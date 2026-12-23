import AppKit
import SwiftUI
import TickoalaCore

/// Expenses and mileage per customer. Billable entries are added to that
/// customer's invoice on top of the hours.
struct ExpensesWindow: View {
    @ObservedObject var model: AppModel

    @State private var showingAdd = false
    @State private var editing: Expense?
    @State private var deleting: Expense?
    @State private var kmRateText = ""

    private var profileId: Int64? {
        model.selectedCustomerId ?? model.profiles.first?.profile.id
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.profiles.isEmpty {
                emptyState
            } else if let profileId {
                content(for: profileId)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        .onAppear(perform: loadKmRate)
        .onChange(of: profileId) { _ in loadKmRate() }
        .sheet(isPresented: $showingAdd) {
            if let profileId {
                ExpenseSheet(model: model, profileId: profileId, expense: nil) { showingAdd = false }
            }
        }
        .sheet(item: $editing) { expense in
            ExpenseSheet(model: model, profileId: expense.profileId, expense: expense) { editing = nil }
        }
        .confirmationDialog(
            "Delete expense \(deleting?.description ?? "")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let target = deleting { model.deleteExpense(id: target.id) }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("It is removed from the invoice of this customer.")
        }
    }

    private var header: some View {
        // One fixed line: the customer, the mileage rate and the two actions fit
        // the narrowest workspace, so resizing never changes the header height.
        HStack(spacing: 12) {
            customerPicker
            mileageRate
                .frame(maxWidth: 240)
            Spacer(minLength: 4)
            customersButton
            addExpenseButton
        }
        .padding(10)
    }

    private var customerPicker: some View {
        Picker("Customer", selection: Binding(
            get: { profileId },
            set: { model.selectedCustomerId = $0; loadKmRate() }
        )) {
            ForEach(model.profiles, id: \.profile.id) { item in
                Text(item.profile.name).tag(Int64?.some(item.profile.id))
            }
        }
        .frame(maxWidth: 260)
    }

    private var mileageRate: some View {
        FormField(label: "Mileage rate", labelWidth: 90) {
            HStack(spacing: 4) {
                FormTextField(text: $kmRateText, prompt: "0.23")
                    .frame(width: 70)
                Text("/ km").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 240, alignment: .leading)
        .onSubmit { saveKmRate() }
    }

    private var customersButton: some View {
        Button("Customers") {
            model.showCustomers()
        }
        .fixedSize()
    }

    private var addExpenseButton: some View {
        Button {
            showingAdd = true
        } label: {
            Label("Add expense", systemImage: "plus")
        }
        .disabled(profileId == nil)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Text("No customer configured yet.")
                .font(.headline)
            Text("Add one in Customers.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Manage customers") {
                model.showCustomers()
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func content(for profileId: Int64) -> some View {
        let expenses = model.expenses(for: profileId)
        return Group {
            if expenses.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Text("No expenses for this customer yet.")
                        .font(.headline)
                    Text("Parking, materials, or a mileage claim; billable entries are added to the invoice.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Add expense") { showingAdd = true }
                        .padding(.top, 4)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let widths = ExpenseColumnWidths(available: geo.size.width)
                    Table(expenses) {
                        TableColumn("Date") { Text(Formatting.day($0.date)) }
                            .width(widths.date)
                        TableColumn("Description") { Text($0.description) }
                            .width(widths.description)
                        TableColumn("Kind") { Text($0.kind.label) }
                            .width(widths.kind)
                        TableColumn("Qty") { expense in
                            Text(expense.kind == .mileage ? "\(Formatting.quantity(expense.quantity)) km" : "—")
                        }
                        .width(widths.qty)
                        TableColumn("Rate") { expense in
                            Text(expense.unitRateCents > 0
                                 ? Formatting.money(cents: expense.unitRateCents, currency: model.selectedCustomer?.currency ?? .eur)
                                 : "—")
                        }
                        .width(widths.rate)
                        TableColumn("Amount") { expense in
                            Text(Formatting.money(cents: expense.amountCents, currency: model.selectedCustomer?.currency ?? .eur))
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.trailing, 4)
                        }
                        .width(widths.amount)
                        TableColumn("Invoice") { expense in
                            let state = model.expenseInvoiceState(expense)
                            Image(systemName: invoiceSymbol(state))
                                .foregroundStyle(invoiceColor(state))
                                .help(invoiceHelp(state))
                                .accessibilityLabel(invoiceHelp(state))
                        }
                        .width(widths.invoice)
                        TableColumn("") { expense in
                            HStack(spacing: 6) {
                                Button { editing = expense } label: { Image(systemName: "pencil") }
                                    .accessibilityLabel("Edit expense")
                                    .help("Edit")
                                Button { deleting = expense } label: { Image(systemName: "trash") }
                                    .accessibilityLabel("Delete expense")
                                    .help("Delete")
                            }
                        }
                        .width(widths.actions)
                    }
                    .tableStyle(.inset(alternatesRowBackgrounds: false))
                    .scrollContentBackground(.hidden)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
    }

    private func invoiceSymbol(_ state: AppModel.ExpenseInvoiceState) -> String {
        switch state {
        case .invoiced: return "checkmark.circle.fill"
        case .addedAfterIssue: return "exclamationmark.circle.fill"
        case .billable: return "circle"
        case .notBillable: return "minus.circle"
        }
    }

    private func invoiceColor(_ state: AppModel.ExpenseInvoiceState) -> Color {
        switch state {
        case .invoiced: return .green
        case .addedAfterIssue: return .orange
        case .billable, .notBillable: return .secondary
        }
    }

    private func invoiceHelp(_ state: AppModel.ExpenseInvoiceState) -> String {
        switch state {
        case .invoiced(let number): return "On invoice \(number)"
        case .addedAfterIssue(let number): return "Added after invoice \(number) was issued — not on that document"
        case .billable: return "Billable — not yet on an invoice"
        case .notBillable: return "Not invoiced"
        }
    }

    private func loadKmRate() {
        guard let profileId, let profile = model.profile(id: profileId) else {
            kmRateText = ""
            return
        }
        kmRateText = profile.kmRateCents > 0 ? Formatting.decimalAmount(cents: profile.kmRateCents) : ""
    }

    private func saveKmRate() {
        guard let profileId else { return }
        let trimmed = kmRateText.trimmingCharacters(in: .whitespaces)
        let cents = trimmed.isEmpty ? 0 : (Formatting.parseMoneyCents(trimmed) ?? -1)
        guard cents >= 0 else {
            model.errorMessage = "Enter the mileage rate as an amount, for example 0.23."
            return
        }
        model.setCustomerKmRate(id: profileId, cents: cents)
        loadKmRate()
    }
}

private struct ExpenseColumnWidths {
    let date: CGFloat
    let description: CGFloat
    let kind: CGFloat
    let qty: CGFloat
    let rate: CGFloat
    let amount: CGFloat
    let invoice: CGFloat
    let actions: CGFloat

    init(available: CGFloat) {
        let padding: CGFloat = 140
        let base: [CGFloat] = [78, 136, 58, 60, 64, 82, 58, 52]
        let ideals: [CGFloat] = [86, 320, 66, 68, 70, 92, 62, 56]
        var widths = base
        var extra = max(0, available - padding - base.reduce(0, +))
        for index in [1, 5, 0, 4, 3, 2, 6, 7] where extra > 0 {
            let grow = min(extra, ideals[index] - widths[index])
            widths[index] += grow
            extra -= grow
        }
        date = widths[0]
        description = widths[1]
        kind = widths[2]
        qty = widths[3]
        rate = widths[4]
        amount = widths[5]
        invoice = widths[6]
        actions = widths[7]
    }
}

/// Add or edit one expense or mileage claim.
struct ExpenseSheet: View {
    @ObservedObject var model: AppModel
    let profileId: Int64
    let expense: Expense?
    var onClose: () -> Void
    private let profileName: String

    @State private var kind: ExpenseKind
    @State private var date: Date
    @State private var description: String
    @State private var amountText: String
    @State private var kmText: String
    @State private var rateText: String
    @State private var billable: Bool
    @State private var note: String

    init(
        model: AppModel,
        profileId: Int64,
        expense: Expense?,
        initialDate: Date? = nil,
        initialDescription: String? = nil,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.profileId = profileId
        self.expense = expense
        self.onClose = onClose
        let profile = model.profile(id: profileId)
        self.profileName = profile?.name ?? "customer"
        let fallbackDate = initialDate ?? (model.period == .day ? model.anchor : Date())
        _kind = State(initialValue: expense?.kind ?? .expense)
        _date = State(initialValue: expense?.date ?? fallbackDate)
        _description = State(initialValue: expense?.description ?? initialDescription ?? "")
        _amountText = State(initialValue: expense.map { Formatting.decimalAmount(cents: $0.amountCents) } ?? "")
        _kmText = State(initialValue: (expense?.kind == .mileage) ? Formatting.quantity(expense?.quantity ?? 0) : "")
        _rateText = State(initialValue: {
            if let expense, expense.kind == .mileage, expense.unitRateCents > 0 {
                return Formatting.decimalAmount(cents: expense.unitRateCents)
            }
            if let rate = profile?.kmRateCents, rate > 0 { return Formatting.decimalAmount(cents: rate) }
            return ""
        }())
        _billable = State(initialValue: expense?.billable ?? true)
        _note = State(initialValue: expense?.note ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(profileName)
                .font(.headline)
            FormSection(title: title) {
                Picker("Kind", selection: $kind) {
                    ForEach(ExpenseKind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                DatePicker("Date", selection: $date, displayedComponents: .date)

                FormField(label: "Description") {
                    VStack(alignment: .leading, spacing: 2) {
                        FormTextField(text: $description, prompt: kind == .mileage ? "Trip for \(profileName)" : "Parking, materials, travel…")
                        if let fieldError = descriptionError {
                            Text(fieldError).font(.caption).foregroundStyle(.red)
                        }
                    }
                }

                if kind == .expense {
                    FormField(label: "Amount") {
                        VStack(alignment: .leading, spacing: 2) {
                            FormTextField(text: $amountText, prompt: "12.50")
                            if let fieldError = amountError {
                                Text(fieldError).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                } else {
                    FormField(label: "Kilometres") {
                        VStack(alignment: .leading, spacing: 2) {
                            FormTextField(text: $kmText, prompt: "120")
                            if let fieldError = kmError {
                                Text(fieldError).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                    FormField(label: "Rate per km") {
                        VStack(alignment: .leading, spacing: 2) {
                            FormTextField(text: $rateText, prompt: "0.23")
                            if let fieldError = rateError {
                                Text(fieldError).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                    Text("Amount: \(Formatting.money(cents: mileageCents, currency: model.profile(id: profileId)?.currency ?? .eur))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Toggle("Add to the invoice", isOn: $billable)

                FormField(label: "Note") {
                    FormTextField(text: $note, prompt: "optional")
                }
            }

            if let error = model.errorMessage, !error.isEmpty, !isValid {
                Text(error).foregroundStyle(.red)
            }

            HStack {
                Button(expense == nil ? "Add" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isValid)
                Button("Cancel", role: .cancel) { onClose() }
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 440)
    }

    private var title: String {
        if let expense { return "Edit \(expense.kind.label.lowercased())" }
        return kind == .mileage ? "Trip for \(profileName)" : "Expense for \(profileName)"
    }

    private var numericKm: Double? {
        Double(kmText.replacingOccurrences(of: ",", with: "."))
    }

    private var descriptionError: String? {
        description.trimmingCharacters(in: .whitespaces).isEmpty ? "Enter a description." : nil
    }

    private var amountError: String? {
        let trimmed = amountText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Enter an amount." }
        guard let cents = Formatting.parseMoneyCents(trimmed), cents > 0 else {
            return "Enter an amount greater than 0, for example 12.50."
        }
        return nil
    }

    private var kmError: String? {
        let trimmed = kmText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Enter the distance in kilometres." }
        guard let km = numericKm, km > 0 else { return "Enter a distance greater than 0." }
        return nil
    }

    private var rateError: String? {
        let trimmed = rateText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Enter a rate per kilometre." }
        guard let cents = Formatting.parseMoneyCents(trimmed), cents > 0 else {
            return "Enter a rate greater than 0, for example 0.23."
        }
        return nil
    }

    private var mileageCents: Int {
        let km = numericKm ?? 0
        let rate = Formatting.parseMoneyCents(rateText) ?? 0
        return Expense.mileageAmountCents(kilometres: km, rateCentsPerKm: rate)
    }

    private var isValid: Bool {
        guard descriptionError == nil else { return false }
        switch kind {
        case .expense:
            return amountError == nil
        case .mileage:
            return kmError == nil && rateError == nil
        }
    }

    private func save() {
        let km = Double(kmText.replacingOccurrences(of: ",", with: ".")) ?? 0
        let rate = Formatting.parseMoneyCents(rateText) ?? 0
        let amount = Formatting.parseMoneyCents(amountText) ?? 0
        if let expense {
            model.updateExpense(
                id: expense.id, date: date, description: description, kind: kind,
                quantity: km, unitRateCents: rate, amountCents: amount, billable: billable, note: note
            )
        } else {
            guard model.addExpense(
                profileId: profileId, date: date, description: description, kind: kind,
                quantity: km, unitRateCents: rate, amountCents: amount, billable: billable, note: note
            ) else { return }
        }
        onClose()
    }
}
