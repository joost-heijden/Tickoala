import AppKit
import SwiftUI
import TickoalaCore

/// Customer management: name, hourly rate and the Wi-Fi networks on which the
/// tracker starts automatically. This is where a customer is created without the
/// command line too.
struct CustomersWindow: View {
    @ObservedObject var model: AppModel
    @State private var showingAdd = false
    @State private var showArchived = false
    /// The list's own selection, limited to the rows currently visible. Switching
    /// Active/Archived can therefore never leave another customer's form open.
    @State private var selection: Int64?

    var body: some View {
        // A plain two-column layout, not a nested NavigationSplitView: the list
        // keeps its width while the form fills the rest, so clicking a customer
        // or resizing the window never shifts the list.
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Picker("", selection: $showArchived) {
                    Text("Active").tag(false)
                    Text("Archived").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(8)
                Divider()
                customerList
                Divider()
                HStack {
                    Button {
                        showingAdd = true
                    } label: {
                        Label("Add customer", systemImage: "plus")
                    }
                    Spacer()
                }
                .padding(8)
            }
            .frame(width: 250)
            .background(Color(nsColor: .tickoalaWindow))

            Divider()

            Group {
                if let customer = selectedVisibleCustomer {
                    CustomerForm(model: model, profile: customer)
                        .id(customer.id)
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        .sheet(isPresented: $showingAdd) {
            AddCustomerSheet(model: model) { showingAdd = false }
        }
        .onAppear {
            syncSelection()
            if model.wantsNewCustomerForm {
                model.wantsNewCustomerForm = false
                showingAdd = true
            }
        }
        .onChange(of: model.selectedCustomerId) { _ in syncSelection() }
        .onChange(of: model.wantsNewCustomerForm) { wants in
            if wants {
                model.wantsNewCustomerForm = false
                showingAdd = true
            }
        }
        .onChange(of: showArchived) { _ in
            if let selection, !visibleProfiles.contains(where: { $0.id == selection }) {
                self.selection = visibleProfiles.first?.id
                model.selectedCustomerId = self.selection
            }
        }
        .onChange(of: selection) { newValue in
            if let newValue { model.selectedCustomerId = newValue }
        }
        .onChange(of: model.allProfiles.map(\.id)) { _ in
            if let selection, !visibleProfiles.contains(where: { $0.id == selection }) {
                self.selection = visibleProfiles.first?.id
            }
        }
    }

    /// The visible customer behind the list selection; never falls back to a
    /// customer outside the shown Active/Archived list.
    private var selectedVisibleCustomer: Profile? {
        guard let selection else { return nil }
        return visibleProfiles.first { $0.id == selection }
    }

    private func syncSelection() {
        let visible = visibleProfiles
        if let current = selection, visible.contains(where: { $0.id == current }) { return }
        if let selected = model.selectedCustomerId, visible.contains(where: { $0.id == selected }) {
            selection = selected
        } else {
            selection = visible.first?.id
        }
    }

    private var customerList: some View {
        List(selection: $selection) {
            ForEach(visibleProfiles, id: \.id) { profile in
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(profile.name)
                        Text(profile.hasHourlyRate
                             ? "\(Formatting.money(cents: profile.hourlyRateCents, currency: profile.currency)) per hour"
                             : "no hourly rate")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !profile.active {
                        Text("archived")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(Int64?.some(profile.id))
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .background(Color(nsColor: .tickoalaWindow))
    }

    /// Active customers in the timer; archived ones stay findable here so they
    /// can be reviewed and reactivated.
    private var visibleProfiles: [Profile] {
        model.allProfiles.filter { $0.active != showArchived }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text(showArchived ? "No archived customers." : "No customer configured yet.")
                .font(.headline)
            Text(showArchived
                 ? "Archived customers appear here; reactivate one to work with it again."
                 : "Add a customer with a Wi-Fi network and an hourly rate.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if !showArchived {
                Button("Add customer") { showingAdd = true }
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The detail form of one customer: name, rate and Wi-Fi networks.
private struct CustomerForm: View {
    @ObservedObject var model: AppModel
    let profile: Profile
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case billingAddress
        case vatNumber
        case billingEmail
    }

    @State private var name = ""
    @State private var rateText = ""
    @State private var currency: Currency = .eur
    @State private var travelRateText = ""
    @State private var commuteRateText = ""
    @State private var retainerDescription = ""
    @State private var retainerAmountText = ""
    @State private var retainerActive = false
    @State private var retainerHasEnd = false
    @State private var retainerEnd = Date()
    @State private var retainerRecurrence: RetainerRecurrence = .monthly
    @State private var roundingMinutes = 0
    @State private var roundUp = false
    @State private var minimumText = ""
    @State private var eveningPercent = 0
    @State private var weekendPercent = 0
    @State private var eveningStart = Date()
    @State private var newContext = ""
    @State private var active = true
    @State private var loaded = false
    @State private var newProjectNumber = ""
    @State private var newProjectName = ""
    @State private var billingAddress = ""
    @State private var vatNumber = ""
    @State private var vatRate = 21
    @State private var poNumber = ""
    @State private var billingEmail = ""
    @State private var billingCc = ""
    @State private var radius = 150
    @State private var confirmDelete = false
    @State private var breakEnabled = false
    @State private var breakMinutes = 30
    @State private var breakThresholdHours = 6
    @State private var breakThresholdMinutes = 0
    @State private var kmRateText = ""
    @State private var newProjectBudget = ""
    @State private var includedText = ""
    @State private var agreementHasStart = false
    @State private var agreementStart = Date()
    @State private var scheduleRateText = ""
    @State private var scheduleRateDate = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !profile.active {
                    HStack {
                        Text("This customer is archived. It stays out of the timer, but its history is kept.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reactivate") {
                            model.setCustomerActive(id: profile.id, active: true)
                            active = true
                        }
                    }
                    .padding(10)
                    .background(Color.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
                Group {
                FormSection(title: "Customer") {
                    FormField(label: "Name") {
                        TextField("", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .focused($focusedField, equals: .name)
                            .onSubmit { save() }
                            .onChange(of: name) { _ in save() }
                    }
                    FormField(label: "Hourly rate") {
                        HStack(spacing: 8) {
                            TextField("", text: $rateText, prompt: Text("0.00"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                                .multilineTextAlignment(.leading)
                                .onSubmit { save() }
                                .onChange(of: rateText) { _ in save() }
                            Picker("", selection: $currency) {
                                ForEach(Currency.allCases, id: \.self) { money in
                                    Text(money.label).tag(money)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 130)
                            .onChange(of: currency) { _ in save() }
                        }
                    }
                    FormField(label: "Travel rate") {
                        HStack(spacing: 8) {
                            TextField("", text: $travelRateText, prompt: Text("same as hourly"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 120)
                                .multilineTextAlignment(.leading)
                                .onSubmit { saveTravelRates() }
                                .onChange(of: travelRateText) { _ in saveTravelRates() }
                            Text("per hour for client travel")
                                .foregroundStyle(.secondary)
                        }
                    }
                    FormField(label: "Commute rate") {
                        HStack(spacing: 8) {
                            TextField("", text: $commuteRateText, prompt: Text("not billed"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 120)
                                .multilineTextAlignment(.leading)
                                .onSubmit { saveTravelRates() }
                                .onChange(of: commuteRateText) { _ in saveTravelRates() }
                            Text("per hour; empty means the commute is not invoiced")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Active", isOn: $active)
                        .onChange(of: active) { _ in save() }
                }

                if model.allProjects(for: profile.id).isEmpty {
                    FormSection(title: "First project") {
                        Text("Add the project you work on, then start the timer right away.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            TextField("", text: $newProjectNumber, prompt: Text("Number"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .frame(width: 80)
                            TextField("", text: $newProjectName, prompt: Text("Project name"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .onSubmit { addProject() }
                            TextField("", text: $newProjectBudget, prompt: Text("Budget h, optional"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .frame(width: 110)
                            Button("Add & start") { addProject(start: true) }
                                .disabled(!canAddProject)
                        }
                    }
                }

                FormSection(title: "Agreements") {
                    Toggle("Automatically deduct break", isOn: $breakEnabled)
                        .onChange(of: breakEnabled) { _ in saveBreak() }
                    HStack {
                        Text("Break duration")
                        Spacer()
                        Stepper(value: $breakMinutes, in: 0...240, step: 5) {
                            Text("\(breakMinutes) minutes").monospacedDigit()
                        }
                        .onChange(of: breakMinutes) { _ in saveBreak() }
                        .frame(width: 200, alignment: .trailing)
                    }
                    .disabled(!breakEnabled)
                    HStack {
                        Text("Deduct from")
                        Spacer()
                        Stepper(value: $breakThresholdHours, in: 0...24) {
                            Text("\(breakThresholdHours) h").monospacedDigit()
                        }
                        .onChange(of: breakThresholdHours) { _ in saveBreak() }
                        .frame(width: 100, alignment: .trailing)
                        Stepper(value: $breakThresholdMinutes, in: 0...55, step: 5) {
                            Text("\(breakThresholdMinutes) min").monospacedDigit()
                        }
                        .onChange(of: breakThresholdMinutes) { _ in saveBreak() }
                        .frame(width: 115, alignment: .trailing)
                    }
                    .disabled(!breakEnabled)
                    FormField(label: "Mileage rate") {
                        HStack(spacing: 4) {
                            TextField("", text: $kmRateText, prompt: Text("0.23"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 70)
                                .multilineTextAlignment(.leading)
                                .onChange(of: kmRateText) { _ in saveKmRate() }
                            Text("per km").foregroundStyle(.secondary)
                        }
                    }
                    Text("Break: \(model.breakRule(for: profile.id).summary)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FormSection(title: "Included hours and rates") {
                    FormField(label: "Included / month") {
                        HStack(spacing: 8) {
                            TextField("", text: $includedText, prompt: Text("e.g. 4:00, off"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 100)
                                .multilineTextAlignment(.leading)
                                .onSubmit { saveAgreement() }
                                .onChange(of: includedText) { _ in saveAgreement() }
                            Text("hours cover the monthly fee")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Agreement starts on a date", isOn: $agreementHasStart)
                        .onChange(of: agreementHasStart) { _ in saveAgreement() }
                    if agreementHasStart {
                        DatePicker("", selection: $agreementStart, displayedComponents: .date)
                            .labelsHidden()
                            .onChange(of: agreementStart) { _ in saveAgreement() }
                    }
                    if profile.includedMinutesPerMonth > 0 {
                        Text("After the included hours, extra time is billed at the rate in effect on each work day. Today's remaining bundle is shown on Today.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Divider()
                    Text("Rate changes")
                        .font(.callout.weight(.medium))
                    let changes = model.rateChanges(for: profile.id)
                    if changes.isEmpty {
                        Text("No dated changes yet; the hourly rate above applies to all work.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(changes) { change in
                            HStack {
                                Text(Formatting.day(change.effectiveFrom))
                                    .monospacedDigit()
                                Text("from this day")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Formatting.money(cents: change.hourlyRateCents, currency: profile.currency))/h")
                                    .monospacedDigit()
                            }
                            .font(.caption)
                        }
                    }
                    FormField(label: "New rate") {
                        HStack(spacing: 6) {
                            TextField("", text: $scheduleRateText, prompt: Text("110.00"))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)
                                .multilineTextAlignment(.leading)
                            DatePicker("", selection: $scheduleRateDate, displayedComponents: .date)
                                .labelsHidden()
                            Button("Schedule") { scheduleRate() }
                                .disabled(Formatting.parseMoneyCents(scheduleRateText.trimmingCharacters(in: .whitespaces)) == nil)
                        }
                    }
                    Text("A future rate is prepared now and only applies from its start day; earlier uninvoiced work keeps its old rate.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FormSection(title: "Invoicing") {
                    FormFieldStacked(label: "Billing address") {
                        TextField("", text: $billingAddress, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .focused($focusedField, equals: .billingAddress)
                            .onChange(of: billingAddress) { _ in saveInvoicing() }
                    }
                    .id("billingAddress")
                    FormField(label: "VAT number") {
                        TextField("", text: $vatNumber)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .onChange(of: vatNumber) { _ in saveInvoicing() }
                    }
                    Stepper(value: $vatRate, in: 0...100) {
                        Text("VAT rate: \(vatRate) %")
                            .monospacedDigit()
                    }
                    .onChange(of: vatRate) { _ in saveInvoicing() }
                    FormField(label: "Invoice email") {
                        TextField("", text: $billingEmail, prompt: Text("client@example.com"))
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .onChange(of: billingEmail) { _ in saveInvoicing() }
                    }
                    FormFieldStacked(label: "CC") {
                        TextField("", text: $billingCc, prompt: Text("extra copies, separated by commas"), axis: .vertical)
                            .lineLimit(1...3)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .onChange(of: billingCc) { _ in saveInvoicing() }
                    }
                    FormField(label: "PO number") {
                        TextField("", text: $poNumber)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .onChange(of: poNumber) { _ in saveInvoicing() }
                    }
                }

                FormSection(title: "Billing rules") {
                    HStack {
                        Text("Round invoiced time")
                        Spacer()
                        Stepper(value: $roundingMinutes, in: 0...60, step: 5) {
                            Text(roundingMinutes == 0 ? "off" : "\(roundingMinutes) min")
                                .monospacedDigit()
                        }
                        .frame(width: 150, alignment: .trailing)
                        .onChange(of: roundingMinutes) { _ in saveBillingRules() }
                    }
                    Toggle("Round up", isOn: $roundUp)
                        .onChange(of: roundUp) { _ in saveBillingRules() }
                        .disabled(roundingMinutes == 0)
                    FormField(label: "Minimum") {
                        TextField("", text: $minimumText, prompt: Text("e.g. 1:00, off"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 100)
                            .multilineTextAlignment(.leading)
                            .onChange(of: minimumText) { _ in saveBillingRules() }
                    }
                    Stepper(value: $eveningPercent, in: 0...200, step: 5) {
                        Text("Evening surcharge: \(eveningPercent) %")
                            .monospacedDigit()
                    }
                    .onChange(of: eveningPercent) { _ in saveBillingRules() }
                    FormField(label: "Evening from") {
                        DatePicker("", selection: $eveningStart, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .onChange(of: eveningStart) { _ in saveBillingRules() }
                    }
                    Stepper(value: $weekendPercent, in: 0...200, step: 5) {
                        Text("Weekend surcharge: \(weekendPercent) %")
                            .monospacedDigit()
                    }
                    .onChange(of: weekendPercent) { _ in saveBillingRules() }
                    Text("Applied when the invoice is built; your recorded time is never changed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FormSection(title: "Retainer") {
                    FormField(label: "Monthly amount") {
                        TextField("", text: $retainerAmountText, prompt: Text("0.00"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                            .multilineTextAlignment(.leading)
                            .onSubmit { saveRetainer() }
                            .onChange(of: retainerAmountText) { _ in saveRetainer() }
                    }
                    FormField(label: "Description") {
                        TextField("", text: $retainerDescription, prompt: Text("Support contract"))
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .onChange(of: retainerDescription) { _ in saveRetainer() }
                    }
                    Toggle("Add to every invoice", isOn: $retainerActive)
                        .onChange(of: retainerActive) { _ in saveRetainer() }
                    FormField(label: "Recurs") {
                        Picker("", selection: $retainerRecurrence) {
                            ForEach(RetainerRecurrence.allCases, id: \.self) { kind in
                                Text(kind.label).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                        .onChange(of: retainerRecurrence) { _ in saveRetainer() }
                    }
                    Toggle("Runs until a date", isOn: $retainerHasEnd)
                        .onChange(of: retainerHasEnd) { _ in saveRetainer() }
                    if retainerHasEnd {
                        DatePicker("", selection: $retainerEnd, displayedComponents: .date)
                            .labelsHidden()
                            .onChange(of: retainerEnd) { _ in saveRetainer() }
                    }
                    Text("A fixed amount per period, put on the invoice automatically. Empty means none. "
                         + "Invoices for a support contract without tracked hours are issued from Invoicing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FormSection(title: "Networks") {
                    if profile.wifiContexts.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("No networks linked — the tracker will not start automatically.")
                                .foregroundStyle(.primary)
                        }
                        .font(.callout)
                    }
                    ForEach(profile.wifiContexts, id: \.self) { context in
                        HStack {
                            Image(systemName: "network")
                                .foregroundStyle(.secondary)
                            Text(context)
                            Spacer()
                            Button {
                                model.removeCustomerContext(profileId: profile.id, context: context)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Unlink network \(context)")
                            .help("Unlink network")
                        }
                    }

                    FormField(label: "Network") {
                        HStack(spacing: 8) {
                            TextField("", text: $newContext, prompt: Text("Wi-Fi SSID or wired DHCP domain"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .onSubmit { addContext() }
                            Button("Link") { addContext() }
                                .disabled(newContext.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }

                FormSection(title: "Location") {
                    if profile.hasLocation, let latitude = profile.latitude, let longitude = profile.longitude {
                        Text(String(format: "%.5f, %.5f", latitude, longitude))
                            .font(.system(.body, design: .monospaced))
                        Stepper(value: $radius, in: 50...2000, step: 50) {
                            Text("Radius: \(radius) m")
                                .monospacedDigit()
                        }
                        .onChange(of: radius) { _ in
                            model.applyCustomerLocation(
                                id: profile.id, latitude: latitude, longitude: longitude, radiusMeters: radius
                            )
                        }
                        Button("Clear location") { model.clearCustomerLocation(id: profile.id) }
                    } else {
                        Text("No location stored. Use this when the client has no linkable Wi-Fi network.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button("Use current location") { model.setCustomerLocation(id: profile.id, radiusMeters: radius) }
                    }
                    Text("Only used when detection is set to Location.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FormSection(title: "Projects") {
                    let projects = model.allProjects(for: profile.id)
                    let activeId = model.activeProjectId(for: profile.id)
                    HStack {
                        Text("Active projects and budget")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Manage budgets…") {
                            model.projectsSheetProfileId = profile.id
                        }
                        .controlSize(.small)
                    }
                    if projects.isEmpty {
                        Text("No projects yet. Add the first one below.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(projects) { project in
                            HStack(spacing: 8) {
                                Button {
                                    model.selectProject(profileId: profile.id, projectId: project.id)
                                } label: {
                                    Image(systemName: project.id == activeId ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(project.id == activeId ? Color.accentColor : Color.secondary)
                                }
                                .buttonStyle(.borderless)
                                .disabled(!project.active)
                                .help("Make this the active project")

                                Text(project.number)
                                    .font(.system(.body, design: .monospaced))
                                    .frame(width: 70, alignment: .leading)
                                Text(project.name)
                                    .foregroundStyle(project.active ? .primary : .secondary)
                                if let budget = model.budget(for: project.id) {
                                    Text(budget.summary)
                                        .font(.caption)
                                        .foregroundStyle(budget.isOver ? Color.red : (budget.level == .nearLimit ? Color.orange : Color.secondary))
                                }
                                Spacer()
                                if !project.active {
                                    Text("inactive")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    FormField(label: "New project") {
                        HStack(spacing: 8) {
                            TextField("", text: $newProjectNumber, prompt: Text("Number"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .frame(width: 80)
                            TextField("", text: $newProjectName, prompt: Text("Project name"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .onSubmit { addProject() }
                            TextField("", text: $newProjectBudget, prompt: Text("Budget h"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .frame(width: 80)
                            Button("Add") { addProject() }
                                .disabled(!canAddProject)
                            Button("Add & start") { addProject(start: true) }
                                .disabled(!canAddProject)
                                .help("Add the project, make it active and start the timer")
                        }
                    }
                }

                FormSection {
                    LabeledContent("Rate", value: rateSummary)
                    Text("Changes are saved immediately.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if let error = model.errorMessage {
                    Text(error).foregroundStyle(.red)
                }

                HStack {
                    Button("Delete customer", role: .destructive) { confirmDelete = true }
                    Spacer()
                }
                }
                .disabled(!profile.active)
            }
            .padding(16)
        }
        .onAppear {
            load()
            DispatchQueue.main.async { focusRequestedField() }
        }
        .onChange(of: model.customerFocusField) { _ in focusRequestedField() }
        .confirmationDialog("Delete \(profile.name) with all projects and blocks?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.deleteCustomer(id: profile.id) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All projects, blocks and invoices of this customer are removed. Press ⌘Z to undo.")
        }
    }

    private var rateSummary: String {
        guard let cents = Formatting.parseMoneyCents(rateText), cents > 0 else {
            return "no hourly rate — no amounts are calculated"
        }
        return "\(Formatting.money(cents: cents, currency: currency)) per hour"
    }

    private func load() {
        guard !loaded else { return }
        name = profile.name
        rateText = profile.hasHourlyRate
            ? Formatting.decimalAmount(cents: profile.hourlyRateCents)
            : ""
        currency = profile.currency
        active = profile.active
        billingAddress = profile.billingAddress ?? ""
        vatNumber = profile.vatNumber ?? ""
        vatRate = profile.vatRatePercent
        poNumber = profile.poNumber ?? ""
        billingEmail = profile.billingEmail ?? ""
        billingCc = profile.billingCc ?? ""
        radius = profile.presenceRadiusMeters
        travelRateText = profile.travelRateCents > 0 ? Formatting.decimalAmount(cents: profile.travelRateCents) : ""
        commuteRateText = profile.commuteRateCents > 0 ? Formatting.decimalAmount(cents: profile.commuteRateCents) : ""
        if let retainer = model.retainer(for: profile.id) {
            retainerDescription = retainer.description
            retainerAmountText = retainer.amountCents > 0 ? Formatting.decimalAmount(cents: retainer.amountCents) : ""
            retainerActive = retainer.active
            retainerRecurrence = retainer.recurrence
            retainerHasEnd = retainer.endsAt != nil
            retainerEnd = retainer.endsAt ?? Date()
        }
        let rules = profile.billingRules
        roundingMinutes = rules.roundingMinutes
        roundUp = rules.roundUp
        minimumText = rules.minimumMinutes > 0
            ? Formatting.duration(TimeInterval(rules.minimumMinutes) * 60)
            : ""
        eveningPercent = rules.eveningSurchargePercent
        weekendPercent = rules.weekendSurchargePercent
        var components = DateComponents()
        components.hour = rules.eveningStartMinutes / 60
        components.minute = rules.eveningStartMinutes % 60
        eveningStart = Formatting.calendar.date(from: components) ?? Date()
        let breakRule = profile.breakRule
        breakEnabled = breakRule.enabled
        breakMinutes = breakRule.minutes
        breakThresholdHours = breakRule.thresholdMinutes / 60
        breakThresholdMinutes = breakRule.thresholdMinutes % 60
        kmRateText = profile.kmRateCents > 0 ? Formatting.decimalAmount(cents: profile.kmRateCents) : ""
        includedText = profile.includedMinutesPerMonth > 0
            ? Formatting.duration(TimeInterval(profile.includedMinutesPerMonth) * 60)
            : ""
        agreementHasStart = profile.agreementStartedAt != nil
        agreementStart = profile.agreementStartedAt ?? Date()
        loaded = true
    }

    private func focusRequestedField() {
        guard let requested = model.customerFocusField else { return }
        model.customerFocusField = nil
        switch requested {
        case "billingAddress": focusedField = .billingAddress
        case "vatNumber": focusedField = .vatNumber
        case "billingEmail": focusedField = .billingEmail
        case "name": focusedField = .name
        default: break
        }
    }

    private func saveAgreement() {
        guard loaded else { return }
        let trimmed = includedText.trimmingCharacters(in: .whitespaces)
        let minutes: Int
        if trimmed.isEmpty {
            minutes = 0
        } else if let parsed = Formatting.parseHoursMinutes(trimmed) {
            minutes = parsed
        } else {
            model.errorMessage = "Cannot read included hours: '\(trimmed)' (use 4:00 or 4)."
            return
        }
        model.updateAgreement(
            profileId: profile.id,
            includedMinutesPerMonth: minutes,
            startedAt: minutes > 0 && agreementHasStart ? agreementStart : nil
        )
    }

    private func scheduleRate() {
        guard loaded else { return }
        let trimmed = scheduleRateText.trimmingCharacters(in: .whitespaces)
        guard let cents = Formatting.parseMoneyCents(trimmed) else {
            model.errorMessage = "Cannot read the scheduled rate: '\(trimmed)'."
            return
        }
        model.setRateChange(
            profileId: profile.id, hourlyRateCents: cents, effectiveFrom: scheduleRateDate
        )
        scheduleRateText = ""
        if scheduleRateDate <= Date() {
            rateText = Formatting.decimalAmount(cents: cents)
        }
    }

    private func saveBreak() {
        guard loaded else { return }
        model.updateBreakRule(
            profileId: profile.id,
            rule: BreakRule(
                enabled: breakEnabled,
                minutes: breakMinutes,
                thresholdMinutes: breakThresholdHours * 60 + breakThresholdMinutes
            )
        )
    }

    private func saveKmRate() {
        guard loaded else { return }
        let trimmed = kmRateText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            model.setCustomerKmRate(id: profile.id, cents: 0)
            return
        }
        guard let cents = Formatting.parseMoneyCents(trimmed) else {
            model.errorMessage = "Cannot read the mileage rate: '\(trimmed)'."
            return
        }
        model.setCustomerKmRate(id: profile.id, cents: cents)
    }

    private func saveBillingRules() {
        guard loaded else { return }
        let trimmed = minimumText.trimmingCharacters(in: .whitespaces)
        var minimum = 0
        if !trimmed.isEmpty {
            guard let parsed = Formatting.parseHoursMinutes(trimmed) else {
                model.errorMessage = "Cannot read the minimum hours: '\(trimmed)'."
                return
            }
            minimum = parsed
        }
        let clock = Formatting.calendar.dateComponents([.hour, .minute], from: eveningStart)
        let eveningStartMinutes = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        model.updateBillingRules(
            profileId: profile.id,
            rules: BillingRules(
                roundingMinutes: roundingMinutes,
                roundUp: roundUp,
                minimumMinutes: minimum,
                eveningSurchargePercent: eveningPercent,
                weekendSurchargePercent: weekendPercent,
                eveningStartMinutes: eveningStartMinutes
            )
        )
    }

    private func saveRetainer() {
        guard loaded else { return }
        let trimmed = retainerAmountText.trimmingCharacters(in: .whitespaces)
        let cents: Int
        if trimmed.isEmpty {
            cents = 0
        } else if let parsed = Formatting.parseMoneyCents(trimmed) {
            cents = parsed
        } else {
            model.errorMessage = "Cannot read the retainer amount: '\(trimmed)'."
            return
        }
        if cents == 0 && retainerDescription.trimmingCharacters(in: .whitespaces).isEmpty {
            model.clearRetainer(profileId: profile.id)
        } else {
            model.setRetainer(
                profileId: profile.id,
                description: retainerDescription,
                amountCents: cents,
                active: retainerActive && cents > 0,
                endsAt: retainerHasEnd ? Formatting.calendar.startOfDay(for: retainerEnd) : nil,
                recurrence: retainerRecurrence
            )
        }
    }

    /// Travel and commute rates save the same way as the hourly rate: empty means
    /// zero, and unreadable input is left in place with a message.
    private func saveTravelRates() {
        guard loaded else { return }
        func cents(_ text: String, _ label: String) -> Int? {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return 0 }
            guard let parsed = Formatting.parseMoneyCents(trimmed) else {
                model.errorMessage = "Cannot read the \(label) rate: '\(trimmed)'."
                return nil
            }
            return parsed
        }
        guard let travel = cents(travelRateText, "travel"), let commute = cents(commuteRateText, "commute") else { return }
        model.updateCustomerTravelRates(id: profile.id, travelRateCents: travel, commuteRateCents: commute)
    }

    private func saveInvoicing() {
        guard loaded else { return }
        model.updateCustomerInvoicing(
            id: profile.id,
            billingAddress: billingAddress,
            vatNumber: vatNumber,
            vatRatePercent: vatRate,
            poNumber: poNumber,
            billingEmail: billingEmail,
            billingCc: billingCc
        )
    }

    private func addContext() {
        let context = newContext.trimmingCharacters(in: .whitespaces)
        guard !context.isEmpty else { return }
        model.addCustomerContext(profileId: profile.id, context: context)
        newContext = ""
    }

    private func save() {
        guard loaded else { return }
        // Leaving it empty means: no rate. We don't save unreadable input, but
        // leave it in place so the user sees something is wrong.
        let cents: Int
        if rateText.trimmingCharacters(in: .whitespaces).isEmpty {
            cents = 0
        } else if let parsed = Formatting.parseMoneyCents(rateText) {
            cents = parsed
        } else {
            model.errorMessage = "Cannot read the hourly rate: '\(rateText)'."
            return
        }
        model.updateCustomer(id: profile.id, name: name, hourlyRateCents: cents, currency: currency)
        model.setCustomerActive(id: profile.id, active: active)
    }

    private var parsedProjectBudget: Int? {
        let trimmed = newProjectBudget.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? 0 : Formatting.parseHoursMinutes(trimmed)
    }

    private var canAddProject: Bool {
        !newProjectNumber.trimmingCharacters(in: .whitespaces).isEmpty
            && !newProjectName.trimmingCharacters(in: .whitespaces).isEmpty
            && parsedProjectBudget != nil
    }

    private func addProject(start: Bool = false) {
        let number = newProjectNumber.trimmingCharacters(in: .whitespaces)
        let name = newProjectName.trimmingCharacters(in: .whitespaces)
        guard !number.isEmpty, !name.isEmpty, let budget = parsedProjectBudget else { return }
        guard model.addProject(profileId: profile.id, number: number, name: name, budgetMinutes: budget) else { return }
        // Set it as the active project right away: you add it to work on it.
        if let created = model.allProjects(for: profile.id).first(where: { $0.number == number }) {
            model.selectProject(profileId: profile.id, projectId: created.id)
            if start {
                model.start(profileId: profile.id)
                model.openWorkspace(tab: "today")
            }
        }
        newProjectNumber = ""
        newProjectName = ""
        newProjectBudget = ""
    }
}

/// New customer: name, one or more Wi-Fi networks and an optional hourly rate.
private struct AddCustomerSheet: View {
    @ObservedObject var model: AppModel
    var onClose: () -> Void

    @State private var name = ""
    @State private var contexts = ""
    @State private var rateText = ""
    @State private var currency: Currency = .eur
    @State private var billingAddress = ""
    @State private var vatNumber = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FormSection(title: "Add customer") {
                FormField(label: "Name") {
                    TextField("", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
                FormFieldStacked(label: "Wi-Fi networks") {
                    TextField("", text: $contexts, prompt: Text("optional, e.g. Acme-Guest, Acme-Staff"))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
                Text("Separate multiple networks with a comma. Leave empty to start this customer by hand and link a network or location later.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                FormField(label: "Hourly rate") {
                    HStack(spacing: 8) {
                        TextField("", text: $rateText, prompt: Text("0.00"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                            .multilineTextAlignment(.leading)
                        Picker("", selection: $currency) {
                            ForEach(Currency.allCases, id: \.self) { money in
                                Text(money.label).tag(money)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 130)
                    }
                }
            }

            FormSection(title: "Invoice details") {
                FormFieldStacked(label: "Billing address") {
                    TextField("", text: $billingAddress, prompt: Text("Street, postal code, city"), axis: .vertical)
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
                FormField(label: "VAT number") {
                    TextField("", text: $vatNumber, prompt: Text("client's VAT number, optional"))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
            }

            if let error = model.errorMessage {
                Text(error).foregroundStyle(.red)
            }

            HStack {
                Button("Add") {
                    let cents = rateText.trimmingCharacters(in: .whitespaces).isEmpty
                        ? 0
                        : Formatting.parseMoneyCents(rateText)
                    guard let cents else {
                        model.errorMessage = "Cannot read the hourly rate: '\(rateText)'."
                        return
                    }
                    let list = contexts
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                    if model.addCustomer(
                        name: name, contexts: list, hourlyRateCents: cents, currency: currency,
                        billingAddress: billingAddress, vatNumber: vatNumber
                    ) {
                        onClose()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)

                Button("Cancel", role: .cancel) { onClose() }
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 480)
    }
}
