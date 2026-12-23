import SwiftUI
import TickoalaCore

/// The one work window: Today, Hours, Customers, Invoicing and Settings in a
/// single place. The menu bar stays the fastest way to start and stop; every
/// route in the app brings this window to the right destination.
struct WorkspaceWindow: View {
    @ObservedObject var model: AppModel
    @AppStorage("workspace-destination") private var destinationRaw = Destination.today.rawValue

    enum Destination: String, CaseIterable, Identifiable {
        case today
        case hours
        case customers
        case invoicing
        case settings

        var id: String { rawValue }

        var label: String {
            switch self {
            case .today: return "Today"
            case .hours: return "Hours"
            case .customers: return "Customers"
            case .invoicing: return "Invoicing"
            case .settings: return "Settings"
            }
        }

        var symbol: String {
            switch self {
            case .today: return "sun.max"
            case .hours: return "clock"
            case .customers: return "person.2"
            case .invoicing: return "doc.text"
            case .settings: return "gearshape"
            }
        }

        static var workDestinations: [Destination] { [.today, .hours, .customers, .invoicing] }
    }

    private var destination: Destination {
        get { Destination(rawValue: destinationRaw) ?? .today }
        nonmutating set { destinationRaw = newValue.rawValue }
    }

    private var destinationBinding: Binding<Destination> {
        Binding(get: { destination }, set: { destinationRaw = $0.rawValue })
    }

    var body: some View {
        // A plain HStack keeps the panes inside the window: in an HSplitView a
        // pane whose content has a wider ideal pushed the whole pane past the
        // window edge, so the table was clipped instead of compressed.
        HStack(spacing: 0) {
            sidebar
                .frame(width: 200)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
        }
        // One stable frame for every pane: the sidebar stays put and the active
        // destination fills the rest, from a small laptop up to a wide display.
        .frame(minWidth: 980, minHeight: 560)
        .tickoalaWindowBackground()
        .onAppear(perform: applyRequestedTab)
        .onChange(of: model.requestedWorkspaceTab) { _ in applyRequestedTab() }
        .sheet(isPresented: $model.showWelcomeSheet) {
            WelcomeView(model: model)
        }
        .sheet(isPresented: $model.showReassignSheet) {
            ReassignSheet(model: model)
        }
        .sheet(isPresented: Binding(
            get: { model.pendingWifiProjectSelection != nil },
            set: { if !$0 { model.cancelWifiProjectSelection() } }
        )) {
            ProjectPromptWindow(model: model)
        }
        .sheet(item: Binding(
            get: { model.projectsSheetProfileId.map(ProfileBox.init) },
            set: { model.projectsSheetProfileId = $0?.id }
        )) { box in
            ProjectsWindow(model: model, initialProfileId: box.id, onManageCustomers: {
                model.projectsSheetProfileId = nil
                destination = .customers
            })
        }
    }

    private struct ProfileBox: Identifiable { var id: Int64 }

    private func applyRequestedTab() {
        if let raw = model.requestedWorkspaceTab, let requested = Destination(rawValue: raw) {
            destinationRaw = requested.rawValue
        }
        model.requestedWorkspaceTab = nil
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: destinationBinding) {
                Section {
                    ForEach(Destination.workDestinations) { item in
                        Label(item.label, systemImage: item.symbol)
                            .tag(item)
                            .accessibilityLabel(item.label)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)

            Divider()
            statusFooter
            Divider()
            Button {
                destinationRaw = Destination.settings.rawValue
            } label: {
                Label("Settings", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(destination == .settings ? Color.accentColor : Color.primary)
            .accessibilityLabel("Settings")
        }
        .background(Color(nsColor: .tickoalaWindow))
    }

    @ViewBuilder
    private var statusFooter: some View {
        let running = model.status?.profiles.first(where: { $0.runningEntry != nil })
        let paused = model.status?.profiles.first(where: { $0.mode == .paused })
        VStack(alignment: .leading, spacing: 6) {
            if let running, let entry = running.runningEntry {
                Button {
                    destinationRaw = Destination.today.rawValue
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(running.profile.name) · \(entry.projectId.flatMap { id in model.projects(for: running.profile.id).first(where: { $0.id == id })?.label } ?? "no project")")
                            .font(.callout)
                            .lineLimit(1)
                        Text(Formatting.duration(running.elapsedCurrent))
                            .font(.headline)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    Button("Pause") { model.pause(profileId: running.profile.id) }
                    Button("Stop") { model.stop(profileId: running.profile.id) }
                }
                .controlSize(.small)
            } else if let paused {
                Button {
                    destinationRaw = Destination.today.rawValue
                } label: {
                    Text("\(paused.profile.name) · Paused")
                        .font(.callout)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    Button("Resume") { model.resume(profileId: paused.profile.id) }
                    Button("End workday") { model.stop(profileId: paused.profile.id) }
                }
                .controlSize(.small)
            } else if let suggestion = model.temporarySuggestion {
                Text("Continue with")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(suggestion.label)
                    .font(.callout)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Button("Continue") { model.resumeTemporary() }
                    Button("Not now") { model.dismissTemporarySuggestion() }
                }
                .controlSize(.small)
            } else {
                Text("No timer active")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Start from Today or the menu bar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .frame(height: 88, alignment: .topLeading)
    }

    @ViewBuilder
    private var content: some View {
        switch destination {
        case .today:
            MainWindow(
                model: model,
                onOpenHours: { destinationRaw = Destination.hours.rawValue },
                onOpenInvoicing: {
                    model.requestedInvoicingSection = "documents"
                    destinationRaw = Destination.invoicing.rawValue
                },
                onOpenHoursFor: { profileId in
                    model.profileFilter = profileId
                    model.tagFilter = nil
                    model.period = .day
                    model.anchor = Date()
                    destinationRaw = Destination.hours.rawValue
                },
                onOpenCustomers: { destinationRaw = Destination.customers.rawValue },
                onOpenSettings: { destinationRaw = Destination.settings.rawValue }
            )
        case .hours:
            OverviewWindow(model: model, onOpenProjects: { profileId in
                model.projectsSheetProfileId = profileId
            })
        case .customers:
            CustomersWindow(model: model)
        case .invoicing:
            InvoicingPane(model: model)
        case .settings:
            SettingsWindow(model: model)
        }
    }
}

/// The four invoicing tasks under one roof: the documents, the costs and the VAT
/// return. The document itself opens from here, and a VAT figure jumps back to
/// the document behind it and returns to the same VAT selection on close.
private struct InvoicingPane: View {
    @ObservedObject var model: AppModel
    @State private var section: Section = .documents

    enum Section: String, CaseIterable, Identifiable {
        case documents
        case costs
        case vat

        var id: String { rawValue }

        var label: String {
            switch self {
            case .documents: return "Invoices"
            case .costs: return "Costs"
            case .vat: return "VAT"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("", selection: $section) {
                    ForEach(Section.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
            }
            .padding(10)
            Divider()
            switch section {
            case .documents:
                InvoicesWindow(model: model)
            case .costs:
                ExpensesWindow(model: model)
            case .vat:
                VATWindow(
                    model: model,
                    onOpenInvoice: { number in
                        model.invoiceOpenedFromVAT = true
                        model.focusedInvoiceNumber = number
                        section = .documents
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear(perform: applyRequestedSection)
        .onChange(of: model.requestedInvoicingSection) { _ in applyRequestedSection() }
    }

    private func applyRequestedSection() {
        if let raw = model.requestedInvoicingSection, let requested = Section(rawValue: raw) {
            section = requested
        }
        model.requestedInvoicingSection = nil
    }
}
