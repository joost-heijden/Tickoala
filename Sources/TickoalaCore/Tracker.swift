import Foundation

public enum TrackerMode: String, Sendable {
    case working
    case paused
    case stopped
    case attention

    /// Label for the menu bar.
    public var label: String {
        switch self {
        case .working: return "Working"
        case .paused: return "Paused"
        case .stopped: return "Stopped"
        case .attention: return "Needs attention"
        }
    }

    public var symbol: String {
        switch self {
        case .working: return "record.circle"
        case .paused: return "pause.circle"
        case .stopped: return "stop.circle"
        case .attention: return "exclamationmark.triangle"
        }
    }
}

public struct ProfileStatus: Sendable {
    public var profile: Profile
    public var project: Project?
    public var mode: TrackerMode
    public var runningEntry: TimeEntry?
    public var pendingStopAt: Date?
    public var elapsedCurrent: TimeInterval
    /// Net, so after deducting the automatic break.
    public var todayTotal: TimeInterval
    public var weekTotal: TimeInterval
    /// Net hours booked in the current month, up to now. Grows while a block runs.
    public var monthTotal: TimeInterval
    /// Included-hours bundle for the current month and how much billable work
    /// has used it so far. Both zero when the client has no bundle.
    public var includedSeconds: TimeInterval = 0
    public var includedUsedSeconds: TimeInterval = 0
    /// What was automatically deducted today/this week; 0 if the rule is off.
    public var todayBreak: TimeInterval
    public var weekBreak: TimeInterval
    public var attention: String?

    /// Time left in this month's bundle before extra work starts; nil when the
    /// client has no bundle.
    public var includedRemainingSeconds: TimeInterval? {
        guard includedSeconds > 0 else { return nil }
        return max(0, includedSeconds - includedUsedSeconds)
    }

    /// This month's revenue at the customer's rate, for the running-total gimmick.
    public var monthAmountCents: Int { profile.amountCents(for: monthTotal) }
}

/// What reassigning the tail of a running block will do, shown before saving.
public struct ReassignPreview: Equatable, Sendable {
    public var originalEntryId: Int64
    public var fromProfileId: Int64
    public var fromProfileName: String
    public var fromProjectId: Int64?
    public var fromProjectLabel: String
    public var toProfileId: Int64
    public var toProfileName: String
    public var toProjectId: Int64?
    public var toProjectLabel: String
    public var startedAt: Date
    public var splitAt: Date
    public var now: Date
    public var originalSeconds: TimeInterval
    public var movedSeconds: TimeInterval
    public var totalBefore: TimeInterval
    public var totalAfter: TimeInterval
    public var keepsOriginalRunning: Bool
    public var warnings: [String]
}

/// The blocks created by a reassignment, enough to undo it in one step.
public struct ReassignResult: Equatable, Sendable {
    public var original: TimeEntry
    public var moved: TimeEntry
    public var continuing: TimeEntry
}

public struct TrackerStatus: Sendable {
    public var profiles: [ProfileStatus]
    public var primary: ProfileStatus?
    public var mode: TrackerMode
    public var openEntryCount: Int

    /// What is shown in the menu bar: the clock if something is running, otherwise a short status word.
    public var menuBarTitle: String {
        switch mode {
        case .working:
            return Formatting.duration(primary?.elapsedCurrent ?? 0)
        case .paused:
            return "Paused"
        case .attention:
            return "!"
        case .stopped:
            return "–"
        }
    }
}

/// All timer rules. The adapter and the menu bar app use exactly this logic.
public final class Tracker {
    public let store: Store

    public init(store: Store) {
        self.store = store
    }

    // MARK: - Context events

    /// Processes a start or stop signal from ControlPlane. Idempotent and always logged.
    @discardableResult
    public func handle(_ event: ContextEvent, now: Date = Date()) throws -> EventOutcome {
        let settings = try store.settings()

        // A stop whose workday is over is final first; only then this event.
        _ = try finalizePendingStops(now: now)

        let key = dedupeKey(for: event, window: settings.dedupeWindowSeconds)
        if try isRepeat(of: event, window: settings.dedupeWindowSeconds) {
            return .ignoredDuplicate
        }
        guard try store.recordEvent(event, dedupeKey: key, outcome: "pending", detail: nil) else {
            return .ignoredDuplicate
        }

        let outcome = try resolve(event, now: now)
        try store.updateEventOutcome(dedupeKey: key, outcome: label(for: outcome), detail: outcome.summary)
        return outcome
    }

    private func resolve(_ event: ContextEvent, now: Date) throws -> EventOutcome {
        guard let profile = try store.profile(context: event.context) else {
            return .ignoredUnknownContext
        }
        guard profile.active else { return .ignoredInactiveProfile }

        switch event.kind {
        case .start:
            return try handleStart(profile: profile, event: event, now: now)
        case .stop:
            return try handleStop(profile: profile, event: event, now: now)
        }
    }

    private func handleStart(profile: Profile, event: ContextEvent, now: Date) throws -> EventOutcome {
        let settings = try store.settings()
        var state = try store.state(profileId: profile.id)

        // The context came back while the pending stop is still open: the block
        // simply keeps running, no new block.
        if let pendingEntryId = state.pendingStopEntryId,
           let pending = try store.entry(id: pendingEntryId),
           pending.status == .running {
            state.pendingStopAt = nil
            state.pendingStopEntryId = nil
            try store.save(state)
            return .stopCancelled(entryId: pending.id)
        }

        if state.paused {
            return .pausedManually
        }

        if let running = try store.runningEntry(profileId: profile.id) {
            return .alreadyRunning(entryId: running.id)
        }

        // Leaving one customer and arriving at another: the block that was left
        // already saw its stop, so that stop is now final and the new block can
        // start cleanly. Two live contexts without a stop stay a conflict.
        if let other = try store.runningEntries().first(where: { $0.profileId != profile.id }) {
            let otherState = try store.state(profileId: other.profileId)
            if otherState.pendingStopEntryId == other.id {
                _ = try finalizePendingStop(profileId: other.profileId, now: now, force: true)
            } else {
                let otherProfile = try store.profile(id: other.profileId)
                let message = "Two work contexts active: \(otherProfile?.name ?? "unknown") is still running. Decide which one counts."
                try setAttention(message, on: [profile.id, other.profileId])
                return .conflict(runningProfileId: other.profileId)
            }
        }

        let activeProjects = try store.projects(profileId: profile.id, includeInactive: false)

        // Ask which project to work on when configured. Only useful with more than
        // one active project; otherwise there is nothing to choose.
        if activeProjects.count > 1, try shouldAskProject(profile: profile, now: now) {
            return .needsProjectChoice(profileId: profile.id, projectIds: activeProjects.map(\.id))
        }

        if let projectId = state.activeProjectId,
           let project = try store.project(id: projectId),
           project.active {
            let entry = try store.createEntry(
                profileId: profile.id,
                projectId: project.id,
                startedAt: settings.roundedStart(event.at),
                endedAt: nil,
                status: .running,
                source: event.source,
                note: nil
            )
            state.attention = nil
            try store.save(state)
            return .started(entryId: entry.id)
        }

        if activeProjects.count > 1 {
            return .needsProjectChoice(profileId: profile.id, projectIds: activeProjects.map(\.id))
        }

        try setAttention("Choose a project for \(profile.name) first.", on: [profile.id])
        return .needsProject(profileId: profile.id)
    }

    /// Should this arrival ask which project to work on? "First of the day" only
    /// asks while nothing was booked on this client yet, so the morning arrival
    /// asks and the rest of the day starts straight away.
    private func shouldAskProject(profile: Profile, now: Date) throws -> Bool {
        switch try store.settings().projectPrompt {
        case .never:
            return false
        case .everyArrival:
            return true
        case .firstOfDay:
            let start = Formatting.calendar.startOfDay(for: now)
            return try store.entries(from: start, to: now, profileId: profile.id).isEmpty
        }
    }

    private func handleStop(profile: Profile, event: ContextEvent, now: Date) throws -> EventOutcome {
        let settings = try store.settings()
        var state = try store.state(profileId: profile.id)
        guard let running = try store.runningEntry(profileId: profile.id) else {
            return .noRunningTimer
        }

        state.pendingStopAt = event.at
        state.pendingStopEntryId = running.id
        try store.save(state)

        // Within the same workday the block keeps running, so a return cancels
        // this pending stop and the block continues. Once the workday end is
        // reached the stop becomes final, with the signal time as the end.
        if try finalizePendingStop(profileId: profile.id, now: now, force: false) != nil {
            return .stopped(entryId: running.id)
        }
        return .stopScheduled(effectiveAt: settings.endOfWorkday(for: event.at))
    }

    // MARK: - Background work

    /// Closes stops whose workday is over. The end is the moment of the stop
    /// signal, not the moment of finalizing.
    @discardableResult
    public func finalizePendingStops(now: Date = Date()) throws -> [TimeEntry] {
        var closed: [TimeEntry] = []
        for profile in try store.profiles() {
            if let entry = try finalizePendingStop(profileId: profile.id, now: now, force: false) {
                closed.append(entry)
            }
        }
        return closed
    }

    /// Cancels a scheduled stop so the running block simply continues. Used when
    /// the user wants to keep the current project after a network change.
    public func cancelPendingStop(profileId: Int64) throws {
        var state = try store.state(profileId: profileId)
        state.pendingStopAt = nil
        state.pendingStopEntryId = nil
        try store.save(state)
    }

    /// Closes the pending stop of one profile. While `force` is false the block
    /// keeps running until the workday end, so a return within the day continues
    /// the same block. `force` is used when another project starts, which makes
    /// the stop final at once.
    private func finalizePendingStop(profileId: Int64, now: Date, force: Bool) throws -> TimeEntry? {
        var state = try store.state(profileId: profileId)
        guard let pendingAt = state.pendingStopAt else { return nil }
        let settings = try store.settings()
        // On a marked holiday or vacation day there is no workday to wait for, so
        // the stop is final right away.
        let nonWorking = try store.nonWorkingDay(pendingAt) != nil
        guard force || nonWorking || now >= settings.endOfWorkday(for: pendingAt) else { return nil }

        var closed: TimeEntry?
        if let entryId = state.pendingStopEntryId,
           let entry = try store.entry(id: entryId),
           entry.status == .running {
            let end = max(settings.roundedEnd(pendingAt), entry.startedAt)
            try store.updateEntry(id: entry.id, endedAt: .some(end), status: .completed)
            closed = try store.entry(id: entry.id)
        }
        state.pendingStopAt = nil
        state.pendingStopEntryId = nil
        try store.save(state)
        return closed
    }

    /// Closes blocks that were left running past the workday end of an earlier
    /// day, for example because the Mac slept or the app was closed. Without this
    /// the block runs into the night and is only closed (or questioned) the next
    /// morning. Today's block is left alone: the user may still be working.
    @discardableResult
    public func closeBlocksPastWorkday(now: Date = Date()) throws -> [TimeEntry] {
        let settings = try store.settings()
        var closed: [TimeEntry] = []
        for entry in try store.runningEntries() {
            guard !Formatting.calendar.isDate(now, inSameDayAs: entry.startedAt) else { continue }
            let cutoff = workdayCutoff(for: entry.startedAt, settings: settings)
            guard now >= cutoff else { continue }

            var state = try store.state(profileId: entry.profileId)
            let end: Date
            if state.pendingStopEntryId == entry.id, let pendingAt = state.pendingStopAt {
                end = min(settings.roundedEnd(pendingAt), cutoff)
            } else {
                end = cutoff
            }
            try store.updateEntry(id: entry.id, endedAt: .some(max(end, entry.startedAt)), status: .completed)
            state.pendingStopAt = nil
            state.pendingStopEntryId = nil
            try store.save(state)
            if let updated = try store.entry(id: entry.id) { closed.append(updated) }
        }
        return closed
    }

    /// The first workday end strictly after `start`. A block that began after the
    /// workday end (late-night work) gets the next day's workday end instead of a
    /// zero-length block.
    private func workdayCutoff(for start: Date, settings: TrackerSettings) -> Date {
        // A block on a holiday or vacation day is not cut off at the workday end;
        // without a stop signal it closes at the end of that day instead.
        if let _ = try? store.nonWorkingDay(start) {
            let dayStart = Formatting.calendar.startOfDay(for: start)
            return Formatting.calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        }
        let sameDay = settings.endOfWorkday(for: start)
        guard start >= sameDay else { return sameDay }
        let nextDay = Formatting.calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return settings.endOfWorkday(for: nextDay)
    }

    /// Flags implausibly long blocks (sleep, restart) as `open`, so the user can
    /// correct them. No end is invented.
    @discardableResult
    public func flagStaleEntries(now: Date = Date()) throws -> [TimeEntry] {
        let settings = try store.settings()
        var flagged: [TimeEntry] = []
        for entry in try store.runningEntries() {
            guard now.timeIntervalSince(entry.startedAt) > TimeInterval(settings.maxEntrySeconds) else { continue }
            var state = try store.state(profileId: entry.profileId)
            // A pending stop already knows where the block ends; it waits for the
            // workday to close, so it is not an implausible block.
            guard state.pendingStopEntryId != entry.id else { continue }
            try store.updateEntry(id: entry.id, status: .open)
            state.attention = "Block \(entry.id) has been running since \(Formatting.timestamp(entry.startedAt)) and needs correction."
            try store.save(state)
            if let updated = try store.entry(id: entry.id) { flagged.append(updated) }
        }
        return flagged
    }

    /// One maintenance round: finalize delayed stops and flag stuck blocks.
    public func tick(now: Date = Date()) throws {
        _ = try finalizePendingStops(now: now)
        _ = try closeBlocksPastWorkday(now: now)
        _ = try flagStaleEntries(now: now)
    }

    // MARK: - Projects

    /// Creates a project. If the profile has no active project yet, this becomes
    /// the active project — otherwise the tracker still wouldn't start on arrival.
    @discardableResult
    public func createProject(profileId: Int64, number: String, name: String, budgetMinutes: Int = 0) throws -> Project {
        let project = try store.createProject(profileId: profileId, number: number, name: name, budgetMinutes: budgetMinutes)
        if try store.state(profileId: profileId).activeProjectId == nil {
            _ = try selectProject(profileId: profileId, projectId: project.id)
        }
        return project
    }

    // MARK: - Manual control

    @discardableResult
    public func start(
        profileId: Int64,
        now: Date = Date(),
        source: EntrySource = .manual,
        kind: EntryKind = .work
    ) throws -> TimeEntry {
        var state = try store.state(profileId: profileId)
        if let running = try store.runningEntry(profileId: profileId) { return running }
        guard let projectId = state.activeProjectId, let project = try store.project(id: projectId) else {
            throw TrackerError.unknownProject("no active project for this profile")
        }
        // Starting a timer for another client switches: the old block closes at
        // the same moment the new one begins, so two timers never run unseen.
        for other in try store.runningEntries() where other.profileId != profileId {
            try store.updateEntry(
                id: other.id, endedAt: .some(max(now, other.startedAt)), status: .completed
            )
            var otherState = try store.state(profileId: other.profileId)
            otherState.pendingStopAt = nil
            otherState.pendingStopEntryId = nil
            otherState.paused = false
            try store.save(otherState)
        }
        // A paused client also gives way when another client starts; otherwise
        // the sidebar would keep showing a second, paused timer.
        for profile in try store.profiles(includeInactive: true) where profile.id != profileId {
            var otherState = try store.state(profileId: profile.id)
            if otherState.paused {
                otherState.paused = false
                try store.save(otherState)
            }
        }
        state.paused = false
        state.pendingStopAt = nil
        state.pendingStopEntryId = nil
        state.attention = nil
        try store.save(state)
        try store.clearTemporarySwitch()
        return try store.createEntry(
            profileId: profileId, projectId: project.id, startedAt: now, endedAt: nil,
            status: .running, source: source, kind: kind, note: nil
        )
    }

    /// Switches to another client while remembering where the interrupted work
    /// was. Stopping the other timer then offers to continue the earlier project.
    @discardableResult
    public func startTemporary(
        profileId: Int64,
        projectId: Int64? = nil,
        now: Date = Date()
    ) throws -> TimeEntry {
        var previous: (profileId: Int64, projectId: Int64?)?
        for entry in try store.runningEntries() where entry.profileId != profileId {
            previous = (entry.profileId, entry.projectId)
            break
        }
        if previous == nil {
            for profile in try store.profiles() where profile.id != profileId {
                let state = try store.state(profileId: profile.id)
                if state.paused {
                    previous = (profile.id, state.activeProjectId)
                    break
                }
            }
        }
        if let projectId {
            let project = try store.project(id: projectId)
            guard let project else { throw TrackerError.unknownProject(String(projectId)) }
            guard project.profileId == profileId else { throw TrackerError.unknownProject(String(projectId)) }
            var targetState = try store.state(profileId: profileId)
            targetState.activeProjectId = projectId
            try store.save(targetState)
        }
        let entry = try start(profileId: profileId, now: now)
        if let previous, previous.profileId != profileId {
            try store.saveTemporarySwitch(TemporarySwitch(
                fromProfileId: previous.profileId,
                fromProjectId: previous.projectId,
                toProfileId: profileId,
                createdAt: now
            ))
        }
        return entry
    }

    /// Continues the work remembered by the last temporary switch. Returns nil
    /// when there is nothing (or no longer anything) to resume.
    @discardableResult
    public func resumeTemporary(now: Date = Date()) throws -> TimeEntry? {
        guard let item = try store.temporarySwitch() else { return nil }
        try store.clearTemporarySwitch()
        guard let profile = try store.profile(id: item.fromProfileId), profile.active else { return nil }
        if let projectId = item.fromProjectId {
            guard let project = try store.project(id: projectId), project.active, project.profileId == profile.id else {
                return nil
            }
            var state = try store.state(profileId: profile.id)
            state.activeProjectId = project.id
            state.paused = false
            try store.save(state)
        }
        return try start(profileId: profile.id, now: now)
    }

    @discardableResult
    public func stop(profileId: Int64, now: Date = Date()) throws -> TimeEntry? {
        var state = try store.state(profileId: profileId)
        state.paused = false
        state.pendingStopAt = nil
        state.pendingStopEntryId = nil
        try store.save(state)
        guard let running = try store.runningEntry(profileId: profileId) else { return nil }
        try store.updateEntry(id: running.id, endedAt: .some(max(now, running.startedAt)), status: .completed)
        return try store.entry(id: running.id)
    }

    /// Pausing closes the running block; resuming starts a new block.
    @discardableResult
    public func pause(profileId: Int64, now: Date = Date()) throws -> TimeEntry? {
        var state = try store.state(profileId: profileId)
        let running = try store.runningEntry(profileId: profileId)
        if let running {
            try store.updateEntry(id: running.id, endedAt: .some(max(now, running.startedAt)), status: .completed)
        }
        state.paused = true
        state.pendingStopAt = nil
        state.pendingStopEntryId = nil
        try store.save(state)
        return running.flatMap { try? store.entry(id: $0.id) }
    }

    @discardableResult
    public func resume(profileId: Int64, now: Date = Date()) throws -> TimeEntry {
        var state = try store.state(profileId: profileId)
        state.paused = false
        try store.save(state)
        return try start(profileId: profileId, now: now)
    }

    /// Switches project. If a block is running, it is closed and a new block starts
    /// on the new project, so the time stays with the right project.
    @discardableResult
    public func selectProject(profileId: Int64, projectId: Int64, now: Date = Date()) throws -> TimeEntry? {
        guard let project = try store.project(id: projectId), project.profileId == profileId else {
            throw TrackerError.unknownProject(String(projectId))
        }
        var state = try store.state(profileId: profileId)
        let previousProjectId = state.activeProjectId
        state.activeProjectId = projectId
        if state.attention?.hasPrefix("Choose a project") == true { state.attention = nil }
        try store.save(state)

        guard let running = try store.runningEntry(profileId: profileId), previousProjectId != projectId else {
            return try store.runningEntry(profileId: profileId)
        }
        if now <= running.startedAt {
            // Switch within the same second: no empty block, just reattach.
            try store.updateEntry(id: running.id, projectId: .some(projectId))
            return try store.entry(id: running.id)
        }
        try store.updateEntry(id: running.id, endedAt: .some(now), status: .completed)
        return try store.createEntry(
            profileId: profileId, projectId: projectId, startedAt: now, endedAt: nil,
            status: .running, source: running.source, kind: running.kind, note: nil
        )
    }

    public func clearAttention(profileId: Int64) throws {
        var state = try store.state(profileId: profileId)
        state.attention = nil
        try store.save(state)
    }

    /// Takes discarded idle time off a block. Like the break deduction this is a
    /// calculation on top of the raw block: its start and end are not touched, so
    /// the idle time can always be reviewed. The amount is capped by what is left
    /// of the block after its recorded break, so a duration never goes negative.
    public func addIdle(entryId: Int64, seconds: TimeInterval) throws {
        guard let entry = try store.entry(id: entryId) else { throw TrackerError.unknownEntry(entryId) }
        let room = max(0, entry.grossDuration() - entry.breakDuration - entry.idleSeconds)
        let add = min(max(0, seconds), room)
        guard add > 0 else { return }
        try store.updateEntry(id: entryId, idleSeconds: entry.idleSeconds + add)
    }

    // MARK: - Reassigning the last minutes

    /// Describes splitting the running block at `splitAt`: the part before goes
    /// to the original client, the part after to the chosen client, and the
    /// original block continues running from `now`. Nothing is written.
    public func previewReassign(
        entryId: Int64? = nil,
        toProfileId: Int64,
        toProjectId: Int64? = nil,
        splitAt: Date,
        now: Date = Date()
    ) throws -> ReassignPreview {
        let runningEntries = try store.runningEntries()
        let entry: TimeEntry
        if let entryId {
            guard let match = runningEntries.first(where: { $0.id == entryId }) else {
                throw TrackerError.invalidRange("that block is not running")
            }
            entry = match
        } else if let first = runningEntries.first {
            entry = first
        } else {
            throw TrackerError.invalidRange("no running timer to split")
        }
        guard let fromProfile = try store.profile(id: entry.profileId),
              let toProfile = try store.profile(id: toProfileId) else {
            throw TrackerError.unknownProfile(String(toProfileId))
        }
        guard toProfile.active else {
            throw TrackerError.invalidRange("\(toProfile.name) is archived")
        }
        guard splitAt > entry.startedAt, splitAt < now else {
            throw TrackerError.invalidRange("the split time must fall between the block's start and now")
        }
        if let toProjectId {
            guard let project = try store.project(id: toProjectId), project.profileId == toProfileId else {
                throw TrackerError.unknownProject(String(toProjectId))
            }
        }
        let fromProject = try entry.projectId.flatMap { try store.project(id: $0) }
        var targetProjectId = toProjectId
        if targetProjectId == nil {
            targetProjectId = try store.state(profileId: toProfileId).activeProjectId
        }
        let toProject = try targetProjectId.flatMap { try store.project(id: $0) }
        let originalGross = splitAt.timeIntervalSince(entry.startedAt)
        let movedGross = now.timeIntervalSince(splitAt)
        let originalBreak = min(entry.breakDuration, originalGross)
        let idleBefore = min(entry.idleDuration(now: now), max(0, originalGross - originalBreak))
        let originalSeconds = max(0, originalGross - originalBreak - idleBefore)
        let totalBefore = entry.duration(now: now)
        let movedIdle = max(0, min(entry.idleDuration(now: now) - idleBefore, movedGross))
        let movedSeconds = max(0, movedGross - movedIdle)
        let totalAfter = originalSeconds + movedSeconds

        var warnings: [String] = []
        if entry.breakDuration > 0 {
            warnings.append("This block has a recorded break; it stays with the first part.")
        }
        if entry.idleSeconds > 0 {
            warnings.append("Discarded idle time is split so the net total stays the same.")
        }
        let others = try store.entries(from: splitAt, to: now.addingTimeInterval(1), profileId: toProfileId)
            .filter { $0.id != entry.id }
        let overlapping = others.filter { other in
            let end = other.endedAt ?? now
            return other.startedAt < now && end > splitAt && other.kind != .pause
        }
        if !overlapping.isEmpty {
            warnings.append("\(overlapping.count) existing block\(overlapping.count == 1 ? "" : "s") for \(toProfile.name) overlap this time; check for double counting.")
        }
        let issued = try store.issuedInvoices().filter { invoice in
            guard !invoice.isCredit,
                  invoice.profileId == entry.profileId || invoice.profileId == toProfileId else { return false }
            return invoice.periodStart < now && invoice.periodEnd > splitAt
        }
        for invoice in issued.prefix(2) {
            warnings.append("Invoice \(invoice.number) already covers part of this time; its frozen document stays unchanged, but the current draft will differ.")
        }
        return ReassignPreview(
            originalEntryId: entry.id,
            fromProfileId: entry.profileId,
            fromProfileName: fromProfile.name,
            fromProjectId: entry.projectId,
            fromProjectLabel: fromProject?.label ?? "(no project)",
            toProfileId: toProfile.id,
            toProfileName: toProfile.name,
            toProjectId: toProject?.id,
            toProjectLabel: toProject?.label ?? "(no project)",
            startedAt: entry.startedAt,
            splitAt: splitAt,
            now: now,
            originalSeconds: originalSeconds,
            movedSeconds: movedSeconds,
            totalBefore: totalBefore,
            totalAfter: totalAfter,
            keepsOriginalRunning: true,
            warnings: warnings
        )
    }

    /// Splits the running block: [start, splitAt) stays with the original
    /// project, [splitAt, now) moves to the chosen client, and the original
    /// project continues running from now. The whole split is one transaction.
    @discardableResult
    public func reassignRunning(
        entryId: Int64? = nil,
        toProfileId: Int64,
        toProjectId: Int64? = nil,
        splitAt: Date,
        now: Date = Date()
    ) throws -> ReassignResult {
        let preview = try previewReassign(
            entryId: entryId, toProfileId: toProfileId, toProjectId: toProjectId,
            splitAt: splitAt, now: now
        )
        guard let entry = try store.entry(id: preview.originalEntryId) else {
            throw TrackerError.unknownEntry(preview.originalEntryId)
        }
        return try store.database.transaction {
            let originalGross = splitAt.timeIntervalSince(entry.startedAt)
            let originalIdle = min(entry.idleSeconds, max(0, originalGross - entry.breakDuration))
            let remainingIdle = max(0, entry.idleSeconds - originalIdle)
            try store.updateEntry(
                id: entry.id,
                endedAt: .some(splitAt),
                idleSeconds: originalIdle,
                status: .completed
            )
            let moved = try store.createEntry(
                profileId: preview.toProfileId,
                projectId: preview.toProjectId,
                startedAt: splitAt,
                endedAt: now,
                idleSeconds: remainingIdle,
                tags: entry.tags,
                status: .completed,
                source: entry.source,
                kind: entry.kind,
                billable: entry.billable,
                note: entry.note
            )
            let continuing = try store.createEntry(
                profileId: entry.profileId,
                projectId: entry.projectId,
                startedAt: now,
                endedAt: nil,
                tags: entry.tags,
                status: .running,
                source: entry.source,
                kind: entry.kind,
                billable: entry.billable,
                note: entry.note
            )
            var state = try store.state(profileId: entry.profileId)
            if state.pendingStopEntryId == entry.id {
                state.pendingStopEntryId = continuing.id
            }
            try store.save(state)
            guard let updatedOriginal = try store.entry(id: entry.id) else {
                throw TrackerError.unknownEntry(entry.id)
            }
            return ReassignResult(original: updatedOriginal, moved: moved, continuing: continuing)
        }
    }

    // MARK: - Status

    /// The status of every active client. `includeTotals` can be turned off for
    /// the once-a-second clock: the mode and elapsed time stay exact while the
    /// day/week/month reports are only rebuilt on the slower content refresh.
    public func status(now: Date = Date(), includeTotals: Bool = true) throws -> TrackerStatus {
        var statuses: [ProfileStatus] = []

        for profile in try store.profiles(includeInactive: false) {
            let state = try store.state(profileId: profile.id)
            let running = try store.runningEntry(profileId: profile.id)
            let project = try state.activeProjectId.flatMap { try store.project(id: $0) }

            let mode: TrackerMode
            if state.attention != nil {
                mode = .attention
            } else if running != nil {
                mode = .working
            } else if state.paused {
                mode = .paused
            } else {
                mode = .stopped
            }

            let todayReport = includeTotals
                ? try Reporting.report(store: store, period: .day, containing: now, profileId: profile.id, now: now)
                : nil
            let weekReport = includeTotals
                ? try Reporting.report(store: store, period: .week, containing: now, profileId: profile.id, now: now)
                : nil
            let monthReport = includeTotals
                ? try Reporting.report(store: store, period: .month, containing: now, profileId: profile.id, now: now)
                : nil
            let agreementStart = profile.agreementStartedAt.map { Formatting.calendar.startOfDay(for: $0) }
            let agreementActive = agreementStart == nil || Formatting.calendar.startOfDay(for: now) >= agreementStart!
            let includedSeconds = agreementActive
                ? profile.includedSeconds(inMonthContaining: now)
                : 0
            var includedUsed: TimeInterval = 0
            if agreementActive, let monthReport {
                let monthRange = monthReport.range
                if let agreementStart, agreementStart > monthRange.start {
                    let bundleReport = try Reporting.report(
                        store: store,
                        range: DateRange(start: agreementStart, end: monthRange.end),
                        profileId: profile.id,
                        now: now
                    )
                    includedUsed = bundleReport.billableWorkSecondsByProfile[profile.id] ?? 0
                } else {
                    includedUsed = monthReport.billableWorkSecondsByProfile[profile.id] ?? 0
                }
            }
            statuses.append(ProfileStatus(
                profile: profile,
                project: project,
                mode: mode,
                runningEntry: running,
                pendingStopAt: state.pendingStopAt,
                elapsedCurrent: running?.duration(now: now) ?? 0,
                todayTotal: todayReport?.netTotal ?? 0,
                weekTotal: weekReport?.netTotal ?? 0,
                monthTotal: monthReport?.netTotal ?? 0,
                includedSeconds: includedSeconds,
                includedUsedSeconds: includedUsed,
                todayBreak: todayReport?.breakDeduction ?? 0,
                weekBreak: weekReport?.breakDeduction ?? 0,
                attention: state.attention
            ))
        }

        let primary = statuses.first(where: { $0.mode == .working })
            ?? statuses.first(where: { $0.mode == .attention })
            ?? statuses.first(where: { $0.mode == .paused })
            ?? statuses.first
        let overall: TrackerMode
        if statuses.contains(where: { $0.mode == .attention }) {
            overall = .attention
        } else {
            overall = primary?.mode ?? .stopped
        }

        return TrackerStatus(
            profiles: statuses,
            primary: primary,
            mode: overall,
            openEntryCount: try store.openEntries().count
        )
    }

    // MARK: - Helpers

    private func setAttention(_ message: String, on profileIds: [Int64]) throws {
        for profileId in profileIds {
            var state = try store.state(profileId: profileId)
            state.attention = message
            try store.save(state)
        }
    }

    private func dedupeKey(for event: ContextEvent, window: Int) -> String {
        let bucketSize = max(1, window)
        let bucket = Int(event.at.timeIntervalSince1970) / bucketSize
        return "\(event.context.lowercased())|\(event.kind.rawValue)|\(bucket)"
    }

    /// Catches repeats that fall just across a bucket boundary.
    private func isRepeat(of event: ContextEvent, window: Int) throws -> Bool {
        guard window > 0 else { return false }
        let at = Int64(event.at.timeIntervalSince1970)
        let rows = try store.database.query(
            """
            SELECT id FROM events
            WHERE kind = ? AND context_name = ? COLLATE NOCASE
              AND occurred_at > ? AND occurred_at <= ?
            LIMIT 1;
            """,
            [.text(event.kind.rawValue), .text(event.context), .int(at - Int64(window)), .int(at)]
        )
        return !rows.isEmpty
    }

    private func label(for outcome: EventOutcome) -> String {
        switch outcome {
        case .started: return "started"
        case .alreadyRunning: return "already_running"
        case .ignoredDuplicate: return "duplicate"
        case .ignoredUnknownContext: return "unknown_context"
        case .ignoredInactiveProfile: return "inactive_profile"
        case .needsProject: return "needs_project"
        case .needsProjectChoice: return "needs_project_choice"
        case .conflict: return "conflict"
        case .stopScheduled: return "stop_scheduled"
        case .stopped: return "stopped"
        case .stopCancelled: return "stop_cancelled"
        case .noRunningTimer: return "no_running_timer"
        case .pausedManually: return "paused"
        }
    }
}
