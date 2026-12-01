import AppKit
import SwiftUI
import TickoalaCore

/// The monthly invoices: what the reminder opens. Per customer a PO field, an
/// email address, and buttons to save the PDF, export the hours, or send it.
struct InvoicesWindow: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    @State private var poNumbers: [Int64: String] = [:]
    @State private var emails: [Int64: String] = [:]
    @State private var attachCSV: [Int64: Bool] = [:]
    @State private var attachHoursPDF: [Int64: Bool] = [:]
    @State private var status: String?
    @State private var sendingId: Int64?
    @State private var sendTarget: AppModel.InvoiceCandidate?
    @State private var deleteTarget: Store.IssuedInvoice?
    @State private var creditTarget: Store.IssuedInvoice?
    @State private var creditSendTarget: Store.IssuedInvoice?
    @State private var detailTarget: Store.IssuedInvoice?
    @State private var showHistory = true

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    let candidates = model.invoiceCandidates()
                    if candidates.isEmpty {
                        Text("No hours to invoice for \(periodLabel).")
                            .foregroundStyle(.secondary)
                            .padding(.top, 40)
                    } else {
                        ForEach(candidates) { candidate in
                            candidateBox(candidate)
                        }
                    }
                    historySection
                }
                .padding()
            }
            Divider()
            footer
        }
        // Narrower and the history row is wider than the pane, clipping its left
        // — including the paid checkbox, which then cannot be clicked at all.
        .frame(minWidth: 840, minHeight: 480)
        .tickoalaWindowBackground()
        .onAppear(perform: loadFields)
        .onAppear(perform: openFocusedInvoiceIfNeeded)
        .onChange(of: model.focusedInvoiceNumber) { _ in openFocusedInvoiceIfNeeded() }
        .confirmationDialog(
            "Send invoice to \(sendTarget?.profile.name ?? "")?",
            isPresented: Binding(get: { sendTarget != nil }, set: { if !$0 { sendTarget = nil } }),
            titleVisibility: .visible
        ) {
            if let target = sendTarget {
                Button("Send to \(email(target))") {
                    let candidate = target
                    sendTarget = nil
                    send(candidate)
                }
            }
            Button("Cancel", role: .cancel) { sendTarget = nil }
        } message: {
            Text(attachmentSummary(sendTarget) + " " + sendSummary(sendTarget))
        }
        .confirmationDialog(
            "Send credit note \(creditSendTarget?.number ?? "")?",
            isPresented: Binding(
                get: { creditSendTarget != nil },
                set: { if !$0 { creditSendTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = creditSendTarget {
                Button("Send to \(creditRecipient(target) ?? "")") {
                    creditSendTarget = nil
                    sendCreditNow(target)
                }
            }
            Button("Cancel", role: .cancel) { creditSendTarget = nil }
        } message: {
            if let target = creditSendTarget {
                Text(creditSendSummary(target))
            }
        }
        .alert(
            "Delete invoice \(deleteTarget?.number ?? "")?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let target = deleteTarget { model.deleteInvoice(target) }
                deleteTarget = nil
                status = "Invoice removed from the history."
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Removes it from the history. The recorded hours stay, so you can issue it again.")
        }
        .confirmationDialog(
            "Credit invoice \(creditTarget?.number ?? "")?",
            isPresented: Binding(get: { creditTarget != nil }, set: { if !$0 { creditTarget = nil } }),
            titleVisibility: .visible
        ) {
            if let target = creditTarget {
                Button("Create credit note for \(target.profileName)") {
                    creditTarget = nil
                    credit(target)
                }
            }
            Button("Cancel", role: .cancel) { creditTarget = nil }
        } message: {
            Text("Creates a credit note that reverses this invoice, with its own number and a reference to the original. The original stays in the history.")
        }
        .sheet(item: $detailTarget) { item in
            InvoiceDetailSheet(
                model: model,
                item: item,
                onPDF: { detailTarget = nil; saveHistoryPDF(item) },
                onUBL: { detailTarget = nil; saveHistoryUBL(item) },
                onResend: { detailTarget = nil; resend(item) },
                onCredit: { detailTarget = nil; creditTarget = item },
                onShowPeriod: {
                    detailTarget = nil
                    model.showInvoicePeriod(historyPeriod(item))
                }
            )
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Invoices").font(.headline)
                    Button { model.shiftInvoicePeriod(-1) } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.borderless)
                    .help("Previous period")
                    Text(periodLabel).font(.headline).monospacedDigit()
                    Button { model.shiftInvoicePeriod(1) } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.borderless)
                    .help("Next period")
                }
                Text(periodCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("", selection: periodKindBinding) {
                ForEach(InvoicePeriodKind.allCases, id: \.self) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("How much time one invoice covers")
            if let status {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Button("Invoice settings") {
                NSApp.activateForUI()
                openWindow(id: "invoice-settings")
            }
        }
        .padding(12)
    }

    private var footer: some View {
        HStack {
            if let summary = outstandingSummary {
                Text(summary)
                    .font(.callout)
                    .foregroundStyle(model.overdueInvoices.isEmpty ? Color.secondary : Color.orange)
                Spacer()
            } else if model.invoiceSettings().senderName.isEmpty {
                Text("⚠︎ Fill in your sender details first, otherwise the invoice has no address.")
                    .font(.callout)
                    .foregroundStyle(.orange)
            } else if !model.invoiceSettings().canSendEmail {
                Text("Set the SMTP server under Invoice settings to send invoices by email.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("Tip: close this window when you are done; it reopens automatically on the 1st.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(10)
    }

    /// Every invoice ever issued, so past months stay findable. Clicking the row
    /// jumps the window to that month; the buttons rebuild the PDF, export the
    /// hours, or send the invoice again.
    @ViewBuilder
    private var historySection: some View {
        let invoices = model.issuedInvoices()
        if !invoices.isEmpty {
            DisclosureGroup(isExpanded: $showHistory) {
                VStack(spacing: 0) {
                    ForEach(invoices) { invoice in
                        HStack(spacing: 8) {
                            if !invoice.isCredit {
                                Toggle("Paid", isOn: Binding(
                                    get: { invoice.isPaid },
                                    set: { model.setInvoicePaid(invoice, paid: $0) }
                                ))
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                                .accessibilityLabel(invoice.isPaid ? "Mark unpaid" : "Mark paid")
                                .help(invoice.isPaid ? "Paid — click to reopen" : "Mark this invoice as paid")
                            }
                            Button {
                                detailTarget = invoice
                            } label: {
                                HStack(spacing: 10) {
                                    Text(historyLabel(invoice))
                                        .monospacedDigit()
                                        .frame(width: 150, alignment: .leading)
                                    Text(invoice.profileName).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(documentLabel(invoice))
                                        .foregroundStyle(invoice.isCredit ? .orange : .secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                    if !invoice.hasSnapshot {
                                        Text("reconstructed")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .fixedSize()
                                            .help("Issued before this version stored the document; made from current data")
                                    }
                                    if invoice.isOverdue() {
                                        Text("\(invoice.daysLate())d late")
                                            .foregroundStyle(.orange)
                                            .fixedSize()
                                    }
                                    Text(Formatting.money(cents: invoice.totalCents, currency: invoice.currency))
                                        .monospacedDigit()
                                        .frame(width: 100, alignment: .trailing)
                                    Text(Formatting.day(invoice.issuedAt))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                        .frame(width: 90, alignment: .trailing)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Open this document")

                            if sendingId == invoice.profileId {
                                ProgressView().controlSize(.small)
                            }
                            Button("Resend") { resend(invoice) }
                            if !invoice.isCredit {
                                Button("Credit") { creditTarget = invoice }
                                    .help("Create a credit note that reverses this invoice")
                            }
                            Menu("Export") {
                                Button("PDF") { saveHistoryPDF(invoice) }
                                Button("UBL") { saveHistoryUBL(invoice) }
                                if !invoice.isCredit {
                                    Button("CSV") { exportHistoryCSV(invoice) }
                                }
                            }
                            .fixedSize()
                            Button {
                                deleteTarget = invoice
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Delete \(documentLabel(invoice))")
                            .help("Delete this document from the history")
                        }
                        .controlSize(.small)
                        .disabled(sendingId != nil)
                        .padding(.vertical, 3)
                        Divider()
                    }
                }
                .padding(.top, 4)
            } label: {
                Text("Invoice history (\(invoices.count))").font(.headline)
            }
            .padding(.top, 8)
        }
    }

    private func candidateBox(_ candidate: AppModel.InvoiceCandidate) -> some View {
        FormSection {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(candidate.profile.name).font(.headline)
                    Spacer()
                    if let number = candidate.number {
                        Text("Invoice \(number)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if let issued = issuedInvoice(for: candidate) {
                        Toggle("Paid", isOn: Binding(
                            get: { issued.isPaid },
                            set: { model.setInvoicePaid(issued, paid: $0) }
                        ))
                        .toggleStyle(.checkbox)
                        .accessibilityLabel(issued.isPaid ? "Mark unpaid" : "Mark paid")
                        .help(issued.isPaid ? "Paid — click to reopen" : "Mark this invoice as paid")
                    }
                }
                Text(summary(candidate))
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if candidate.lines.count > 1 {
                    Text(lineSummary(candidate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                let missing = missingFields(candidate)
                if !missing.isEmpty {
                    HStack(spacing: 8) {
                        Text("⚠︎ Not ready to invoice: fill in \(missing.joined(separator: ", ")).")
                            .font(.callout)
                            .foregroundStyle(.orange)
                        if missing.contains(where: { $0.hasPrefix("your ") }) {
                            Button("Open invoice settings") {
                                NSApp.activateForUI()
                                openWindow(id: "invoice-settings")
                            }
                            .controlSize(.small)
                        }
                        if missing.contains(where: { !$0.hasPrefix("your ") }) {
                            Button("Fill in customer details") {
                                model.selectedCustomerId = candidate.profile.id
                                NSApp.activateForUI()
                                openWindow(id: "customers")
                            }
                            .controlSize(.small)
                            .help("Opens this customer's address and billing fields")
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("PO number", text: poBinding(candidate), prompt: Text("Purchase order, optional"))
                        .frame(maxWidth: 200)
                    TextField("Email", text: emailBinding(candidate), prompt: Text("client@example.com"))
                        .frame(maxWidth: 220)
                }

                HStack(spacing: 8) {
                    Menu("Export") {
                        Button("Invoice PDF") { createPDF(candidate) }
                            .disabled(!missing.isEmpty)
                        Button("UBL/Peppol XML") { exportUBL(candidate) }
                            .disabled(!missing.isEmpty)
                        Divider()
                        Button("Hours CSV") { exportCSV(candidate) }
                    }
                    .fixedSize()
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Include hours in PDF", isOn: hoursPDFBinding(candidate))
                        Toggle("Include hours CSV", isOn: csvBinding(candidate))
                    }
                    .toggleStyle(.checkbox)
                    if sendingId == candidate.id {
                        ProgressView().controlSize(.small)
                    }
                    Button("Approve & send") { sendTarget = candidate }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!missing.isEmpty || !canSend(candidate) || sendingId != nil)
                }
            }
        }
    }

    private var periodKindBinding: Binding<InvoicePeriodKind> {
        Binding(
            get: { model.invoicePeriodKind },
            set: { model.setInvoicePeriodKind($0) }
        )
    }

    private var periodLabel: String {
        let range = model.invoicePeriod
        switch model.invoicePeriodKind {
        case .month:
            return String(Formatting.day(range.start).prefix(7))
        case .week, .twoWeeks:
            let last = Formatting.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
            return "\(Formatting.day(range.start)) – \(Formatting.day(last))"
        }
    }

    private var periodCaption: String {
        let kind = model.invoicePeriodKind
        if model.invoicePeriod.start == kind.shifted(-1, from: Date()).start {
            return "The previous \(kind.noun), ready to send."
        }
        if model.invoicePeriod.start == kind.range(containing: Date()).start {
            return "This \(kind.noun) so far, ready to send."
        }
        return "Manually chosen \(kind.noun), ready to send."
    }

    /// The open amount and how much of it is late, for the footer.
    private var outstandingSummary: String? {
        let totals = model.outstandingTotals
        guard !totals.isEmpty else { return nil }
        let amounts = totals
            .map { Formatting.money(cents: $0.cents, currency: $0.currency) }
            .joined(separator: " · ")
        let overdue = model.overdueInvoices.count
        let tail = overdue > 0 ? " · ⚠︎ \(overdue) overdue" : ""
        return "Outstanding \(amounts)\(tail)"
    }

    /// The stored invoice behind a candidate box, once its number is issued.
    private func issuedInvoice(for candidate: AppModel.InvoiceCandidate) -> Store.IssuedInvoice? {
        guard let number = candidate.number else { return nil }
        return model.issuedInvoices().first { $0.number == number }
    }

    private func summary(_ candidate: AppModel.InvoiceCandidate) -> String {
        let worked = Formatting.decimalHours(candidate.grossSeconds)
        let net = Formatting.decimalHours(candidate.netSeconds)
        let money = candidate.profile.hasHourlyRate
            ? Formatting.money(cents: candidate.amountCents - candidate.expensesCents, currency: candidate.profile.currency)
            : "no rate"
        var line = "\(worked) h worked · \(net) h net · \(money)"
        if candidate.expensesCents > 0 {
            line += " + \(Formatting.money(cents: candidate.expensesCents, currency: candidate.profile.currency)) expenses"
        }
        if candidate.totalCents != 0 {
            line += " · subtotal \(Formatting.money(cents: candidate.subtotalCents, currency: candidate.profile.currency))"
            line += " · VAT \(Formatting.money(cents: candidate.vatCents, currency: candidate.profile.currency))"
            line += " · total \(Formatting.money(cents: candidate.totalCents, currency: candidate.profile.currency))"
        }
        return line
    }

    /// The same lines the PDF and UBL will carry, so the preview cannot promise a
    /// different amount than the document.
    private func lineSummary(_ candidate: AppModel.InvoiceCandidate) -> String {
        candidate.lines
            .filter { $0.amountCents != 0 || $0.seconds != 0 }
            .map { line in
                let quantity = line.seconds != 0
                    ? "\(Formatting.decimalHours(abs(line.seconds))) h"
                    : "\(line.quantity ?? 1)"
                return "\(line.label) (\(quantity)) \(Formatting.money(cents: line.amountCents, currency: candidate.profile.currency))"
            }
            .joined(separator: " · ")
    }

    private func poBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<String> {
        Binding(
            get: { poNumbers[candidate.id] ?? candidate.profile.poNumber ?? "" },
            set: { poNumbers[candidate.id] = $0 }
        )
    }

    private func emailBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<String> {
        Binding(
            get: { emails[candidate.id] ?? candidate.profile.billingEmail ?? "" },
            set: { emails[candidate.id] = $0 }
        )
    }

    private func csvBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<Bool> {
        Binding(
            get: { includeCSV(candidate) },
            set: { attachCSV[candidate.id] = $0 }
        )
    }

    private func hoursPDFBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<Bool> {
        Binding(
            get: { includeHoursPDF(candidate) },
            set: { attachHoursPDF[candidate.id] = $0 }
        )
    }

    private func includeCSV(_ candidate: AppModel.InvoiceCandidate?) -> Bool {
        guard let candidate else { return false }
        return attachCSV[candidate.id] ?? model.invoiceSettings().attachHoursCSV
    }

    private func includeHoursPDF(_ candidate: AppModel.InvoiceCandidate?) -> Bool {
        guard let candidate else { return false }
        return attachHoursPDF[candidate.id] ?? model.invoiceSettings().attachHoursPDF
    }

    /// What will be attached to the invoice email, for the send confirmation.
    private func attachmentSummary(_ candidate: AppModel.InvoiceCandidate?) -> String {
        let pdf = includeHoursPDF(candidate)
            ? "the invoice PDF with the hours as extra pages"
            : "the invoice PDF"
        var parts = [pdf]
        if model.invoiceSettings().attachUBL { parts.append("the UBL/Peppol XML") }
        if includeCSV(candidate) { parts.append("the hours CSV") }
        let list = parts.count == 1
            ? parts[0]
            : parts.dropLast().joined(separator: ", ") + " and " + (parts.last ?? "")
        return "Attached: \(list). This cannot be undone."
    }

    private func email(_ candidate: AppModel.InvoiceCandidate) -> String {
        (emails[candidate.id] ?? candidate.profile.billingEmail ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// Who receives the invoice and which CC addresses get a copy, shown in the
    /// confirmation so a resend is reviewed before it leaves.
    private func sendSummary(_ candidate: AppModel.InvoiceCandidate?) -> String {
        guard let candidate else { return "" }
        let recipient = email(candidate)
        var cc = model.invoiceSettings().ccRecipients
        cc += InvoiceSettings.parseAddresses(candidate.profile.billingCc ?? "")
        var parts = ["To: \(recipient.isEmpty ? "no address" : recipient)."]
        if !cc.isEmpty { parts.append("CC: \(cc.joined(separator: ", ")).") }
        return parts.joined(separator: " ")
    }

    private func canSend(_ candidate: AppModel.InvoiceCandidate) -> Bool {
        model.invoiceSettings().canSendEmail && !email(candidate).isEmpty
    }

    /// Invoice details the Belastingdienst requires that are still blank for this
    /// customer, so it is clear why a PDF is refused.
    private func missingFields(_ candidate: AppModel.InvoiceCandidate) -> [String] {
        Invoicing.missingRequiredFields(profile: candidate.profile, sender: model.invoiceSettings())
    }

    private func loadFields() {
        for candidate in model.invoiceCandidates() {
            if poNumbers[candidate.id] == nil { poNumbers[candidate.id] = candidate.profile.poNumber ?? "" }
            if emails[candidate.id] == nil { emails[candidate.id] = candidate.profile.billingEmail ?? "" }
        }
    }

    /// Opens the document another pane asked for, such as a VAT row. Cleared at
    /// once, so a second request for the same number still opens it.
    private func openFocusedInvoiceIfNeeded() {
        guard let number = model.focusedInvoiceNumber else { return }
        model.focusedInvoiceNumber = nil
        guard let item = model.issuedInvoices().first(where: { $0.number == number }) else { return }
        showHistory = true
        detailTarget = item
    }

    private func createPDF(_ candidate: AppModel.InvoiceCandidate) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = pdfName(candidate)
        panel.message = "Save the invoice for \(candidate.profile.name)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let invoice = model.makeInvoice(profileId: candidate.profile.id, poNumber: po(candidate)) else {
            status = model.errorMessage ?? "Could not build the invoice."
            return
        }
        if model.write(invoice, to: url, includeHours: includeHoursPDF(candidate)) {
            status = "Invoice \(invoice.number) saved."
        }
        model.refresh()
        loadFields()
    }

    private func exportUBL(_ candidate: AppModel.InvoiceCandidate) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.xml]
        panel.nameFieldStringValue = ublName(candidate)
        panel.message = "Save the UBL/Peppol invoice for \(candidate.profile.name)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let invoice = model.makeInvoice(profileId: candidate.profile.id, poNumber: po(candidate)) else {
            status = model.errorMessage ?? "Could not build the invoice."
            return
        }
        if model.writeUBL(invoice, to: url) {
            status = "UBL \(invoice.number) saved."
        }
        model.refresh()
        loadFields()
    }

    private func exportCSV(_ candidate: AppModel.InvoiceCandidate) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "hours-\(safeName(candidate.profile.name))-\(periodLabel).csv"
        panel.message = "Export the hours of \(candidate.profile.name) for \(periodLabel)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if model.exportMonthlyCSV(profileId: candidate.profile.id, to: url) {
            status = "CSV saved."
        }
    }

    private func historyPeriod(_ invoice: Store.IssuedInvoice) -> DateRange {
        DateRange(start: invoice.periodStart, end: invoice.periodEnd)
    }

    /// How a stored invoice's period reads in the history list.
    private func historyLabel(_ invoice: Store.IssuedInvoice) -> String {
        let range = historyPeriod(invoice)
        guard InvoicePeriodKind.matching(start: range.start, end: range.end) == .month else {
            let last = Formatting.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
            return "\(Formatting.day(range.start)) – \(Formatting.day(last))"
        }
        return String(Formatting.day(range.start).prefix(7))
    }

    /// A short, file-name-safe tag for a stored invoice's period.
    private func fileLabel(_ invoice: Store.IssuedInvoice) -> String {
        Invoicing.periodTag(start: invoice.periodStart, end: invoice.periodEnd)
    }

    /// How a stored document reads in the history: a credit names the invoice it
    /// reverses, so the reference the Belastingdienst asks for is visible.
    private func documentLabel(_ invoice: Store.IssuedInvoice) -> String {
        guard invoice.isCredit else { return "Invoice \(invoice.number)" }
        let original = invoice.creditForNumber.map { " for \($0)" } ?? ""
        return "Credit \(invoice.number)\(original)"
    }

    /// What a history row shows as its file name stem.
    private func documentFile(_ invoice: Store.IssuedInvoice) -> String {
        "\(invoice.isCredit ? "credit" : "invoice")-\(invoice.number)-\(safeName(invoice.profileName))"
    }

    /// The frozen document behind a stored number, or a reconstruction for a row
    /// from an older build.
    private func rebuild(_ item: Store.IssuedInvoice) -> Invoice? {
        model.issuedDocument(item)
    }

    private func saveHistoryPDF(_ item: Store.IssuedInvoice) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(documentFile(item)).pdf"
        panel.message = "Save the \(item.isCredit ? "credit note" : "invoice") for \(item.profileName)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let invoice = rebuild(item) else {
            status = model.errorMessage ?? "Could not rebuild the invoice."
            return
        }
        if model.write(
            invoice, to: url,
            includeHours: !item.isCredit && model.invoiceSettings().attachHoursPDF
        ) {
            status = "\(item.isCredit ? "Credit" : "Invoice") \(invoice.number) saved."
            NSWorkspace.shared.open(url)
        }
        model.refresh()
        loadFields()
    }

    private func saveHistoryUBL(_ item: Store.IssuedInvoice) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.xml]
        panel.nameFieldStringValue = "\(documentFile(item)).xml"
        panel.message = "Save the UBL/Peppol \(item.isCredit ? "credit note" : "invoice") for \(item.profileName)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let invoice = rebuild(item) else {
            status = model.errorMessage ?? "Could not rebuild the invoice."
            return
        }
        if model.writeUBL(invoice, to: url) {
            status = "UBL \(invoice.number) saved."
            NSWorkspace.shared.open(url)
        }
        model.refresh()
        loadFields()
    }

    /// Makes the credit note for an invoice, then offers to save its PDF.
    private func credit(_ item: Store.IssuedInvoice) {
        guard let credit = model.makeCredit(originalNumber: item.number) else {
            status = model.errorMessage ?? "Could not create the credit note."
            return
        }
        status = "Credit \(credit.number) for invoice \(item.number) created."
        model.refresh()
        loadFields()
        saveCreditPDF(credit)
    }

    private func saveCreditPDF(_ credit: Invoice) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "credit-\(credit.number)-\(safeName(credit.profile.name)).pdf"
        panel.message = "Save the credit note for \(credit.profile.name)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if model.write(credit, to: url) {
            status = "Credit \(credit.number) saved."
            NSWorkspace.shared.open(url)
        }
    }

    private func exportHistoryCSV(_ item: Store.IssuedInvoice) {
        let label = fileLabel(item)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "hours-\(safeName(item.profileName))-\(label).csv"
        panel.message = "Export the hours of \(item.profileName) for \(label)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if model.exportMonthlyCSV(profileId: item.profileId, period: historyPeriod(item), to: url) {
            status = "CSV saved."
        }
    }

    private func resend(_ item: Store.IssuedInvoice) {
        if item.isCredit { resendCredit(item) } else { resendHistory(item) }
    }

    private func resendHistory(_ item: Store.IssuedInvoice) {
        model.showInvoicePeriod(historyPeriod(item))
        if let candidate = model.invoiceCandidates().first(where: { $0.id == item.profileId }) {
            sendTarget = candidate
        } else {
            status = "No invoice to rebuild for \(item.profileName)."
        }
    }

    /// Emails a stored credit note to the customer's billing address, after the
    /// confirmation has shown the recipient and CC list.
    private func resendCredit(_ item: Store.IssuedInvoice) {
        guard let recipient = creditRecipient(item), !recipient.isEmpty else {
            status = "No email address for \(item.profileName)."
            return
        }
        creditSendTarget = item
    }

    private func creditRecipient(_ item: Store.IssuedInvoice) -> String? {
        model.profile(id: item.profileId)?.billingEmail?.trimmingCharacters(in: .whitespaces)
    }

    private func creditSendSummary(_ item: Store.IssuedInvoice) -> String {
        let recipient = creditRecipient(item) ?? "no address"
        var cc = model.invoiceSettings().ccRecipients
        cc += InvoiceSettings.parseAddresses(model.profile(id: item.profileId)?.billingCc ?? "")
        var text = "Attached: the credit PDF"
        if model.invoiceSettings().attachUBL { text += " and the UBL/Peppol XML" }
        text += ". To: \(recipient)."
        if !cc.isEmpty { text += " CC: \(cc.joined(separator: ", "))." }
        return text + " This cannot be undone."
    }

    private func sendCreditNow(_ item: Store.IssuedInvoice) {
        guard let recipient = creditRecipient(item), !recipient.isEmpty else {
            status = "No email address for \(item.profileName)."
            return
        }
        guard let credit = model.makeCredit(item) else {
            status = model.errorMessage ?? "Could not rebuild the credit note."
            return
        }
        sendingId = item.profileId
        status = "Sending credit \(credit.number)…"
        Task {
            do {
                try await model.sendInvoice(credit, to: recipient, attachCSV: false)
                status = "Credit \(credit.number) sent to \(recipient)."
            } catch {
                status = "Sending failed: \(error)"
            }
            sendingId = nil
            model.refresh()
            loadFields()
        }
    }

    private func send(_ candidate: AppModel.InvoiceCandidate) {
        let recipient = email(candidate)
        guard !recipient.isEmpty else {
            status = "No email address for \(candidate.profile.name)."
            return
        }
        guard let invoice = model.makeInvoice(profileId: candidate.profile.id, poNumber: po(candidate)) else {
            status = model.errorMessage ?? "Could not build the invoice."
            return
        }
        sendingId = candidate.id
        status = "Sending invoice \(invoice.number)…"
        let csv = includeCSV(candidate)
        let hours = includeHoursPDF(candidate)
        Task {
            do {
                try await model.sendInvoice(
                    invoice, to: recipient, attachCSV: csv, includeHours: hours
                )
                status = "Invoice \(invoice.number) sent to \(recipient)."
            } catch {
                status = "Sending failed: \(error)"
            }
            sendingId = nil
            model.refresh()
            loadFields()
        }
    }

    private func po(_ candidate: AppModel.InvoiceCandidate) -> String? {
        let value = (poNumbers[candidate.id] ?? "").trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private func ublName(_ candidate: AppModel.InvoiceCandidate) -> String {
        let client = safeName(candidate.profile.name)
        if let number = candidate.number {
            return "invoice-\(number)-\(client).xml"
        }
        return "invoice-\(client)-\(periodLabel).xml"
    }

    private func pdfName(_ candidate: AppModel.InvoiceCandidate) -> String {
        let client = safeName(candidate.profile.name)
        if let number = candidate.number {
            return "invoice-\(number)-\(client).pdf"
        }
        return "invoice-\(client)-\(periodLabel).pdf"
    }

    private func safeName(_ name: String) -> String {
        name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }
}
/// The issued document itself: what the customer received, with the actions that
/// belong to that number. The figures come from the frozen copy, never from the
/// current rates or hours.
private struct InvoiceDetailSheet: View {
    @ObservedObject var model: AppModel
    let item: Store.IssuedInvoice
    let document: Invoice?
    var onPDF: () -> Void
    var onUBL: () -> Void
    var onResend: () -> Void
    var onCredit: () -> Void
    var onShowPeriod: () -> Void

    @Environment(\.dismiss) private var dismiss

    init(
        model: AppModel,
        item: Store.IssuedInvoice,
        onPDF: @escaping () -> Void,
        onUBL: @escaping () -> Void,
        onResend: @escaping () -> Void,
        onCredit: @escaping () -> Void,
        onShowPeriod: @escaping () -> Void
    ) {
        self.model = model
        self.item = item
        self.document = model.issuedDocument(item)
        self.onPDF = onPDF
        self.onUBL = onUBL
        self.onResend = onResend
        self.onCredit = onCredit
        self.onShowPeriod = onShowPeriod
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    facts
                    lines
                    totals
                    if !item.hasSnapshot {
                        Text("This number was issued before Tickoala stored the document. The figures are reconstructed from current data and can differ from what the customer received.")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }
            Divider()
            actions
        }
        .frame(width: 560, height: 520)
        .tickoalaWindowBackground()
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.isCredit ? "Credit \(item.number)" : "Invoice \(item.number)")
                    .font(.title3.bold())
                Text(item.profileName)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if item.isCredit {
                Text("Credit note").foregroundStyle(.orange)
            } else if item.isPaid {
                Text("Paid").foregroundStyle(.green)
            } else if item.isOverdue() {
                Text("\(item.daysLate()) days late").foregroundStyle(.orange)
            } else {
                Text("Open").foregroundStyle(.secondary)
            }
        }
        .padding(14)
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 6) {
            fact("Period", periodText)
            fact("Issued", Formatting.day(item.issuedAt))
            if let due = item.dueAt, !item.isCredit {
                fact("Due", Formatting.day(due))
            }
            if item.isCredit, let original = item.creditForNumber {
                fact("Reverses", "invoice \(original)")
            }
            if let po = item.poNumber, !po.isEmpty {
                fact("PO number", po)
            }
            if let sent = item.sentAt {
                fact("Sent", Formatting.day(sent))
            }
            if let error = item.sendError, !error.isEmpty {
                fact("Send error", error)
            }
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lines").font(.headline)
            if let document {
                ForEach(Array(document.lines.enumerated()), id: \.offset) { _, line in
                    HStack {
                        Text(line.label).lineLimit(1)
                        Spacer()
                        Text(Formatting.money(cents: line.amountCents, currency: document.currency))
                            .monospacedDigit()
                    }
                    .font(.callout)
                }
            } else {
                Text("Could not read the document.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var totals: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            total("Subtotal", item.totalCents - vatCents)
            total("VAT", vatCents)
            total("Total", item.totalCents, bold: true)
        }
    }

    private var vatCents: Int {
        document?.vatCents ?? 0
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(value)
            Spacer()
        }
        .font(.callout)
    }

    private func total(_ label: String, _ cents: Int, bold: Bool = false) -> some View {
        HStack {
            Text(label).font(bold ? .headline : .callout)
            Spacer()
            Text(Formatting.money(cents: cents, currency: item.currency))
                .font(bold ? .headline : .callout)
                .monospacedDigit()
        }
    }

    private var actions: some View {
        HStack {
            Button("PDF") { onPDF() }
            Button("UBL") { onUBL() }
            Button("Resend") { onResend() }
            if !item.isCredit {
                Button("Credit") { onCredit() }
            }
            Spacer()
            Button("Show period") { onShowPeriod() }
            Button("Close") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(12)
    }

    private var periodText: String {
        let range = DateRange(start: item.periodStart, end: item.periodEnd)
        let last = Formatting.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
        return "\(Formatting.day(range.start)) – \(Formatting.day(last))"
    }
}
