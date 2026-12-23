import SwiftUI
import TickoalaCore

/// The quarterly VAT return: turnover and VAT per rate and currency, ready for
/// the Belastingdienst's form. Built from the issued documents and their credits,
/// so every figure can be traced back to what the customer received.
struct VATWindow: View {
    @ObservedObject var model: AppModel
    /// When embedded in the workspace, a document row can open the document in
    /// the invoices pane. The separate window leaves this `nil`.
    var onOpenInvoice: ((String) -> Void)? = nil
    @State private var showDocuments = true

    // Kept on the model, so opening an invoice and closing it returns to the
    // same quarter, rate, currency and documents.
    private var period: VATPeriod {
        get { model.vatPeriod }
        nonmutating set { model.vatPeriod = newValue }
    }

    private var filterRate: Int? {
        get { model.vatFilterRate }
        nonmutating set { model.vatFilterRate = newValue }
    }

    private var filterCurrency: Currency? {
        get { model.vatFilterCurrency }
        nonmutating set { model.vatFilterCurrency = newValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        .onChange(of: period) { _ in
            filterRate = nil
            filterCurrency = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { period = period.shifted(-1) } label: {
                Image(systemName: "chevron.left")
            }
            .help("Previous quarter")
            Text(period.label)
                .font(.headline)
                .monospacedDigit()
                .frame(width: 90)
            Button { period = period.shifted(1) } label: {
                Image(systemName: "chevron.right")
            }
            .help("Next quarter")

            Text(rangeLabel)
                .foregroundStyle(.secondary)

            Spacer()
            Button("This quarter") { period = VATPeriod.containing(Date()) }
        }
        .padding(10)
    }

    @ViewBuilder
    private var content: some View {
        let report = model.vatReport(for: period)
        if let report, !report.lines.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    row(header: true, rate: "Rate", net: "Turnover", vat: "VAT")
                    Divider()
                    ForEach(Array(report.lines.enumerated()), id: \.offset) { _, line in
                        Button {
                            if filterRate == line.ratePercent, filterCurrency == line.currency {
                                filterRate = nil
                                filterCurrency = nil
                            } else {
                                filterRate = line.ratePercent
                                filterCurrency = line.currency
                                showDocuments = true
                            }
                        } label: {
                            row(
                                header: false,
                                rate: "\(line.ratePercent)% \(line.currency.rawValue)",
                                net: Formatting.money(cents: line.netCents, currency: line.currency),
                                vat: Formatting.money(cents: line.vatCents, currency: line.currency)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Show the documents behind this total")
                        Divider()
                    }
                    ForEach(Array(report.totalsByCurrency.enumerated()), id: \.offset) { _, total in
                        row(
                            header: false,
                            rate: "Total \(total.currency.rawValue)",
                            net: Formatting.money(cents: total.netCents, currency: total.currency),
                            vat: Formatting.money(cents: total.vatCents, currency: total.currency)
                        )
                        Divider()
                    }
                    documentsSection(report)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        } else if report == nil {
            VStack(spacing: 8) {
                Spacer()
                Text("Could not read the VAT return.")
                    .font(.headline)
                Text("Check the invoice history for a document that cannot be rebuilt.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 8) {
                Spacer()
                Text("Nothing to declare for \(period.label).")
                    .font(.headline)
                Text("The return counts issued invoices and credit notes in this quarter.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func documentsSection(_ report: VATReport) -> some View {
        let documents = filteredDocuments(report)
        DisclosureGroup(isExpanded: $showDocuments) {
            VStack(spacing: 0) {
                if filterRate != nil {
                    HStack {
                        Text("Showing the documents behind one total.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Show all") {
                            filterRate = nil
                            filterCurrency = nil
                        }
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
                ForEach(documents) { document in
                    HStack(spacing: 10) {
                        if let onOpenInvoice {
                            Button(document.isCredit ? "Credit \(document.number)" : "Invoice \(document.number)") {
                                onOpenInvoice(document.number)
                            }
                            .buttonStyle(.link)
                            .monospacedDigit()
                            .frame(width: 140, alignment: .leading)
                            .help("Open this document")
                        } else {
                            Text(document.isCredit ? "Credit \(document.number)" : "Invoice \(document.number)")
                                .monospacedDigit()
                                .frame(width: 140, alignment: .leading)
                        }
                        Text(document.profileName).lineLimit(1)
                        Spacer()
                        Text(Formatting.money(cents: document.netCents, currency: document.currency))
                            .monospacedDigit()
                            .frame(width: 110, alignment: .trailing)
                        Text(Formatting.money(cents: document.vatCents, currency: document.currency))
                            .monospacedDigit()
                            .frame(width: 100, alignment: .trailing)
                        Text(Formatting.day(document.issuedAt))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 90, alignment: .trailing)
                    }
                    .font(.callout)
                    .padding(.vertical, 4)
                    Divider()
                }
            }
            .padding(.top, 4)
        } label: {
            Text("Documents (\(documents.count))").font(.headline)
        }
        .padding(.top, 12)
    }

    private func filteredDocuments(_ report: VATReport) -> [VATDocument] {
        guard let rate = filterRate, let currency = filterCurrency else { return report.documents }
        return report.documents.filter { $0.ratePercent == rate && $0.currency == currency }
    }

    private func row(header: Bool, rate: String, net: String, vat: String) -> some View {
        HStack {
            Text(rate)
                .frame(width: 110, alignment: .leading)
            Spacer()
            Text(net)
                .monospacedDigit()
                .frame(width: 140, alignment: .trailing)
            Text(vat)
                .monospacedDigit()
                .frame(width: 140, alignment: .trailing)
        }
        .font(header ? .headline : .body)
        .foregroundStyle(header ? .secondary : .primary)
        .padding(.vertical, 6)
    }

    private var rangeLabel: String {
        let last = period.end.addingTimeInterval(-86400)
        return "\(Formatting.day(period.start)) to \(Formatting.day(last))"
    }
}
