import Foundation

/// A calendar quarter, the period a Dutch VAT return covers.
public struct VATPeriod: Equatable, Sendable {
    public var year: Int
    /// 1 through 4.
    public var quarter: Int
    public var start: Date
    public var end: Date

    public init(year: Int, quarter: Int, calendar: Calendar = Formatting.calendar) {
        let clamped = min(max(1, quarter), 4)
        self.year = year
        self.quarter = clamped
        var components = DateComponents()
        components.year = year
        components.month = (clamped - 1) * 3 + 1
        components.day = 1
        let start = calendar.date(from: components) ?? Date()
        self.start = start
        self.end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
    }

    public var label: String { "Q\(quarter) \(year)" }

    /// The quarter `date` falls in.
    public static func containing(_ date: Date, calendar: Calendar = Formatting.calendar) -> VATPeriod {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        return VATPeriod(year: year, quarter: (month - 1) / 3 + 1, calendar: calendar)
    }

    /// One quarter forward (`direction` 1) or back (-1).
    public func shifted(_ direction: Int, calendar: Calendar = Formatting.calendar) -> VATPeriod {
        let absolute = year * 4 + (quarter - 1) + direction
        let newYear = Int(floor(Double(absolute) / 4.0))
        let remainder = absolute - newYear * 4
        return VATPeriod(year: newYear, quarter: remainder + 1, calendar: calendar)
    }
}

/// One VAT rate in the return: the turnover and the VAT charged at that rate, in
/// one currency. Several currencies are never added together.
public struct VATLine: Equatable, Sendable {
    public var ratePercent: Int
    public var currency: Currency
    /// Turnover excluding VAT, in cents.
    public var netCents: Int
    public var vatCents: Int
    public var totalCents: Int { netCents + vatCents }
}

/// One issued document behind a VAT figure, so a total can be opened and traced.
public struct VATDocument: Equatable, Sendable, Identifiable {
    public var id: String { number }
    public var number: String
    public var profileName: String
    public var issuedAt: Date
    public var netCents: Int
    public var vatCents: Int
    public var currency: Currency
    public var isCredit: Bool
    public var ratePercent: Int
}

/// The totals for one currency. Euro and dollar turnover stay apart.
public struct VATCurrencyTotal: Equatable, Sendable {
    public var currency: Currency
    public var netCents: Int
    public var vatCents: Int

    public var totalCents: Int { netCents + vatCents }
}

/// The quarterly VAT return: turnover and VAT grouped by rate and currency,
/// built from the documents actually issued in the quarter: invoices and the
/// credits that reverse them.
public struct VATReport: Sendable {
    public var period: VATPeriod
    /// One line per rate and currency that occurred, lowest rate first.
    public var lines: [VATLine]
    /// The issued documents the lines are built from.
    public var documents: [VATDocument]
    /// The totals per currency, never summed across currencies.
    public var totalsByCurrency: [VATCurrencyTotal]
}

public enum VAT {
    /// The return for a quarter. Every invoice and credit issued in the quarter
    /// counts with the frozen figures from its own document, so the return matches
    /// what the customer received. A credit is negative turnover and negative VAT
    /// in the quarter it was issued.
    public static func report(
        store: Store,
        period: VATPeriod,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> VATReport {
        struct Key: Hashable {
            var rate: Int
            var currency: Currency
        }
        var byKey: [Key: VATLine] = [:]
        var documents: [VATDocument] = []
        for item in try store.issuedInvoices()
        where item.issuedAt >= period.start && item.issuedAt < period.end {
            guard let invoice = try Invoicing.document(store: store, number: item.number) else { continue }
            guard invoice.subtotalCents != 0 || invoice.vatCents != 0 else { continue }
            let rate = max(0, invoice.vatRatePercent)
            let key = Key(rate: rate, currency: invoice.currency)
            var line = byKey[key] ?? VATLine(
                ratePercent: rate, currency: invoice.currency, netCents: 0, vatCents: 0
            )
            line.netCents += invoice.subtotalCents
            line.vatCents += invoice.vatCents
            byKey[key] = line
            documents.append(VATDocument(
                number: invoice.number,
                profileName: invoice.profile.name,
                issuedAt: invoice.issuedAt,
                netCents: invoice.subtotalCents,
                vatCents: invoice.vatCents,
                currency: invoice.currency,
                isCredit: invoice.isCredit,
                ratePercent: rate
            ))
        }

        let lines = byKey.values
            .filter { $0.netCents != 0 || $0.vatCents != 0 }
            .sorted {
                if $0.currency != $1.currency { return $0.currency.rawValue < $1.currency.rawValue }
                return $0.ratePercent < $1.ratePercent
            }

        var totals: [Currency: VATCurrencyTotal] = [:]
        for line in lines {
            var total = totals[line.currency] ?? VATCurrencyTotal(
                currency: line.currency, netCents: 0, vatCents: 0
            )
            total.netCents += line.netCents
            total.vatCents += line.vatCents
            totals[line.currency] = total
        }
        return VATReport(
            period: period,
            lines: lines,
            documents: documents.sorted {
                if $0.issuedAt != $1.issuedAt { return $0.issuedAt > $1.issuedAt }
                return $0.number > $1.number
            },
            totalsByCurrency: totals.values.sorted { $0.currency.rawValue < $1.currency.rawValue }
        )
    }
}
