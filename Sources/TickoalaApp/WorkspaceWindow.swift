import SwiftUI
import TickoalaCore

/// The one work window: Today, Hours, Customers and Invoicing in a single place.
/// The menu bar stays the fastest way to start and stop; this is where the work
/// is reviewed, corrected and invoiced. The separate windows stay available for
/// working side by side.
struct WorkspaceWindow: View {
    @ObservedObject var model: AppModel
    @State private var destination: Destination = .today

    enum Destination: String, CaseIterable, Identifiable {
        case today
        case hours
        case customers
        case invoicing

        var id: String { rawValue }

        var label: String {
            switch self {
            case .today: return "Today"
            case .hours: return "Hours"
            case .customers: return "Customers"
            case .invoicing: return "Invoicing"
            }
        }

        var symbol: String {
            switch self {
            case .today: return "sun.max"
            case .hours: return "clock"
            case .customers: return "person.2"
            case .invoicing: return "doc.text"
            }
        }
    }

    var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 170, idealWidth: 190, maxWidth: 240)
            content
                .frame(minWidth: 900, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1080, minHeight: 620)
        .tickoalaWindowBackground()
        .onAppear(perform: applyRequestedTab)
        .onChange(of: model.requestedWorkspaceTab) { _ in applyRequestedTab() }
    }

    private func applyRequestedTab() {
        if let raw = model.requestedWorkspaceTab, let requested = Destination(rawValue: raw) {
            destination = requested
        }
        model.requestedWorkspaceTab = nil
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: $destination) {
                ForEach(Destination.allCases) { item in
                    Label(item.label, systemImage: item.symbol)
                        .tag(item)
                        .accessibilityLabel(item.label)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            Divider()
            HStack {
                Button {
                    NSApp.activateForUI()
                } label: {
                    Text(model.status?.mode.label ?? "Stopped")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(10)
        }
        .background(Color(nsColor: .tickoalaWindow))
    }

    @ViewBuilder
    private var content: some View {
        switch destination {
        case .today:
            MainWindow(
                model: model,
                onOpenHours: { destination = .hours },
                onOpenInvoicing: { destination = .invoicing },
                onOpenHoursFor: { profileId in
                    model.profileFilter = profileId
                    model.anchor = Date()
                    destination = .hours
                }
            )
        case .hours:
            OverviewWindow(model: model)
        case .customers:
            CustomersWindow(model: model)
        case .invoicing:
            InvoicingPane(model: model)
        }
    }
}

/// The four invoicing tasks under one roof: the monthly documents, the costs and
/// the VAT return. The document itself opens from here, and a VAT figure can jump
/// back to the document behind it.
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
                        model.focusedInvoiceNumber = number
                        section = .documents
                    }
                )
            }
        }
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
