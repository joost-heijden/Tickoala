import Foundation

/// A day checked across every client: missing ends, overlapping blocks, very
/// short blocks, and gaps that can be given a destination after confirmation.
public struct DayReview: Sendable {
    public enum IssueKind: String, Sendable {
        case missingEnd
        case overlap
        case shortBlock
    }

    public struct Issue: Identifiable, Equatable, Sendable {
        public var id: String
        public var kind: IssueKind
        public var entryIds: [Int64]
        public var start: Date?
        public var end: Date?
        public var message: String
    }

    public struct Gap: Identifiable, Equatable, Sendable {
        public var id: String
        public var start: Date
        public var end: Date
        public var previousEntryIds: [Int64]
        public var nextEntryIds: [Int64]
        public var profileIds: [Int64]
        public var suggestedTitle: String?

        public var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
    }

    public enum Destination: Equatable, Sendable {
        case pause
        case internalWork(profileId: Int64, projectId: Int64?)
        case client(profileId: Int64, projectId: Int64?)

        public var isBillable: Bool {
            if case .client = self { return true }
            return false
        }
    }

    public var day: Date
    public var entries: [TimeEntry]
    public var issues: [Issue]
    public var gaps: [Gap]
    public var workedSeconds: TimeInterval
    public var nonBillableSeconds: TimeInterval

    public static func build(
        store: Store,
        day: Date,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) throws -> DayReview {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            return review(entries: [], day: start, now: now, calendar: calendar)
        }
        let entries = try store.entries(from: start, to: end)
        return review(entries: entries, day: start, now: now, calendar: calendar)
    }

    /// Pure review of a set of blocks for one day.
    public static func review(
        entries allEntries: [TimeEntry],
        day: Date,
        now: Date = Date(),
        calendar: Calendar = Formatting.calendar
    ) -> DayReview {
        let dayStart = calendar.startOfDay(for: day)
        let entries = allEntries.filter {
            calendar.isDate($0.startedAt, inSameDayAs: dayStart)
        }
        let blocks = entries.filter { $0.kind != .pause }
        let pauses = entries.filter { $0.kind == .pause }
        let worked = blocks.reduce(0) { $0 + $1.duration(now: now) }
        let nonBillable = blocks.filter { !$0.billable }.reduce(0) { $0 + $1.duration(now: now) }

        var issues: [Issue] = []
        for entry in blocks {
            let end = entry.endedAt ?? now
            if entry.status == .open || (entry.endedAt == nil && entry.status != .running) {
                issues.append(Issue(
                    id: "missing-\(entry.id)",
                    kind: .missingEnd,
                    entryIds: [entry.id],
                    start: entry.startedAt,
                    end: entry.endedAt,
                    message: "\(Formatting.clock(entry.startedAt)) has no credible end."
                ))
            }
            let duration = max(0, end.timeIntervalSince(entry.startedAt))
            if entry.endedAt != nil, duration > 0, duration < 5 * 60 {
                issues.append(Issue(
                    id: "short-\(entry.id)",
                    kind: .shortBlock,
                    entryIds: [entry.id],
                    start: entry.startedAt,
                    end: end,
                    message: "\(Formatting.clock(entry.startedAt)) is only \(Formatting.duration(duration)); check whether this is a real block."
                ))
            }
        }

        let sorted = blocks.sorted { $0.startedAt < $1.startedAt }
        for (index, first) in sorted.enumerated() {
            let firstEnd = first.endedAt ?? now
            for second in sorted[(index + 1)...] {
                let secondEnd = second.endedAt ?? now
                guard second.startedAt < firstEnd, secondEnd > first.startedAt else { continue }
                let overlapStart = max(first.startedAt, second.startedAt)
                let overlapEnd = min(firstEnd, secondEnd)
                issues.append(Issue(
                    id: "overlap-\(first.id)-\(second.id)",
                    kind: .overlap,
                    entryIds: [first.id, second.id],
                    start: overlapStart,
                    end: overlapEnd,
                    message: "Blocks overlap from \(Formatting.clock(overlapStart)) to \(Formatting.clock(overlapEnd))."
                ))
            }
        }

        var gaps: [Gap] = []
        if var lastEnd = sorted.first.map({ $0.endedAt ?? now }) {
            var lastIds = [sorted.first!.id]
            var lastProfile = sorted.first!.profileId
            for block in sorted.dropFirst() {
                let gapStart = lastEnd
                let gapEnd = block.startedAt
                if gapEnd.timeIntervalSince(gapStart) >= 5 * 60 {
                    let covered = pauses.contains { pause in
                        let pauseEnd = pause.endedAt ?? now
                        return pause.startedAt <= gapStart && pauseEnd >= gapEnd
                    }
                    if !covered {
                        var profiles = [lastProfile]
                        if block.profileId != lastProfile { profiles.append(block.profileId) }
                        gaps.append(Gap(
                            id: "gap-\(Int(gapStart.timeIntervalSince1970))-\(Int(gapEnd.timeIntervalSince1970))",
                            start: gapStart,
                            end: gapEnd,
                            previousEntryIds: lastIds,
                            nextEntryIds: [block.id],
                            profileIds: profiles,
                            suggestedTitle: nil
                        ))
                    }
                }
                let blockEnd = block.endedAt ?? now
                if blockEnd > lastEnd {
                    lastEnd = blockEnd
                    lastIds = [block.id]
                    lastProfile = block.profileId
                } else if blockEnd == lastEnd {
                    lastIds.append(block.id)
                }
            }
        }
        return DayReview(
            day: dayStart,
            entries: entries,
            issues: issues,
            gaps: gaps,
            workedSeconds: worked,
            nonBillableSeconds: nonBillable
        )
    }

    /// Creates the entry that fills a gap, only when called after confirmation.
    @discardableResult
    public static func fill(
        _ gap: Gap,
        with destination: Destination,
        store: Store,
        fallbackProfileId: Int64? = nil,
        note: String? = nil
    ) throws -> TimeEntry {
        let profileId: Int64
        let projectId: Int64?
        let kind: EntryKind
        let billable: Bool
        switch destination {
        case .pause:
            guard let fallback = gap.profileIds.first ?? fallbackProfileId else {
                throw TrackerError.invalidRange("choose a customer before adding a pause")
            }
            profileId = fallback
            projectId = nil
            kind = .pause
            billable = false
        case .internalWork(let id, let project):
            profileId = id
            projectId = project
            kind = .work
            billable = false
        case .client(let id, let project):
            profileId = id
            projectId = project
            kind = .work
            billable = true
        }
        return try store.createEntry(
            profileId: profileId,
            projectId: projectId,
            startedAt: gap.start,
            endedAt: gap.end,
            status: .completed,
            source: .manual,
            kind: kind,
            billable: billable,
            note: note
        )
    }
}
