import AppKit
import SwiftUI
import TickoalaCore

/// Hours: day, week and month with corrections. One toolbar that folds to two
/// lines when the detail opens, a table that keeps its actions inside the pane
/// and one net explanation for every number.
struct OverviewWindow: View {
    @ObservedObject var model: AppModel
    var onOpenProjects: ((Int64) -> Void)? = nil
    @State private var selection: Int64?
    @State private var addingFor: Int64?
    @State private var choosingProfileForBlock = false
    @State private var confirmDelete = false
    @State private var deleteTarget: Int64?
    @AppStorage("overview-view") private var viewMode: ViewMode = .table
    /// Set by clicking a chart bar, so the toolbar can offer a way back.
    @State private var backTo: (anchor: Date, period: ReportPeriod, view: ViewMode)?

    private enum ViewMode: String, CaseIterable {
        case table, timeline, chart, heatmap

        var label: String {
            switch self {
            case .table: return "Table"
            case .timeline: return "Timeline"
            case .chart: return "Chart"
            case .heatmap: return "Pattern"
            }
        }

        var symbol: String {
            switch self {
            case .table: return "list.bullet"
            case .timeline: return "chart.bar"
            case .chart: return "chart.xyaxis.line"
            case .heatmap: return "square.grid.3x3.fill"
            }
        }

        var help: String {
            switch self {
            case .table: return "Table"
            case .timeline: return "Timeline with draggable bars"
            case .chart: return "Chart of hours per day"
            case .heatmap: return "Work pattern heatmap"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            toolbar
            Divider()
            // The correction panel overlays the list instead of taking width from
            // it: selecting a row never reflows the toolbar, table or footer.
            ZStack(alignment: .topTrailing) {
                Group {
                    if model.overviewEntries.isEmpty {
                        emptyState
                    } else {
                        switch viewMode {
                        case .table: table
                        case .timeline: TimelinePane(model: model, selection: $selection)
                        case .chart:
                            ChartPane(model: model) { day in
                                let previous = (anchor: model.anchor, period: model.period, view: viewMode)
                                backTo = previous
                                viewMode = .table
                                model.period = .day
                                model.anchor = day
                            }
                        case .heatmap: HeatmapPane(model: model)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if let selection, let row = model.overviewEntries.first(where: { $0.id == selection }) {
                    EntryEditor(
                        model: model,
                        row: row,
                        onClose: { self.selection = nil }
                    )
                        .id(row.id)
                        .frame(width: 340)
                        .frame(maxHeight: .infinity)
                        .background(Color(nsColor: .tickoalaWindow))
                        .overlay(alignment: .leading) { Divider() }
                        .shadow(color: .black.opacity(0.18), radius: 12, x: -3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            Divider()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        // A disappeared block (different period, deleted) must not stay selected;
        // otherwise the form points at something that no longer exists.
        .onAppear { consumeRequestedEntry() }
        .onChange(of: model.requestedEntryId) { _ in consumeRequestedEntry() }
        .onChange(of: model.overviewEntries.map { $0.id }) { ids in
            if let selection, !ids.contains(selection) {
                self.selection = nil
            }
        }
        .confirmationDialog("Delete block \(deleteTarget ?? 0)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                if let id = deleteTarget, model.deleteEntry(id: id) {
                    model.entryDrafts[id] = nil
                    selection = nil
                    deleteTarget = nil
                }
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("You can undo this with ⌘Z.")
        }
        .sheet(item: Binding(get: { addingFor.map(ProfileBox.init) }, set: { addingFor = $0?.id })) { box in
            AddEntrySheet(model: model, profileId: box.id, day: model.anchor) { addingFor = nil }
        }
        .confirmationDialog(
            "Add a block for which customer?",
            isPresented: $choosingProfileForBlock,
            titleVisibility: .visible
        ) {
            ForEach(model.profiles, id: \.profile.id) { item in
                Button(item.profile.name) { addingFor = item.profile.id }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose the customer this block belongs to.")
        }
    }

    private struct ProfileBox: Identifiable { var id: Int64 }

    // MARK: - Toolbar

    private var periodPicker: some View {
        Picker("", selection: $model.period) {
            ForEach(ReportPeriod.allCases, id: \.self) { period in
                Text(period.label).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 190)
        .fixedSize()
    }

    private var viewPicker: some View {
        Picker("", selection: $viewMode) {
            ForEach(ViewMode.allCases, id: \.self) { mode in
                Text(mode.label)
                    .tag(mode)
                    .help(mode.help)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 260)
        .fixedSize()
        .help("Table and timeline, or analyse with chart and pattern")
        .accessibilityLabel("View")
    }

    private var profilePicker: some View {
        Picker("", selection: $model.profileFilter) {
            Text("All customers").tag(Int64?.none)
            ForEach(model.profiles, id: \.profile.id) { item in
                Text(item.profile.name).tag(Int64?.some(item.profile.id))
            }
        }
        .frame(width: 150)
        .fixedSize()
        .accessibilityLabel("Customer filter")
    }

    @ViewBuilder
    private var tagPicker: some View {
        if model.tagsEnabled {
            let options: [String] = {
                var list = model.overviewTagOptions
                if let current = model.tagFilter, !list.contains(where: { $0.caseInsensitiveCompare(current) == .orderedSame }) {
                    list.append(current)
                }
                return list
            }()
            Picker("", selection: $model.tagFilter) {
                Text("All tags").tag(String?.none)
                ForEach(options, id: \.self) { tag in
                    Text(tag).tag(String?.some(tag))
                }
            }
            .frame(width: 130)
            .fixedSize()
            .accessibilityLabel("Tag filter")
            .opacity(model.tagFilter != nil && options.isEmpty ? 0.5 : 1)
        }
    }

    private var hasFilters: Bool {
        model.profileFilter != nil || model.tagFilter != nil
    }

    private var clearFiltersButton: some View {
        Group {
            if hasFilters {
                Button("Clear filters") {
                    model.profileFilter = nil
                    model.tagFilter = nil
                }
                .fixedSize()
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button { addNewBlock() } label: {
                Image(systemName: "plus").accessibilityLabel("Add block")
            }
            .help("Add a new block")
            .disabled(model.profiles.isEmpty)
            Button { duplicateSelectedEntry() } label: {
                Image(systemName: "plus.on.rectangle").accessibilityLabel("Duplicate")
            }
            .help("Duplicate the selected block (⌘D)")
            .keyboardShortcut("d", modifiers: .command)
            .disabled(!canDuplicate)
            Button { deleteSelectedEntry() } label: {
                Image(systemName: "trash").accessibilityLabel("Delete")
            }
            .help("Delete the selected block (Delete or ⌘Delete)")
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(!canDelete)
        }
    }

    private var toolbar: some View {
        // Always two lines: period and views on the first, filters on the second,
        // with the range below. It stays inside the pane whether or not the detail
        // is open and whether or not tags and filters are active.
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                periodPicker
                viewPicker
                if backTo != nil { backButton }
                Spacer(minLength: 8)
                actionButtons
            }
            HStack(spacing: 8) {
                profilePicker
                tagPicker
                clearFiltersButton
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Button { model.shiftPeriod(-1) } label: {
                    Image(systemName: "chevron.left")
                }
                .help("Previous \(model.period.label.lowercased())")
                .accessibilityLabel("Previous \(model.period.label.lowercased())")

                Text(rangeLabel)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(minWidth: 190, alignment: .center)

                Button { model.shiftPeriod(1) } label: {
                    Image(systemName: "chevron.right")
                }
                .help("Next \(model.period.label.lowercased())")
                .accessibilityLabel("Next \(model.period.label.lowercased())")

                Button("Today") { model.anchor = Date() }
                    .fixedSize()
                    .help("Jump to today")

                Spacer(minLength: 0)
            }
        }
        .padding(10)
    }

    private var backButton: some View {
        Button("Back to \(backTo?.period.label.lowercased() ?? "overview")") {
            if let back = backTo {
                model.period = back.period
                model.anchor = back.anchor
                viewMode = back.view
                backTo = nil
            }
        }
        .fixedSize()
    }

    // MARK: - Table

    private func rowContextMenu(_ row: AppModel.EntryRow) -> some View {
        Group {
            Button("Edit") { selection = row.id }
            Button("Duplicate") { duplicateSelectedEntry(row.id) }
                .disabled(row.entry.status == .running)
            Divider()
            Button("Delete", role: .destructive) { requestDelete(row.id) }
        }
    }

    private var table: some View {
        GeometryReader { geo in
            if geo.size.width >= 820 {
                let widths = EntryColumnWidths(available: geo.size.width)
                Table(of: AppModel.EntryRow.self, selection: $selection) {
                    TableColumn("Date") { Text(Formatting.day($0.entry.startedAt)) }
                        .width(widths.date)
                    TableColumn("Start") { Text(Formatting.clock($0.entry.startedAt)) }
                        .width(widths.start)
                    TableColumn("End") { Text($0.entry.endedAt.map(Formatting.clock) ?? "—") }
                        .width(widths.end)
                    TableColumn("Break") { row in
                        Text(row.breakDisplay > 0 ? Formatting.duration(row.breakDisplay) : "—")
                            .foregroundStyle(row.breakDisplay > 0 ? (row.breakIsAutomatic ? .secondary : .primary) : .secondary)
                            .help(row.breakIsAutomatic ? "Automatic break deduction for this customer" : "")
                    }
                    .width(widths.breakTime)
                    TableColumn("Duration") { Text(Formatting.duration($0.durationDisplay)) }
                        .width(widths.duration)
                    TableColumn("Customer") { Text($0.profileName) }
                        .width(widths.customer)
                    TableColumn("Project") { Text($0.projectLabel) }
                        .width(widths.project)
                    TableColumn("Amount") { row in
                        Text(row.hourlyRateCents > 0 ? Formatting.money(cents: row.amountCents, currency: row.currency) : "—")
                            .foregroundStyle(row.hourlyRateCents > 0 ? .primary : .secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .monospacedDigit()
                            .padding(.trailing, 6)
                    }
                    .width(widths.amount)
                    TableColumn("Status") { row in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(row.entry.status.rawValue)
                                .foregroundStyle(.primary)
                            Text(row.entry.source.rawValue)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .width(widths.status)
                    TableColumn(model.tagsEnabled ? "Note / tags" : "Note") { row in
                        VStack(alignment: .leading, spacing: 0) {
                            if model.tagsEnabled, !row.entry.tags.isEmpty {
                                Text(Tags.text(row.entry.tags))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(row.entry.note ?? "")
                        }
                    }
                    .width(widths.note)
                } rows: {
                    ForEach(model.overviewEntries) { row in
                        TableRow(row)
                            .contextMenu { rowContextMenu(row) }
                    }
                }
                .tableStyle(.inset(alternatesRowBackgrounds: false))
                .focusable()
                .onDeleteCommand { deleteSelectedEntry() }
                .scrollContentBackground(.hidden)
                .frame(width: geo.size.width, height: geo.size.height)
            } else {
                // Narrow pane (detail open): secondary columns live in the detail
                // pane, so the primary columns fit without pushing actions out.
                let widths = CompactColumnWidths(available: geo.size.width)
                Table(of: AppModel.EntryRow.self, selection: $selection) {
                    TableColumn("Date") { Text(shortDay($0.entry.startedAt)) }.width(widths.date)
                    TableColumn("Start") { Text(Formatting.clock($0.entry.startedAt)) }.width(widths.start)
                    TableColumn("End") { Text($0.entry.endedAt.map(Formatting.clock) ?? "—") }.width(widths.end)
                    TableColumn("Duration") { Text(Formatting.duration($0.durationDisplay)) }.width(widths.duration)
                    TableColumn("Customer") { Text($0.profileName) }.width(widths.customer)
                    TableColumn("Project") { Text($0.projectLabel) }.width(widths.project)
                    TableColumn("Amount") { row in
                        Text(row.hourlyRateCents > 0 ? Formatting.money(cents: row.amountCents, currency: row.currency) : "—")
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .monospacedDigit()
                            .padding(.trailing, 6)
                    }
                    .width(widths.amount)
                } rows: {
                    ForEach(model.overviewEntries) { row in
                        TableRow(row)
                            .contextMenu { rowContextMenu(row) }
                    }
                }
                .tableStyle(.inset(alternatesRowBackgrounds: false))
                .focusable()
                .onDeleteCommand { deleteSelectedEntry() }
                .scrollContentBackground(.hidden)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            if let tag = model.tagFilter {
                Text("No hours with tag \(tag) for \(rangeLabel).")
                    .font(.headline)
                Text("The tag filter is still active; clear it to see this customer's other blocks.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if model.profileFilter != nil {
                Text("No hours for this customer in \(rangeLabel).")
                    .font(.headline)
            } else {
                Text("No blocks in \(rangeLabel).")
                    .font(.headline)
                Text("Nothing was recorded in this period.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if hasFilters {
                    Button("Clear filters") {
                        model.profileFilter = nil
                        model.tagFilter = nil
                    }
                }
                Button("Add block") { addNewBlock() }
                    .disabled(model.profiles.isEmpty)
                if let back = backTo {
                    Button("Back to \(back.period.label.lowercased())") {
                        model.period = back.period
                        model.anchor = back.anchor
                        viewMode = back.view
                        backTo = nil
                    }
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    Text("Total \(Formatting.duration(model.overviewTotal))  (\(Formatting.decimalHours(model.overviewTotal)) hours)")
                        .font(.headline)
                        .lineLimit(1)
                        .fixedSize()
                        .help("Net hours, after the automatic break deduction")

                    if model.overviewBreak > 0 {
                        Text("break −\(Formatting.duration(model.overviewBreak))")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .help("Automatic break deduction, calculated per customer per day")
                    }

                    if let travel = model.overviewByKind[.travel], travel > 0 {
                        Text("travel \(Formatting.duration(travel))")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    if let commute = model.overviewByKind[.commute], commute > 0 {
                        Text("commute \(Formatting.duration(commute))")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }

                    ForEach(Array(model.overviewAmounts.enumerated()), id: \.offset) { _, total in
                        if total.amountCents > 0 {
                            Text("Amount \(Formatting.money(cents: total.amountCents, currency: total.currency))")
                                .font(.headline)
                                .lineLimit(1)
                                .fixedSize()
                                .help("Billable net hours × the effective rate, per currency")
                        }
                    }

                    if let filter = model.profileFilter,
                       let item = model.overviewByProfile.first(where: { $0.label == model.profiles.first(where: { $0.profile.id == filter })?.profile.name }) {
                        if item.effectiveRateCents > 0 {
                            Text("Effective \(Formatting.money(cents: item.effectiveRateCents, currency: item.currency))/h")
                                .lineLimit(1)
                                .fixedSize()
                                .help("Amount earned divided by all worked hours, non-billable time included")
                        }
                        if item.nonBillableSeconds > 0 {
                            Text("not billable \(Formatting.duration(item.nonBillableSeconds))")
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize()
                                .help("Counted in the workweek, left off invoices and VAT")
                        }
                    }
                }
            }

            if !model.overviewByProject.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        Text("Projects")
                            .foregroundStyle(.secondary)
                        ForEach(model.overviewByProject, id: \.label) { item in
                            if let projectId = item.projectId,
                               let first = model.overviewEntries.first(where: { $0.entry.projectId == projectId }) {
                                Button("\(item.label): \(Formatting.duration(item.total))") {
                                    selection = first.id
                                }
                                .buttonStyle(.plain)
                                .lineLimit(1)
                                .help("Open a block of this project")
                            } else {
                                Text("\(item.label): \(Formatting.duration(item.total))")
                                    .lineLimit(1)
                            }
                        }
                    }
                    .font(.callout)
                }
            }

            if model.tagsEnabled, !model.overviewByTag.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        Image(systemName: "tag")
                        Text("Tags (a block with several tags counts in each)")
                            .foregroundStyle(.secondary)
                        ForEach(model.overviewByTag, id: \.label) { item in
                            Text("\(item.label): \(Formatting.duration(item.total))")
                                .lineLimit(1)
                        }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            if let goal = model.overviewGoal {
                HStack(spacing: 8) {
                    Image(systemName: goal.isReached ? "flag.checkered" : "target")
                    Text("My \(model.period.goalLabel.lowercased()) goal \(goal.summary)")
                        .lineLimit(1)
                        .fixedSize()
                    ProgressView(value: goal.fraction)
                        .frame(width: 140)
                        .controlSize(.small)
                    if hasFilters {
                        Text("· Selection \(Formatting.duration(model.overviewTotal))")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .foregroundStyle(goal.isReached ? Color.green : Color.secondary)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Projects") {
                    let id = preferredProfileId
                        ?? model.projectsWindowProfileId
                        ?? model.profiles.first?.profile.id
                    if let id { onOpenProjects?(id) }
                }
                .fixedSize()

                Button("Export CSV") { exportSelection() }
                    .fixedSize()
                    .help("Exports the shown period with the customer and tag filters")

                Menu("Add block") {
                    ForEach(model.profiles, id: \.profile.id) { item in
                        Button(item.profile.name) { addingFor = item.profile.id }
                    }
                }
                .fixedSize()
            }
        }
        .padding(10)
    }

    private func shortDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    private var rangeLabel: String {
        let range = model.overviewRange
        let last = range.end.addingTimeInterval(-1)
        let base: String
        switch model.period {
        case .day: base = Formatting.day(range.start)
        case .week, .month: base = "\(Formatting.day(range.start)) to \(Formatting.day(last))"
        }
        if let filter = model.profileFilter,
           let name = model.profiles.first(where: { $0.profile.id == filter })?.profile.name {
            return "\(base) · \(name)"
        }
        return base
    }

    private var selectedRow: AppModel.EntryRow? {
        guard let selection else { return nil }
        return model.overviewEntries.first(where: { $0.id == selection })
    }

    private var canDuplicate: Bool {
        selectedRow.map { $0.entry.status != .running } ?? false
    }

    private var canDelete: Bool { selectedRow != nil }

    private var preferredProfileId: Int64? {
        if let selectedRow { return selectedRow.entry.profileId }
        if let filter = model.profileFilter { return filter }
        return nil
    }

    private func consumeRequestedEntry() {
        guard let requested = model.requestedEntryId else { return }
        model.requestedEntryId = nil
        if model.overviewEntries.contains(where: { $0.id == requested }) {
            selection = requested
        }
    }

    private func addNewBlock() {
        if let profileId = preferredProfileId {
            addingFor = profileId
        } else if model.profiles.count == 1, let only = model.profiles.first {
            addingFor = only.profile.id
        } else {
            choosingProfileForBlock = true
        }
    }

    private func exportSelection() {
        guard let csv = model.exportCSV() else { return }
        NSApp.activateForUI()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = model.suggestedExportName()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.message = "Export the shown period (\(model.period.label.lowercased()))"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            model.errorMessage = "Could not export: \(error)"
        }
    }

    private var editingText: Bool {
        NSApp.keyWindow?.firstResponder is NSTextView
    }

    private func duplicateSelectedEntry() {
        guard !editingText, let id = selectedRow?.id else { return }
        duplicateSelectedEntry(id)
    }

    private func duplicateSelectedEntry(_ id: Int64) {
        guard let duplicateID = model.duplicateEntry(id: id) else { return }
        selection = duplicateID
    }

    private func deleteSelectedEntry() {
        guard !editingText, let id = selectedRow?.id else { return }
        requestDelete(id)
    }

    private func requestDelete(_ id: Int64) {
        guard model.overviewEntries.contains(where: { $0.id == id }) else { return }
        deleteTarget = id
        confirmDelete = true
    }
}

/// Correction form for one block. Unsaved edits stay in `model.entryDrafts` so
/// switching rows or closing the pane never silently throws them away.
struct EntryEditor: View {
    @ObservedObject var model: AppModel
    let row: AppModel.EntryRow
    var onClose: () -> Void

    @State private var start: Date
    @State private var end: Date
    @State private var hasEnd: Bool
    @State private var note: String
    @State private var tags: String
    @State private var projectId: Int64?
    @State private var kind: EntryKind
    @State private var billable: Bool
    @State private var confirmDelete = false
    @State private var hasBreak: Bool
    @State private var pauseStart: Date
    @State private var pauseEnd: Date
    @State private var showingExpense = false
    @State private var deleted = false

    init(
        model: AppModel,
        row: AppModel.EntryRow,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.row = row
        self.onClose = onClose
        let draft = model.entryDrafts[row.id] ?? Self.freshDraft(model: model, row: row)
        _start = State(initialValue: draft.start)
        _end = State(initialValue: draft.end)
        _hasEnd = State(initialValue: draft.hasEnd)
        _note = State(initialValue: draft.note)
        _tags = State(initialValue: draft.tags)
        _projectId = State(initialValue: draft.projectId)
        _kind = State(initialValue: draft.kind)
        _billable = State(initialValue: draft.billable)
        _hasBreak = State(initialValue: draft.hasBreak)
        _pauseStart = State(initialValue: draft.pauseStart)
        _pauseEnd = State(initialValue: draft.pauseEnd)
    }

    private static func freshDraft(model: AppModel, row: AppModel.EntryRow) -> AppModel.EntryDraft {
        let rule = model.breakRule(for: row.entry.profileId)
        let start = Formatting.minute(row.entry.startedAt)
        let end = Formatting.minute(row.entry.endedAt ?? row.entry.startedAt.addingTimeInterval(3600))
        let breakWindow = defaultBreak(
            start: start, end: end, minutes: rule.enabled ? rule.minutes : 30
        )
        let recorded = row.entry.breakStartedAt != nil && row.entry.breakEndedAt != nil
        return AppModel.EntryDraft(
            start: start,
            end: end,
            hasEnd: row.entry.endedAt != nil,
            note: row.entry.note ?? "",
            tags: Tags.text(row.entry.tags),
            projectId: row.entry.projectId,
            kind: row.entry.kind,
            billable: row.entry.billable,
            hasBreak: recorded,
            pauseStart: row.entry.breakStartedAt.map(Formatting.minute) ?? breakWindow.start,
            pauseEnd: row.entry.breakEndedAt.map(Formatting.minute) ?? breakWindow.end
        )
    }

    private var snapshot: AppModel.EntryDraft {
        AppModel.EntryDraft(
            start: start, end: end, hasEnd: hasEnd, note: note, tags: tags,
            projectId: projectId, kind: kind, billable: billable, hasBreak: hasBreak,
            pauseStart: pauseStart, pauseEnd: pauseEnd
        )
    }

    private var hasDraft: Bool { model.entryDrafts[row.id] != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(row.profileName) · \(row.projectLabel)")
                            .font(.headline)
                            .lineLimit(2)
                        Text(Formatting.day(row.entry.startedAt))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { onClose() } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Close details")
                    .help("Close details (Escape)")
                }

                FormSection(title: "Time") {
                    DatePicker("Start", selection: $start)
                    Toggle("End recorded", isOn: $hasEnd)
                    DatePicker("End", selection: $end)
                        .disabled(!hasEnd)
                    Toggle("Break recorded", isOn: $hasBreak)
                        .disabled(!hasEnd)
                    DatePicker("Break starts", selection: $pauseStart)
                        .disabled(!hasEnd || !hasBreak)
                    DatePicker("Break ends", selection: $pauseEnd)
                        .disabled(!hasEnd || !hasBreak)
                }

                FormSection(title: "Work") {
                    Picker("Project", selection: $projectId) {
                        Text("(no project)").tag(Int64?.none)
                        ForEach(model.projects(for: row.entry.profileId)) { project in
                            Text(project.label).tag(Int64?.some(project.id))
                        }
                    }
                    Picker("Kind", selection: $kind) {
                        ForEach(EntryKind.allCases, id: \.self) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .onChange(of: kind) { newKind in
                        if newKind == .pause { billable = false }
                    }
                    Toggle("Billable (add to invoice)", isOn: $billable)
                        .disabled(kind == .pause)
                        .help("Turn off for internal or goodwill work: it still counts in the workweek.")
                    FormFieldStacked(label: "Note") {
                        TextField("", text: $note, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                    }
                    if model.tagsEnabled {
                        FormField(label: "Tags", labelWidth: 60) {
                            TextField("", text: $tags, prompt: Text("meeting, admin"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    if kind == .travel {
                        Button("Add kilometres") { showingExpense = true }
                            .controlSize(.small)
                    }
                }

                FormSection(title: "Calculation") {
                    LabeledContent("Present", value: Formatting.duration(presentDuration))
                    if manualBreak > 0 {
                        LabeledContent("Recorded break", value: "−\(Formatting.duration(manualBreak))")
                    }
                    if row.breakIsAutomatic, row.breakDisplay > 0 {
                        LabeledContent("Automatic break", value: "−\(Formatting.duration(row.breakDisplay))")
                    }
                    LabeledContent("Net", value: Formatting.duration(netDuration))
                    if let amount = previewAmount {
                        LabeledContent("Amount", value: amount)
                    }
                    LabeledContent("Source", value: row.entry.source.rawValue)
                    if row.breakIsAutomatic, row.breakDisplay > 0 {
                        Text("\(Formatting.duration(presentDuration)) present − \(Formatting.duration(manualBreak)) recorded − \(Formatting.duration(row.breakDisplay)) automatic = \(Formatting.duration(netDuration)) net")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if row.entry.status == .open {
                    warning("This block is missing a credible end. Enter the end and save; the status will then be completed.")
                }
                if !canSave {
                    warning("The end must be after the start, and the break must fall within the block.")
                }
                if hasDraft {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(.secondary)
                        Text("Draft kept — not saved yet")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Discard") { discardDraft() }
                            .controlSize(.small)
                    }
                }

                HStack {
                    Button("Save") { save() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                    Button("Delete", role: .destructive) { confirmDelete = true }
                    Spacer()
                }
            }
            .padding(14)
        }
        .onChange(of: snapshot) { new in
            persist(new)
        }
        .onDisappear {
            persist(snapshot)
        }
        .confirmationDialog("Delete block \(row.entry.id)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                deleted = true
                model.entryDrafts[row.id] = nil
                model.deleteEntry(id: row.entry.id)
                onClose()
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showingExpense) {
            ExpenseSheet(
                model: model,
                profileId: row.entry.profileId,
                expense: nil,
                initialDate: row.entry.startedAt,
                initialDescription: "Trip for \(row.profileName)"
            ) { showingExpense = false }
        }
        // Switching the break on fills a sensible window within the block.
        .onChange(of: hasBreak) { on in
            guard on, hasEnd, end > start else { return }
            let rule = model.breakRule(for: row.entry.profileId)
            let window = defaultBreak(start: start, end: end, minutes: rule.enabled ? rule.minutes : 30)
            pauseStart = window.start
            pauseEnd = window.end
        }
    }

    private func persist(_ draft: AppModel.EntryDraft) {
        guard !deleted else { return }
        let fresh = Self.freshDraft(model: model, row: row)
        if draft == fresh {
            model.entryDrafts[row.id] = nil
        } else {
            model.entryDrafts[row.id] = draft
        }
    }

    private func warning(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(text)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }

    private var presentDuration: TimeInterval {
        hasEnd ? max(0, end.timeIntervalSince(start)) : row.entry.duration()
    }

    private var manualBreak: TimeInterval {
        guard hasBreak, hasEnd else { return 0 }
        return max(0, pauseEnd.timeIntervalSince(pauseStart))
    }

    private var automaticBreak: TimeInterval {
        row.breakIsAutomatic ? row.breakDisplay : 0
    }

    /// The shown duration has recorded and automatic break taken off.
    private var netDuration: TimeInterval {
        guard hasEnd else { return row.entry.duration() }
        return max(0, presentDuration - manualBreak - automaticBreak)
    }

    private var previewAmount: String? {
        guard billable, kind != .pause, row.hourlyRateCents > 0 else { return nil }
        let cents = Int((netDuration / 3600 * Double(row.hourlyRateCents)).rounded())
        return Formatting.money(cents: cents, currency: row.currency)
    }

    private var canSave: Bool {
        guard hasEnd || row.entry.status == .running || row.entry.status == .open else { return true }
        guard !hasEnd || end >= start else { return false }
        guard hasBreak, hasEnd else { return true }
        return pauseStart >= start && pauseEnd <= end && pauseStart < pauseEnd
    }

    private func discardDraft() {
        let fresh = Self.freshDraft(model: model, row: row)
        start = fresh.start
        end = fresh.end
        hasEnd = fresh.hasEnd
        note = fresh.note
        tags = fresh.tags
        projectId = fresh.projectId
        kind = fresh.kind
        billable = fresh.billable
        hasBreak = fresh.hasBreak
        pauseStart = fresh.pauseStart
        pauseEnd = fresh.pauseEnd
        model.entryDrafts[row.id] = nil
    }

    private func save() {
        model.updateEntry(
            id: row.entry.id,
            projectId: projectId,
            start: start,
            end: hasEnd ? end : nil,
            breakStart: hasBreak && hasEnd ? pauseStart : nil,
            breakEnd: hasBreak && hasEnd ? pauseEnd : nil,
            note: note,
            tags: Tags.parse(tags),
            status: hasEnd ? .completed : (row.entry.status == .running ? .running : .open),
            kind: kind,
            billable: billable
        )
        model.entryDrafts[row.id] = nil
    }
}

/// Add a block by hand, for example after sleep. The form starts on the day the
/// user is looking at, not on today when a past period is shown.
struct AddEntrySheet: View {
    @ObservedObject var model: AppModel
    let profileId: Int64
    var onClose: () -> Void

    @State private var start: Date
    @State private var end: Date
    @State private var note = ""
    @State private var tags = ""
    @State private var projectId: Int64?
    @State private var kind: EntryKind = .work
    @State private var billable = true
    @State private var hasBreak = false
    @State private var pauseStart: Date
    @State private var pauseEnd: Date
    private let day: Date

    init(model: AppModel, profileId: Int64, day: Date? = nil, onClose: @escaping () -> Void) {
        self.model = model
        self.profileId = profileId
        self.onClose = onClose
        let calendar = Formatting.calendar
        let chosenDay = calendar.startOfDay(for: day ?? model.anchor)
        self.day = chosenDay
        let begin = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: chosenDay) ?? chosenDay
        let finish = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: chosenDay) ?? chosenDay
        _start = State(initialValue: begin)
        _end = State(initialValue: finish)
        let rule = model.breakRule(for: profileId)
        let breakWindow = defaultBreak(start: begin, end: finish, minutes: rule.enabled ? rule.minutes : 30)
        _pauseStart = State(initialValue: breakWindow.start)
        _pauseEnd = State(initialValue: breakWindow.end)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add block for \(model.profiles.first(where: { $0.profile.id == profileId })?.profile.name ?? "customer") on \(Formatting.day(day))")
                .font(.headline)
            FormSection {
                DatePicker("Start", selection: $start)
                DatePicker("End", selection: $end)
                Picker("Project", selection: $projectId) {
                    Text("(no project)").tag(Int64?.none)
                    ForEach(model.projects(for: profileId)) { project in
                        Text(project.label).tag(Int64?.some(project.id))
                    }
                }
                Picker("Kind", selection: $kind) {
                    ForEach(EntryKind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .onChange(of: kind) { newKind in
                    if newKind == .pause { billable = false }
                }
                Toggle("Billable (add to invoice)", isOn: $billable)
                    .disabled(kind == .pause)
                FormField(label: "Note", labelWidth: 90) {
                    TextField("", text: $note)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
                if model.tagsEnabled {
                    FormField(label: "Tags", labelWidth: 90) {
                        TextField("", text: $tags, prompt: Text("meeting, admin"))
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                    }
                }
                LabeledContent("Duration", value: Formatting.duration(end.timeIntervalSince(start)))
            }
            FormSection(title: "Break") {
                Toggle("Add break", isOn: $hasBreak)
                if hasBreak {
                    DatePicker("Break starts", selection: $pauseStart)
                    DatePicker("Break ends", selection: $pauseEnd)
                    LabeledContent("Break duration", value: Formatting.duration(max(0, pauseEnd.timeIntervalSince(pauseStart))))
                }
            }
            HStack {
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdd)
                Button("Cancel", role: .cancel) { onClose() }
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear {
            projectId = model.profiles.first(where: { $0.profile.id == profileId })?.project?.id
        }
        .onChange(of: hasBreak) { on in
            guard on, end > start else { return }
            let rule = model.breakRule(for: profileId)
            let window = defaultBreak(start: start, end: end, minutes: rule.enabled ? rule.minutes : 30)
            pauseStart = window.start
            pauseEnd = window.end
        }
    }

    private var canAdd: Bool {
        guard end > start else { return false }
        guard hasBreak else { return true }
        return pauseStart >= start && pauseEnd <= end && pauseStart < pauseEnd
    }

    private func add() {
        model.addEntry(
            profileId: profileId, projectId: projectId, start: start, end: end,
            breakStart: hasBreak ? pauseStart : nil,
            breakEnd: hasBreak ? pauseEnd : nil,
            note: note,
            tags: Tags.parse(tags),
            kind: kind,
            billable: billable
        )
        onClose()
    }
}

/// The configured break around the middle of the block, clipped to the end.
private func defaultBreak(start: Date, end: Date, minutes: Int) -> (start: Date, end: Date) {
    let middle = Formatting.minute(start.addingTimeInterval(end.timeIntervalSince(start) / 2))
    let length = min(TimeInterval(max(1, minutes) * 60), max(0, end.timeIntervalSince(middle)))
    return (middle, middle.addingTimeInterval(length))
}

/// The compact table beside an open detail pane keeps date, times, duration,
/// customer, project and amount inside the pane; the rest lives in the detail.
private struct CompactColumnWidths {
    let date: CGFloat
    let start: CGFloat
    let end: CGFloat
    let duration: CGFloat
    let customer: CGFloat
    let project: CGFloat
    let amount: CGFloat

    init(available: CGFloat) {
        let padding: CGFloat = 110
        let base: [CGFloat] = [54, 44, 44, 48, 92, 112, 82]
        let ideals: [CGFloat] = [64, 48, 48, 56, 120, 165, 92]
        var widths = base
        var extra = max(0, available - padding - base.reduce(0, +))
        for index in [5, 4, 0, 6, 3, 1, 2] where extra > 0 {
            let grow = min(extra, ideals[index] - widths[index])
            widths[index] += grow
            extra -= grow
        }
        date = widths[0]
        start = widths[1]
        end = widths[2]
        duration = widths[3]
        customer = widths[4]
        project = widths[5]
        amount = widths[6]
    }
}

/// The block table's columns fit the pane: their content widths plus the Table's
/// per-column padding add up to the available width, so nothing is pushed past
/// the edge. Extra space goes to Project first, then Note.
private struct EntryColumnWidths {
    let date: CGFloat
    let start: CGFloat
    let end: CGFloat
    let breakTime: CGFloat
    let duration: CGFloat
    let customer: CGFloat
    let project: CGFloat
    let amount: CGFloat
    let status: CGFloat
    let note: CGFloat

    init(available: CGFloat) {
        // Every column gains cell padding and spacing the width modifier does not
        // count; ten columns add up to roughly this much.
        let padding: CGFloat = 185
        let base: [CGFloat] = [90, 50, 50, 50, 60, 80, 130, 75, 70, 50]
        let ideals: [CGFloat] = [95, 52, 52, 52, 65, 160, 240, 100, 110, 400]
        let order = [6, 9, 5, 7, 8, 0, 4, 1, 2, 3]
        var widths = base
        var extra = max(0, available - padding - base.reduce(0, +))
        for index in order where extra > 0 {
            let grow = min(extra, ideals[index] - widths[index])
            widths[index] += grow
            extra -= grow
        }
        if extra > 0 { widths[9] += extra }
        date = widths[0]
        start = widths[1]
        end = widths[2]
        breakTime = widths[3]
        duration = widths[4]
        customer = widths[5]
        project = widths[6]
        amount = widths[7]
        status = widths[8]
        note = widths[9]
    }
}
