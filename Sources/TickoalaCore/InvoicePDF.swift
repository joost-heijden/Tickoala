import AppKit
import Foundation
import PDFKit

/// Renders an invoice to a single A4 PDF page, optionally followed by the
/// recorded hours as extra pages.
///
/// The invoice itself is deliberately one page: a month of one client is a
/// handful of project lines. ponytail: content taller than A4 is clipped, add
/// pagination when a real invoice ever needs more than ~20 lines. The hour
/// sheet does paginate, since a month can easily run to several pages.
public enum InvoicePDF {
    static let pageSize = NSSize(width: 595.276, height: 841.89) // A4 at 72 dpi

    /// Renders the invoice with the sender's stored logo, if there is one.
    public static func data(for invoice: Invoice) -> Data {
        data(for: invoice, logo: logoImage(invoice.sender), hours: nil)
    }

    /// Renders the invoice followed by the hour sheet as extra A4 pages.
    public static func data(for invoice: Invoice, hours: InvoiceHours?) -> Data {
        data(for: invoice, logo: logoImage(invoice.sender), hours: hours)
    }

    public static func data(for invoice: Invoice, logo: NSImage?) -> Data {
        data(for: invoice, logo: logo, hours: nil)
    }

    static func data(for invoice: Invoice, logo: NSImage?, hours: InvoiceHours?) -> Data {
        let view = InvoicePageView(invoice: invoice, logo: logo)
        view.frame = NSRect(origin: .zero, size: pageSize)
        let invoiceData = view.dataWithPDF(inside: view.bounds)
        guard let hours, !hours.isEmpty, let document = PDFDocument(data: invoiceData) else {
            return invoiceData
        }
        let pages = InvoiceHoursLayout.pages(for: hours.lines)
        for (index, lines) in pages.enumerated() {
            let page = InvoiceHoursPageView(
                invoice: invoice,
                lines: lines,
                pageNumber: index + 1,
                pageCount: pages.count,
                totalSeconds: hours.totalSeconds
            )
            page.frame = NSRect(origin: .zero, size: pageSize)
            guard let pageDocument = PDFDocument(data: page.dataWithPDF(inside: page.bounds)),
                  let pdfPage = pageDocument.page(at: 0) else { continue }
            document.insert(pdfPage, at: document.pageCount)
        }
        return document.dataRepresentation() ?? invoiceData
    }

    /// Loads the logo from Tickoala's support folder. `nil` when none is set or
    /// the file has since disappeared.
    public static func logoImage(_ settings: InvoiceSettings) -> NSImage? {
        guard let name = settings.logoFileName, !name.isEmpty,
              let directory = try? Store.supportDirectory() else { return nil }
        return NSImage(contentsOf: directory.appendingPathComponent(name))
    }
}

/// The recorded hours behind an invoice: every block, with the automatic break
/// deduction as its own line at the end of the day.
public struct InvoiceHours: Equatable, Sendable, Codable {
    public struct Line: Equatable, Sendable, Codable {
        public var day: Date
        public var start: Date?
        public var end: Date?
        public var label: String
        /// Negative on a break deduction.
        public var seconds: TimeInterval
        public var note: String?
        public var isBreakDeduction: Bool

        public init(
            day: Date,
            start: Date? = nil,
            end: Date? = nil,
            label: String,
            seconds: TimeInterval,
            note: String? = nil,
            isBreakDeduction: Bool = false
        ) {
            self.day = day
            self.start = start
            self.end = end
            self.label = label
            self.seconds = seconds
            self.note = note
            self.isBreakDeduction = isBreakDeduction
        }
    }

    public var lines: [Line]

    public init(lines: [Line]) {
        self.lines = lines
    }

    public var isEmpty: Bool { lines.isEmpty }

    /// The sum of the lines; break deductions are already negative.
    public var totalSeconds: TimeInterval { lines.reduce(0) { $0 + $1.seconds } }

    /// Builds the sheet for one client and period. A running or open block is
    /// measured up to `now`; the break deduction follows `Reporting`, so it
    /// matches the invoice exactly.
    public static func build(
        store: Store,
        profileId: Int64,
        from: Date,
        to: Date,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> InvoiceHours {
        var projectCache: [Int64: Project] = [:]
        var lines: [Line] = []
        let profile = try store.profile(id: profileId)
        var workTotalByDay: [Date: TimeInterval] = [:]
        var billableWorkByDay: [Date: TimeInterval] = [:]
        for entry in try store.entries(from: from, to: to, profileId: profileId) {
            let day = calendar.startOfDay(for: entry.startedAt)
            let duration = entry.duration(now: now)
            guard entry.kind != .pause else { continue }
            if entry.kind == .work {
                workTotalByDay[day, default: 0] += duration
                if entry.billable { billableWorkByDay[day, default: 0] += duration }
            }
            guard entry.billable, profile?.isBillable(kind: entry.kind) != false else { continue }
            let label: String
            switch entry.kind {
            case .work:
                if let projectId = entry.projectId {
                    if let cached = projectCache[projectId] {
                        label = cached.label
                    } else if let project = try store.project(id: projectId) {
                        projectCache[projectId] = project
                        label = project.label
                    } else {
                        label = "(no project)"
                    }
                } else {
                    label = "(no project)"
                }
            case .travel:
                label = "Travel time"
            case .commute:
                label = "Commute"
            case .pause:
                continue
            }
            lines.append(Line(
                day: day,
                start: entry.startedAt,
                end: entry.endedAt,
                label: label,
                seconds: duration,
                note: entry.note
            ))
        }
        let deductions = try Reporting.breakDeductions(
            store: store, from: from, to: to, profileId: profileId, now: now, calendar: calendar
        )
        for (key, seconds) in deductions {
            let dayTotal = workTotalByDay[key.day] ?? 0
            guard dayTotal > 0 else { continue }
            let billable = billableWorkByDay[key.day] ?? 0
            let share = min(billable, seconds * billable / dayTotal)
            guard share > 0.5 else { continue }
            lines.append(Line(
                day: key.day,
                label: "Break deduction",
                seconds: -share,
                isBreakDeduction: true
            ))
        }
        lines.sort {
            if $0.day != $1.day { return $0.day < $1.day }
            if $0.isBreakDeduction != $1.isBreakDeduction { return !$0.isBreakDeduction }
            return ($0.start ?? $0.day) < ($1.start ?? $1.day)
        }
        return InvoiceHours(lines: lines)
    }
}

/// The column positions and pagination for the hour sheet pages.
private enum InvoiceHoursLayout {
    static let margin: CGFloat = 50
    static let rowGap: CGFloat = 7
    static let tableHeaderY: CGFloat = 116
    static let rowsTop: CGFloat = 142
    static let bottomReserve: CGFloat = 58
    static let totalReserve: CGFloat = 34

    static let dateX: CGFloat = 50
    static let dateWidth: CGFloat = 62
    static let labelX: CGFloat = 116
    static let labelWidth: CGFloat = 120
    static let timeX: CGFloat = 240
    static let timeWidth: CGFloat = 95
    static let noteX: CGFloat = 339
    static let noteWidth: CGFloat = 143
    static let hoursX: CGFloat = 486
    static let hoursWidth: CGFloat = 59

    static let bodyFont = NSFont.systemFont(ofSize: 8.5)
    static let dateFont = NSFont.systemFont(ofSize: 8.5)

    static func timeText(_ line: InvoiceHours.Line) -> String {
        guard let start = line.start else { return "" }
        return "\(Formatting.clock(start)) – \(line.end.map(Formatting.clock) ?? "…")"
    }

    static func hoursText(_ line: InvoiceHours.Line) -> String {
        line.seconds < 0 ? "-" + Formatting.decimalHours(-line.seconds) : Formatting.decimalHours(line.seconds)
    }

    static func measured(_ text: String, width: CGFloat, font: NSFont) -> CGFloat {
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let bounds = attributed.boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        return ceil(max(bounds.height, font.ascender - font.descender + font.leading))
    }

    static func rowHeight(for line: InvoiceHours.Line) -> CGFloat {
        let height = max(
            max(
                measured(Formatting.day(line.day), width: dateWidth, font: dateFont),
                measured(line.label, width: labelWidth, font: bodyFont)
            ),
            max(
                measured(timeText(line), width: timeWidth, font: bodyFont),
                max(
                    measured(line.note ?? "", width: noteWidth, font: bodyFont),
                    measured(hoursText(line), width: hoursWidth, font: bodyFont)
                )
            )
        )
        return max(height, 10) + rowGap
    }

    /// Splits the lines into A4 pages, leaving room for the total on the last
    /// one. A day stays together where it can, so a break deduction never lands
    /// alone on the next page; a day taller than a page is split row by row.
    static func pages(for lines: [InvoiceHours.Line]) -> [[InvoiceHours.Line]] {
        let limit = InvoicePDF.pageSize.height - bottomReserve - rowsTop - totalReserve
        var pages: [[InvoiceHours.Line]] = []
        var current: [InvoiceHours.Line] = []
        var used: CGFloat = 0

        func flush() {
            guard !current.isEmpty else { return }
            pages.append(current)
            current = []
            used = 0
        }

        var start = lines.startIndex
        while start < lines.endIndex {
            let day = lines[start].day
            var end = start
            while end < lines.endIndex, lines[end].day == day { end += 1 }
            let group = lines[start..<end]
            let groupHeight = group.reduce(0) { $0 + rowHeight(for: $1) }
            if !current.isEmpty, used + groupHeight > limit { flush() }
            if groupHeight > limit {
                for line in group {
                    let height = rowHeight(for: line)
                    if !current.isEmpty, used + height > limit { flush() }
                    current.append(line)
                    used += height
                }
            } else {
                current.append(contentsOf: group)
                used += groupHeight
            }
            start = end
        }
        flush()
        return pages
    }
}

/// One page of the hour sheet: the same frame and palette as the invoice, with
/// the date only on the first row of each day.
private final class InvoiceHoursPageView: NSView {
    private let invoice: Invoice
    private let lines: [InvoiceHours.Line]
    private let pageNumber: Int
    private let pageCount: Int
    private let totalSeconds: TimeInterval
    private let palette: InvoicePalette

    init(invoice: Invoice, lines: [InvoiceHours.Line], pageNumber: Int, pageCount: Int, totalSeconds: TimeInterval) {
        self.invoice = invoice
        self.lines = lines
        self.pageNumber = pageNumber
        self.pageCount = pageCount
        self.totalSeconds = totalSeconds
        self.palette = InvoicePalette(accentHex: invoice.sender.accentColorHex)
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()

        palette.accent.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 4).fill()

        drawHeader()
        drawTableHeader()

        var y = InvoiceHoursLayout.rowsTop
        var previousDay: Date?
        for line in lines {
            let showDay = previousDay != line.day
            y += drawRow(line, showDay: showDay, at: y)
            previousDay = line.day
        }
        if pageNumber == pageCount {
            drawTotal(at: y + 2)
        }
    }

    private func drawHeader() {
        let rightX = bounds.width - InvoiceHoursLayout.margin
        _ = draw(
            "HOURS WORKED", x: InvoiceHoursLayout.margin, y: 56, width: 280,
            font: .boldSystemFont(ofSize: 20), color: palette.accent, kern: 2
        )
        _ = draw(
            invoice.profile.name, x: InvoiceHoursLayout.margin, y: 84, width: 280,
            font: .boldSystemFont(ofSize: 9.5), color: InvoicePalette.ink
        )
        _ = draw(
            "Invoice \(invoice.number)", x: rightX - 230, y: 58, width: 230,
            font: .systemFont(ofSize: 9), color: InvoicePalette.muted, alignment: .right
        )
        _ = draw(
            Invoicing.periodText(start: invoice.periodStart, end: invoice.periodEnd),
            x: rightX - 230, y: 72, width: 230,
            font: .systemFont(ofSize: 9), color: InvoicePalette.ink, alignment: .right
        )
        _ = draw(
            "Page \(pageNumber) of \(pageCount)", x: rightX - 230, y: 86, width: 230,
            font: .systemFont(ofSize: 8), color: InvoicePalette.muted, alignment: .right
        )
        rule(
            from: NSPoint(x: InvoiceHoursLayout.margin, y: 102),
            to: NSPoint(x: rightX, y: 102), color: palette.accent, width: 2
        )
    }

    private func drawTableHeader() {
        let font = NSFont.boldSystemFont(ofSize: 8.5)
        InvoicePalette.panel.setFill()
        NSRect(
            x: InvoiceHoursLayout.margin, y: InvoiceHoursLayout.tableHeaderY - 5,
            width: bounds.width - 2 * InvoiceHoursLayout.margin, height: 19
        ).fill()
        _ = draw("Date", x: InvoiceHoursLayout.dateX, y: InvoiceHoursLayout.tableHeaderY,
                 width: InvoiceHoursLayout.dateWidth, font: font, color: palette.accent)
        _ = draw("Description", x: InvoiceHoursLayout.labelX, y: InvoiceHoursLayout.tableHeaderY,
                 width: InvoiceHoursLayout.labelWidth, font: font, color: palette.accent)
        _ = draw("Time", x: InvoiceHoursLayout.timeX, y: InvoiceHoursLayout.tableHeaderY,
                 width: InvoiceHoursLayout.timeWidth, font: font, color: palette.accent)
        _ = draw("Note", x: InvoiceHoursLayout.noteX, y: InvoiceHoursLayout.tableHeaderY,
                 width: InvoiceHoursLayout.noteWidth, font: font, color: palette.accent)
        _ = draw("Hours", x: InvoiceHoursLayout.hoursX, y: InvoiceHoursLayout.tableHeaderY,
                 width: InvoiceHoursLayout.hoursWidth, font: font, color: palette.accent, alignment: .right)
    }

    @discardableResult
    private func drawRow(_ line: InvoiceHours.Line, showDay: Bool, at y: CGFloat) -> CGFloat {
        let color = line.isBreakDeduction ? InvoicePalette.muted : InvoicePalette.ink
        var height: CGFloat = 0
        if showDay {
            height = max(height, draw(
                Formatting.day(line.day), x: InvoiceHoursLayout.dateX, y: y,
                width: InvoiceHoursLayout.dateWidth, font: InvoiceHoursLayout.dateFont,
                color: InvoicePalette.muted
            ))
        }
        height = max(height, draw(
            line.label, x: InvoiceHoursLayout.labelX, y: y,
            width: InvoiceHoursLayout.labelWidth,
            font: .systemFont(ofSize: 8.5, weight: line.isBreakDeduction ? .regular : .medium),
            color: color
        ))
        height = max(height, draw(
            InvoiceHoursLayout.timeText(line), x: InvoiceHoursLayout.timeX, y: y,
            width: InvoiceHoursLayout.timeWidth, font: InvoiceHoursLayout.bodyFont,
            color: InvoicePalette.muted
        ))
        height = max(height, draw(
            line.note ?? "", x: InvoiceHoursLayout.noteX, y: y,
            width: InvoiceHoursLayout.noteWidth, font: InvoiceHoursLayout.bodyFont,
            color: InvoicePalette.muted
        ))
        height = max(height, draw(
            InvoiceHoursLayout.hoursText(line), x: InvoiceHoursLayout.hoursX, y: y,
            width: InvoiceHoursLayout.hoursWidth, font: InvoiceHoursLayout.bodyFont,
            color: color, alignment: .right
        ))
        return max(height, 10) + InvoiceHoursLayout.rowGap
    }

    private func drawTotal(at top: CGFloat) {
        let rightX = bounds.width - InvoiceHoursLayout.margin
        rule(
            from: NSPoint(x: InvoiceHoursLayout.margin, y: top),
            to: NSPoint(x: rightX, y: top), color: InvoicePalette.hairline, width: 1
        )
        _ = draw(
            "Total hours", x: InvoiceHoursLayout.noteX, y: top + 8,
            width: InvoiceHoursLayout.hoursX - InvoiceHoursLayout.noteX,
            font: .boldSystemFont(ofSize: 9), color: InvoicePalette.ink, alignment: .right
        )
        _ = draw(
            Formatting.decimalHours(totalSeconds), x: InvoiceHoursLayout.hoursX, y: top + 8,
            width: InvoiceHoursLayout.hoursWidth, font: .boldSystemFont(ofSize: 9),
            color: palette.accent, alignment: .right
        )
    }

    @discardableResult
    private func draw(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        font: NSFont,
        color: NSColor = InvoicePalette.ink,
        alignment: NSTextAlignment = .left,
        kern: CGFloat = 0
    ) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        if kern != 0 { attributes[.kern] = kern }
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let height = InvoiceHoursLayout.measured(text, width: width, font: font)
        attributed.draw(
            with: NSRect(x: x, y: y, width: width, height: height),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        return height
    }

    private func rule(from start: NSPoint, to end: NSPoint, color: NSColor, width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        color.setStroke()
        path.lineWidth = width
        path.stroke()
    }
}


/// Reads and writes the stored accent as `#RRGGBB`. `nil` for an empty or
/// unreadable string, so the caller falls back to the greyscale default. Shared
/// with the settings UI, which is why it is public.
public enum InvoiceAccent {
    public static func color(hex: String?) -> NSColor? {
        let text = (hex ?? "").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard text.count == 6, let value = Int(text, radix: 16) else { return nil }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    public static func hex(from color: NSColor) -> String {
        let srgb = color.usingColorSpace(.sRGB) ?? color
        func channel(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(srgb.redComponent), channel(srgb.greenComponent), channel(srgb.blueComponent))
    }
}

/// The invoice palette. Body text, panels and hairlines are neutral greys;
/// `accent` colours the title, the header rule, the table header and the total
/// line. With no accent configured it falls back to near-black — the plain
/// greyscale look.
private struct InvoicePalette {
    let accent: NSColor
    static let ink = NSColor(white: 0.13, alpha: 1)
    static let muted = NSColor(white: 0.42, alpha: 1)
    static let panel = NSColor(white: 0.945, alpha: 1)
    static let hairline = NSColor(white: 0.84, alpha: 1)

    init(accentHex: String?) {
        accent = InvoiceAccent.color(hex: accentHex) ?? InvoicePalette.ink
    }
}

private final class InvoicePageView: NSView {
    private let invoice: Invoice
    private let logo: NSImage?
    private let palette: InvoicePalette

    private let margin: CGFloat = 50

    init(invoice: Invoice, logo: NSImage?) {
        self.invoice = invoice
        self.logo = logo
        self.palette = InvoicePalette(accentHex: invoice.sender.accentColorHex)
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Top-left origin, so layout reads top to bottom.
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()

        // A single accent rule along the top edge, for structure.
        palette.accent.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 4).fill()

        var y = margin + 6
        y = drawHeader(at: y)
        y += 18
        y = drawBillTo(at: y)
        y += 22
        y = drawTable(at: y)
        y += 16
        y = drawTotals(at: y)
        y += 26
        drawFooter(at: y)
    }

    // MARK: - Header

    private func drawHeader(at top: CGFloat) -> CGFloat {
        let rightX = bounds.width - margin
        var leftY = top

        if let logo {
            let size = fittedSize(of: logo, maxWidth: 190, maxHeight: 70)
            logo.draw(in: NSRect(x: margin, y: leftY, width: size.width, height: size.height))
            leftY += size.height + 12
        }

        leftY += draw(invoice.sender.senderName, x: margin, y: leftY, width: 280, font: .boldSystemFont(ofSize: 10), color: InvoicePalette.ink)

        var senderLines = nonEmptyLines(invoice.sender.senderAddress)
        if !invoice.sender.senderKvk.isEmpty { senderLines.append("KvK \(invoice.sender.senderKvk)") }
        if !invoice.sender.senderVatNumber.isEmpty { senderLines.append("VAT \(invoice.sender.senderVatNumber)") }
        if !invoice.sender.senderEmail.isEmpty { senderLines.append(invoice.sender.senderEmail) }
        if !invoice.sender.senderIban.isEmpty { senderLines.append("IBAN \(invoice.sender.senderIban)") }

        for line in senderLines where !line.isEmpty {
            leftY += draw(line, x: margin, y: leftY, width: 280, font: .systemFont(ofSize: 9), color: InvoicePalette.muted)
        }

        var rightY = top
        let isConcept = invoice.number == "CONCEPT"
        let title = isConcept ? "CONCEPT" : (invoice.isCredit ? "CREDIT INVOICE" : "INVOICE")
        rightY += draw(title, x: rightX - 240, y: rightY, width: 240, font: .boldSystemFont(ofSize: 22), color: palette.accent, alignment: .right, kern: 3)
        rightY += 8

        // A credit note points at the invoice it changes; the Belastingdienst
        // asks for that reference on any document that amends an earlier one.
        var meta: [(String, String)] = isConcept
            ? [("Status", "No number assigned")]
            : (invoice.isCredit
                ? [("Credit number", invoice.number)]
                : [("Invoice number", invoice.number)])
        if invoice.isCredit, let original = invoice.creditForNumber {
            meta.append(("Credits invoice", original))
        }
        meta.append(("Invoice date", Formatting.day(invoice.issuedAt)))
        meta.append(("Period", "\(Formatting.day(invoice.periodStart)) – \(Formatting.day(invoice.periodEnd.addingTimeInterval(-86400)))"))
        if !invoice.isCredit {
            meta.append(("Due date", Formatting.day(invoice.dueAt)))
        }
        if let po = invoice.poNumber { meta.append(("PO number", po)) }

        for (label, value) in meta {
            let height = max(
                draw(label, x: rightX - 240, y: rightY, width: 240, font: .systemFont(ofSize: 9), color: InvoicePalette.muted, alignment: .left),
                draw(value, x: rightX - 240, y: rightY, width: 240, font: .boldSystemFont(ofSize: 9), color: InvoicePalette.ink, alignment: .right)
            )
            rightY += height
        }

        let bottom = max(leftY, rightY)
        rule(from: NSPoint(x: margin, y: bottom + 10), to: NSPoint(x: rightX, y: bottom + 10), color: palette.accent, width: 2)
        return bottom + 10
    }

    // MARK: - Bill to

    private func drawBillTo(at top: CGFloat) -> CGFloat {
        var y = top
        y += draw("BILL TO", x: margin, y: y, width: 300, font: .boldSystemFont(ofSize: 8), color: palette.accent, kern: 1.5)
        y += 4
        y += draw(invoice.profile.name, x: margin, y: y, width: 300, font: .boldSystemFont(ofSize: 12), color: InvoicePalette.ink)
        for line in nonEmptyLines(invoice.profile.billingAddress) {
            y += draw(line, x: margin, y: y, width: 300, font: .systemFont(ofSize: 10), color: InvoicePalette.ink)
        }
        if let vat = invoice.profile.vatNumber, !vat.isEmpty {
            y += draw("VAT \(vat)", x: margin, y: y, width: 300, font: .systemFont(ofSize: 10), color: InvoicePalette.muted)
        }
        return y
    }

    // MARK: - Table

    private let descX: CGFloat = 50
    private let hoursX: CGFloat = 295
    private let rateX: CGFloat = 365
    private let amountX: CGFloat = 435
    private let colWidth: CGFloat = 110
    private let hoursWidth: CGFloat = 65
    private let rateWidth: CGFloat = 65

    private func drawTable(at top: CGFloat) -> CGFloat {
        var y = top

        let headerFont = NSFont.boldSystemFont(ofSize: 9)
        let hasExpense = invoice.lines.contains { $0.isExpense }
        InvoicePalette.panel.setFill()
        NSRect(x: margin, y: y - 5, width: bounds.width - 2 * margin, height: 19).fill()
        _ = draw("Description", x: descX, y: y, width: hoursX - descX - 8, font: headerFont, color: palette.accent)
        _ = draw(hasExpense ? "Qty" : "Hours", x: hoursX, y: y, width: hoursWidth, font: headerFont, color: palette.accent, alignment: .right)
        _ = draw("Rate", x: rateX, y: y, width: rateWidth, font: headerFont, color: palette.accent, alignment: .right)
        _ = draw("Amount", x: amountX, y: y, width: colWidth, font: headerFont, color: palette.accent, alignment: .right)
        y += 24

        for line in invoice.lines {
            let bodyFont = NSFont.systemFont(ofSize: 10)
            let amount = Formatting.money(cents: line.amountCents, currency: invoice.currency)
            let rowHeight = max(
                measured(line.label, width: hoursX - descX - 8, font: bodyFont),
                measured(amount, width: colWidth, font: bodyFont)
            )
            _ = draw(line.label, x: descX, y: y, width: hoursX - descX - 8, font: bodyFont, color: InvoicePalette.ink)
            let quantity: String
            if let value = line.quantity {
                quantity = line.unit.map { "\(Formatting.quantity(value)) \($0)" } ?? Formatting.quantity(value)
            } else {
                quantity = line.seconds < 0 ? "-" + Formatting.decimalHours(-line.seconds) : Formatting.decimalHours(line.seconds)
            }
            _ = draw(quantity, x: hoursX, y: y, width: hoursWidth, font: bodyFont, color: InvoicePalette.ink, alignment: .right)
            let rateCents = line.unitRateCents ?? line.hourlyRateCents
            if rateCents > 0 {
                _ = draw(Formatting.money(cents: rateCents, currency: invoice.currency), x: rateX, y: y, width: rateWidth, font: bodyFont, color: InvoicePalette.ink, alignment: .right)
            }
            _ = draw(amount, x: amountX, y: y, width: colWidth, font: bodyFont, color: InvoicePalette.ink, alignment: .right)
            y += rowHeight + 6
        }

        rule(from: NSPoint(x: margin, y: y), to: NSPoint(x: bounds.width - margin, y: y), color: InvoicePalette.hairline, width: 1)
        return y + 6
    }

    // MARK: - Totals

    private func drawTotals(at top: CGFloat) -> CGFloat {
        var y = top
        let labelX: CGFloat = 305
        let labelWidth: CGFloat = 130
        let rightX = bounds.width - margin

        func row(_ label: String, _ value: String, font: NSFont, color: NSColor) -> CGFloat {
            let height = max(measured(label, width: labelWidth, font: font), measured(value, width: colWidth, font: font))
            _ = draw(label, x: labelX, y: y, width: labelWidth, font: font, color: color, alignment: .right)
            _ = draw(value, x: amountX, y: y, width: colWidth, font: font, color: color, alignment: .right)
            return height
        }

        rule(from: NSPoint(x: labelX, y: y - 8), to: NSPoint(x: rightX, y: y - 8), color: InvoicePalette.hairline, width: 1)
        y += row("Subtotal", Formatting.money(cents: invoice.subtotalCents, currency: invoice.currency), font: .systemFont(ofSize: 10), color: InvoicePalette.muted) + 6
        y += row("VAT \(invoice.vatRatePercent)%", Formatting.money(cents: invoice.vatCents, currency: invoice.currency), font: .systemFont(ofSize: 10), color: InvoicePalette.muted) + 6

        rule(from: NSPoint(x: labelX, y: y), to: NSPoint(x: rightX, y: y), color: palette.accent, width: 2)
        y += 6
        y += row("Total", Formatting.money(cents: invoice.totalCents, currency: invoice.currency), font: .boldSystemFont(ofSize: 13), color: palette.accent) + 4
        return y
    }

    // MARK: - Footer

    private func drawFooter(at top: CGFloat) {
        var lines: [String]
        if invoice.isCredit {
            let original = invoice.creditForNumber.map { " It reverses invoice \($0)." } ?? ""
            lines = ["This credit note corrects an earlier invoice.\(original)"]
        } else {
            lines = ["Please pay the total within \(invoice.sender.paymentTermDays) days, before \(Formatting.day(invoice.dueAt))."]
            if !invoice.sender.senderIban.isEmpty {
                lines.append("Transfer to IBAN \(invoice.sender.senderIban), quoting invoice number \(invoice.number).")
            }
        }
        var y = top
        for line in lines {
            y += draw(line, x: margin, y: y, width: bounds.width - 2 * margin, font: .systemFont(ofSize: 9), color: InvoicePalette.muted)
        }
    }

    // MARK: - Drawing helpers

    @discardableResult
    private func draw(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        font: NSFont,
        color: NSColor = InvoicePalette.ink,
        alignment: NSTextAlignment = .left,
        kern: CGFloat = 0
    ) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        if kern != 0 { attributes[.kern] = kern }
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let height = measured(text, width: width, font: font)
        attributed.draw(with: NSRect(x: x, y: y, width: width, height: height), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return height
    }

    private func rule(from start: NSPoint, to end: NSPoint, color: NSColor, width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        color.setStroke()
        path.lineWidth = width
        path.stroke()
    }

    private func measured(_ text: String, width: CGFloat, font: NSFont) -> CGFloat {
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let bounds = attributed.boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        return ceil(max(bounds.height, font.ascender - font.descender + font.leading))
    }

    private func nonEmptyLines(_ text: String?) -> [String] {
        (text ?? "").split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func fittedSize(of image: NSImage, maxWidth: CGFloat, maxHeight: CGFloat) -> NSSize {
        guard image.size.height > 0, image.size.width > 0 else { return NSSize(width: maxWidth, height: maxHeight) }
        let scale = min(maxWidth / image.size.width, maxHeight / image.size.height, 1)
        return NSSize(width: image.size.width * scale, height: image.size.height * scale)
    }
}
