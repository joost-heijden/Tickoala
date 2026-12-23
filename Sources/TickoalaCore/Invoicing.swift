import Foundation

/// Sender details and numbering for the invoice, shared by every client. Stored
/// as JSON in the `settings` table, so it needs no schema of its own.
public struct InvoiceSettings: Equatable, Sendable, Codable {
    public var senderName: String
    public var senderAddress: String
    public var senderKvk: String
    public var senderVatNumber: String
    public var senderIban: String
    public var senderEmail: String
    /// Days between the invoice date and the due date.
    public var paymentTermDays: Int
    /// VAT rate a new customer starts with. Each customer can override it.
    public var defaultVatRatePercent: Int
    /// Optional prefix for the invoice number, for example `2026-`.
    public var invoiceNumberPrefix: String
    /// The next number to hand out. Never lowered automatically.
    public var nextInvoiceNumber: Int
    /// File name of a logo in Tickoala's support folder, shown on the invoice.
    public var logoFileName: String?
    /// Accent colour for the invoice, as `#RRGGBB`. `nil` or empty means the
    /// default greyscale look; see `InvoiceAccent`.
    public var accentColorHex: String?
    /// SMTP server for sending the invoice straight from the app. The password
    /// is deliberately not here: it lives in the macOS Keychain.
    public var smtpHost: String
    public var smtpPort: Int
    public var smtpUsername: String
    public var smtpFromEmail: String
    /// Extra addresses that get a copy of every invoice email (CC). Several can
    /// be entered, separated by commas, semicolons or new lines.
    public var smtpCcEmails: String
    /// Implicit TLS (SMTPS). True for port 465; STARTTLS on 587 is not supported.
    public var smtpUseTLS: Bool
    /// Attach the hour sheet (CSV) to the invoice email by default.
    public var attachHoursCSV: Bool
    /// Add the hour sheet as extra pages behind the invoice PDF by default.
    public var attachHoursPDF: Bool
    /// Attach the UBL/Peppol XML to the invoice email. On by default, so
    /// bookkeeping on the other side can import the invoice.
    public var attachUBL: Bool

    public static let `default` = InvoiceSettings()

    public init(
        senderName: String = "",
        senderAddress: String = "",
        senderKvk: String = "",
        senderVatNumber: String = "",
        senderIban: String = "",
        senderEmail: String = "",
        paymentTermDays: Int = 30,
        defaultVatRatePercent: Int = 21,
        invoiceNumberPrefix: String = "",
        nextInvoiceNumber: Int = 1,
        logoFileName: String? = nil,
        accentColorHex: String? = nil,
        smtpHost: String = "",
        smtpPort: Int = 465,
        smtpUsername: String = "",
        smtpFromEmail: String = "",
        smtpCcEmails: String = "",
        smtpUseTLS: Bool = true,
        attachHoursCSV: Bool = false,
        attachHoursPDF: Bool = false,
        attachUBL: Bool = true
    ) {
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.senderKvk = senderKvk
        self.senderVatNumber = senderVatNumber
        self.senderIban = senderIban
        self.senderEmail = senderEmail
        self.paymentTermDays = paymentTermDays
        self.defaultVatRatePercent = defaultVatRatePercent
        self.invoiceNumberPrefix = invoiceNumberPrefix
        self.nextInvoiceNumber = nextInvoiceNumber
        self.logoFileName = logoFileName
        self.accentColorHex = accentColorHex
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.smtpUsername = smtpUsername
        self.smtpFromEmail = smtpFromEmail
        self.smtpCcEmails = smtpCcEmails
        self.smtpUseTLS = smtpUseTLS
        self.attachHoursCSV = attachHoursCSV
        self.attachHoursPDF = attachHoursPDF
        self.attachUBL = attachUBL
    }

    /// Splits a free-form list of addresses (commas, semicolons or new lines)
    /// into clean addresses, keeping the order.
    public static func parseAddresses(_ text: String) -> [String] {
        text
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The CC addresses as a clean list, from the free-form text field.
    public var ccRecipients: [String] { Self.parseAddresses(smtpCcEmails) }

    /// Can an invoice be emailed? Host and a from-address are the minimum; the
    /// password is checked separately in the Keychain.
    public var canSendEmail: Bool {
        !smtpHost.trimmingCharacters(in: .whitespaces).isEmpty
            && !smtpFromEmail.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The prefix with any four-digit year in it moved to `year`, so `2026-`
    /// reads `2027-` once the year turns over. A prefix without a year (for
    /// example `INV-`) is left alone.
    public static func prefix(_ prefix: String, forYear year: Int) -> String {
        prefix.replacingOccurrences(
            of: #"(?:19|20)\d{2}"#,
            with: String(year),
            options: .regularExpression
        )
    }

    /// The prefix with its year moved to the current one, for display.
    public var currentPrefix: String {
        Self.prefix(invoiceNumberPrefix, forYear: Formatting.calendar.component(.year, from: Date()))
    }

    /// The number that `nextInvoiceNumber` will produce, with the year in the
    /// prefix set to the year of `date`.
    public func nextNumberText(on date: Date = Date()) -> String {
        let year = Formatting.calendar.component(.year, from: date)
        return String(format: "%@%04d", Self.prefix(invoiceNumberPrefix, forYear: year), max(1, nextInvoiceNumber))
    }

    /// Tolerant decoding: missing keys fall back to the default, so a settings
    /// blob written by an older build keeps working when fields are added.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = InvoiceSettings.default
        senderName = try container.decodeIfPresent(String.self, forKey: .senderName) ?? fallback.senderName
        senderAddress = try container.decodeIfPresent(String.self, forKey: .senderAddress) ?? fallback.senderAddress
        senderKvk = try container.decodeIfPresent(String.self, forKey: .senderKvk) ?? fallback.senderKvk
        senderVatNumber = try container.decodeIfPresent(String.self, forKey: .senderVatNumber) ?? fallback.senderVatNumber
        senderIban = try container.decodeIfPresent(String.self, forKey: .senderIban) ?? fallback.senderIban
        senderEmail = try container.decodeIfPresent(String.self, forKey: .senderEmail) ?? fallback.senderEmail
        paymentTermDays = try container.decodeIfPresent(Int.self, forKey: .paymentTermDays) ?? fallback.paymentTermDays
        defaultVatRatePercent = try container.decodeIfPresent(Int.self, forKey: .defaultVatRatePercent) ?? fallback.defaultVatRatePercent
        invoiceNumberPrefix = try container.decodeIfPresent(String.self, forKey: .invoiceNumberPrefix) ?? fallback.invoiceNumberPrefix
        nextInvoiceNumber = try container.decodeIfPresent(Int.self, forKey: .nextInvoiceNumber) ?? fallback.nextInvoiceNumber
        logoFileName = try container.decodeIfPresent(String.self, forKey: .logoFileName) ?? fallback.logoFileName
        accentColorHex = try container.decodeIfPresent(String.self, forKey: .accentColorHex) ?? fallback.accentColorHex
        smtpHost = try container.decodeIfPresent(String.self, forKey: .smtpHost) ?? fallback.smtpHost
        smtpPort = try container.decodeIfPresent(Int.self, forKey: .smtpPort) ?? fallback.smtpPort
        smtpUsername = try container.decodeIfPresent(String.self, forKey: .smtpUsername) ?? fallback.smtpUsername
        smtpFromEmail = try container.decodeIfPresent(String.self, forKey: .smtpFromEmail) ?? fallback.smtpFromEmail
        smtpCcEmails = try container.decodeIfPresent(String.self, forKey: .smtpCcEmails) ?? fallback.smtpCcEmails
        smtpUseTLS = try container.decodeIfPresent(Bool.self, forKey: .smtpUseTLS) ?? fallback.smtpUseTLS
        attachHoursCSV = try container.decodeIfPresent(Bool.self, forKey: .attachHoursCSV) ?? fallback.attachHoursCSV
        attachHoursPDF = try container.decodeIfPresent(Bool.self, forKey: .attachHoursPDF) ?? fallback.attachHoursPDF
        attachUBL = try container.decodeIfPresent(Bool.self, forKey: .attachUBL) ?? fallback.attachUBL
    }
}

/// One line of the invoice: a project, the automatic break deduction, or an
/// expense / mileage claim.
public struct InvoiceLine: Equatable, Sendable, Codable {
    public var label: String
    /// Recorded seconds; negative for the break deduction. Zero on an expense.
    public var seconds: TimeInterval
    public var hourlyRateCents: Int
    public var amountCents: Int
    /// On an expense or mileage line: the quantity, its unit (`km`) and the
    /// per-unit rate. `nil` on an hours line.
    public var quantity: Double? = nil
    public var unit: String? = nil
    public var unitRateCents: Int? = nil

    public var isDeduction: Bool { seconds < 0 }
    public var isExpense: Bool { quantity != nil }
}

/// Everything the PDF and the CLI need, fully computed.
public struct Invoice: Equatable, Sendable, Codable {
    public var number: String
    public var poNumber: String?
    public var sender: InvoiceSettings
    public var profile: Profile
    public var periodStart: Date
    public var periodEnd: Date
    public var issuedAt: Date
    public var dueAt: Date
    public var lines: [InvoiceLine]
    /// Net seconds invoiced (after break deduction).
    public var netSeconds: TimeInterval
    /// Billable expenses and mileage included in the subtotal.
    public var expensesCents: Int
    public var subtotalCents: Int
    public var vatRatePercent: Int
    public var vatCents: Int
    public var totalCents: Int
    public var currency: Currency
    /// True for a credit note: every amount is negative and it points at the
    /// invoice it reverses.
    public var isCredit: Bool = false
    /// The number of the invoice this credit note changes, when it is a credit.
    public var creditForNumber: String? = nil
}

/// What is frozen when an invoice is issued: the document itself and the hour
/// sheet that belongs to it. PDF, UBL, resend and credit all read this copy, so a
/// later rate, address or hour change cannot rewrite what the customer received.
public struct IssuedInvoiceContent: Equatable, Sendable, Codable {
    public var invoice: Invoice
    /// `nil` on a credit note, and on documents issued before this was stored.
    public var hours: InvoiceHours?

    public init(invoice: Invoice, hours: InvoiceHours? = nil) {
        self.invoice = invoice
        self.hours = hours
    }
}

/// The explanation behind one project line on a concept invoice: recorded time,
/// pauses, rounding, included bundle hours, rate and price, plus the blocks a
/// discrepancy can jump back to.
public struct InvoiceLineBreakdown: Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var projectId: Int64?
    public var recordedSeconds: TimeInterval
    public var breakSeconds: TimeInterval
    public var netSeconds: TimeInterval
    public var roundedSeconds: TimeInterval
    public var includedSeconds: TimeInterval
    public var invoicedSeconds: TimeInterval
    public var hourlyRateCents: Int
    public var amountCents: Int
    public var entryIds: [Int64]
    public var nonBillableSeconds: TimeInterval = 0
    public var nonBillableEntryIds: [Int64] = []
    public var hadRateChange: Bool = false

    /// Does rounding, a pause, the bundle or a rate change make this line worth
    /// a closer look?
    public var hasDeviation: Bool {
        breakSeconds > 0.5
            || includedSeconds > 0.5
            || abs(roundedSeconds - netSeconds) > 0.5
            || hadRateChange
            || nonBillableSeconds > 0.5
    }
}

/// The invoice before a number is allocated: the same figures the document will
/// show, for the preview and for picking the customers to list. Computing a draft
/// never writes anything.
public struct InvoiceDraft: Sendable {
    public var profile: Profile
    public var period: DateRange
    public var lines: [InvoiceLine]
    public var grossSeconds: TimeInterval
    public var netSeconds: TimeInterval
    public var expensesCents: Int
    public var subtotalCents: Int
    public var vatRatePercent: Int
    public var vatCents: Int
    public var currency: Currency
    public var breakdowns: [InvoiceLineBreakdown] = []
    public var includedSeconds: TimeInterval = 0
    public var includedUsedSeconds: TimeInterval = 0
    public var nonBillableSeconds: TimeInterval = 0

    public var totalCents: Int { subtotalCents + vatCents }
    public var hasAmounts: Bool { subtotalCents != 0 || vatCents != 0 }
}

/// How much time one invoice covers. The month is the default; a week or two
/// weeks suit clients who are billed more often.
public enum InvoicePeriodKind: String, CaseIterable, Sendable {
    case month
    case week
    case twoWeeks

    public var label: String {
        switch self {
        case .month: return "Month"
        case .week: return "Week"
        case .twoWeeks: return "2 weeks"
        }
    }

    /// The word used in a sentence, such as "the previous period".
    public var noun: String {
        switch self {
        case .month: return "month"
        case .week: return "week"
        case .twoWeeks: return "two-week period"
        }
    }

    /// The calendar window around `date` for this length, Monday-based.
    public func range(containing date: Date, calendar: Calendar = Formatting.calendar) -> DateRange {
        switch self {
        case .month:
            return Reporting.range(.month, containing: date, calendar: calendar)
        case .week:
            return Reporting.range(.week, containing: date, calendar: calendar)
        case .twoWeeks:
            let week = Reporting.range(.week, containing: date, calendar: calendar)
            let end = calendar.date(byAdding: .day, value: 14, to: week.start) ?? week.end
            return DateRange(start: week.start, end: end)
        }
    }

    /// The window one step forward (`direction` 1) or back (-1) from `date`.
    public func shifted(_ direction: Int, from date: Date, calendar: Calendar = Formatting.calendar) -> DateRange {
        let start = range(containing: date, calendar: calendar).start
        let moved: Date
        switch self {
        case .month:
            moved = calendar.date(byAdding: .month, value: direction, to: start) ?? start
        case .week:
            moved = calendar.date(byAdding: .day, value: 7 * direction, to: start) ?? start
        case .twoWeeks:
            moved = calendar.date(byAdding: .day, value: 14 * direction, to: start) ?? start
        }
        return range(containing: moved, calendar: calendar)
    }

    /// The length a stored window corresponds to, so the history can jump to it.
    public static func matching(start: Date, end: Date, calendar: Calendar = Formatting.calendar) -> InvoicePeriodKind {
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        if days <= 7 { return .week }
        if days <= 14 { return .twoWeeks }
        return .month
    }
}

public enum Invoicing {
    /// The day the reminder appears: the first weekday of the month. If the 1st
    /// is on a Saturday or Sunday, it slides to the Monday after.
    public static func reminderDate(
        forMonthContaining date: Date,
        calendar: Calendar = Formatting.calendar
    ) -> Date {
        let first = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        switch calendar.component(.weekday, from: first) {
        case 1: return calendar.date(byAdding: .day, value: 1, to: first) ?? first // Sunday → Monday
        case 7: return calendar.date(byAdding: .day, value: 2, to: first) ?? first // Saturday → Monday
        default: return first
        }
    }

    /// True from the first weekday of this month until the end of that month.
    public static func isReminderDue(
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) -> Bool {
        let interval = calendar.dateInterval(of: .month, for: now)
        let reminder = reminderDate(forMonthContaining: now, calendar: calendar)
        guard let end = interval?.end else { return false }
        return now >= reminder && now < end
    }

    /// The month before the one `date` falls in, as a half-open range.
    public static func previousMonthRange(
        containing date: Date,
        calendar: Calendar = Formatting.calendar
    ) -> DateRange {
        let previous = calendar.date(byAdding: .month, value: -1, to: date) ?? date
        return Reporting.range(.month, containing: previous, calendar: calendar)
    }

    /// How the invoice period reads in text and email: a month name for a monthly
    /// invoice, a date range for a shorter period.
    public static func periodText(start: Date, end: Date, calendar: Calendar = Formatting.calendar) -> String {
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        guard days <= 14 else { return Formatting.monthName(start) }
        let last = calendar.date(byAdding: .day, value: -1, to: end) ?? end
        return "\(Formatting.day(start)) – \(Formatting.day(last))"
    }

    /// A short, file-name-safe tag for an invoice period: `2026-09` for a month,
    /// the start day for a shorter period.
    public static func periodTag(start: Date, end: Date, calendar: Calendar = Formatting.calendar) -> String {
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        return days <= 14 ? Formatting.day(start) : String(Formatting.day(start).prefix(7))
    }

    /// The details a full invoice may not go without. Empty means it is complete.
    /// Only the fields that are both legally required and can still be blank in
    /// practice; the sender's btw-id and KvK are optional here because a
    /// KOR-ondernemer does not charge VAT.
    public static func missingRequiredFields(profile: Profile, sender: InvoiceSettings) -> [String] {
        func blank(_ text: String?) -> Bool {
            (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        var missing: [String] = []
        if blank(sender.senderName) { missing.append("your name") }
        if blank(sender.senderAddress) { missing.append("your address") }
        if blank(profile.name) { missing.append("the customer name") }
        if blank(profile.billingAddress) { missing.append("the customer address") }
        return missing
    }

    /// The figures of an invoice, before a number is allocated. A credit note
    /// reuses this and flips the sign, so both always describe the same work.
    private struct Computed {
        var profile: Profile
        var sender: InvoiceSettings
        var period: DateRange
        var lines: [InvoiceLine]
        var grossSeconds: TimeInterval
        var expensesCents: Int
        var subtotalCents: Int
        var vatCents: Int
        var netSeconds: TimeInterval
        var breakdowns: [InvoiceLineBreakdown] = []
        var includedSeconds: TimeInterval = 0
        var includedUsedSeconds: TimeInterval = 0
        var nonBillableSeconds: TimeInterval = 0
    }

    /// The same figures the document will show, without allocating a number or
    /// writing anything. Used by the candidate list, the preview and the checks.
    public static func draft(
        store: Store,
        profileId: Int64,
        period: DateRange,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> InvoiceDraft {
        let computed = try compute(
            store: store, profileId: profileId, period: period, now: now, calendar: calendar
        )
        return InvoiceDraft(
            profile: computed.profile,
            period: computed.period,
            lines: computed.lines,
            grossSeconds: computed.grossSeconds,
            netSeconds: computed.netSeconds,
            expensesCents: computed.expensesCents,
            subtotalCents: computed.subtotalCents,
            vatRatePercent: computed.profile.vatRatePercent,
            vatCents: computed.vatCents,
            currency: computed.profile.currency,
            breakdowns: computed.breakdowns,
            includedSeconds: computed.includedSeconds,
            includedUsedSeconds: computed.includedUsedSeconds,
            nonBillableSeconds: computed.nonBillableSeconds
        )
    }

    /// A concept document with the same figures as the draft, without allocating
    /// a number or writing anything. Its number field reads "CONCEPT".
    public static func previewDocument(
        store: Store,
        profileId: Int64,
        period: DateRange,
        poNumber: String? = nil,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice {
        let computed = try compute(
            store: store, profileId: profileId, period: period, now: now, calendar: calendar
        )
        return assemble(
            computed, number: "CONCEPT", poNumber: poNumber, issuedAt: now,
            isCredit: false, creditFor: nil, calendar: calendar
        )
    }

    /// Builds and issues the invoice for one client and one period. The number is
    /// allocated on first generation; the document is frozen in the same
    /// transaction and reused afterwards, so the same period can never produce a
    /// duplicate and later data changes cannot rewrite it.
    public static func invoice(
        store: Store,
        profileId: Int64,
        period: DateRange,
        poNumber: String? = nil,
        issuedAt: Date = Date(),
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice {
        // An already issued document wins over every current setting: a rate,
        // address or hour change must not make the old invoice unreadable or
        // different. Only the PO may still be filled in before sending.
        if let number = try store.issuedInvoiceNumber(
            profileId: profileId, periodStart: period.start, periodEnd: period.end
        ),
           let stored = try store.issuedDocument(number: number) {
            if let poNumber, poNumber != stored.invoice.poNumber {
                return try store.updateInvoicePO(number: number, poNumber: poNumber)?.invoice
                    ?? stored.invoice
            }
            return stored.invoice
        }
        try store.ensureNoOverlappingInvoice(profileId: profileId, periodStart: period.start, periodEnd: period.end)
        let computed = try compute(
            store: store, profileId: profileId, period: period, now: now, calendar: calendar
        )
        let missing = missingRequiredFields(profile: computed.profile, sender: computed.sender)
        guard missing.isEmpty else {
            throw TrackerError.invalidRange(
                "cannot issue an invoice: fill in \(missing.joined(separator: ", ")) first"
            )
        }
        return try store.storeInvoice(
            profileId: profileId,
            periodStart: computed.period.start,
            periodEnd: computed.period.end,
            poNumber: poNumber,
            issuedAt: issuedAt,
            totalCents: computed.subtotalCents + computed.vatCents,
            currency: computed.profile.currency
        ) { number in
            let invoice = assemble(
                computed, number: number, poNumber: poNumber,
                issuedAt: issuedAt, isCredit: false, creditFor: nil, calendar: calendar
            )
            let hours = try? InvoiceHours.build(
                store: store, profileId: profileId,
                from: computed.period.start, to: computed.period.end, now: now, calendar: calendar
            )
            return IssuedInvoiceContent(invoice: invoice, hours: hours)
        }.invoice
    }

    /// A fixed-fee invoice for a client and period, built from the retainer only:
    /// no hours, one line with the whole retainer amount. Used to bill a support
    /// contract that does not depend on tracked time. It only builds a document
    /// when the client actually has a retainer that covers the period, otherwise
    /// `nil`.
    public static func fixedInvoice(
        store: Store,
        profileId: Int64,
        period: DateRange,
        issuedAt: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice? {
        // An issued document for this period stays exactly as it was, even if the
        // retainer has since been changed or removed.
        if let number = try store.issuedInvoiceNumber(
            profileId: profileId, periodStart: period.start, periodEnd: period.end
        ),
           let stored = try store.issuedDocument(number: number) {
            return stored.invoice
        }
        try store.ensureNoOverlappingInvoice(profileId: profileId, periodStart: period.start, periodEnd: period.end)
        guard let profile = try store.profile(id: profileId),
              let retainer = try store.retainer(profileId: profileId),
              retainer.bills(in: period, calendar: calendar)
        else { return nil }
        let sender = try store.invoiceSettings()
        let missing = missingRequiredFields(profile: profile, sender: sender)
        guard missing.isEmpty else {
            throw TrackerError.invalidRange(
                "cannot issue an invoice: fill in \(missing.joined(separator: ", ")) first"
            )
        }
        let (lines, subtotal, vat) = fixedFigures(profile: profile, retainer: retainer)
        return try store.storeInvoice(
            profileId: profileId,
            periodStart: period.start,
            periodEnd: period.end,
            poNumber: profile.poNumber,
            issuedAt: issuedAt,
            totalCents: subtotal + vat,
            currency: profile.currency
        ) { number in
            let dueAt = calendar.date(byAdding: .day, value: max(0, sender.paymentTermDays), to: issuedAt) ?? issuedAt
            let invoice = Invoice(
                number: number,
                poNumber: profile.poNumber,
                sender: sender,
                profile: profile,
                periodStart: period.start,
                periodEnd: period.end,
                issuedAt: issuedAt,
                dueAt: dueAt,
                lines: lines,
                netSeconds: 0,
                expensesCents: 0,
                subtotalCents: subtotal,
                vatRatePercent: profile.vatRatePercent,
                vatCents: vat,
                totalCents: subtotal + vat,
                currency: profile.currency,
                isCredit: false,
                creditForNumber: nil
            )
            return IssuedInvoiceContent(invoice: invoice)
        }.invoice
    }

    /// A fixed-fee concept for reports and pre-flight, without allocating a
    /// number. Uses the same figures as `fixedInvoice`.
    public static func fixedInvoicePreview(
        store: Store,
        profileId: Int64,
        period: DateRange,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice? {
        guard let profile = try store.profile(id: profileId),
              let retainer = try store.retainer(profileId: profileId),
              retainer.bills(in: period, calendar: calendar) else { return nil }
        let sender = try store.invoiceSettings()
        let missing = missingRequiredFields(profile: profile, sender: sender)
        guard missing.isEmpty else {
            throw TrackerError.invalidRange(
                "cannot prepare an invoice: fill in \(missing.joined(separator: ", ")) first"
            )
        }
        let (lines, subtotal, vat) = fixedFigures(profile: profile, retainer: retainer)
        let dueAt = calendar.date(byAdding: .day, value: max(0, sender.paymentTermDays), to: now) ?? now
        return Invoice(
            number: "CONCEPT",
            poNumber: profile.poNumber,
            sender: sender,
            profile: profile,
            periodStart: period.start,
            periodEnd: period.end,
            issuedAt: now,
            dueAt: dueAt,
            lines: lines,
            netSeconds: 0,
            expensesCents: 0,
            subtotalCents: subtotal,
            vatRatePercent: profile.vatRatePercent,
            vatCents: vat,
            totalCents: subtotal + vat,
            currency: profile.currency,
            isCredit: false,
            creditForNumber: nil
        )
    }

    private static func fixedFigures(profile: Profile, retainer: Retainer) -> ([InvoiceLine], Int, Int) {
        let lines = [InvoiceLine(
            label: retainer.label,
            seconds: 0,
            hourlyRateCents: 0,
            amountCents: retainer.amountCents,
            quantity: 1,
            unit: nil,
            unitRateCents: retainer.amountCents
        )]
        let subtotal = retainer.amountCents
        let vat = Int((Double(subtotal) * Double(max(0, profile.vatRatePercent)) / 100).rounded())
        return (lines, subtotal, vat)
    }

    /// The clients whose retainer should be billed for this period's month, in
    /// name order. Handy for scripting a batch of fixed invoices.
    public static func fixedInvoiceCandidates(
        store: Store,
        period: DateRange,
        calendar: Calendar = Formatting.calendar
    ) throws -> [Profile] {
        try store.profiles().filter { profile in
            guard let retainer = try store.retainer(profileId: profile.id),
                  retainer.bills(in: period, calendar: calendar) else { return false }
            return true
        }
    }

    /// The credit note that reverses an issued invoice: the same customer and
    /// period, the same lines with a negative sign, its own number and a
    /// reference to the original. The Belastingdienst wants that reference on any
    /// document that changes an earlier invoice, so it is kept and shown. When the
    /// original's content was frozen, that copy is reversed exactly; only a
    /// document from an older build is reconstructed from current data.
    public static func credit(
        store: Store,
        originalNumber: String,
        issuedAt: Date = Date(),
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice {
        guard let original = try store.issuedInvoice(number: originalNumber), !original.isCredit else {
            throw TrackerError.invalidRange("unknown invoice: \(originalNumber)")
        }
        let source: Invoice
        if let stored = try store.issuedDocument(number: originalNumber) {
            source = stored.invoice
        } else {
            let period = DateRange(start: original.periodStart, end: original.periodEnd)
            let computed = try compute(
                store: store, profileId: original.profileId, period: period, now: now, calendar: calendar
            )
            source = assemble(
                computed, number: originalNumber, poNumber: original.poNumber,
                issuedAt: original.issuedAt, isCredit: false, creditFor: nil, calendar: calendar
            )
        }
        return try store.storeInvoice(
            profileId: original.profileId,
            periodStart: original.periodStart,
            periodEnd: original.periodEnd,
            poNumber: original.poNumber,
            issuedAt: issuedAt,
            totalCents: -source.totalCents,
            currency: source.currency,
            creditFor: originalNumber
        ) { number in
            IssuedInvoiceContent(invoice: mirrored(
                source, number: number, issuedAt: issuedAt, creditFor: originalNumber, calendar: calendar
            ))
        }.invoice
    }

    /// Rebuilds a stored credit note for its PDF or UBL export. The frozen copy is
    /// used when available; a document from an older build falls back to the
    /// credited period's data.
    public static func restoredCredit(
        store: Store,
        credit: Store.IssuedInvoice,
        calendar: Calendar = Formatting.calendar
    ) throws -> Invoice {
        if let stored = try store.issuedDocument(number: credit.number) {
            return stored.invoice
        }
        let period = DateRange(start: credit.periodStart, end: credit.periodEnd)
        let computed = try compute(
            store: store, profileId: credit.profileId, period: period,
            now: credit.issuedAt, calendar: calendar
        )
        return assemble(
            computed, number: credit.number, poNumber: credit.poNumber,
            issuedAt: credit.issuedAt, isCredit: true, creditFor: credit.creditForNumber, calendar: calendar
        )
    }

    /// The issued document for a number: the frozen copy when this build stored
    /// one, otherwise a reconstruction from the current data. `nil` when the
    /// number does not exist.
    public static func document(store: Store, number: String) throws -> Invoice? {
        if let stored = try store.issuedDocument(number: number) { return stored.invoice }
        guard let row = try store.issuedInvoice(number: number) else { return nil }
        if row.isCredit { return try restoredCredit(store: store, credit: row) }
        let period = DateRange(start: row.periodStart, end: row.periodEnd)
        let computed = try compute(
            store: store, profileId: row.profileId, period: period,
            now: row.issuedAt, calendar: Formatting.calendar
        )
        return assemble(
            computed, number: row.number, poNumber: row.poNumber,
            issuedAt: row.issuedAt, isCredit: false, creditFor: nil, calendar: Formatting.calendar
        )
    }

    /// The frozen hour sheet behind a document, when it was stored.
    public static func storedHours(store: Store, number: String) throws -> InvoiceHours? {
        try store.issuedDocument(number: number)?.hours
    }

    private static func compute(
        store: Store,
        profileId: Int64,
        period: DateRange,
        now: Date,
        calendar: Calendar
    ) throws -> Computed {
        guard let profile = try store.profile(id: profileId) else {
            throw TrackerError.unknownProfile(String(profileId))
        }
        let sender = try store.invoiceSettings()
        let report = try Reporting.report(
            store: store,
            range: period,
            profileId: profileId,
            now: now,
            calendar: calendar
        )
        let entries = try store.entries(from: period.start, to: period.end, profileId: profileId)
        let rules = profile.billingRules
        let rateChanges = try store.rateChanges(profileId: profileId)
        let effectivePeriod = report.range

        var projectLabels: [Int64: String] = [:]
        func projectLabel(_ id: Int64?) throws -> String {
            guard let id else { return "(no project)" }
            if let cached = projectLabels[id] { return cached }
            let label = try store.project(id: id)?.label ?? "(no project)"
            projectLabels[id] = label
            return label
        }
        func amount(_ seconds: TimeInterval, _ rate: Int) -> Int {
            guard rate > 0, seconds > 0 else { return 0 }
            return Int((seconds / 3600 * Double(rate)).rounded())
        }

        // Worked seconds per day include non-billable blocks too, so the
        // automatic break is shared over the whole day just like the report.
        var dayWorkTotal: [Date: TimeInterval] = [:]
        for entry in entries where entry.kind == .work {
            let day = calendar.startOfDay(for: entry.startedAt)
            dayWorkTotal[day, default: 0] += entry.duration(now: now)
        }

        struct BucketKey: Hashable {
            var projectId: Int64?
            var rateCents: Int
        }
        struct Bucket {
            var label: String
            var projectId: Int64?
            var rateCents: Int
            var recordedSeconds: TimeInterval = 0
            var breakSeconds: TimeInterval = 0
            var netSeconds: TimeInterval = 0
            var entryIds: [Int64] = []
            var hadRateChange: Bool = false
        }
        var buckets: [BucketKey: Bucket] = [:]
        var nonBillableByProject: [Int64?: (seconds: TimeInterval, ids: [Int64])] = [:]
        var nonBillableTotal: TimeInterval = 0
        var travelSeconds: [EntryKind: TimeInterval] = [:]

        func addNonBillable(_ projectId: Int64?, seconds: TimeInterval, id: Int64) {
            guard seconds > 0 else { return }
            nonBillableTotal += seconds
            var item = nonBillableByProject[projectId] ?? (0, [])
            item.seconds += seconds
            item.ids.append(id)
            nonBillableByProject[projectId] = item
        }

        for entry in entries {
            guard entry.kind != .pause else { continue }
            let duration = entry.duration(now: now)
            if entry.kind == .work {
                let day = calendar.startOfDay(for: entry.startedAt)
                let dayTotal = dayWorkTotal[day] ?? 0
                let automatic = dayTotal > 0
                    ? (report.breakByProfileDay[ProfileDay(profileId: profileId, day: day)] ?? 0) * duration / dayTotal
                    : 0
                let net = max(0, duration - automatic)
                if !entry.billable {
                    addNonBillable(entry.projectId, seconds: net, id: entry.id)
                    continue
                }
                let rate = profile.effectiveRateCents(on: entry.startedAt, changes: rateChanges)
                let key = BucketKey(projectId: entry.projectId, rateCents: rate)
                var bucket: Bucket
                if let existing = buckets[key] {
                    bucket = existing
                } else {
                    bucket = Bucket(
                        label: try projectLabel(entry.projectId),
                        projectId: entry.projectId,
                        rateCents: rate
                    )
                }
                bucket.recordedSeconds += entry.grossDuration(now: now)
                bucket.breakSeconds += entry.breakDuration + automatic + entry.idleDuration(now: now)
                bucket.netSeconds += net
                bucket.entryIds.append(entry.id)
                if rate != profile.hourlyRateCents { bucket.hadRateChange = true }
                buckets[key] = bucket
            } else {
                if !entry.billable {
                    addNonBillable(entry.projectId, seconds: duration, id: entry.id)
                    continue
                }
                guard profile.isBillable(kind: entry.kind) else { continue }
                travelSeconds[entry.kind, default: 0] += duration
            }
        }

        let includedSeconds = includedBundleSeconds(profile: profile, period: effectivePeriod, calendar: calendar)
        let sortedKeys = buckets.keys.sorted { lhs, rhs in
            let left = buckets[lhs]!
            let right = buckets[rhs]!
            let order = left.label.localizedCaseInsensitiveCompare(right.label)
            if order != .orderedSame { return order == .orderedAscending }
            if left.projectId != right.projectId {
                return (left.projectId ?? 0) < (right.projectId ?? 0)
            }
            return left.rateCents < right.rateCents
        }

        var lines: [InvoiceLine] = []
        var breakdowns: [InvoiceLineBreakdown] = []
        var allowanceLeft = includedSeconds
        var includedUsed: TimeInterval = 0
        var attachedNonBillable = Set<Int64?>()

        for key in sortedKeys {
            guard let bucket = buckets[key] else { continue }
            let rounded = rules.roundingMinutes > 0 ? rules.rounded(bucket.netSeconds) : bucket.netSeconds
            let included = min(allowanceLeft, rounded)
            allowanceLeft -= included
            includedUsed += included
            let extra = max(0, rounded - included)
            let lineAmount = amount(extra, key.rateCents)
            let label = includedSeconds > 0 && extra > 0
                ? "\(bucket.label) — additional hours"
                : bucket.label
            var breakdown = InvoiceLineBreakdown(
                id: "\(key.projectId.map(String.init) ?? "none")-\(key.rateCents)",
                label: bucket.label,
                projectId: key.projectId,
                recordedSeconds: bucket.recordedSeconds,
                breakSeconds: bucket.breakSeconds,
                netSeconds: bucket.netSeconds,
                roundedSeconds: rounded,
                includedSeconds: included,
                invoicedSeconds: extra,
                hourlyRateCents: key.rateCents,
                amountCents: lineAmount,
                entryIds: bucket.entryIds,
                hadRateChange: bucket.hadRateChange
            )
            if !attachedNonBillable.contains(key.projectId),
               let excluded = nonBillableByProject[key.projectId] {
                breakdown.nonBillableSeconds = excluded.seconds
                breakdown.nonBillableEntryIds = excluded.ids
                attachedNonBillable.insert(key.projectId)
            }
            breakdowns.append(breakdown)
            if extra > 0 {
                lines.append(InvoiceLine(
                    label: label,
                    seconds: extra,
                    hourlyRateCents: key.rateCents,
                    amountCents: lineAmount
                ))
            }
        }
        if includedUsed > 0.5 {
            lines.insert(InvoiceLine(
                label: "Included hours",
                seconds: includedUsed,
                hourlyRateCents: 0,
                amountCents: 0
            ), at: 0)
        }
        for (projectId, excluded) in nonBillableByProject.sorted(by: { ($0.key ?? 0) < ($1.key ?? 0) }) {
            guard !attachedNonBillable.contains(projectId) else { continue }
            let label = try projectLabel(projectId)
            breakdowns.append(InvoiceLineBreakdown(
                id: "not-billed-\(projectId.map(String.init) ?? "none")",
                label: "\(label) · not billed",
                projectId: projectId,
                recordedSeconds: excluded.seconds,
                breakSeconds: 0,
                netSeconds: 0,
                roundedSeconds: 0,
                includedSeconds: 0,
                invoicedSeconds: 0,
                hourlyRateCents: 0,
                amountCents: 0,
                entryIds: [],
                nonBillableSeconds: excluded.seconds,
                nonBillableEntryIds: excluded.ids
            ))
        }

        // Minimum billing tops up the timed lines (included bundle hours do not
        // count as paid time).
        if rules.minimumMinutes > 0 {
            let worked = lines
                .filter { $0.label != "Included hours" && $0.seconds > 0 }
                .reduce(0) { $0 + $1.seconds }
            let minimum = TimeInterval(rules.minimumMinutes) * 60
            if worked < minimum {
                let short = minimum - worked
                lines.append(InvoiceLine(
                    label: "Minimum billing",
                    seconds: short,
                    hourlyRateCents: profile.hourlyRateCents,
                    amountCents: amount(short, profile.hourlyRateCents)
                ))
            }
        }

        // Travel and commute get their own line, at their own rate. A commute
        // without a rate stays off the invoice; its time is still recorded.
        for kind in [EntryKind.travel, .commute] {
            let seconds = travelSeconds[kind] ?? 0
            guard seconds > 0, profile.isBillable(kind: kind) else { continue }
            let kindRate = profile.rateCents(for: kind)
            guard kindRate > 0 else { continue }
            lines.append(InvoiceLine(
                label: kind == .travel ? "Travel time" : "Commute",
                seconds: seconds,
                hourlyRateCents: kindRate,
                amountCents: profile.amountCents(for: seconds, rateCents: kindRate)
            ))
        }

        // The retainer only lands in its recurrence month and before its end.
        if let retainer = try store.retainer(profileId: profileId),
           retainer.bills(in: effectivePeriod, calendar: calendar) {
            lines.append(InvoiceLine(
                label: retainer.label,
                seconds: 0,
                hourlyRateCents: 0,
                amountCents: retainer.amountCents,
                quantity: 1,
                unit: nil,
                unitRateCents: retainer.amountCents
            ))
        }

        // Billable expenses and mileage for the same period become their own
        // lines, on top of the hours.
        let expenses = try store.expenses(profileId: profileId, from: period.start, to: period.end)
            .filter { $0.billable && $0.amountCents != 0 }
        lines.append(contentsOf: expenses.map { expense in
            InvoiceLine(
                label: expense.description,
                seconds: 0,
                hourlyRateCents: 0,
                amountCents: expense.amountCents,
                quantity: expense.quantity,
                unit: expense.kind == .mileage ? "km" : nil,
                unitRateCents: expense.unitRateCents
            )
        })

        // Evening and weekend surcharges, as their own line. Their amount is a
        // percentage of the hours, so they carry no quantity of their own.
        let rate = profile.hourlyRateCents
        if rules.isActive, rate > 0,
           rules.eveningSurchargePercent > 0 || rules.weekendSurchargePercent > 0 {
            let extra = Billing.surchargeSeconds(entries: entries, rules: rules, now: now, calendar: calendar)
            func surcharge(_ seconds: TimeInterval, percent: Int, label: String) {
                guard percent > 0, seconds > 0 else { return }
                let base = Int((seconds / 3600 * Double(rate)).rounded())
                let surchargeAmount = Int((Double(base) * Double(percent) / 100).rounded())
                lines.append(InvoiceLine(
                    label: "\(label) surcharge (\(percent)%)",
                    seconds: 0,
                    hourlyRateCents: 0,
                    amountCents: surchargeAmount,
                    quantity: 1,
                    unit: nil,
                    unitRateCents: surchargeAmount
                ))
            }
            surcharge(extra.evening, percent: rules.eveningSurchargePercent, label: "Evening")
            surcharge(extra.weekend, percent: rules.weekendSurchargePercent, label: "Weekend")
        }
        if lines.isEmpty {
            lines.append(InvoiceLine(
                label: "No hours recorded in this period",
                seconds: 0,
                hourlyRateCents: rate,
                amountCents: 0
            ))
        }

        let subtotal = lines.reduce(0) { $0 + $1.amountCents }
        let expensesTotal = expenses.reduce(0) { $0 + $1.amountCents }
        let vat = Int((Double(subtotal) * Double(max(0, profile.vatRatePercent)) / 100).rounded())

        return Computed(
            profile: profile,
            sender: sender,
            period: effectivePeriod,
            lines: lines,
            grossSeconds: max(0, report.total - nonBillableTotal),
            expensesCents: expensesTotal,
            subtotalCents: subtotal,
            vatCents: vat,
            netSeconds: lines.reduce(0) { $0 + max(0, $1.seconds) },
            breakdowns: breakdowns,
            includedSeconds: includedSeconds,
            includedUsedSeconds: includedUsed,
            nonBillableSeconds: nonBillableTotal
        )
    }

    /// Bundle seconds available in an arbitrary period, prorated to the overlap
    /// with each calendar month and cut off before the agreement start day.
    public static func includedBundleSeconds(
        profile: Profile,
        period: DateRange,
        calendar: Calendar = Formatting.calendar
    ) -> TimeInterval {
        guard profile.includedMinutesPerMonth > 0 else { return 0 }
        let agreementStart = profile.agreementStartedAt.map { calendar.startOfDay(for: $0) }
        if let agreementStart, calendar.startOfDay(for: period.start) < agreementStart {
            return 0
        }
        var cursor = calendar.dateInterval(of: .month, for: period.start)?.start ?? period.start
        var total: TimeInterval = 0
        var guardCount = 0
        while cursor < period.end, guardCount < 120 {
            guardCount += 1
            guard let month = calendar.dateInterval(of: .month, for: cursor) else { break }
            let start = max(period.start, max(month.start, agreementStart ?? month.start))
            let end = min(period.end, month.end)
            let monthLength = month.end.timeIntervalSince(month.start)
            if end > start, monthLength > 0 {
                total += TimeInterval(profile.includedMinutesPerMonth * 60)
                    * end.timeIntervalSince(start) / monthLength
            }
            guard month.end > cursor else { break }
            cursor = month.end
        }
        return total
    }

    /// Turns the computed figures into an `Invoice`. A credit flips every amount,
    /// including each line, so the document reads as a reversal.
    private static func assemble(
        _ computed: Computed,
        number: String,
        poNumber: String?,
        issuedAt: Date,
        isCredit: Bool,
        creditFor: String?,
        calendar: Calendar
    ) -> Invoice {
        let sign = isCredit ? -1 : 1
        let lines = isCredit ? computed.lines.map(negated) : computed.lines
        // A credit note has no payment term: there is nothing to pay on it.
        let dueAt = isCredit
            ? issuedAt
            : calendar.date(byAdding: .day, value: max(0, computed.sender.paymentTermDays), to: issuedAt) ?? issuedAt
        return Invoice(
            number: number,
            poNumber: poNumber,
            sender: computed.sender,
            profile: computed.profile,
            periodStart: computed.period.start,
            periodEnd: computed.period.end,
            issuedAt: issuedAt,
            dueAt: dueAt,
            lines: lines,
            netSeconds: TimeInterval(sign) * computed.netSeconds,
            expensesCents: sign * computed.expensesCents,
            subtotalCents: sign * computed.subtotalCents,
            vatRatePercent: computed.profile.vatRatePercent,
            vatCents: sign * computed.vatCents,
            totalCents: sign * (computed.subtotalCents + computed.vatCents),
            currency: computed.profile.currency,
            isCredit: isCredit,
            creditForNumber: creditFor
        )
    }

    /// The mirror of an invoice line: same wording, rates and quantity, every
    /// count and amount negative.
    private static func negated(_ line: InvoiceLine) -> InvoiceLine {
        InvoiceLine(
            label: line.label,
            seconds: -line.seconds,
            hourlyRateCents: line.hourlyRateCents,
            amountCents: -line.amountCents,
            quantity: line.quantity.map { -$0 },
            unit: line.unit,
            unitRateCents: line.unitRateCents
        )
    }

    /// The mirror of a frozen invoice: every figure negative, a new number, its
    /// own issue date and a reference to the original. Reversing the frozen copy
    /// is what makes a credit always match what the customer received.
    private static func mirrored(
        _ original: Invoice,
        number: String,
        issuedAt: Date,
        creditFor: String,
        calendar: Calendar
    ) -> Invoice {
        Invoice(
            number: number,
            poNumber: original.poNumber,
            sender: original.sender,
            profile: original.profile,
            periodStart: original.periodStart,
            periodEnd: original.periodEnd,
            issuedAt: issuedAt,
            dueAt: issuedAt,
            lines: original.lines.map(negated),
            netSeconds: -original.netSeconds,
            expensesCents: -original.expensesCents,
            subtotalCents: -original.subtotalCents,
            vatRatePercent: original.vatRatePercent,
            vatCents: -original.vatCents,
            totalCents: -original.totalCents,
            currency: original.currency,
            isCredit: true,
            creditForNumber: creditFor
        )
    }
}

/// The email that carries the invoice PDF.
public enum InvoiceEmail {
    public static func subject(for invoice: Invoice) -> String {
        let kind = invoice.isCredit ? "Credit note" : "Invoice"
        let sender = invoice.sender.senderName.trimmingCharacters(in: .whitespaces)
        return sender.isEmpty ? "\(kind) \(invoice.number)" : "\(kind) \(invoice.number) - \(sender)"
    }

    public static func body(for invoice: Invoice) -> String {
        var opening = "Here is \(invoice.isCredit ? "credit note" : "invoice") \(invoice.number) "
            + "for \(Invoicing.periodText(start: invoice.periodStart, end: invoice.periodEnd))."
        if invoice.isCredit, let original = invoice.creditForNumber {
            opening += " It reverses invoice \(original)."
        }
        var lines = [
            "Dear \(invoice.profile.name),",
            "",
            opening,
        ]
        if let po = invoice.poNumber, !po.isEmpty {
            lines.append("Purchase order: \(po)")
        }
        lines.append("")
        lines.append("Total: \(Formatting.money(cents: invoice.totalCents, currency: invoice.currency))")
        lines.append("")
        lines.append("Kind regards,")
        let sender = invoice.sender.senderName.trimmingCharacters(in: .whitespaces)
        if !sender.isEmpty { lines.append(sender) }
        if !invoice.sender.senderEmail.isEmpty { lines.append(invoice.sender.senderEmail) }
        return lines.joined(separator: "\r\n")
    }

    /// The message as the app sends it: the rendered PDF, optionally the
    /// UBL/Peppol XML and the hour sheet.
    public static func message(
        for invoice: Invoice, to recipient: String, pdf: Data, csv: Data? = nil, includeUBL: Bool = true
    ) -> EmailMessage {
        let base = "\(invoice.isCredit ? "credit" : "invoice")-\(invoice.number)"
        var attachments = [
            EmailAttachment(name: "\(base).pdf", mimeType: "application/pdf", data: pdf)
        ]
        if includeUBL {
            attachments.append(EmailAttachment(
                name: "\(base).xml", mimeType: "application/xml", data: UBLExport.data(for: invoice)
            ))
        }
        if let csv {
            let client = invoice.profile.name
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let tag = Invoicing.periodTag(start: invoice.periodStart, end: invoice.periodEnd)
            attachments.append(EmailAttachment(
                name: "hours-\(client)-\(tag).csv", mimeType: "text/csv; charset=utf-8", data: csv
            ))
        }
        // The global CC list plus this client's own, without duplicates.
        var cc: [String] = []
        for address in invoice.sender.ccRecipients + InvoiceSettings.parseAddresses(invoice.profile.billingCc ?? "")
        where !cc.contains(where: { $0.caseInsensitiveCompare(address) == .orderedSame }) {
            cc.append(address)
        }
        return EmailMessage(
            from: invoice.sender.smtpFromEmail.isEmpty ? invoice.sender.senderEmail : invoice.sender.smtpFromEmail,
            to: [recipient],
            cc: cc,
            subject: subject(for: invoice),
            body: body(for: invoice),
            attachments: attachments
        )
    }
}

// MARK: - Store: invoice settings and numbering

extension Store {
    /// Folder beside the database, used for the stored logo. Tests get their own
    /// temporary folder through the same `TICKOALA_DB` override as the database.
    public static func supportDirectory() throws -> URL {
        URL(fileURLWithPath: try defaultDatabasePath()).deletingLastPathComponent()
    }

    public func invoiceSettings() throws -> InvoiceSettings {
        guard let row = try database.query(
            "SELECT value FROM settings WHERE key = ?;", [.text("invoice-settings")]
        ).first,
        let raw = row.string("value"),
        let data = raw.data(using: .utf8),
        let decoded = try? JSONDecoder().decode(InvoiceSettings.self, from: data)
        else {
            return .default
        }
        return decoded
    }

    /// Writes the settings. The invoice counter only ever moves forward: a number
    /// that was handed out is never handed out again, not even after its invoice
    /// was deleted or after a settings window writes back an older figure. That is
    /// what keeps a deleted number from reappearing as a duplicate.
    public func updateInvoiceSettings(_ settings: InvoiceSettings) throws {
        var settings = settings
        settings.nextInvoiceNumber = max(settings.nextInvoiceNumber, try invoiceSettings().nextInvoiceNumber)
        let data = try JSONEncoder().encode(settings)
        let json = String(data: data, encoding: .utf8) ?? "{}"
        try database.run(
            "INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
            [.text("invoice-settings"), .text(json)]
        )
    }

    /// Allocates the number for this client and period on the first call and
    /// reuses it on every later call. The number, the row and the frozen document
    /// are written in one transaction. With `creditFor` set, a credit note is
    /// stored instead: it gets its own number and only one credit per original
    /// invoice is allowed.
    @discardableResult
    public func storeInvoice(
        profileId: Int64,
        periodStart: Date,
        periodEnd: Date,
        poNumber: String?,
        issuedAt: Date,
        totalCents: Int,
        currency: Currency,
        creditFor: String? = nil,
        build: (String) -> IssuedInvoiceContent
    ) throws -> IssuedInvoiceContent {
        let start = Int64(periodStart.timeIntervalSince1970)
        return try database.transaction {
            // A credit never reuses the original's number; only a regular invoice
            // reopens the one it already had for this period.
            let end = Int64(periodEnd.timeIntervalSince1970)
            if creditFor == nil, let row = try database.query(
                "SELECT * FROM invoices WHERE profile_id = ? AND period_start = ? AND period_end = ? AND is_credit = 0;",
                [.int(profileId), .int(start), .int(end)]
            ).first, let number = row.string("number") {
                if let stored = try issuedDocument(number: number) {
                    // The document is frozen. Only the PO may still be filled in
                    // or corrected before sending; amounts, dates and parties stay.
                    let effectivePO = poNumber ?? stored.invoice.poNumber
                    if effectivePO != stored.invoice.poNumber {
                        var updated = stored
                        updated.invoice.poNumber = effectivePO
                        try database.run(
                            "UPDATE invoices SET po_number = ?, content = ? WHERE id = ?;",
                            [
                                effectivePO.map { SQLValue.text($0) } ?? .null,
                                encode(updated).map { SQLValue.text($0) } ?? .null,
                                row.int("id").map { SQLValue.int($0) } ?? .null,
                            ]
                        )
                        return updated
                    }
                    return stored
                }
                // An invoice from an older build kept only its number and total.
                // Leave that history alone; return a reconstruction so the caller
                // can still show the document. Only the PO may be filled in.
                if let poNumber, poNumber != row.string("po_number") {
                    try database.run(
                        "UPDATE invoices SET po_number = ? WHERE id = ?;",
                        [.text(poNumber), row.int("id").map { SQLValue.int($0) } ?? .null]
                    )
                }
                return build(number)
            }
            if let creditFor, let existing = try creditNumber(creditFor: creditFor) {
                throw TrackerError.invalidRange("invoice \(creditFor) already has credit note \(existing)")
            }

            // The year in the prefix follows the system clock, not the invoice's
            // issue date, so rebuilding an old invoice never rewinds the year.
            var settings = try invoiceSettings()
            var number = settings.nextNumberText()
            while try invoiceNumberExists(number) {
                settings.nextInvoiceNumber += 1
                number = settings.nextNumberText()
            }
            settings.nextInvoiceNumber += 1
            try updateInvoiceSettings(settings)

            let content = build(number)
            let term = creditFor == nil ? max(0, settings.paymentTermDays) : 0
            let dueAt = Formatting.calendar.date(byAdding: .day, value: term, to: issuedAt) ?? issuedAt
            try database.run(
                """
                INSERT INTO invoices (profile_id, period_start, period_end, number, po_number, issued_at, due_at, total_cents, currency, is_credit, credit_for, content)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                """,
                [
                    .int(profileId),
                    .int(start),
                    .int(Int64(periodEnd.timeIntervalSince1970)),
                    .text(number),
                    poNumber.map { SQLValue.text($0) } ?? .null,
                    .int(Int64(issuedAt.timeIntervalSince1970)),
                    .int(Int64(dueAt.timeIntervalSince1970)),
                    .int(Int64(totalCents)),
                    .text(currency.rawValue),
                    .int(creditFor == nil ? 0 : 1),
                    creditFor.map { SQLValue.text($0) } ?? .null,
                    encode(content).map { SQLValue.text($0) } ?? .null,
                ]
            )
            return content
        }
    }

    private func encode(_ content: IssuedInvoiceContent) -> String? {
        (try? JSONEncoder().encode(content)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Fills in or corrects the purchase-order reference on an issued document.
    /// The row and the frozen copy move together; no amount changes.
    @discardableResult
    public func updateInvoicePO(number: String, poNumber: String?) throws -> IssuedInvoiceContent? {
        guard var stored = try issuedDocument(number: number) else { return nil }
        stored.invoice.poNumber = poNumber
        try database.run(
            "UPDATE invoices SET po_number = ?, content = ? WHERE number = ?;",
            [
                poNumber.map { SQLValue.text($0) } ?? .null,
                encode(stored).map { SQLValue.text($0) } ?? .null,
                .text(number),
            ]
        )
        return stored
    }

    /// The frozen document stored under this number, when this build issued it.
    /// `nil` for invoices issued by an older build.
    public func issuedDocument(number: String) throws -> IssuedInvoiceContent? {
        guard let raw = try database.query(
            "SELECT content FROM invoices WHERE number = ?;", [.text(number)]
        ).first?.string("content"),
        let data = raw.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(IssuedInvoiceContent.self, from: data)
    }

    /// A stored invoice as the history list shows it, with the client's name.
    public struct IssuedInvoice: Equatable, Sendable, Identifiable {
        public var id: String { number }
        public var number: String
        public var profileId: Int64
        public var profileName: String
        public var periodStart: Date
        public var periodEnd: Date
        public var issuedAt: Date
        public var totalCents: Int
        public var currency: Currency
        public var poNumber: String?
        /// True when this row is a credit note rather than an invoice.
        public var isCredit: Bool = false
        /// For a credit note: the number of the invoice it reverses.
        public var creditForNumber: String? = nil
        /// The day the invoice has to be paid. `nil` on a credit note, and on
        /// rows issued before the column existed until they are read back.
        public var dueAt: Date?
        /// When the customer paid. `nil` while the invoice is still open.
        public var paidAt: Date?
        /// True when the document itself was frozen at issue. A row without it
        /// comes from an older build and can only be reconstructed.
        public var hasSnapshot: Bool = false
        /// The last successful send, and the last error when it failed. Kept as
        /// two separate facts, so a failed retry does not erase the fact that an
        /// earlier copy did reach the customer.
        public var sentAt: Date?
        public var sendError: String?

        /// Has this invoice been paid? Credits are never "paid".
        public var isPaid: Bool { !isCredit && paidAt != nil }

        /// Is the invoice unpaid and past its due date? Compares whole days, so
        /// the due day itself is not counted as late.
        public func isOverdue(now: Date = Date()) -> Bool {
            guard !isCredit, paidAt == nil, let dueAt else { return false }
            return Formatting.calendar.startOfDay(for: now) > Formatting.calendar.startOfDay(for: dueAt)
        }

        /// How many days past due the invoice is; zero when it is not overdue.
        public func daysLate(now: Date = Date()) -> Int {
            guard isOverdue(now: now), let dueAt else { return 0 }
            let calendar = Formatting.calendar
            let from = calendar.startOfDay(for: dueAt)
            let to = calendar.startOfDay(for: now)
            return calendar.dateComponents([.day], from: from, to: to).day ?? 0
        }
    }

    /// Every invoice and credit ever issued, newest month first: when you
    /// invoiced and whom, and whether it has been paid.
    public func issuedInvoices() throws -> [IssuedInvoice] {
        let term = max(0, (try? invoiceSettings().paymentTermDays) ?? 30)
        return try database.query(
            """
            SELECT i.number, i.profile_id, p.name AS profile_name, i.period_start,
                   i.period_end, i.issued_at, i.due_at, i.paid_at, i.total_cents,
                   i.currency, i.po_number, i.is_credit, i.credit_for,
                   (i.content IS NOT NULL) AS has_snapshot, i.sent_at, i.send_error
            FROM invoices i JOIN profiles p ON p.id = i.profile_id
            ORDER BY i.period_start DESC, i.issued_at DESC, p.name COLLATE NOCASE ASC;
            """
        ).compactMap { row in
            issuedInvoice(from: row).map { withDueDate($0, term: term) }
        }
    }

    /// One stored invoice or credit by its number, for rebuilding a document or
    /// checking whether a credit already exists.
    public func issuedInvoice(number: String) throws -> IssuedInvoice? {
        let term = max(0, (try? invoiceSettings().paymentTermDays) ?? 30)
        return try database.query(
            """
            SELECT i.number, i.profile_id, p.name AS profile_name, i.period_start,
                   i.period_end, i.issued_at, i.due_at, i.paid_at, i.total_cents,
                   i.currency, i.po_number, i.is_credit, i.credit_for,
                   (i.content IS NOT NULL) AS has_snapshot, i.sent_at, i.send_error
            FROM invoices i JOIN profiles p ON p.id = i.profile_id
            WHERE i.number = ?;
            """,
            [.text(number)]
        ).first.flatMap(issuedInvoice(from:)).map { withDueDate($0, term: term) }
    }

    /// Rows issued before the due-date column existed get it computed from the
    /// current payment term, so an old invoice can still be shown as overdue.
    private func withDueDate(_ item: IssuedInvoice, term: Int) -> IssuedInvoice {
        guard item.dueAt == nil, !item.isCredit else { return item }
        var copy = item
        copy.dueAt = Formatting.calendar.date(byAdding: .day, value: term, to: item.issuedAt)
        return copy
    }

    private func issuedInvoice(from row: Row) -> IssuedInvoice? {
        guard let number = row.string("number"),
              let profileId = row.int("profile_id"),
              let periodStart = row.date("period_start"),
              let issuedAt = row.date("issued_at") else { return nil }
        return IssuedInvoice(
            number: number,
            profileId: profileId,
            profileName: row.string("profile_name") ?? "",
            periodStart: periodStart,
            periodEnd: row.date("period_end") ?? periodStart,
            issuedAt: issuedAt,
            totalCents: row.int("total_cents").map(Int.init) ?? 0,
            currency: row.string("currency").flatMap(Currency.init(rawValue:)) ?? .eur,
            poNumber: row.string("po_number"),
            isCredit: row.bool("is_credit"),
            creditForNumber: row.string("credit_for"),
            dueAt: row.date("due_at"),
            paidAt: row.date("paid_at"),
            hasSnapshot: row.bool("has_snapshot"),
            sentAt: row.date("sent_at"),
            sendError: row.string("send_error")
        )
    }

    /// Records that an invoice was paid (`paidAt` set) or reopens it (`nil`).
    /// Credits are never marked paid.
    public func setInvoicePaid(number: String, paidAt: Date?) throws {
        let existing = try issuedInvoice(number: number)
        guard existing != nil else { throw TrackerError.invalidRange("unknown invoice: \(number)") }
        guard existing?.isCredit != true else {
            throw TrackerError.invalidRange("a credit note has nothing to pay")
        }
        try database.run(
            "UPDATE invoices SET paid_at = ? WHERE number = ?;",
            [paidAt.map { SQLValue.int(Int64($0.timeIntervalSince1970)) } ?? .null, .text(number)]
        )
    }

    /// Removes an issued invoice from the history. The recorded hours stay; only
    /// the stored number and its allocation go away.
    public func deleteInvoice(number: String) throws {
        try database.run("DELETE FROM invoices WHERE number = ?;", [.text(number)])
    }

    /// The number already handed out for this client and exact period, if any.
    /// Matches both ends, so a week and two weeks starting on the same day cannot
    /// silently share one document. A credit note does not count.
    public func issuedInvoiceNumber(profileId: Int64, periodStart: Date, periodEnd: Date) throws -> String? {
        try database.query(
            """
            SELECT number FROM invoices
            WHERE profile_id = ? AND period_start = ? AND period_end = ? AND is_credit = 0;
            """,
            [
                .int(profileId),
                .int(Int64(periodStart.timeIntervalSince1970)),
                .int(Int64(periodEnd.timeIntervalSince1970)),
            ]
        ).first?.string("number")
    }

    /// The number already handed out for a client whose start day matches. Kept
    /// for callers that only know the start, but issue checks use the exact period.
    public func issuedInvoiceNumber(profileId: Int64, periodStart: Date) throws -> String? {
        try database.query(
            "SELECT number FROM invoices WHERE profile_id = ? AND period_start = ? AND is_credit = 0;",
            [.int(profileId), .int(Int64(periodStart.timeIntervalSince1970))]
        ).first?.string("number")
    }

    /// An issued invoice of this client whose period overlaps [start, end), if
    /// any. Used to stop double invoicing before a document is written.
    public func overlappingIssuedInvoice(
        profileId: Int64, periodStart: Date, periodEnd: Date
    ) throws -> IssuedInvoice? {
        let start = Int64(periodStart.timeIntervalSince1970)
        let end = Int64(periodEnd.timeIntervalSince1970)
        return try database.query(
            """
            SELECT i.number, i.profile_id, p.name AS profile_name, i.period_start,
                   i.period_end, i.issued_at, i.due_at, i.paid_at, i.total_cents,
                   i.currency, i.po_number, i.is_credit, i.credit_for,
                   (i.content IS NOT NULL) AS has_snapshot, i.sent_at, i.send_error
            FROM invoices i JOIN profiles p ON p.id = i.profile_id
            WHERE i.profile_id = ? AND i.is_credit = 0
              AND i.period_start < ? AND i.period_end > ?
            ORDER BY i.period_start LIMIT 1;
            """,
            [.int(profileId), .int(end), .int(start)]
        ).first.flatMap(issuedInvoice(from:))
    }

    /// Refuses a new invoice when another one already covers part of the same
    /// days, and explains which document and days are in the way.
    public func ensureNoOverlappingInvoice(
        profileId: Int64, periodStart: Date, periodEnd: Date
    ) throws {
        guard let existing = try overlappingIssuedInvoice(
            profileId: profileId, periodStart: periodStart, periodEnd: periodEnd
        ) else { return }
        let last = Formatting.calendar.date(byAdding: .day, value: -1, to: existing.periodEnd) ?? existing.periodEnd
        let range = "\(Formatting.day(existing.periodStart)) – \(Formatting.day(last))"
        throw TrackerError.invalidRange(
            "this period overlaps invoice \(existing.number) (\(range))"
        )
    }

    /// The number of the credit note already made for an invoice, if any. Only
    /// one credit per original invoice is allowed.
    public func creditNumber(creditFor: String) throws -> String? {
        try database.query(
            "SELECT number FROM invoices WHERE credit_for = ? LIMIT 1;", [.text(creditFor)]
        ).first?.string("number")
    }

    /// Is this invoice number already handed out? Used to skip duplicates after
    /// a manual edit of the counter.
    public func invoiceNumberExists(_ number: String) throws -> Bool {
        try database.query("SELECT 1 FROM invoices WHERE number = ? LIMIT 1;", [.text(number)]).first != nil
    }

    /// Records the outcome of a send attempt. On success the time is stored and
    /// the old error cleared; on failure the error is stored and the last
    /// successful send stays visible.
    public func recordInvoiceSend(number: String, at date: Date = Date(), error: String? = nil) throws {
        if let error {
            try database.run(
                "UPDATE invoices SET send_error = ? WHERE number = ?;",
                [.text(error), .text(number)]
            )
        } else {
            try database.run(
                "UPDATE invoices SET sent_at = ?, send_error = NULL WHERE number = ?;",
                [.int(Int64(date.timeIntervalSince1970)), .text(number)]
            )
        }
    }

    /// Does this customer have any issued document? Such a customer may be
    /// archived, but not deleted without losing the invoice history.
    public func hasIssuedDocuments(profileId: Int64) throws -> Bool {
        try database.query(
            "SELECT 1 FROM invoices WHERE profile_id = ? LIMIT 1;", [.int(profileId)]
        ).first != nil
    }
}