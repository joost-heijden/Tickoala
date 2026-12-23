import EventKit
import SwiftUI
import TickoalaCore

/// Day check for every customer: flags overlaps, missing ends and very short
/// blocks, and lets a gap get a destination only after confirmation. Calendar
/// events are read locally and only used as suggestions.
struct DayReviewSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var agenda: [LocalAgendaEvent] = []
    @State private var agendaMessage: String?
    @State private var pendingGap: DayReview.Gap?

    private var day: Date {
        Formatting.calendar.startOfDay(for: model.anchor)
    }

    private var review: DayReview {
        model.dayReview(for: day)
    }

    var body: some View {
        let review = self.review
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Day check · \(Formatting.day(day))")
                        .font(.title3.bold())
                    Text("\(Formatting.duration(review.workedSeconds)) worked across all customers"
                         + (review.nonBillableSeconds > 0
                            ? " · \(Formatting.duration(review.nonBillableSeconds)) not billable"
                            : ""))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check calendar") { scanAgenda() }
                    .controlSize(.small)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let agendaMessage {
                        Text(agendaMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    issuesSection(review)
                    gapsSection(review)
                }
                .padding(14)
            }
        }
        .frame(width: 620, height: 540)
        .tickoalaWindowBackground()
        .sheet(item: $pendingGap) { gap in
            GapAssignmentSheet(
                model: model,
                gap: gap,
                suggestedTitle: suggestion(for: gap)?.title,
                initialProfileId: gap.profileIds.first,
                onDone: { pendingGap = nil }
            )
        }
    }

    @ViewBuilder
    private func issuesSection(_ review: DayReview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("To check")
                    .font(.headline)
                Spacer()
                Text(review.issues.isEmpty ? "Nothing unusual" : "\(review.issues.count) point\(review.issues.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(review.issues.isEmpty ? .secondary : .primary)
            }
            if review.issues.isEmpty {
                Text("No overlaps, missing ends or blocks shorter than five minutes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(review.issues) { issue in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: issue.kind == .overlap ? "square.on.square" : "exclamationmark.triangle.fill")
                        .foregroundStyle(issue.kind == .overlap ? Color.orange : Color.red)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(issue.message)
                            .font(.callout)
                        if let start = issue.start {
                            Text("Starts \(Formatting.clock(start))"
                                 + (issue.end.map { " · ends \(Formatting.clock($0))" } ?? ""))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let id = issue.entryIds.first {
                        Button("Open block") {
                            dismiss()
                            model.requestedEntryId = id
                        }
                        .controlSize(.small)
                    }
                }
                .padding(8)
                .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private func gapsSection(_ review: DayReview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Gaps")
                    .font(.headline)
                Spacer()
                Text("Nothing is filled without confirmation")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if review.gaps.isEmpty {
                Text("No gaps of five minutes or more between blocks.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(review.gaps) { gap in
                let suggestion = suggestion(for: gap)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: suggestion == nil ? "clock.badge.questionmark" : "calendar")
                        .foregroundStyle(suggestion == nil ? Color.secondary : Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Formatting.clock(gap.start))–\(Formatting.clock(gap.end)) · \(Formatting.duration(gap.seconds))")
                            .font(.callout)
                            .monospacedDigit()
                        if let suggestion {
                            Text("Agenda: \(suggestion.title) (\(Formatting.clock(suggestion.start))–\(Formatting.clock(suggestion.end)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Between two blocks; give it a destination if it was work or pause.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Assign…") { pendingGap = gap }
                        .controlSize(.small)
                }
                .padding(8)
                .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func suggestion(for gap: DayReview.Gap) -> LocalAgendaEvent? {
        agenda.first { event in
            event.start < gap.end && event.end > gap.start
        }
    }

    private func scanAgenda() {
        agendaMessage = "Reading the local calendar…"
        let store = EKEventStore()
        store.requestAccess(to: .event) { granted, error in
            DispatchQueue.main.async {
                guard granted else {
                    agendaMessage = error.map { "Calendar not available: \($0.localizedDescription)" }
                        ?? "Calendar access was not granted. You can allow it in System Settings → Privacy & Security → Calendars."
                    return
                }
                let calendar = Formatting.calendar
                guard let end = calendar.date(byAdding: .day, value: 1, to: day) else { return }
                let predicate = store.predicateForEvents(withStart: day, end: end, calendars: nil)
                agenda = store.events(matching: predicate).map { event in
                    LocalAgendaEvent(
                        start: event.startDate,
                        end: event.endDate,
                        title: event.title?.isEmpty == false ? event.title : "Busy"
                    )
                }.sorted { $0.start < $1.start }
                agendaMessage = agenda.isEmpty
                    ? "No calendar events on \(Formatting.day(day))."
                    : "\(agenda.count) calendar event\(agenda.count == 1 ? "" : "s") found locally; matching gaps are suggested below."
            }
        }
    }
}

private struct LocalAgendaEvent: Identifiable {
    let id = UUID()
    var start: Date
    var end: Date
    var title: String
}

/// Confirmation form for giving a gap a destination.
private struct GapAssignmentSheet: View {
    @ObservedObject var model: AppModel
    let gap: DayReview.Gap
    let suggestedTitle: String?
    let initialProfileId: Int64?
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss

    enum Kind: String, CaseIterable, Identifiable {
        case pause
        case internalWork
        case client
        var id: String { rawValue }
        var label: String {
            switch self {
            case .pause: return "Pause"
            case .internalWork: return "Internal work (not billed)"
            case .client: return "Customer work"
            }
        }
    }

    @State private var kind: Kind = .client
    @State private var profileId: Int64?
    @State private var projectId: Int64?
    @State private var note = ""
    @State private var loaded = false

    private var profiles: [Profile] { model.profiles.map(\.profile).filter(\.active) }

    private var projects: [Project] {
        guard let profileId else { return [] }
        return model.projects(for: profileId)
    }

    private var destination: DayReview.Destination {
        switch kind {
        case .pause: return .pause
        case .internalWork: return .internalWork(profileId: profileId ?? initialProfileId ?? 0, projectId: projectId)
        case .client: return .client(profileId: profileId ?? initialProfileId ?? 0, projectId: projectId)
        }
    }

    private var summary: String {
        let when = "\(Formatting.clock(gap.start))–\(Formatting.clock(gap.end))"
        switch kind {
        case .pause:
            return "Mark \(when) as a pause. It stays visible in the timeline and is not counted as worked or billed."
        case .internalWork:
            return "Add \(when) as non-billable work for \(profileName). It counts in the workweek, not on the invoice."
        case .client:
            return "Add \(when) as billable work for \(profileName)\(projectLabel)."
        }
    }

    private var profileName: String {
        guard let id = profileId ?? initialProfileId else { return "the customer" }
        return profiles.first { $0.id == id }?.name ?? "the customer"
    }

    private var projectLabel: String {
        guard let projectId, let project = projects.first(where: { $0.id == projectId }) else { return "" }
        return " · \(project.label)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Assign gap · \(Formatting.clock(gap.start))–\(Formatting.clock(gap.end))")
                .font(.headline)
            FormSection {
                Picker("Destination", selection: $kind) {
                    ForEach(Kind.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                if kind != .pause {
                    Picker("Customer", selection: Binding(
                        get: { profileId ?? initialProfileId },
                        set: { newValue in
                            profileId = newValue
                            projectId = newValue.flatMap { model.activeProjectId(for: $0) }
                        }
                    )) {
                        ForEach(profiles, id: \.id) { profile in
                            Text(profile.name).tag(Int64?.some(profile.id))
                        }
                    }
                    if kind == .client {
                        Picker("Project", selection: $projectId) {
                            Text("(no project)").tag(Int64?.none)
                            ForEach(projects) { project in
                                Text(project.label).tag(Int64?.some(project.id))
                            }
                        }
                    }
                }
                FormField(label: "Note", labelWidth: 50) {
                    TextField("", text: $note, prompt: Text(suggestedTitle ?? "optional"))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                }
            }
            Text(summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Confirm and add") {
                    let id = model.fillGap(
                        gap,
                        with: destination,
                        note: note.isEmpty ? nil : note
                    )
                    if id != nil { onDone() } else { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(kind != .pause && (profileId ?? initialProfileId) == nil)
            }
        }
        .padding(16)
        .frame(width: 460)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let preferred = initialProfileId ?? profiles.first?.id
            profileId = preferred
            projectId = preferred.flatMap { model.activeProjectId(for: $0) }
            if let suggestedTitle { note = suggestedTitle }
        }
    }
}
