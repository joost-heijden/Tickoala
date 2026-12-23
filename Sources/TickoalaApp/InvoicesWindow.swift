import AppKit
import SwiftUI
import TickoalaCore

/// The monthly invoices: what the reminder opens. Per customer a PO field, an
/// email address, and buttons to save the PDF, export the hours, or send it.
struct InvoicesWindow: View {
    @ObservedObject var model: AppModel

    @State private var status: String?
    @State private var sendingId: Int64?
    @State private var sendTarget: AppModel.InvoiceCandidate?
    @State private var deleteTarget: Store.IssuedInvoice?
    @State private var creditTarget: Store.IssuedInvoice?
    @State private var creditSendTarget: Store.IssuedInvoice?
    @State private var detailTarget: Store.IssuedInvoice?
    @State private var showHistory = true
    @State private var mode: Mode = .toProcess
    @State private var selectedCandidateId: Int64?
    @State private var compareDraft = false

    private enum Mode: String, CaseIterable, Identifiable {
        case toProcess, history
        var id: String { rawValue }
        var label: String { self == .toProcess ? "To process" : "History" }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            toProcessOrHistory
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer
        }
        // One stable layout: the candidate list keeps its width, the selected
        // invoice fills the right side, and the header and footer never move.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        // The history row keeps its actions in one menu, so the whole pane fits
        // the work window when that is at its narrowest.
        .onAppear(perform: loadFields)
        .onAppear {
            selectedCandidateId = model.invoiceCandidates().first?.id
        }
        .onAppear(perform: openFocusedInvoiceIfNeeded)
        .onChange(of: model.invoicePeriod) { _ in
            let ids = model.invoiceCandidates().map(\.id)
            if selectedCandidateId == nil || !ids.contains(selectedCandidateId ?? -1) {
                selectedCandidateId = ids.first
            }
        }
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
                    model.invoiceOpenedFromVAT = false
                    detailTarget = nil
                    model.showInvoicePeriod(historyPeriod(item))
                },
                onClose: {
                    detailTarget = nil
                    returnFromDetailIfNeeded()
                }
            )
        }
    }

    private struct CandidateBox: Identifiable { var id: Int64 }

    @ViewBuilder
    private var toProcessOrHistory: some View {
        if mode == .history {
            ScrollView {
                historySection
                    .padding(12)
            }
        } else {
            let candidates = model.invoiceCandidates()
            if candidates.isEmpty {
                VStack(spacing: 6) {
                    Text("No hours to invoice for \(periodLabel).")
                        .font(.headline)
                    Text("Pick another period or switch to History to reopen an issued document.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(candidates) { candidate in
                                candidateRow(candidate)
                            }
                        }
                        .padding(10)
                    }
                    .frame(width: 250)

                    Divider()

                    let selected = selectedCandidate(from: candidates)
                    if let selected {
                        ScrollView {
                            candidateBox(selected)
                                .padding(12)
                        }
                        .id(selected.id)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Text("Choose a customer on the left.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
    }

    private func selectedCandidate(from candidates: [AppModel.InvoiceCandidate]) -> AppModel.InvoiceCandidate? {
        if let selectedCandidateId,
           let match = candidates.first(where: { $0.id == selectedCandidateId }) {
            return match
        }
        return candidates.first
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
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
                }
                Spacer()
                Picker("", selection: $mode) {
                    ForEach(Mode.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Button("Invoice settings") {
                    model.showSettings(tab: "Invoices")
                }
            }
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    if !model.invoiceSettings().canSendEmail && mode == .toProcess {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.secondary)
                    }
                    Text(periodCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer()
                if model.invoiceSettings().canSendEmail == false && mode == .toProcess {
                    Button("Configure email") { model.showSettings(tab: "Invoices") }
                        .controlSize(.small)
                }
                Picker("", selection: periodKindBinding) {
                    ForEach(InvoicePeriodKind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("How much time one invoice covers")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            if let summary = outstandingSummary {
                HStack(spacing: 6) {
                    if !model.overdueInvoices.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(model.overdueInvoices.isEmpty ? Color.secondary : Color.primary)
                }
                Spacer()
            } else if model.invoiceSettings().senderName.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Fill in your sender details first, otherwise the invoice has no address.")
                        .font(.callout)
                        .foregroundStyle(.primary)
                }
            } else if !model.invoiceSettings().canSendEmail {
                Text("Export works without email; sending needs an SMTP server under Invoice settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("Exported documents keep their issued figures; later changes appear separately.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let status {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(status)
            }
        }
        .padding(10)
    }

    /// Every invoice ever issued, so past months stay findable. Clicking the row
    /// jumps the window to that month; the buttons rebuild the PDF, export the
    /// hours, or send the invoice again.
    @ViewBuilder
    private var historySection: some View {
        let invoices = model.issuedInvoices()
        if invoices.isEmpty {
            VStack(spacing: 6) {
                Text("No issued invoices yet.")
                    .font(.headline)
                Text("Exported invoices appear here with the figures frozen at issue.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 40)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Invoice history (\(invoices.count))")
                    .font(.headline)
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
                                        .frame(width: 120, alignment: .leading)
                                    Text(invoice.profileName).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(documentLabel(invoice))
                                        .foregroundStyle(.secondary)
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
                                            .foregroundStyle(.primary)
                                            .fixedSize()
                                    }
                                    Text(Formatting.money(cents: invoice.totalCents, currency: invoice.currency))
                                        .monospacedDigit()
                                        .frame(width: 90, alignment: .trailing)
                                    Text(Formatting.day(invoice.issuedAt))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                        .frame(width: 80, alignment: .trailing)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Open this document")

                            if sendingId == invoice.profileId {
                                ProgressView().controlSize(.small)
                            }
                            Menu {
                                Button("Resend") { resend(invoice) }
                                if !invoice.isCredit {
                                    Button("Credit") {
                                        creditTarget = invoice
                                    }
                                }
                                Divider()
                                Button("Export PDF") { saveHistoryPDF(invoice) }
                                Button("Export UBL") { saveHistoryUBL(invoice) }
                                if !invoice.isCredit {
                                    Button("Export original hours CSV") { exportHistoryCSV(invoice) }
                                }
                                Divider()
                                Button("Delete", role: .destructive) { deleteTarget = invoice }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .accessibilityLabel("Actions for \(documentLabel(invoice))")
                            .help("Resend, credit, export or delete this document")
                        }
                        .controlSize(.small)
                        .disabled(sendingId != nil)
                        .padding(.vertical, 3)
                        Divider()
                    }
                }
            }
        }
    }

    /// A scanable list row: customer, status, total and the next action. It
    /// opens the details in the fixed right-hand pane without reflowing the list.
    private func candidateRow(_ candidate: AppModel.InvoiceCandidate) -> some View {
        let missing = missingFields(candidate)
        let selected = selectedCandidateId == candidate.id
        let statusText: String
        let statusSymbol: String
        if candidate.overlapNumber != nil {
            statusText = "Overlaps invoice \(candidate.overlapNumber ?? "")"
            statusSymbol = "exclamationmark.triangle.fill"
        } else if !missing.isEmpty {
            statusText = "Needs details"
            statusSymbol = "exclamationmark.triangle.fill"
        } else if candidate.isIssued {
            statusText = "Issued"
            statusSymbol = "checkmark.seal.fill"
        } else {
            statusText = "Draft"
            statusSymbol = "doc.text"
        }
        let warn = candidate.overlapNumber != nil || !missing.isEmpty
        return Button {
            selectedCandidateId = candidate.id
            compareDraft = false
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(candidate.profile.name)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Image(systemName: statusSymbol)
                        .foregroundStyle(warn ? Color.orange : (candidate.isIssued ? Color.green : Color.secondary))
                    Text(statusText)
                        .lineLimit(1)
                    if let number = candidate.number {
                        Text("· \(number)")
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Text(candidate.totalCents != 0
                         ? Formatting.money(cents: candidate.totalCents, currency: candidate.profile.currency)
                         : "—")
                        .font(.headline)
                        .monospacedDigit()
                }
                if candidate.isIssued && candidate.postIssueDeltaCents != 0 {
                    Text("Added after issue \(Formatting.money(cents: candidate.postIssueDeltaCents, currency: candidate.profile.currency))")
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.gray.opacity(selected ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(selected ? 0.18 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(candidate.profile.name), \(statusText), \(Formatting.money(cents: candidate.totalCents, currency: candidate.profile.currency))")
    }

    private func candidateBox(_ candidate: AppModel.InvoiceCandidate) -> some View {
        FormSection {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(candidate.profile.name).font(.headline)
                    if candidate.isIssued {
                        Text("Definitief")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    } else {
                        Text("CONCEPT")
                            .font(.caption.bold())
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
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

                if candidate.isIssued {
                    if candidate.lines.count > 1 || candidate.grossSeconds == 0 {
                        Text(lineSummary(candidate))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                } else {
                    invoiceBreakdown(candidate)
                }

                if candidate.isIssued, candidate.postIssueDeltaCents != 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Added after invoice \(candidate.number ?? "") was issued: \(Formatting.money(cents: candidate.postIssueDeltaCents, currency: candidate.profile.currency)) incl. VAT.")
                                .foregroundStyle(.primary)
                            Spacer()
                            Button(compareDraft ? "Hide current draft" : "Compare") {
                                compareDraft.toggle()
                            }
                            .controlSize(.small)
                        }
                        .font(.callout)
                        Text("Invoice \(candidate.number ?? "") stays \(Formatting.money(cents: candidate.totalCents, currency: candidate.profile.currency)) incl. VAT; the current draft is \(Formatting.money(cents: candidate.currentTotalCents, currency: candidate.profile.currency)).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if compareDraft {
                            Text(currentLineSummary(candidate))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                        }
                    }
                    .padding(8)
                    .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }

                if let overlap = candidate.overlapNumber {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("This period overlaps invoice \(overlap) (\(candidate.overlapRange ?? "")). Choose a period that does not repeat those days, or open the existing document.")
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button("Open invoice \(overlap)") {
                            if let item = model.issuedInvoices().first(where: { $0.number == overlap }) {
                                detailTarget = item
                            }
                        }
                        .controlSize(.small)
                    }
                    .font(.callout)
                }

                let missing = missingFields(candidate)
                if !missing.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Not ready to invoice: fill in \(missing.joined(separator: ", ")).")
                                .font(.callout)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 8) {
                            if missing.contains(where: { $0.hasPrefix("your ") }) {
                                Button("Open invoice settings") {
                                    model.showSettings(tab: "Invoices")
                                }
                                .controlSize(.small)
                            }
                            if missing.contains(where: { !$0.hasPrefix("your ") }) {
                                Button("Fill in customer details") {
                                    let field = missing.contains("the customer address") ? "billingAddress" : "name"
                                    model.showCustomers(focusField: field, profileId: candidate.profile.id)
                                }
                                .controlSize(.small)
                                .help("Opens this customer's address and billing fields")
                            }
                        }
                    }
                }

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        TextField("PO number", text: poBinding(candidate), prompt: Text("Purchase order, optional"))
                            .frame(maxWidth: 200)
                        if let custom = model.invoiceDraftPO[candidate.draftKey], !custom.isEmpty,
                           custom != candidate.profile.poNumber {
                            Text("For this period only. Customer default: \(candidate.profile.poNumber ?? "none").")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if candidate.profile.poNumber?.isEmpty == false {
                            Text("From customer settings for \(periodLabel).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        TextField("Email", text: emailBinding(candidate), prompt: Text("client@example.com"))
                            .frame(maxWidth: 220)
                        if candidate.profile.billingEmail?.isEmpty == false {
                            Text("From customer settings unless changed here.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Menu("Export") {
                        Button("Concept PDF (no number)") { conceptPDF(candidate) }
                            .disabled(candidate.isIssued || candidate.overlapNumber != nil)
                        Button("Invoice PDF") { createPDF(candidate) }
                            .disabled(!candidate.isIssued || missing.count > 0 || candidate.overlapNumber != nil)
                        Button("UBL/Peppol XML") { exportUBL(candidate) }
                            .disabled(!candidate.isIssued || missing.count > 0 || candidate.overlapNumber != nil)
                        Divider()
                        Button("Current hours CSV") { exportCSV(candidate) }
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
                    if !candidate.isIssued {
                        Button("Definitief maken") { issue(candidate) }
                            .keyboardShortcut(.defaultAction)
                            .disabled(missing.count > 0 || candidate.overlapNumber != nil)
                            .help("Allocate an invoice number and freeze this document. Preview and export stay number-free until then.")
                    } else {
                        Button("Approve & send") { sendTarget = candidate }
                            .disabled(missing.count > 0 || candidate.overlapNumber != nil || !canSend(candidate) || sendingId != nil)
                            .help(sendDisabledReason(candidate) ?? "Review and send this invoice")
                    }
                }
                if !candidate.isIssued {
                    Text("Only Definitief maken allocates a number. A concept PDF stays marked CONCEPT.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// The customer-facing concept with a per-project audit trail next to it.
    /// A deviation can jump straight back to the blocks that caused it.
    @ViewBuilder
    private func invoiceBreakdown(_ candidate: AppModel.InvoiceCandidate) -> some View {
        let draft = model.currentInvoiceDraft(for: candidate)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Concept preview")
                    .font(.headline)
                Spacer()
                Text(Formatting.money(cents: draft?.totalCents ?? candidate.currentTotalCents, currency: candidate.profile.currency))
                    .font(.headline)
                    .monospacedDigit()
            }
            if let draft {
                if draft.includedSeconds > 0 {
                    Text("Bundle: \(Formatting.duration(draft.includedUsedSeconds)) of \(Formatting.duration(draft.includedSeconds)) included this period, \(Formatting.duration(max(0, draft.includedSeconds - draft.includedUsedSeconds))) left.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if draft.nonBillableSeconds > 0 {
                    Text("\(Formatting.duration(draft.nonBillableSeconds)) marked not billable is left off this invoice.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if draft.breakdowns.isEmpty, draft.lines.isEmpty {
                    Text("No recorded work in this period.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(draft.breakdowns) { item in
                    breakdownRow(item, candidate: candidate)
                }
                if draft.breakdowns.isEmpty {
                    ForEach(Array(draft.lines.enumerated()), id: \.offset) { _, line in
                        HStack {
                            Text(line.label)
                            Spacer()
                            Text(Formatting.money(cents: line.amountCents, currency: candidate.profile.currency))
                                .monospacedDigit()
                        }
                        .font(.callout)
                    }
                }
            }
        }
        .padding(8)
        .background(Color.gray.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func breakdownRow(_ item: InvoiceLineBreakdown, candidate: AppModel.InvoiceCandidate) -> some View {
        let hasBlocks = !item.entryIds.isEmpty || !item.nonBillableEntryIds.isEmpty
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.label)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                if item.hasDeviation {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.orange)
                        .help("This line has a break, rounding, bundle or rate change to review.")
                }
                Spacer()
                Text(Formatting.money(cents: item.amountCents, currency: candidate.profile.currency))
                    .font(.callout)
                    .monospacedDigit()
            }
            HStack(spacing: 8) {
                Text("Registered \(Formatting.duration(item.recordedSeconds))")
                if item.breakSeconds > 0.5 {
                    Text("· break −\(Formatting.duration(item.breakSeconds))")
                }
                if abs(item.roundedSeconds - item.netSeconds) > 0.5 {
                    Text("· rounded \(Formatting.duration(item.roundedSeconds))")
                }
                if item.includedSeconds > 0.5 {
                    Text("· included \(Formatting.duration(item.includedSeconds))")
                }
                if item.nonBillableSeconds > 0.5 {
                    Text("· not billed \(Formatting.duration(item.nonBillableSeconds))")
                }
                Spacer()
                if item.hourlyRateCents > 0 {
                    Text("\(Formatting.money(cents: item.hourlyRateCents, currency: candidate.profile.currency))/h")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if item.hourlyRateCents == 0, item.invoicedSeconds > 0.5 {
                Text("No hourly rate set")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if hasBlocks {
                Button(item.hasDeviation ? "Open blocks behind this difference" : "Open blocks") {
                    let ids = item.entryIds.isEmpty ? item.nonBillableEntryIds : item.entryIds
                    model.openInvoiceBreakdown(
                        profileId: candidate.profile.id,
                        period: DateRange(start: candidate.periodStart, end: candidate.periodEnd),
                        entryIds: ids
                    )
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
        .padding(.vertical, 3)
        Divider()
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

    /// Factual period status: what the period is, how many customers still need
    /// details, and whether sending is configured. Never promises "ready to
    /// send" while a document or route is incomplete.
    private var periodCaption: String {
        let kind = model.invoicePeriodKind
        let name: String
        if model.invoicePeriod.start == kind.shifted(-1, from: Date()).start {
            name = "Previous \(kind.noun)"
        } else if model.invoicePeriod.start == kind.range(containing: Date()).start {
            name = "This \(kind.noun) so far"
        } else {
            name = "Chosen \(kind.noun)"
        }
        let candidates = model.invoiceCandidates()
        var parts = [name]
        if candidates.isEmpty {
            parts.append("no hours to invoice")
        } else {
            let blocked = candidates.filter { !missingFields($0).isEmpty }.count
            if blocked > 0 {
                parts.append("\(blocked) customer\(blocked == 1 ? "" : "s") need details")
            } else {
                parts.append("\(candidates.count) invoice\(candidates.count == 1 ? "" : "s") ready to export")
            }
        }
        if !model.invoiceSettings().canSendEmail {
            parts.append("email not configured")
        }
        return parts.joined(separator: " · ")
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
        let currency = candidate.profile.currency
        let total = Formatting.money(cents: candidate.totalCents, currency: currency)
        let subtotal = Formatting.money(cents: candidate.subtotalCents, currency: currency)
        let vat = Formatting.money(cents: candidate.vatCents, currency: currency)
        if candidate.grossSeconds == 0, let first = candidate.lines.first {
            // Retainer or fixed-fee invoice: name the amount instead of "0.00 h".
            return "\(first.label) · \(subtotal) excl. VAT · VAT \(vat) · total \(total)"
        }
        let worked = Formatting.decimalHours(candidate.grossSeconds)
        let net = Formatting.decimalHours(candidate.netSeconds)
        let timedCents = candidate.lines.filter { $0.seconds != 0 }.reduce(0) { $0 + $1.amountCents }
        let otherCents = candidate.lines.filter { $0.seconds == 0 }.reduce(0) { $0 + $1.amountCents }
        let money = candidate.profile.hasHourlyRate
            ? Formatting.money(cents: timedCents, currency: currency)
            : "no rate"
        var line = "\(worked) h worked · \(net) h net · \(money)"
        if otherCents > 0 {
            line += " + \(Formatting.money(cents: otherCents, currency: currency)) fixed/costs"
        }
        if candidate.totalCents != 0 {
            line += " · subtotal \(subtotal) · VAT \(vat) · total \(total)"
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

    private func currentLineSummary(_ candidate: AppModel.InvoiceCandidate) -> String {
        candidate.currentLines
            .filter { $0.amountCents != 0 || $0.seconds != 0 }
            .map { line in
                let quantity = line.seconds != 0
                    ? "\(Formatting.decimalHours(abs(line.seconds))) h"
                    : "\(line.quantity ?? 1)"
                return "\(line.label) (\(quantity)) \(Formatting.money(cents: line.amountCents, currency: candidate.profile.currency))"
            }
            .joined(separator: " · ")
    }

    private func sendDisabledReason(_ candidate: AppModel.InvoiceCandidate) -> String? {
        if candidate.overlapNumber != nil { return "This period overlaps another issued invoice." }
        if !missingFields(candidate).isEmpty { return "Fill in the missing customer or sender details first." }
        if !model.invoiceSettings().canSendEmail { return "Set up the SMTP server under Invoice settings first." }
        if email(candidate).isEmpty { return "Enter an email address for this customer." }
        if sendingId != nil { return "Sending already in progress." }
        return nil
    }

    private func poBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<String> {
        Binding(
            get: { model.invoiceDraftPO[candidate.draftKey] ?? candidate.profile.poNumber ?? "" },
            set: { model.invoiceDraftPO[candidate.draftKey] = $0 }
        )
    }

    private func emailBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<String> {
        Binding(
            get: { model.invoiceDraftEmail[candidate.draftKey] ?? candidate.profile.billingEmail ?? "" },
            set: { model.invoiceDraftEmail[candidate.draftKey] = $0 }
        )
    }

    private func csvBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<Bool> {
        Binding(
            get: { includeCSV(candidate) },
            set: { model.invoiceDraftAttachCSV[candidate.draftKey] = $0 }
        )
    }

    private func hoursPDFBinding(_ candidate: AppModel.InvoiceCandidate) -> Binding<Bool> {
        Binding(
            get: { includeHoursPDF(candidate) },
            set: { model.invoiceDraftAttachHoursPDF[candidate.draftKey] = $0 }
        )
    }

    private func includeCSV(_ candidate: AppModel.InvoiceCandidate?) -> Bool {
        guard let candidate else { return false }
        return model.invoiceDraftAttachCSV[candidate.draftKey] ?? model.invoiceSettings().attachHoursCSV
    }

    private func includeHoursPDF(_ candidate: AppModel.InvoiceCandidate?) -> Bool {
        guard let candidate else { return false }
        return model.invoiceDraftAttachHoursPDF[candidate.draftKey] ?? model.invoiceSettings().attachHoursPDF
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
        (model.invoiceDraftEmail[candidate.draftKey] ?? candidate.profile.billingEmail ?? "")
            .trimmingCharacters(in: .whitespaces)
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
        // The issued document is already frozen; later address changes must not
        // make its own card look incomplete.
        if candidate.isIssued { return [] }
        return Invoicing.missingRequiredFields(profile: candidate.profile, sender: model.invoiceSettings())
    }

    /// Draft fields now live on the model, keyed by customer and exact period, so
    /// switching month or pane keeps each period's PO, email and attachments.
    private func loadFields() {}

    /// Opens the document another pane asked for, such as a VAT row. Cleared at
    /// once, so a second request for the same number still opens it.
    private func openFocusedInvoiceIfNeeded() {
        guard let number = model.focusedInvoiceNumber else { return }
        model.focusedInvoiceNumber = nil
        guard let item = model.issuedInvoices().first(where: { $0.number == number }) else { return }
        showHistory = true
        mode = .history
        detailTarget = item
    }

    private func returnFromDetailIfNeeded() {
        guard model.invoiceOpenedFromVAT else { return }
        model.invoiceOpenedFromVAT = false
        model.requestedInvoicingSection = "vat"
    }

    /// Allocates the number and freezes the document. Before this step the
    /// concept preview and concept PDF never touch the invoice history.
    private func issue(_ candidate: AppModel.InvoiceCandidate) {
        guard !candidate.isIssued else { return }
        guard let invoice = model.makeInvoice(
            profileId: candidate.profile.id,
            period: DateRange(start: candidate.periodStart, end: candidate.periodEnd),
            poNumber: po(candidate)
        ) else {
            status = model.errorMessage ?? "Could not issue the invoice."
            return
        }
        status = "Invoice \(invoice.number) issued and frozen."
        model.refresh()
        selectedCandidateId = candidate.id
    }

    private func conceptPDF(_ candidate: AppModel.InvoiceCandidate) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "concept-\(safeName(candidate.profile.name))-\(periodLabel).pdf"
        panel.message = "Save the concept invoice for \(candidate.profile.name) — no number is allocated"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let invoice = model.makeConceptInvoice(
            profileId: candidate.profile.id,
            period: DateRange(start: candidate.periodStart, end: candidate.periodEnd),
            poNumber: po(candidate)
        ) else {
            status = model.errorMessage ?? "Could not build the concept."
            return
        }
        if model.write(invoice, to: url, includeHours: includeHoursPDF(candidate)) {
            status = "Concept PDF saved without a number."
        }
    }

    private func createPDF(_ candidate: AppModel.InvoiceCandidate) {
        guard candidate.isIssued else {
            status = "Press Definitief maken first; only that allocates a number."
            return
        }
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
        guard candidate.isIssued else {
            status = "Press Definitief maken first; only that allocates a number."
            return
        }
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
        panel.message = "Export the original hours CSV of \(documentLabel(item))"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if model.exportIssuedCSV(item, to: url) {
            status = "Original hours CSV saved."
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
        guard candidate.isIssued else {
            status = "Press Definitief maken first; only that allocates a number."
            return
        }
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
        let value = (model.invoiceDraftPO[candidate.draftKey] ?? candidate.profile.poNumber ?? "")
            .trimmingCharacters(in: .whitespaces)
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
    var onClose: () -> Void

    init(
        model: AppModel,
        item: Store.IssuedInvoice,
        onPDF: @escaping () -> Void,
        onUBL: @escaping () -> Void,
        onResend: @escaping () -> Void,
        onCredit: @escaping () -> Void,
        onShowPeriod: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.item = item
        self.document = model.issuedDocument(item)
        self.onPDF = onPDF
        self.onUBL = onUBL
        self.onResend = onResend
        self.onCredit = onCredit
        self.onShowPeriod = onShowPeriod
        self.onClose = onClose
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
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("This number was issued before Tickoala stored the document. The figures are reconstructed from current data and can differ from what the customer received.")
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.callout)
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
                Text("Credit note").foregroundStyle(.secondary)
            } else if item.isPaid {
                Text("Paid").foregroundStyle(.green)
            } else if item.isOverdue() {
                Text("\(item.daysLate()) days late").foregroundStyle(.primary)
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
            Button(closeLabel) { onClose() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(12)
    }

    private var closeLabel: String {
        guard model.invoiceOpenedFromVAT else { return "Close" }
        if let rate = model.vatFilterRate {
            let currency = model.vatFilterCurrency.map { " \($0.rawValue)" } ?? ""
            return "Back to VAT · \(rate)%\(currency)"
        }
        return "Back to VAT"
    }

    private var periodText: String {
        let range = DateRange(start: item.periodStart, end: item.periodEnd)
        let last = Formatting.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
        return "\(Formatting.day(range.start)) – \(Formatting.day(last))"
    }
}
