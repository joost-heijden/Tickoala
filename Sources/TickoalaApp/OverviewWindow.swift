import AppKit
import SwiftUI
import TickoalaCore

/// Day, week and month overview with corrections.
struct OverviewWindow: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var selection: Int64?
    @State private var addingFor: Int64?
    @State private var choosingProfileForBlock = false
    @State private var confirmDelete = false
    @State private var deleteTarget: Int64?
    @AppStorage("overview-view") private var viewMode: ViewMode = .table

    private enum ViewMode: String, CaseIterable {
        case table, timeline, chart, heatmap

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
            case .heatmap: return "Heatmap of when you work"
            }
        }
    }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                toolbar
                Divider()
                switch viewMode {
                case .table: table
                case .timeline: TimelinePane(model: model, selection: $selection)
                case .chart: ChartPane(model: model)
                case .heatmap: HeatmapPane(model: model)
                }
                Divider()
                footer
            }
            .frame(minWidth: 620)

            if let selection, let row = model.overviewEntries.first(where: { $0.id == selection }) {
                EntryEditor(
                    model: model,
                    row: row,
                    onClose: { self.selection = nil }
                )
                    .id(row.id)
                    .frame(minWidth: 280, maxWidth: 360)
            } else {
                VStack {
                    Text("Choose a block to correct it.")
                        .foregroundStyle(.secondary)
                        .padding()
                    Spacer()
                }
                .frame(minWidth: 280, maxWidth: 360)
            }
        }
        // The control row needs ~700 for the table pane plus the editor's 360;
        // below this the toolbar clips and the Date column scrolls out of sight.
        .frame(minWidth: 1060, minHeight: 460)
        .tickoalaWindowBackground()
        // A disappeared block (different period, deleted) must not stay selected;
        // otherwise the form points at something that no longer exists.
        .onChange(of: model.overviewEntries.map { $0.id }) { ids in
            if let selection, !ids.contains(selection) {
                self.selection = nil
            }
        }
        .confirmationDialog("Delete block \(deleteTarget ?? 0)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                if let id = deleteTarget, model.deleteEntry(id: id) {
                    selection = nil
                    deleteTarget = nil
                }
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("You can undo this with ⌘Z.")
        }
        .sheet(item: Binding(get: { addingFor.map(ProfileBox.init) }, set: { addingFor = $0?.id })) { box in
            AddEntrySheet(model: model, profileId: box.id) { addingFor = nil }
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

    private var toolbar: some View {
        // The range gets its own line: in the control row it was the first thing
        // to be squeezed away, so the shown period disappeared on a narrow window.
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Picker("", selection: $model.period) {
                    ForEach(ReportPeriod.allCases, id: \.self) { period in
                        Text(period.label).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
                .fixedSize()

                Picker("", selection: $viewMode) {
                    ForEach(ViewMode.allCases, id: \.self) { mode in
                        Image(systemName: mode.symbol)
                            .tag(mode)
                            .help(mode.help)
                            .accessibilityLabel(Text(mode.help))
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 152)
                .fixedSize()
                .help("Table, timeline, chart or heatmap")
                .accessibilityLabel("View")

                Spacer(minLength: 8)

                Picker("", selection: $model.profileFilter) {
                    Text("All customers").tag(Int64?.none)
                    ForEach(model.profiles, id: \.profile.id) { item in
                        Text(item.profile.name).tag(Int64?.some(item.profile.id))
                    }
                }
                .frame(width: 150)
                .fixedSize()
                .accessibilityLabel("Customer filter")

                if model.tagsEnabled, !model.overviewByTag.isEmpty {
                    Picker("", selection: $model.tagFilter) {
                        Text("All tags").tag(String?.none)
                        ForEach(model.overviewByTag, id: \.label) { item in
                            Text(item.label).tag(String?.some(item.label))
                        }
                    }
                    .frame(width: 130)
                    .fixedSize()
                    .accessibilityLabel("Tag filter")
                }

                // Fixed size, otherwise this vertical line stretches the whole toolbar.
                Rectangle()
                    .fill(.separator)
                    .frame(width: 1, height: 22)

                Button {
                    addNewBlock()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("Add block")
                }
                .help("Add a new block")
                .disabled(model.profiles.isEmpty)

                Button {
                    duplicateSelectedEntry()
                } label: {
                    Image(systemName: "plus.on.rectangle")
                        .accessibilityLabel("Duplicate")
                }
                .help("Duplicate the selected block (⌘D)")
                .keyboardShortcut("d", modifiers: .command)
                .disabled(!canDuplicate)

                Button {
                    deleteSelectedEntry()
                } label: {
                    Image(systemName: "trash")
                        .accessibilityLabel("Delete")
                }
                .help("Delete the selected block (Delete or ⌘Delete)")
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!canDelete)
            }

            // The arrows flank the range so it is obvious they step the shown
            // period; kept apart from the Day/Week/Month picker they read as part
            // of it and the previous period was hard to find.
            HStack(spacing: 6) {
                Button {
                    model.shiftPeriod(-1)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help("Previous \(model.period.label.lowercased())")
                .accessibilityLabel("Previous \(model.period.label.lowercased())")

                Text(rangeLabel)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(minWidth: 190, alignment: .center)

                Button {
                    model.shiftPeriod(1)
                } label: {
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

    private var table: some View {
        Table(of: AppModel.EntryRow.self, selection: $selection) {
            TableColumn("Date") { Text(Formatting.day($0.entry.startedAt)) }.width(90)
            TableColumn("Start") { Text(Formatting.clock($0.entry.startedAt)) }.width(50)
            TableColumn("End") { Text($0.entry.endedAt.map(Formatting.clock) ?? "—") }.width(50)
            TableColumn("Break") { row in
                Text(row.breakDisplay > 0 ? Formatting.duration(row.breakDisplay) : "—")
                    .foregroundStyle(row.breakDisplay > 0 ? (row.breakIsAutomatic ? .secondary : .primary) : .secondary)
                    .help(row.breakIsAutomatic ? "Automatic break deduction for this customer" : "")
            }.width(50)
            TableColumn("Duration") { Text(Formatting.duration($0.durationDisplay)) }.width(60)
            TableColumn("Customer") { Text($0.profileName) }.width(min: 100, ideal: 120)
            TableColumn("Project") { Text($0.projectLabel) }.width(min: 160, ideal: 220)
            TableColumn("Amount") { row in
                Text(row.hourlyRateCents > 0 ? Formatting.money(cents: row.amountCents, currency: row.currency) : "—")
                    .foregroundStyle(row.hourlyRateCents > 0 ? .primary : .secondary)
            }.width(90)
            // Status and source share one column: `Table` allows at most ten, and
            // the break column is worth more than splitting these two.
            TableColumn("Status") { row in
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.entry.status.rawValue)
                        .foregroundStyle(row.entry.status == .open ? Color.orange : .primary)
                    Text(row.entry.source.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }.width(90)
            // Tags share the note column: `Table` allows at most ten, and tags are
            // the label on the note anyway. A conditional column needs macOS 14.4,
            // so the column always exists and only its content changes.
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
        } rows: {
            ForEach(model.overviewEntries) { row in
                TableRow(row)
                    .contextMenu {
                        Button("Edit") { selection = row.id }
                        Button("Duplicate") { duplicateSelectedEntry(row.id) }
                            .disabled(row.entry.status == .running)
                        Divider()
                        Button("Delete", role: .destructive) { requestDelete(row.id) }
                    }
            }
        }
        // Plain Delete only reaches here with the table as the first responder, so
        // Backspace in the note cannot wipe a whole row.
        .focusable()
        .onDeleteCommand { deleteSelectedEntry() }
        .scrollContentBackground(.hidden)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 16) {
                // lineLimit + fixedSize: these figures are the point of the footer,
                // so they must not wrap.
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

                ForEach(Array(model.overviewAmounts.enumerated()), id: \.offset) { _, total in
                    if total.amountCents > 0 {
                        Text("Amount \(Formatting.money(cents: total.amountCents, currency: total.currency))")
                            .font(.headline)
                            .lineLimit(1)
                            .fixedSize()
                            .help("Net hours × the customer's hourly rate, per currency")
                    }
                }

                Spacer()

                Button("Projects") {
                    model.projectsWindowProfileId = preferredProfileId
                        ?? model.projectsWindowProfileId
                        ?? model.profiles.first?.profile.id
                    NSApp.activateForUI()
                    openWindow(id: "projects")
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
                .frame(width: 160)
                .fixedSize()
            }

            // The per-project totals get their own line: in the row above they
            // were squeezed down to an unreadable fragment on a narrow window.
            if !model.overviewByProject.isEmpty {
                HStack(spacing: 12) {
                    ForEach(model.overviewByProject.prefix(4), id: \.label) { item in
                        Text("\(item.label): \(Formatting.duration(item.total))")
                            .lineLimit(1)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            // The per-tag totals, only once tags are switched on.
            if model.tagsEnabled, !model.overviewByTag.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "tag")
                    ForEach(model.overviewByTag.prefix(5), id: \.label) { item in
                        Text("\(item.label): \(Formatting.duration(item.total))")
                            .lineLimit(1)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            // The goal that fits the shown period, when one is set.
            if let goal = model.overviewGoal {
                HStack(spacing: 8) {
                    Image(systemName: goal.isReached ? "flag.checkered" : "target")
                    Text("\(model.period.goalLabel) goal \(goal.summary)")
                        .lineLimit(1)
                        .fixedSize()
                    ProgressView(value: goal.fraction)
                        .frame(width: 140)
                        .controlSize(.small)
                }
                .font(.callout)
                .foregroundStyle(goal.isReached ? Color.green : Color.secondary)
            }
        }
        .padding(10)
    }

    private var rangeLabel: String {
        let range = model.overviewRange
        let last = range.end.addingTimeInterval(-1)
        switch model.period {
        case .day: return Formatting.day(range.start)
        case .week, .month: return "\(Formatting.day(range.start)) to \(Formatting.day(last))"
        }
    }

    private var selectedRow: AppModel.EntryRow? {
        guard let selection else { return nil }
        return model.overviewEntries.first(where: { $0.id == selection })
    }

    /// A running block has no end yet and therefore cannot be copied.
    private var canDuplicate: Bool {
        selectedRow.map { $0.entry.status != .running } ?? false
    }

    private var canDelete: Bool { selectedRow != nil }

    /// The customer the current block or filter points at. `nil` means the user
    /// has not chosen one, so an action must ask instead of picking the first.
    private var preferredProfileId: Int64? {
        if let selectedRow { return selectedRow.entry.profileId }
        if let filter = model.profileFilter { return filter }
        return nil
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

    /// Exports exactly what the table shows: same period, customer and tag.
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

    /// A correction-form text field wins over the shortcuts, so ⌘D and ⌘Delete
    /// don't fire while the note is being edited.
    private var editingText: Bool {
        NSApp.keyWindow?.firstResponder is NSTextView
    }

    /// Duplicate from the keyboard or the buttons.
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

    /// Deleting is irreversible, so a confirmation first.
    private func requestDelete(_ id: Int64) {
        guard model.overviewEntries.contains(where: { $0.id == id }) else { return }
        deleteTarget = id
        confirmDelete = true
    }
}

/// Correction form for one block.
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
    @State private var confirmDelete = false
    @State private var hasBreak: Bool
    @State private var pauseStart: Date
    @State private var pauseEnd: Date

    init(
        model: AppModel,
        row: AppModel.EntryRow,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.row = row
        self.onClose = onClose
        _start = State(initialValue: Formatting.minute(row.entry.startedAt))
        _end = State(initialValue: Formatting.minute(row.entry.endedAt ?? row.entry.startedAt.addingTimeInterval(3600)))
        _hasEnd = State(initialValue: row.entry.endedAt != nil)
        _note = State(initialValue: row.entry.note ?? "")
        _tags = State(initialValue: Tags.text(row.entry.tags))
        _projectId = State(initialValue: row.entry.projectId)
        _kind = State(initialValue: row.entry.kind)

        // By default the customer's configured break around the middle (half an
        // hour when nothing is configured), so something sensible is there
        // immediately without the user having to calculate.
        let rule = model.breakRule(for: row.entry.profileId)
        let breakWindow = defaultBreak(
            start: Formatting.minute(row.entry.startedAt),
            end: Formatting.minute(row.entry.endedAt ?? row.entry.startedAt.addingTimeInterval(3600)),
            minutes: rule.enabled ? rule.minutes : 30
        )
        let recorded = row.entry.breakStartedAt != nil && row.entry.breakEndedAt != nil
        _hasBreak = State(initialValue: recorded)
        _pauseStart = State(initialValue: row.entry.breakStartedAt.map(Formatting.minute) ?? breakWindow.start)
        _pauseEnd = State(initialValue: row.entry.breakEndedAt.map(Formatting.minute) ?? breakWindow.end)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FormSection(title: "Block \(row.entry.id) — \(row.profileName)") {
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
                    FormFieldStacked(label: "Note") {
                        TextField("", text: $note, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                    }
                    if model.tagsEnabled {
                        FormField(label: "Tags") {
                            TextField("", text: $tags, prompt: Text("meeting, admin"))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    LabeledContent("Duration", value: Formatting.duration(netDuration))
                    LabeledContent("Source", value: row.entry.source.rawValue)
                }

                if row.entry.status == .open {
                    Text("This block is missing a credible end. Enter the end and save; the status will then be completed.")
                        .foregroundStyle(.orange)
                }

                if !canSave {
                    Text("The end must be after the start, and the break must fall within the block.")
                        .foregroundStyle(.orange)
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
        .confirmationDialog("Delete block \(row.entry.id)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                model.deleteEntry(id: row.entry.id)
                onClose()
            }
            Button("Cancel", role: .cancel) {}
        }
        // Switching the break on fills a sensible window within the block, so the
        // fields are usable right away.
        .onChange(of: hasBreak) { on in
            guard on, hasEnd, end > start else { return }
            let rule = model.breakRule(for: row.entry.profileId)
            let window = defaultBreak(start: start, end: end, minutes: rule.enabled ? rule.minutes : 30)
            pauseStart = window.start
            pauseEnd = window.end
        }
    }

    /// The end has to follow the start, and a switched-on break has to fall in
    /// between.
    private var canSave: Bool {
        guard !hasEnd || end >= start else { return false }
        guard hasBreak, hasEnd else { return true }
        return pauseStart >= start && pauseEnd <= end && pauseStart < pauseEnd
    }

    /// The shown duration already has the break taken off.
    private var netDuration: TimeInterval {
        guard hasEnd else { return row.entry.duration() }
        let span = max(0, end.timeIntervalSince(start))
        guard hasBreak else { return span }
        return max(0, span - max(0, pauseEnd.timeIntervalSince(pauseStart)))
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
            kind: kind
        )
    }
}

/// Add a block by hand, for example after sleep.
struct AddEntrySheet: View {
    @ObservedObject var model: AppModel
    let profileId: Int64
    var onClose: () -> Void

    @State private var start = Formatting.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var end = Formatting.calendar.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var note = ""
    @State private var tags = ""
    @State private var projectId: Int64?
    @State private var kind: EntryKind = .work
    @State private var hasBreak = false
    @State private var pauseStart: Date
    @State private var pauseEnd: Date

    init(model: AppModel, profileId: Int64, onClose: @escaping () -> Void) {
        self.model = model
        self.profileId = profileId
        self.onClose = onClose
        // The customer's configured break around the middle (half an hour when
        // nothing is configured), so a sensible default is there immediately
        // without the user having to calculate.
        let begin = Formatting.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        let finish = Formatting.calendar.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
        let rule = model.breakRule(for: profileId)
        let breakWindow = defaultBreak(start: begin, end: finish, minutes: rule.enabled ? rule.minutes : 30)
        _pauseStart = State(initialValue: breakWindow.start)
        _pauseEnd = State(initialValue: breakWindow.end)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FormSection(title: "Add block") {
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
        // With a changed start/end the break should still fall in the block.
        .onChange(of: hasBreak) { on in
            guard on, end > start else { return }
            let rule = model.breakRule(for: profileId)
            let window = defaultBreak(start: start, end: end, minutes: rule.enabled ? rule.minutes : 30)
            pauseStart = window.start
            pauseEnd = window.end
        }
    }

    /// The block must be positive, and a break must fall within it.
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
            kind: kind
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
