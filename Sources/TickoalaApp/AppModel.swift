import AppKit
import Combine
import CoreGraphics
import Foundation
import SwiftUI
import TickoalaCore

/// Holds the status that the menu bar and the overview show. Reads from SQLite
/// every time, so changes made through the adapter command show up immediately.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var status: TrackerStatus?
    @Published private(set) var projectsPerProfile: [Int64: [Project]] = [:]
    @Published private(set) var allProjectsPerProfile: [Int64: [Project]] = [:]
    @Published var errorMessage: String?

    /// Is there a project or block change that Cmd+Z can take back?
    @Published private(set) var canUndo = false
    /// Is there a change that Shift+Cmd+Z can put back?
    @Published private(set) var canRedo = false

    /// Which customer the Customers window shows and where the Projects open.
    @Published var selectedCustomerId: Int64?
    /// The customer the Projects window shows. Kept apart from the Customers
    /// selection, so opening projects for one customer never retargets another
    /// window that is already open.
    @Published var projectsWindowProfileId: Int64?
    /// Set when a task route wants the new-customer form opened straight away.
    @Published var wantsNewCustomerForm = false
    /// The customer shown in the detached customer window, so a second window can
    /// show a different customer than the list.
    @Published var detachedCustomerId: Int64?
    /// Every customer, including archived ones, for the management list and for
    /// keeping an archived customer reachable.
    @Published private(set) var allProfiles: [Profile] = []

    /// Detect presence from the network name or from the Mac's location.
    @Published var presenceSource: PresenceSource = .wifi {
        didSet {
            guard presenceSource != oldValue else { return }
            UserDefaults.standard.set(presenceSource.rawValue, forKey: Self.presenceSourceKey)
            wifi.source = presenceSource
            currentLocationProfileId = nil
            refresh()
        }
    }
    private static let presenceSourceKey = "presence-source"

    /// Gimmick: show the current month's revenue next to the menu bar icon. Off
    /// by default; the option lives in Settings.
    @Published var showEarningsInIcon = false {
        didSet {
            guard showEarningsInIcon != oldValue else { return }
            UserDefaults.standard.set(showEarningsInIcon, forKey: Self.showEarningsInIconKey)
        }
    }
    private static let showEarningsInIconKey = "menu-bar-earnings"

    /// Show the running timer's elapsed time next to the menu bar icon, so the
    /// clock is readable without opening the menu. Off by default.
    @Published var showTimerInIcon = false {
        didSet {
            guard showTimerInIcon != oldValue else { return }
            UserDefaults.standard.set(showTimerInIcon, forKey: Self.showTimerInIconKey)
        }
    }
    private static let showTimerInIconKey = "menu-bar-timer"

    /// Once a week, show a short review of the week that just ended. Off by
    /// default; the option lives in Settings.
    @Published var weeklySummaryEnabled = false {
        didSet {
            guard weeklySummaryEnabled != oldValue else { return }
            UserDefaults.standard.set(weeklySummaryEnabled, forKey: Self.weeklySummaryEnabledKey)
        }
    }
    private static let weeklySummaryEnabledKey = "weekly-summary-enabled"

    /// Also email the weekly review to yourself, over the invoice SMTP settings.
    @Published var weeklySummaryEmail = false {
        didSet {
            guard weeklySummaryEmail != oldValue else { return }
            UserDefaults.standard.set(weeklySummaryEmail, forKey: Self.weeklySummaryEmailKey)
        }
    }
    private static let weeklySummaryEmailKey = "weekly-summary-email"

    /// Set once a week with the review; the app delegate turns it into a
    /// notification.
    @Published private(set) var weeklySummaryNotice: WeeklySummaryNotice?

    /// Gimmick: show the current month's revenue per customer in the menu.
    @Published var showEarningsInMenu = false {
        didSet {
            guard showEarningsInMenu != oldValue else { return }
            UserDefaults.standard.set(showEarningsInMenu, forKey: Self.showEarningsInMenuKey)
        }
    }
    private static let showEarningsInMenuKey = "menu-earnings"

    /// End of the workday in minutes since midnight. A block that gets no signal
    /// (the Mac slept, the app was closed) is closed here rather than running on.
    @Published var workdayEndMinutes = TrackerSettings.default.workdayEndMinutes {
        didSet {
            guard workdayEndMinutes != oldValue else { return }
            persistSetting(key: "workday-end-minutes", value: workdayEndMinutes)
        }
    }

    /// Start of the workday in minutes since midnight. Automatic check-ins within
    /// half an hour of it are recorded as this time.
    @Published var workdayStartMinutes = TrackerSettings.default.workdayStartMinutes {
        didSet {
            guard workdayStartMinutes != oldValue else { return }
            persistSetting(key: "workday-start-minutes", value: workdayStartMinutes)
        }
    }

    /// When an automatic start at a client asks which project to work on.
    @Published var projectPrompt = TrackerSettings.default.projectPrompt {
        didSet {
            guard projectPrompt != oldValue else { return }
            persistSetting(key: "project-prompt", value: projectPrompt.rawValue)
        }
    }

    /// Warn once when a project's hour budget reaches 80% and once at 100%. Off
    /// by default: a budget on its own only shows the burn-down, this adds a
    /// notification, so setting a budget never forces a warning on you.
    @Published var showBudgetWarnings = TrackerSettings.default.budgetWarningsEnabled {
        didSet {
            guard showBudgetWarnings != oldValue else { return }
            persistSetting(key: "budget-warnings", value: showBudgetWarnings ? 1 : 0)
        }
    }

    /// Minutes without keyboard or mouse input before Tickoala treats the return
    /// as a question: discard that time or keep it? Zero turns the check off.
    @Published var idleThresholdMinutes = TrackerSettings.default.idleThresholdMinutes {
        didSet {
            guard idleThresholdMinutes != oldValue else { return }
            persistSetting(key: "idle-threshold-minutes", value: idleThresholdMinutes)
            idleStartedAt = nil
        }
    }

    /// Whether tags are shown and editable. Off by default; the tag field,
    /// overview column, tag breakdown and filter stay hidden until it is on.
    @Published var tagsEnabled = TrackerSettings.default.tagsEnabled {
        didSet {
            guard tagsEnabled != oldValue else { return }
            persistSetting(key: "tags-enabled", value: tagsEnabled ? 1 : 0)
            if !tagsEnabled { tagFilter = nil }
        }
    }

    /// How much to work on a day, in minutes, across all clients. Zero is off.
    @Published var dailyGoalMinutes = TrackerSettings.default.dailyGoalMinutes {
        didSet {
            guard dailyGoalMinutes != oldValue else { return }
            persistSetting(key: "daily-goal-minutes", value: dailyGoalMinutes)
        }
    }

    /// How much to work in a week, in minutes, across all clients. Zero is off.
    @Published var weeklyGoalMinutes = TrackerSettings.default.weeklyGoalMinutes {
        didSet {
            guard weeklyGoalMinutes != oldValue else { return }
            persistSetting(key: "weekly-goal-minutes", value: weeklyGoalMinutes)
        }
    }

    /// The tag the overview is filtered on, or `nil` for all blocks. Only used
    /// when tags are enabled.
    @Published var tagFilter: String?

    // Overview window
    @Published var period: ReportPeriod = .day {
        didSet { reloadOverview() }
    }
    @Published var anchor: Date = Date() {
        didSet { reloadOverview() }
    }
    @Published var profileFilter: Int64? {
        didSet { reloadOverview() }
    }
    /// The calendar day the anchor was last on while it followed "today". The
    /// overview has to move along when the clock passes midnight, otherwise it
    /// keeps showing yesterday while the week totals already include today.
    private var anchorDay = Formatting.calendar.startOfDay(for: Date())
    @Published private(set) var overviewEntries: [EntryRow] = []
    /// Net hours of the shown period, after the automatic break deduction.
    @Published private(set) var overviewTotal: TimeInterval = 0
    /// The automatic break deduction over the shown period, so the overview can
    /// show why the total is lower than the sum of the blocks.
    @Published private(set) var overviewBreak: TimeInterval = 0
    @Published private(set) var overviewByProject: [ProjectTotal] = []
    @Published private(set) var overviewByProfile: [ProfileTotal] = []
    @Published private(set) var overviewByTag: [ProjectTotal] = []
    /// Net seconds per kind (work, travel, commute) in the shown selection.
    @Published private(set) var overviewByKind: [EntryKind: TimeInterval] = [:]
    /// Every tag present in the shown period and customer, regardless of the
    /// active tag filter, so a filter never becomes invisible.
    @Published private(set) var overviewTagOptions: [String] = []
    /// Currencies present in the shown rows, so the chart uses the same money as
    /// the footer instead of a different client's currency.
    @Published private(set) var overviewCurrencies: [Currency] = []
    /// The total over every customer and tag for the shown period, so the
    /// personal goal stays stable while one customer is selected.
    @Published private(set) var overviewOverallTotal: TimeInterval = 0
    /// The currency the user picked for the chart when the selection has several.
    @Published var preferredChartCurrency: Currency?
    /// Net hours per day, for the chart. Each day carries its per-project split,
    /// so the chart can show one total bar per day or a stacked one.
    @Published private(set) var overviewByDayProject: [DayProjectTotal] = []
    /// Net seconds per weekday and hour of day, for the heatmap.
    @Published private(set) var heatmapCells: [HeatmapCell] = []
    /// The amount per currency in the shown period, never mixed into one total.
    @Published private(set) var overviewAmounts: [CurrencyAmount] = []

    /// Burn-down per project that has a budget, keyed by project id. Empty when
    /// no budget is set anywhere, so the feature is invisible by default.
    @Published private(set) var projectBudgets: [Int64: ProjectBudget] = [:]
    /// Set when a project crosses the 80% or 100% threshold; the app delegate
    /// turns it into a notification. Only assigned on a fresh crossing.
    @Published private(set) var budgetAlert: BudgetAlert?
    @Published private(set) var nonWorkingDays: [NonWorkingDay] = []

    /// Source of the start/stop signals: the app watches the Wi-Fi network itself.
    let wifi = WifiWatcher()
    /// Checks whether a newer release exists. The existing timer drives the check.
    let updateChecker = UpdateChecker()
    /// Controls the login item, shown in the welcome screen.
    let launchAtLogin = LaunchAtLogin()
    /// What the last network signal produced, for explanation in the menu.
    @Published private(set) var lastWifiOutcome: String?
    /// An arrival where the organization has multiple active projects.
    @Published private(set) var pendingWifiProjectSelection: WifiProjectSelection?
    /// A network change while a block runs elsewhere: continue or start new?
    @Published private(set) var pendingNetworkSwitch: NetworkSwitch?

    /// A stretch of idle time on a running block that the user has to rule on:
    /// discard it from the block or keep it. Nothing is changed until answered.
    @Published private(set) var pendingIdle: PendingIdle?
    /// When the current stretch of being away began; cleared on return.
    private var idleStartedAt: Date?

    /// Set on the first weekday of the month when there are hours to invoice; the
    /// menu bar label watches it and opens the invoices window once.
    @Published private(set) var shouldOpenInvoices = false

    /// Set when the Dock icon is clicked while the app runs; the menu bar label
    /// watches it and brings the Settings window up once.
    @Published private(set) var shouldOpenSettings = false

    /// Set once a day when an invoice has passed its due date; the app delegate
    /// turns it into a notification.
    @Published private(set) var overdueAlert: OverdueAlert?

    private var tracker: Tracker?
    private var timer: Timer?
    /// The last `PRAGMA data_version`, to detect a write from the CLI or
    /// Shortcuts without rebuilding every report every second.
    private var lastDataVersion: Int64 = 0
    private var lastFullRefresh = Date.distantPast
    /// The last error caused by reading, so a successful refresh only clears its
    /// own error and not a message from an action the user has to see.
    private var lastReadError: String?
    private var wifiObserver: AnyCancellable?
    private var updateObserver: AnyCancellable?
    private var loginObserver: AnyCancellable?
    private var wakeObserver: AnyCancellable?

    /// Unsaved corrections for one block, kept on the model so switching rows,
    /// tabs, Escape or closing the detail keeps the draft instead of throwing it
    /// away without a word.
    struct EntryDraft: Equatable {
        var start: Date
        var end: Date
        var hasEnd: Bool
        var note: String
        var tags: String
        var projectId: Int64?
        var kind: EntryKind
        var billable: Bool = true
        var hasBreak: Bool
        var pauseStart: Date
        var pauseEnd: Date
    }

    /// Drafts keyed by block id. Removed when saved or discarded.
    @Published var entryDrafts: [Int64: EntryDraft] = [:]

    struct EntryRow: Identifiable {
        var entry: TimeEntry
        var profileName: String
        var projectLabel: String
        var hourlyRateCents: Int
        var currency: Currency
        /// The break the row shows: the block's own break, or the customer's
        /// automatic deduction for the day when the block has none.
        var breakDisplay: TimeInterval = 0
        /// Is `breakDisplay` the automatic deduction rather than a recorded break?
        var breakIsAutomatic: Bool = false
        /// Duration to show: the worked time, with the automatic deduction for the
        /// day taken off the row that carries it.
        var durationDisplay: TimeInterval = 0
        var id: Int64 { entry.id }

        /// Amount of this block at the customer's rate, on the shown (net) duration.
        var amountCents: Int {
            guard hourlyRateCents > 0 else { return 0 }
            return Int((durationDisplay / 3600 * Double(hourlyRateCents)).rounded())
        }
    }

    /// One day's hours and amount for one project, the unit the chart plots. The
    /// chart shows either `seconds` or `cents`, so both travel together.
    struct DayProjectTotal: Identifiable, Equatable {
        var day: Date
        var project: String
        var seconds: TimeInterval
        /// The amount at the client's rate, in cents, for the same hours.
        var cents: Int
        /// The currency of `cents`; currencies are never added together.
        var currency: Currency
        var id: String { "\(day.timeIntervalSince1970)-\(project)-\(currency.rawValue)" }
    }

    struct WifiProjectSelection: Equatable {
        var profileId: Int64
        var ssid: String
        var eventAt: Date
        var source: EntrySource
        var projects: [Project]
    }

    /// A change to another network while a block is running elsewhere. The user
    /// decides whether the current project simply continues or a new block starts.
    struct NetworkSwitch: Equatable {
        var runningProfileId: Int64
        var runningLabel: String
        var context: String
        var event: ContextEvent
    }

    /// A stretch of idle time on a running block, waiting for the user to say
    /// whether it counts as work.
    /// Where a temporary switch came from, shown as a one-click "Continue
    /// with…" offer once the other timer has stopped.
    struct TemporarySuggestion: Equatable, Identifiable {
        var fromProfileId: Int64
        var fromProjectId: Int64?
        var toProfileId: Int64
        var fromName: String
        var fromProjectLabel: String

        var id: Int64 { fromProfileId }
        var label: String { "\(fromName) · \(fromProjectLabel)" }
    }

    struct PendingIdle: Equatable {
        var entryId: Int64
        var profileId: Int64
        var startedAt: Date
        var endedAt: Date
        var seconds: TimeInterval
    }

    /// The week-in-review notice: a title and a short body.
    struct WeeklySummaryNotice: Equatable {
        var title: String
        var body: String
    }

    /// An unpaid invoice that has passed its due date, announced once a day.
    struct OverdueAlert: Equatable {
        var count: Int
        var oldestNumber: String
        var customerName: String
        var daysLate: Int

        var body: String {
            let days = daysLate == 1 ? "1 day" : "\(daysLate) days"
            if count == 1 {
                return "Invoice \(oldestNumber) for \(customerName) is \(days) overdue."
            }
            return "\(count) invoices are unpaid; the oldest, \(oldestNumber) for \(customerName), is \(days) overdue."
        }
    }

    /// A project that just crossed its 80% or 100% budget threshold.
    struct BudgetAlert: Equatable {
        var profileId: Int64
        var projectLabel: String
        var customerName: String
        var level: ProjectBudget.Level
        var budgetSeconds: TimeInterval
        var usedSeconds: TimeInterval

        var title: String {
            level == .exceeded ? "Project budget reached" : "Project budget at 80%"
        }

        var body: String {
            let used = Formatting.duration(usedSeconds)
            let total = Formatting.duration(budgetSeconds)
            let tail = level == .exceeded ? "Over budget." : "\(Formatting.duration(max(0, budgetSeconds - usedSeconds))) left."
            return "\(customerName) · \(projectLabel): \(used) of \(total) used. \(tail)"
        }
    }

    init() {
        Self.migrateOldPreferences()
        restoreInvoiceDrafts()
        do {
            tracker = Tracker(store: try Store(path: try Store.defaultDatabasePath()))
        } catch {
            errorMessage = "Cannot open the database: \(error)"
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickClock() }
        }

        // Restore the chosen detection source before the watcher starts.
        presenceSource = PresenceSource(rawValue: UserDefaults.standard.string(forKey: Self.presenceSourceKey) ?? "") ?? .wifi
        wifi.source = presenceSource

        // Both revenue gimmicks are off unless the user ticked them in Settings.
        showEarningsInIcon = UserDefaults.standard.bool(forKey: Self.showEarningsInIconKey)
        showEarningsInMenu = UserDefaults.standard.bool(forKey: Self.showEarningsInMenuKey)
        showTimerInIcon = UserDefaults.standard.bool(forKey: Self.showTimerInIconKey)
        weeklySummaryEnabled = UserDefaults.standard.bool(forKey: Self.weeklySummaryEnabledKey)
        weeklySummaryEmail = UserDefaults.standard.bool(forKey: Self.weeklySummaryEmailKey)
        // Restore the workday end from the database.
        if let settings = try? tracker?.store.settings() {
            workdayEndMinutes = settings.workdayEndMinutes
            workdayStartMinutes = settings.workdayStartMinutes
            projectPrompt = settings.projectPrompt
            showBudgetWarnings = settings.budgetWarningsEnabled
            idleThresholdMinutes = settings.idleThresholdMinutes
            tagsEnabled = settings.tagsEnabled
            dailyGoalMinutes = settings.dailyGoalMinutes
            weeklyGoalMinutes = settings.weeklyGoalMinutes
        }
        // A coordinate only becomes a signal when it is near a stored location.
        wifi.resolveLocationContext = { [weak self] latitude, longitude in
            self?.locationContext(latitude: latitude, longitude: longitude)
        }

        // Every Wi-Fi network change becomes a normal context signal; the tracker
        // decides for itself whether anything should happen.
        wifi.onEvent = { [weak self] event in
            self?.handle(event)
        }
        // The watcher publishes separately from this model, so pass it on to the views.
        wifiObserver = wifi.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        // The same for the update check, so the menu updates immediately.
        updateObserver = updateChecker.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        // And for the login item, so the welcome screen reflects the real status.
        loginObserver = launchAtLogin.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        // After the Mac wakes from sleep the network often did not change, so the
        // watcher's poll sees nothing new. Re-evaluate it so a wake at a client
        // can still ask which project to work on.
        wakeObserver = NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in self?.handleWake() }
            }
        wifi.start()
    }

    /// The app used `local.tickoala.app` before the bundle id had to change for
    /// macOS 26's menu bar administration. Carry the handful of preferences over
    /// once, so the detection source and the update switch are not silently lost.
    private static func migrateOldPreferences() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "migrated-bundle-id") else { return }
        defaults.set(true, forKey: "migrated-bundle-id")
        guard let old = UserDefaults(suiteName: "local.tickoala.app") else { return }
        for key in ["presence-source", "update-check-disabled", "invoice-reminder-shown", "welcome-seen"] {
            if defaults.object(forKey: key) == nil, let value = old.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
    }

    private struct InvoiceDraftStore: Codable {
        var po: [String: String]
        var email: [String: String]
        var csv: [String: Bool]
        var hoursPDF: [String: Bool]
    }

    /// Draft inputs per customer and exact period survive quitting as well as tab
    /// switches. Kept in UserDefaults because it is unsaved UI state, not data.
    private func persistInvoiceDrafts() {
        let store = InvoiceDraftStore(
            po: invoiceDraftPO, email: invoiceDraftEmail,
            csv: invoiceDraftAttachCSV, hoursPDF: invoiceDraftAttachHoursPDF
        )
        guard let data = try? JSONEncoder().encode(store) else { return }
        UserDefaults.standard.set(data, forKey: Self.invoiceDraftsKey)
    }

    private func restoreInvoiceDrafts() {
        guard let data = UserDefaults.standard.data(forKey: Self.invoiceDraftsKey),
              let store = try? JSONDecoder().decode(InvoiceDraftStore.self, from: data) else { return }
        invoiceDraftPO = store.po
        invoiceDraftEmail = store.email
        invoiceDraftAttachCSV = store.csv
        invoiceDraftAttachHoursPDF = store.hoursPDF
    }

    /// Stores a setting in the database, so the tracker reads the same value.
    private func persistSetting(key: String, value: Int) {
        guard let tracker else { return }
        do {
            try tracker.store.setSetting(key: key, value: value)
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// After the Mac wakes from sleep: re-check the network. Only relevant when
    /// Tickoala is set to ask for a project; otherwise waking must not restart
    /// tracking by itself.
    private func handleWake() {
        guard projectPrompt != .never else { return }
        wifi.recheckAfterWake()
    }

    /// Processes a network signal. A start on another network while a block runs
    /// is not applied silently: the user first chooses continue or start new.
    private func handle(_ event: ContextEvent) {
        guard let tracker else { return }
        // A block left running past the workday end (Mac slept, app closed) is
        // closed first, so a morning arrival starts fresh instead of asking whether
        // the block from yesterday should continue.
        _ = try? tracker.closeBlocksPastWorkday()
        if event.kind == .start, let pending = networkSwitchChoice(for: event, tracker: tracker) {
            pendingNetworkSwitch = pending
            lastWifiOutcome = "\(Formatting.clock(event.at))  \(displayContext(event.context)) start: waiting for your choice"
            refresh()
            return
        }
        process(event)
    }

    /// Applies a signal the normal way; the tracker decides what happens.
    private func process(_ event: ContextEvent) {
        guard let tracker else { return }
        do {
            let outcome = try tracker.handle(event)
            lastWifiOutcome = "\(Formatting.clock(event.at))  \(displayContext(event.context)) \(event.kind.rawValue): \(outcome.summary)"

            switch outcome {
            case .needsProjectChoice(let profileId, let projectIds):
                let projects = projectIds.compactMap { try? tracker.store.project(id: $0) }
                if projects.count > 1 {
                    pendingWifiProjectSelection = WifiProjectSelection(
                        profileId: profileId,
                        ssid: displayContext(event.context),
                        eventAt: event.at,
                        source: event.source,
                        projects: projects
                    )
                }
            default:
                pendingWifiProjectSelection = nil
            }

            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// A change to another network while a block runs elsewhere needs a choice.
    private func networkSwitchChoice(for event: ContextEvent, tracker: Tracker) -> NetworkSwitch? {
        guard let running = try? tracker.store.runningEntries().first else { return nil }
        // Same customer (roaming) continues silently and automatically.
        if let newProfile = try? tracker.store.profile(context: event.context),
           newProfile.id == running.profileId {
            return nil
        }
        let runningProfile = try? tracker.store.profile(id: running.profileId)
        let project = running.projectId.flatMap { try? tracker.store.project(id: $0) }
        return NetworkSwitch(
            runningProfileId: running.profileId,
            runningLabel: "\(runningProfile?.name ?? "?") · \(project?.label ?? "no project")",
            context: event.context,
            event: event
        )
    }

    /// Keep the current block running after a network change: undo the scheduled
    /// stop and ignore the new network.
    func keepRunningAfterNetworkSwitch() {
        guard let pending = pendingNetworkSwitch, let tracker else { return }
        do {
            try tracker.cancelPendingStop(profileId: pending.runningProfileId)
            pendingNetworkSwitch = nil
            lastWifiOutcome = "\(Formatting.clock(pending.event.at))  \(displayContext(pending.context)) start: kept running"
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Confirm the switch: close the old block at the event time and start on
    /// the new network at that same moment.
    func startNewBlockAfterNetworkSwitch() {
        guard let pending = pendingNetworkSwitch, let tracker else { return }
        pendingNetworkSwitch = nil
        if let running = try? tracker.store.runningEntry(profileId: pending.runningProfileId) {
            let end = max(pending.event.at, running.startedAt)
            try? tracker.store.updateEntry(id: running.id, endedAt: .some(end), status: .completed)
            if var state = try? tracker.store.state(profileId: pending.runningProfileId) {
                state.pendingStopAt = nil
                state.pendingStopEntryId = nil
                try? tracker.store.save(state)
            }
        }
        process(pending.event)
    }

    /// Stop the current block after a network change, without starting a new one.
    func stopAfterNetworkSwitch() {
        guard let pending = pendingNetworkSwitch else { return }
        pendingNetworkSwitch = nil
        perform { try $0.stop(profileId: pending.runningProfileId) }
    }

    /// A location context (`geo:<id>`) shows the customer's name instead.
    func displayContext(_ context: String) -> String {
        guard context.hasPrefix("geo:"), let id = Int64(context.dropFirst(4)) else { return context }
        return (try? tracker?.store.profile(id: id))?.name ?? context
    }

    var profiles: [ProfileStatus] { status?.profiles ?? [] }

    var menuBarTitle: String { status?.menuBarTitle ?? "–" }

    var menuBarSymbol: String { (status?.mode ?? .stopped).symbol }

    /// The month revenue to show next to the icon, `nil` when the option is off
    /// or there is nothing to show. It grows every second while a block runs,
    /// because each `refresh()` measures the running block up to now.
    var menuBarEarnings: String? {
        guard showEarningsInIcon, let primary = status?.primary else { return nil }
        return Formatting.money(cents: primary.monthAmountCents, currency: primary.profile.currency)
    }

    /// The running timer's elapsed time for the menu bar, `nil` when the option
    /// is off or nothing is running. Ticks every second with `refresh()`.
    var menuBarTimer: String? {
        guard showTimerInIcon, let primary = status?.primary, primary.mode == .working else { return nil }
        return Formatting.duration(primary.elapsedCurrent)
    }

    /// Progress towards today's goal, summed over every client; `nil` when no
    /// daily goal is set.
    var todayGoal: Goal? {
        Goal(minutes: dailyGoalMinutes, workedSeconds: profiles.reduce(0) { $0 + $1.todayTotal })
    }

    /// Progress towards this week's goal, summed over every client.
    var weekGoal: Goal? {
        Goal(minutes: weeklyGoalMinutes, workedSeconds: profiles.reduce(0) { $0 + $1.weekTotal })
    }

    /// The goal that fits the overview's shown period, always over every
    /// customer and tag so selecting one client never changes your personal
    /// goal. A month's target is the weekly one scaled to the days in the month,
    /// so a short week shows up as room to catch up later in the month.
    /// ponytail: derived, add a separate monthly setting if the scaled figure is
    /// ever wrong for someone.
    var overviewGoal: Goal? {
        switch period {
        case .day: return Goal(minutes: dailyGoalMinutes, workedSeconds: overviewOverallTotal)
        case .week: return Goal(minutes: weeklyGoalMinutes, workedSeconds: overviewOverallTotal)
        case .month: return monthGoal
        }
    }

    private var monthGoal: Goal? {
        let calendar = Formatting.calendar
        let days = calendar.dateComponents([.day], from: overviewRange.start, to: overviewRange.end).day ?? 0
        return Goal(weeklyMinutes: weeklyGoalMinutes, days: days, workedSeconds: overviewOverallTotal)
    }

    /// Once per second: the clock and the timer state. Reports, project lists and
    /// charts are left alone; those come from `refresh()`.
    func tickClock() {
        guard let tracker else { return }
        do {
            try tracker.tick()
            let fresh = try tracker.status(includeTotals: false)
            var merged = fresh
            if let old = status {
                let totals = Dictionary(uniqueKeysWithValues: old.profiles.map { ($0.profile.id, $0) })
                for index in merged.profiles.indices {
                    guard let cached = totals[merged.profiles[index].profile.id] else { continue }
                    merged.profiles[index].todayTotal = cached.todayTotal
                    merged.profiles[index].weekTotal = cached.weekTotal
                    merged.profiles[index].monthTotal = cached.monthTotal
                    merged.profiles[index].todayBreak = cached.todayBreak
                    merged.profiles[index].weekBreak = cached.weekBreak
                    merged.profiles[index].includedSeconds = cached.includedSeconds
                    merged.profiles[index].includedUsedSeconds = cached.includedUsedSeconds
                }
            }
            status = merged
        } catch {
            errorMessage = "\(error)"
        }
        // Other processes (the CLI, Shortcuts) commit to the same database. WAL
        // makes that visible here, and `data_version` changes when it happened.
        // Poll it on the slow cadence, so a year of entries is not re-read every
        // second.
        let version = tracker.store.database.dataVersion
        if version != lastDataVersion || Date().timeIntervalSince(lastFullRefresh) >= 5 {
            refresh()
        }
    }

    /// Once per second: finalize delayed stops and refresh the status.
    func refresh() {
        // The same tick drives the update check; it does nothing until the day is over.
        updateChecker.checkIfNeeded()
        guard let tracker else { return }
        do {
            try tracker.tick()
            status = try tracker.status()
            allProfiles = try tracker.store.profiles(includeInactive: true)
            // A prompt about a switch is worthless once nothing runs any more.
            if pendingNetworkSwitch != nil, try tracker.store.runningEntries().isEmpty {
                pendingNetworkSwitch = nil
            }
            // The same for an idle question whose block is gone.
            if let pending = pendingIdle, (try? tracker.store.entry(id: pending.entryId)) == nil {
                pendingIdle = nil
            }
            var active: [Int64: [Project]] = [:]
            var all: [Int64: [Project]] = [:]
            for item in try tracker.store.profiles(includeInactive: false) {
                active[item.id] = try tracker.store.projects(profileId: item.id, includeInactive: false)
                all[item.id] = try tracker.store.projects(profileId: item.id, includeInactive: true)
            }
            projectsPerProfile = active
            allProjectsPerProfile = all
            reloadBudgets()
            nonWorkingDays = try tracker.store.nonWorkingDays()
            lastDataVersion = tracker.store.database.dataVersion
            lastFullRefresh = Date()
            if let readError = lastReadError, errorMessage == readError {
                errorMessage = nil
            }
            lastReadError = nil
        } catch {
            let message = "\(error)"
            lastReadError = message
            errorMessage = message
        }
        monitorIdle()
        ensureSelectedCustomer()
        followTodayIfNeeded()
        reloadOverview()
        checkInvoiceReminder()
        checkOverdueReminder()
        checkWeeklySummary()
    }

    /// Watches how long the Mac has had no keyboard or mouse input. While a block
    /// runs and the idle time passes the threshold, the moment the user returns is
    /// turned into a question: discard that stretch or keep it. Nothing is changed
    /// until the user answers, so the raw block always stays intact.
    private func monitorIdle(now: Date = Date()) {
        guard idleThresholdMinutes > 0, let tracker else {
            idleStartedAt = nil
            return
        }
        // No running block means there is nothing to ask about.
        guard let running = try? tracker.store.runningEntries().first else {
            idleStartedAt = nil
            return
        }
        // One open question at a time.
        guard pendingIdle == nil else { return }

        let idle = Self.systemIdleSeconds()
        let threshold = TimeInterval(idleThresholdMinutes * 60)
        if idle >= threshold {
            // Remember where the absence began; the block keeps counting until
            // the user has answered.
            if idleStartedAt == nil { idleStartedAt = now.addingTimeInterval(-idle) }
            return
        }
        // Input is back: close the idle stretch and ask about it.
        guard let started = idleStartedAt else { return }
        idleStartedAt = nil
        let ended = now.addingTimeInterval(-idle)
        let seconds = max(0, ended.timeIntervalSince(started))
        guard seconds >= threshold else { return }
        pendingIdle = PendingIdle(
            entryId: running.id,
            profileId: running.profileId,
            startedAt: started,
            endedAt: ended,
            seconds: seconds
        )
    }

    /// Seconds since the last keyboard or mouse input, read from the system. This
    /// needs no permission and nothing leaves the Mac.
    private static func systemIdleSeconds() -> TimeInterval {
        let anyInput = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// The idle stretch counts as work; nothing is changed.
    func keepIdleTime() {
        pendingIdle = nil
    }

    /// Takes the idle stretch off the block. The block keeps its start and end;
    /// only the worked duration drops, exactly like a break.
    func discardIdleTime() {
        guard let pending = pendingIdle else { return }
        pendingIdle = nil
        perform { try $0.addIdle(entryId: pending.entryId, seconds: pending.seconds) }
    }

    /// A pending coalesced refresh, so typing or a held stepper does not reload
    /// every profile, project and overview row on every single change. The store
    /// write still happens at once; only this heavier read-back is delayed.
    private var pendingRefresh: Task<Void, Never>?

    private func refreshSoon() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    /// Advances the overview anchor when the day has rolled over and the anchor
    /// was still on the day the app started; a day the user chose stays.
    private func followTodayIfNeeded() {
        let now = Date()
        let today = Formatting.calendar.startOfDay(for: now)
        guard today != anchorDay else { return }
        if Reporting.shouldFollowToday(anchor: anchor, lastDay: anchorDay, now: now) {
            anchor = now
        }
        anchorDay = today
    }

    /// Keeps the chosen customer valid: if it disappears (or nothing is chosen
    /// yet), the choice moves to the first customer.
    private func ensureSelectedCustomer() {
        let ids = profiles.map { $0.profile.id }
        if let selectedCustomerId, ids.contains(selectedCustomerId) { return }
        selectedCustomerId = ids.first
        if let projectsWindowProfileId, ids.contains(projectsWindowProfileId) { return }
        projectsWindowProfileId = selectedCustomerId
    }

    // MARK: - Wi-Fi

    /// Does this network already belong to a customer?
    func isKnownNetwork(_ ssid: String) -> Bool {
        profiles.contains { $0.profile.contexts.contains { $0.caseInsensitiveCompare(ssid) == .orderedSame } }
    }

    /// The client the Mac is currently considered to be at, for hysteresis.
    private var currentLocationProfileId: Int64?

    /// The client context for a coordinate, if it lies within a stored radius.
    /// Keeps the current client until it is clearly out of range.
    private func locationContext(latitude: Double, longitude: Double) -> String? {
        guard let tracker, let all = try? tracker.store.profiles() else { return nil }
        let candidates = all.filter(\.active)
        let current = candidates.first { $0.id == currentLocationProfileId }
        let found = Geo.nearestProfile(to: latitude, longitude, profiles: candidates, stayingAt: current)
        currentLocationProfileId = found?.id
        return found?.geoContext
    }

    /// Name of the client the Mac is at, when detecting by location.
    var currentLocationName: String? {
        guard let context = wifi.currentSSID, context.hasPrefix("geo:") else { return nil }
        return displayContext(context)
    }

    /// Marks a customer at the Mac's current position, for location detection.
    func setCustomerLocation(id: Int64, radiusMeters: Int) {
        guard let latitude = wifi.latitude, let longitude = wifi.longitude else {
            errorMessage = "No location fix yet. Wait a moment and try again."
            return
        }
        applyCustomerLocation(id: id, latitude: latitude, longitude: longitude, radiusMeters: radiusMeters)
    }

    /// Stores or updates a customer's coordinates and radius.
    func applyCustomerLocation(id: Int64, latitude: Double, longitude: Double, radiusMeters: Int) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfileLocation(
                id: id, latitude: latitude, longitude: longitude, radiusMeters: radiusMeters
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Switches a customer back to network detection only.
    func clearCustomerLocation(id: Int64) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfileLocation(id: id, latitude: nil, longitude: nil, radiusMeters: 150)
            if currentLocationProfileId == id { currentLocationProfileId = nil }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Links the network the Mac is currently on to a customer, so the next
    /// arrival starts automatically.
    func linkCurrentNetwork(to profileId: Int64) {
        guard let tracker, let ssid = wifi.currentSSID else { return }
        do {
            _ = try tracker.store.addContext(profileId: profileId, context: ssid)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func chooseWifiProject(_ selection: WifiProjectSelection, projectId: Int64) {
        guard let tracker else { return }
        guard selection.projects.contains(where: { $0.id == projectId }) else { return }
        do {
            _ = try tracker.selectProject(profileId: selection.profileId, projectId: projectId, now: selection.eventAt)
            _ = try tracker.start(profileId: selection.profileId, now: selection.eventAt, source: selection.source)
            pendingWifiProjectSelection = nil
            lastWifiOutcome = "\(Formatting.clock(selection.eventAt))  \(selection.ssid) start: timer started"
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func cancelWifiProjectSelection() {
        pendingWifiProjectSelection = nil
    }

    // MARK: - Customer management

    /// Adds a customer. A Wi-Fi network is optional: without one the customer can
    /// be started by hand and detection can be added later.
    @discardableResult
    func addCustomer(
        name: String,
        contexts: [String],
        hourlyRateCents: Int,
        currency: Currency,
        billingAddress: String = "",
        vatNumber: String = ""
    ) -> Bool {
        guard let tracker else { return false }
        let name = name.trimmingCharacters(in: .whitespaces)
        let cleaned = contexts
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !name.isEmpty else {
            errorMessage = "Enter a name for the customer."
            return false
        }
        do {
            let profile: Profile
            if cleaned.isEmpty {
                guard try tracker.store.profiles().allSatisfy({
                    $0.name.caseInsensitiveCompare(name) != .orderedSame
                }) else {
                    errorMessage = "A customer named \(name) already exists."
                    return false
                }
                profile = try tracker.store.ensureProfile(name: name)
                try tracker.store.updateProfile(
                    id: profile.id, hourlyRateCents: hourlyRateCents, currency: currency
                )
            } else {
                profile = try tracker.store.createProfile(
                    name: name, contexts: cleaned, hourlyRateCents: hourlyRateCents, currency: currency,
                    vatRatePercent: invoiceSettings().defaultVatRatePercent
                )
            }
            try tracker.store.updateProfileInvoicing(
                id: profile.id, billingAddress: billingAddress, vatNumber: vatNumber,
                vatRatePercent: invoiceSettings().defaultVatRatePercent, poNumber: ""
            )
            selectedCustomerId = profile.id
            projectsWindowProfileId = profile.id
            refresh()
            return true
        } catch {
            errorMessage = "\(error)"
            return false
        }
    }

    func updateCustomer(id: Int64, name: String, hourlyRateCents: Int, currency: Currency) {
        guard let tracker else { return }
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else {
            errorMessage = "The customer name must not be empty."
            return
        }
        do {
            try tracker.store.updateProfile(id: id, name: name, hourlyRateCents: hourlyRateCents, currency: currency)
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func updateBillingRules(profileId: Int64, rules: BillingRules) {
        guard let tracker else { return }
        do {
            try tracker.store.updateBillingRules(profileId: profileId, rules: rules)
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func updateCustomerTravelRates(id: Int64, travelRateCents: Int, commuteRateCents: Int) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfile(
                id: id, travelRateCents: travelRateCents, commuteRateCents: commuteRateCents
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func retainer(for profileId: Int64) -> Retainer? {
        try? tracker?.store.retainer(profileId: profileId)
    }

    /// The interrupted work from the last temporary switch. Only offered once
    /// the other client's timer has stopped, so "Continue with…" can start it.
    var temporarySuggestion: TemporarySuggestion? {
        guard let tracker,
              let item = try? tracker.store.temporarySwitch(),
              (try? tracker.store.runningEntries().isEmpty) == true,
              let from = try? tracker.store.profile(id: item.fromProfileId),
              from.active,
              (try? tracker.store.profile(id: item.toProfileId)) != nil else { return nil }
        let project: Project? = item.fromProjectId.flatMap { try? tracker.store.project(id: $0) }
        if item.fromProjectId != nil, project == nil { return nil }
        return TemporarySuggestion(
            fromProfileId: item.fromProfileId,
            fromProjectId: item.fromProjectId,
            toProfileId: item.toProfileId,
            fromName: from.name,
            fromProjectLabel: project?.label ?? "(no project)"
        )
    }

    func updateAgreement(profileId: Int64, includedMinutesPerMonth: Int, startedAt: Date?) {
        guard let tracker else { return }
        do {
            try tracker.store.updateAgreement(
                profileId: profileId, includedMinutesPerMonth: includedMinutesPerMonth, startedAt: startedAt
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func setRateChange(profileId: Int64, hourlyRateCents: Int, effectiveFrom: Date) {
        guard let tracker else { return }
        do {
            try tracker.store.setRateChange(
                profileId: profileId, hourlyRateCents: hourlyRateCents, effectiveFrom: effectiveFrom
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func rateChanges(for profileId: Int64) -> [RateChange] {
        (try? tracker?.store.rateChanges(profileId: profileId)) ?? []
    }

    func effectiveRateCents(profileId: Int64, on date: Date) -> Int {
        guard let tracker,
              let profile = try? tracker.store.profile(id: profileId) else { return 0 }
        let changes = (try? tracker.store.rateChanges(profileId: profileId)) ?? []
        return profile.effectiveRateCents(on: date, changes: changes)
    }

    func addNonWorkingDay(_ date: Date, label: String, kind: NonWorkingKind) {
        guard let tracker else { return }
        do {
            try tracker.store.addNonWorkingDay(date, label: label, kind: kind)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func removeNonWorkingDay(_ date: Date) {
        guard let tracker else { return }
        do {
            try tracker.store.deleteNonWorkingDay(date)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func setRetainer(
        profileId: Int64,
        description: String,
        amountCents: Int,
        active: Bool,
        endsAt: Date? = nil,
        recurrence: RetainerRecurrence = .monthly
    ) {
        guard let tracker else { return }
        do {
            try tracker.store.setRetainer(
                profileId: profileId,
                description: description,
                amountCents: amountCents,
                active: active,
                endsAt: endsAt,
                recurrence: recurrence
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func clearRetainer(profileId: Int64) {
        guard let tracker else { return }
        do {
            try tracker.store.clearRetainer(profileId: profileId)
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func setCustomerActive(id: Int64, active: Bool) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfile(id: id, active: active)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Deletes a customer with all their projects and blocks. Undo puts the whole
    /// customer back from a raw copy of the rows.
    func deleteCustomer(id: Int64, undoManager: UndoManager? = nil) {
        guard let tracker else { return }
        do {
            guard try !tracker.store.hasIssuedDocuments(profileId: id) else {
                errorMessage = "This customer has issued invoices. Archive the customer instead, so the history stays intact."
                return
            }
            let backup = try tracker.store.deleteProfile(id: id)
            record("Delete customer",
                perform: { [weak self] in
                    try? self?.tracker?.store.restoreProfile(backup)
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.store.deleteProfile(id: id)
                })
            if selectedCustomerId == id { selectedCustomerId = nil }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func addCustomerContext(profileId: Int64, context: String) {
        guard let tracker else { return }
        let context = context.trimmingCharacters(in: .whitespaces)
        guard !context.isEmpty else { return }
        do {
            _ = try tracker.store.addContext(profileId: profileId, context: context)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func removeCustomerContext(profileId: Int64, context: String) {
        guard let tracker else { return }
        do {
            _ = try tracker.store.removeContext(profileId: profileId, context: context)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// The chosen customer as `Profile`, or the first customer if none is chosen.
    var selectedCustomer: Profile? {
        if let selectedCustomerId,
           let match = profiles.first(where: { $0.profile.id == selectedCustomerId }) {
            return match.profile
        }
        return profiles.first?.profile
    }

    /// The customer the management list shows: also an archived one, so it can be
    /// reviewed and reactivated.
    var managedCustomer: Profile? {
        if let selectedCustomerId,
           let match = allProfiles.first(where: { $0.id == selectedCustomerId }) {
            return match
        }
        return allProfiles.first
    }

    /// Every customer that can still be chosen for new work. Archived customers
    /// stay out of the timer and its menus.
    var activeProfiles: [Profile] {
        allProfiles.filter(\.active)
    }

    // MARK: - Quick start (menu bar)

    /// A client-and-project pair the menu can start in one click: a pinned
    /// favourite or a recently used combination.
    struct QuickStart: Identifiable, Equatable {
        var profileId: Int64
        var projectId: Int64?
        var customerName: String
        var projectLabel: String
        var isFavorite: Bool
        var id: String { "\(profileId)-\(projectId.map(String.init) ?? "none")" }

        /// "Efteling · 001 — AI Platform", or just the customer with no project.
        var label: String { projectLabel.isEmpty ? customerName : "\(customerName) · \(projectLabel)" }
    }

    private static let favoriteStartsKey = "favorite-starts"

    /// The one key format for a client+project pair, used for storage, dedup and
    /// lookup alike: `profileId:projectId`, with an empty project id for none.
    private static func startKey(profileId: Int64, projectId: Int64?) -> String {
        "\(profileId):\(projectId.map(String.init) ?? "")"
    }

    /// The pinned favourites, in the order they were pinned. Stored in
    /// UserDefaults as `profileId:projectId` strings; no schema of its own.
    var favoriteStarts: [QuickStart] {
        let raw = UserDefaults.standard.stringArray(forKey: Self.favoriteStartsKey) ?? []
        return raw.compactMap { quickStart(fromKey: $0, isFavorite: true) }
    }

    /// Recently used client+project pairs from the last 30 days, favourites
    /// first and without repeating what is already pinned.
    var recentStarts: [QuickStart] {
        guard let tracker else { return [] }
        var seen = Set(favoriteStarts.map { Self.startKey(profileId: $0.profileId, projectId: $0.projectId) })
        let recents = (try? tracker.store.recentProjects(limit: 8)) ?? []
        var result: [QuickStart] = []
        for recent in recents {
            let key = Self.startKey(profileId: recent.profileId, projectId: recent.projectId)
            guard seen.insert(key).inserted else { continue }
            if let start = quickStart(fromKey: key, isFavorite: false) {
                result.append(start)
                if result.count >= 4 { break }
            }
        }
        return result
    }

    /// Turns a stored `profileId:projectId` key into a `QuickStart`, resolving
    /// the names. Returns `nil` when the client or project has since gone.
    private func quickStart(fromKey key: String, isFavorite: Bool) -> QuickStart? {
        let parts = key.split(separator: ":")
        guard let profileId = parts.first.flatMap({ Int64($0) }),
              let profile = profile(id: profileId) else { return nil }
        var projectId: Int64?
        var projectLabel = ""
        if parts.count > 1, let id = Int64(parts[1]) {
            guard let project = try? tracker?.store.project(id: id), project.active else { return nil }
            projectId = project.id
            projectLabel = project.label
        }
        return QuickStart(
            profileId: profileId, projectId: projectId,
            customerName: profile.name, projectLabel: projectLabel, isFavorite: isFavorite
        )
    }

    /// Pins or unpins a client+project pair for the quick-start section.
    func toggleFavoriteStart(profileId: Int64, projectId: Int64?) {
        let key = Self.startKey(profileId: profileId, projectId: projectId)
        var raw = UserDefaults.standard.stringArray(forKey: Self.favoriteStartsKey) ?? []
        if raw.contains(key) {
            raw.removeAll { $0 == key }
        } else {
            raw.insert(key, at: 0)
            if raw.count > 8 { raw.removeLast() }
        }
        UserDefaults.standard.set(raw, forKey: Self.favoriteStartsKey)
        objectWillChange.send()
    }

    func isFavoriteStart(profileId: Int64, projectId: Int64?) -> Bool {
        favoriteStarts.contains { $0.profileId == profileId && $0.projectId == projectId }
    }

    /// Starts a client+project in one click: switch the active project first
    /// (which also opens the right block if something else was running) and then
    /// start. No project means just start the client.
    func startQuick(profileId: Int64, projectId: Int64?) {
        selectedCustomerId = profileId
        if let projectId {
            selectProject(profileId: profileId, projectId: projectId)
        }
        start(profileId: profileId)
    }

    // MARK: - Project management

    /// All projects of a profile, including deactivated ones. For the management screen.
    func allProjects(for profileId: Int64) -> [Project] {
        allProjectsPerProfile[profileId] ?? []
    }

    /// Creates a project. Returns `false` if it failed, for example because the
    /// number already exists within this organization.
    @discardableResult
    func addProject(profileId: Int64, number: String, name: String, budgetMinutes: Int = 0) -> Bool {
        guard let tracker else { return false }
        let number = number.trimmingCharacters(in: .whitespaces)
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !number.isEmpty, !name.isEmpty else {
            errorMessage = "Enter both a project number and a project name."
            return false
        }
        do {
            let previousActive = (try? tracker.store.state(profileId: profileId))?.activeProjectId
            let project = try tracker.createProject(
                profileId: profileId, number: number, name: name, budgetMinutes: max(0, budgetMinutes)
            )
            record("Add project",
                perform: { [weak self] in
                    guard let self, let tracker = self.tracker else { return }
                    try? tracker.store.deleteProject(id: project.id)
                    if var state = try? tracker.store.state(profileId: profileId) {
                        state.activeProjectId = previousActive
                        try? tracker.store.save(state)
                    }
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.createProject(
                        profileId: profileId, number: number, name: name, budgetMinutes: max(0, budgetMinutes)
                    )
                })
            refresh()
            return true
        } catch {
            errorMessage = "\(error)"
            return false
        }
    }

    /// Saves number and name together. Returns `false` if the number already
    /// exists within this organization, so the form can stay open.
    @discardableResult
    func updateProject(id: Int64, number: String, name: String) -> Bool {
        guard let tracker else { return false }
        let number = number.trimmingCharacters(in: .whitespaces)
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !number.isEmpty, !name.isEmpty else {
            errorMessage = "Project number and project name must not be empty."
            return false
        }
        do {
            let previous = try? tracker.store.project(id: id)
            try tracker.store.updateProject(id: id, number: number, name: name)
            if let previous {
                record("Edit project",
                    perform: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, number: previous.number, name: previous.name)
                    },
                    revert: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, number: number, name: name)
                    })
            }
            refresh()
            return true
        } catch {
            errorMessage = "\(error)"
            return false
        }
    }

    // MARK: - Break deduction

    func updateBreakRule(profileId: Int64, rule: BreakRule) {
        guard let tracker else { return }
        do {
            try tracker.store.updateBreakRule(profileId: profileId, rule: rule)
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Deactivating leaves existing time entries alone; the project merely
    /// disappears from the selection lists.
    func setProjectActive(id: Int64, active: Bool) {
        guard let tracker else { return }
        do {
            let previous = (try? tracker.store.project(id: id))?.active
            try tracker.store.updateProject(id: id, active: active)
            if let previous {
                record(active ? "Activate project" : "Deactivate project",
                    perform: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, active: previous)
                    },
                    revert: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, active: active)
                    })
            }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Deletes a project. Its blocks stay but lose the project link; undoing puts
    /// the project back and relinks the blocks that pointed at it.
    func deleteProject(id: Int64) {
        guard let tracker else { return }
        do {
            guard let project = try tracker.store.project(id: id) else {
                throw TrackerError.unknownProject(String(id))
            }
            let linkedEntries = try tracker.store.entryIds(projectId: id)
            let previousActive = try tracker.store.state(profileId: project.profileId).activeProjectId
            try tracker.store.deleteProject(id: id)

            var restoredId: Int64?
            record("Delete project",
                perform: { [weak self] in
                    guard let self, let tracker = self.tracker,
                          let restored = try? tracker.store.createProject(
                              profileId: project.profileId, number: project.number, name: project.name,
                              budgetMinutes: project.budgetMinutes
                          ) else { return }
                    restoredId = restored.id
                    if !project.active {
                        try? tracker.store.updateProject(id: restored.id, active: false)
                    }
                    for entryId in linkedEntries {
                        try? tracker.store.updateEntry(id: entryId, projectId: .some(restored.id))
                    }
                    if previousActive == id {
                        var state = (try? tracker.store.state(profileId: project.profileId))
                            ?? ProfileState(profileId: project.profileId)
                        state.activeProjectId = restored.id
                        try? tracker.store.save(state)
                    }
                },
                revert: { [weak self] in
                    if let restoredId { try? self?.tracker?.store.deleteProject(id: restoredId) }
                })
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func activeProjectId(for profileId: Int64) -> Int64? {
        profiles.first(where: { $0.profile.id == profileId })?.project?.id
    }

    // MARK: - Project budgets

    /// The burn-down of a project with a budget; `nil` when it has none.
    func budget(for projectId: Int64) -> ProjectBudget? { projectBudgets[projectId] }

    /// The projects of a customer that carry a budget, for the menu.
    func budgetedProjects(for profileId: Int64) -> [Project] {
        allProjects(for: profileId).filter { $0.hasBudget }
    }

    /// Sets or clears a project's hour budget; 0 clears it. Changing the budget
    /// re-arms the warnings, because the thresholds moved.
    func setProjectBudget(id: Int64, minutes: Int) {
        guard let tracker else { return }
        let value = max(0, minutes)
        do {
            let previous = try? tracker.store.project(id: id)
            try tracker.store.updateProject(id: id, budgetMinutes: value)
            UserDefaults.standard.removeObject(forKey: Self.budgetWarnedKey(id))
            if let previous, previous.budgetMinutes != value {
                record("Change budget",
                    perform: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, budgetMinutes: previous.budgetMinutes)
                        UserDefaults.standard.removeObject(forKey: Self.budgetWarnedKey(id))
                    },
                    revert: { [weak self] in
                        try? self?.tracker?.store.updateProject(id: id, budgetMinutes: value)
                        UserDefaults.standard.removeObject(forKey: Self.budgetWarnedKey(id))
                    })
            }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    // MARK: - Expenses and mileage

    /// All expenses of a customer, for the management window.
    func expenses(for profileId: Int64) -> [Expense] {
        (try? tracker?.store.expenses(profileId: profileId)) ?? []
    }

    enum ExpenseInvoiceState: Equatable {
        case invoiced(String)
        case addedAfterIssue(String)
        case billable
        case notBillable
    }

    /// Whether a cost is actually on an issued invoice, came in after one was
    /// issued for its period, or is still only billable. "May be invoiced" and
    /// "is already invoiced" are different facts.
    func expenseInvoiceState(_ expense: Expense) -> ExpenseInvoiceState {
        guard let tracker else { return expense.billable ? .billable : .notBillable }
        let invoices = ((try? tracker.store.issuedInvoices()) ?? [])
            .filter { $0.profileId == expense.profileId && !$0.isCredit }
        for invoice in invoices {
            guard let document = try? Invoicing.document(store: tracker.store, number: invoice.number) else { continue }
            let matches = document.lines.contains { line in
                line.amountCents == expense.amountCents && line.label == expense.description
            }
            if matches { return .invoiced(invoice.number) }
        }
        guard expense.billable else { return .notBillable }
        if let invoice = invoices.first(where: {
            expense.date >= $0.periodStart && expense.date < $0.periodEnd
        }) {
            return .addedAfterIssue(invoice.number)
        }
        return .billable
    }

    /// Exports the CSV of a frozen hour sheet, so a historical attachment matches
    /// what the customer received even after a later correction.
    func frozenCSV(for invoice: Invoice) -> String? {
        guard let tracker, let profile = try? tracker.store.profile(id: invoice.profile.id),
              let hours = try? Invoicing.storedHours(store: tracker.store, number: invoice.number)
        else { return nil }
        return CSVExport.export(hours: hours, profile: profile)
    }

    /// Net cents of the billable expenses of a customer within a window, so the
    /// invoices window can show what will be added on top of the hours.
    func expenseTotalCents(for profileId: Int64, in range: DateRange) -> Int {
        ((try? tracker?.store.expenses(profileId: profileId, from: range.start, to: range.end)) ?? [])
            .filter { $0.billable }
            .reduce(0) { $0 + $1.amountCents }
    }

    func setCustomerKmRate(id: Int64, cents: Int) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfile(id: id, kmRateCents: max(0, cents))
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Adds an expense or mileage claim. The amount of a mileage claim is worked
    /// out here; a plain expense stores the amount as both amount and unit rate so
    /// the invoice can show `1 × €12.50`.
    @discardableResult
    func addExpense(
        profileId: Int64,
        date: Date,
        description: String,
        kind: ExpenseKind,
        quantity: Double,
        unitRateCents: Int,
        amountCents: Int,
        billable: Bool,
        note: String
    ) -> Bool {
        guard let tracker else { return false }
        let description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else {
            errorMessage = "Enter a description for the expense."
            return false
        }
        let values = normalizedExpense(kind: kind, quantity: quantity, unitRateCents: unitRateCents, amountCents: amountCents)
        guard values.amountCents > 0 else {
            errorMessage = "The amount must be greater than zero."
            return false
        }
        do {
            _ = try tracker.store.createExpense(
                profileId: profileId,
                date: Formatting.calendar.startOfDay(for: date),
                description: description,
                kind: kind,
                quantity: values.quantity,
                unitRateCents: values.unitRateCents,
                amountCents: values.amountCents,
                billable: billable,
                note: note.isEmpty ? nil : note
            )
            refresh()
            return true
        } catch {
            errorMessage = "\(error)"
            return false
        }
    }

    func updateExpense(
        id: Int64,
        date: Date,
        description: String,
        kind: ExpenseKind,
        quantity: Double,
        unitRateCents: Int,
        amountCents: Int,
        billable: Bool,
        note: String
    ) {
        guard let tracker else { return }
        let description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else {
            errorMessage = "Enter a description for the expense."
            return
        }
        let values = normalizedExpense(kind: kind, quantity: quantity, unitRateCents: unitRateCents, amountCents: amountCents)
        do {
            try tracker.store.updateExpense(
                id: id,
                date: Formatting.calendar.startOfDay(for: date),
                description: description,
                kind: kind,
                quantity: values.quantity,
                unitRateCents: values.unitRateCents,
                amountCents: values.amountCents,
                billable: billable,
                note: .some(note.isEmpty ? nil : note)
            )
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func deleteExpense(id: Int64) {
        guard let tracker else { return }
        do {
            try tracker.store.deleteExpense(id: id)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    private func normalizedExpense(
        kind: ExpenseKind,
        quantity: Double,
        unitRateCents: Int,
        amountCents: Int
    ) -> (quantity: Double, unitRateCents: Int, amountCents: Int) {
        switch kind {
        case .mileage:
            let kilometres = max(0, quantity)
            let rate = max(0, unitRateCents)
            return (kilometres, rate, Expense.mileageAmountCents(kilometres: kilometres, rateCentsPerKm: rate))
        case .expense:
            let amount = max(0, amountCents)
            return (1, amount, amount)
        }
    }

    private static func budgetWarnedKey(_ projectId: Int64) -> String { "budget-warned-\(projectId)" }

    /// Recomputes the burn-down of every budgeted project and raises a warning on
    /// a fresh threshold crossing. The highest warned level is remembered per
    /// project, so a warning is not repeated every tick or after a restart.
    private func reloadBudgets() {
        guard let tracker else { return }
        let usage = (try? tracker.store.projectUsageSeconds()) ?? [:]
        let defaults = UserDefaults.standard
        var budgets: [Int64: ProjectBudget] = [:]
        for projects in allProjectsPerProfile.values {
            for project in projects where project.hasBudget {
                let budget = ProjectBudget(budgetSeconds: project.budgetSeconds, usedSeconds: usage[project.id] ?? 0)
                budgets[project.id] = budget
                guard showBudgetWarnings else { continue }
                let key = Self.budgetWarnedKey(project.id)
                let previous = ProjectBudget.Level(rawValue: defaults.integer(forKey: key)) ?? .none
                guard let crossed = budget.crossedLevel(above: previous) else { continue }
                defaults.set(crossed.rawValue, forKey: key)
                let customer = profiles.first { $0.profile.id == project.profileId }?.profile.name ?? ""
                budgetAlert = BudgetAlert(
                    profileId: project.profileId,
                    projectLabel: project.label,
                    customerName: customer,
                    level: crossed,
                    budgetSeconds: budget.budgetSeconds,
                    usedSeconds: budget.usedSeconds
                )
            }
        }
        projectBudgets = budgets
    }

    // MARK: - Control

    /// Switches the active project. A running block is closed and a new one starts
    /// on the new project, so undo has to reopen the old block and drop the new.
    func selectProject(profileId: Int64, projectId: Int64) {
        if pendingWifiProjectSelection?.profileId == profileId {
            pendingWifiProjectSelection = nil
        }
        guard let tracker else { return }
        do {
            let previousState = try tracker.store.state(profileId: profileId)
            let previousRunning = try tracker.store.runningEntry(profileId: profileId)
            _ = try tracker.selectProject(profileId: profileId, projectId: projectId)
            let newRunning = try tracker.store.runningEntry(profileId: profileId)

            // Choosing the project that is already active changes nothing to undo.
            guard previousState.activeProjectId != projectId else {
                refresh()
                return
            }

            record("Switch project",
                perform: { [weak self] in
                    guard let self, let tracker = self.tracker else { return }
                    // Drop the block the switch opened, then reopen the old one.
                    if let newRunning, newRunning.id != previousRunning?.id {
                        try? tracker.store.deleteEntry(id: newRunning.id)
                    }
                    try? tracker.store.save(previousState)
                    if let previousRunning {
                        try? tracker.store.updateEntry(
                            id: previousRunning.id,
                            projectId: .some(previousRunning.projectId),
                            endedAt: .some(previousRunning.endedAt),
                            status: previousRunning.status
                        )
                    }
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.selectProject(profileId: profileId, projectId: projectId)
                })
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func pause(profileId: Int64) {
        perform { try $0.pause(profileId: profileId) }
    }

    func resume(profileId: Int64) {
        pendingWifiProjectSelection = nil
        perform { try $0.resume(profileId: profileId) }
    }

    func start(profileId: Int64) {
        pendingWifiProjectSelection = nil
        guard let tracker else { return }
        do {
            let other = try tracker.store.runningEntries().first { $0.profileId != profileId }
            let before = try tracker.store.runningEntries()
            let entry = try tracker.start(profileId: profileId)
            if let other, !before.contains(where: { $0.profileId == profileId }) {
                let previous = other
                record("Switch timer",
                    perform: { [weak self] in
                        guard let store = self?.tracker?.store else { return }
                        try? store.deleteEntry(id: entry.id)
                        try? store.updateEntry(
                            id: previous.id, endedAt: .some(nil), status: .running
                        )
                        var state = (try? store.state(profileId: previous.profileId))
                            ?? ProfileState(profileId: previous.profileId)
                        state.paused = false
                        state.pendingStopAt = nil
                        state.pendingStopEntryId = nil
                        try? store.save(state)
                    },
                    revert: { [weak self] in
                        guard let tracker = self?.tracker else { return }
                        _ = try? tracker.stop(profileId: previous.profileId)
                        _ = try? tracker.start(profileId: profileId)
                    })
            }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func stop(profileId: Int64) {
        pendingWifiProjectSelection = nil
        perform { try $0.stop(profileId: profileId) }
    }

    func startTemporary(profileId: Int64, projectId: Int64? = nil) {
        pendingWifiProjectSelection = nil
        guard let tracker else { return }
        do {
            _ = try tracker.startTemporary(profileId: profileId, projectId: projectId)
            selectedCustomerId = profileId
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func resumeTemporary() {
        pendingWifiProjectSelection = nil
        guard let tracker else { return }
        do {
            guard let entry = try tracker.resumeTemporary() else {
                refresh()
                return
            }
            selectedCustomerId = entry.profileId
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    func dismissTemporarySuggestion() {
        guard let tracker else { return }
        try? tracker.store.clearTemporarySwitch()
        refresh()
    }

    func reassignPreview(
        entryId: Int64,
        toProfileId: Int64,
        toProjectId: Int64?,
        splitAt: Date,
        now: Date = Date()
    ) -> ReassignPreview? {
        guard let tracker else { return nil }
        do {
            return try tracker.previewReassign(
                entryId: entryId, toProfileId: toProfileId, toProjectId: toProjectId,
                splitAt: splitAt, now: now
            )
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    @discardableResult
    func confirmReassign(
        entryId: Int64,
        toProfileId: Int64,
        toProjectId: Int64?,
        splitAt: Date,
        now: Date = Date()
    ) -> ReassignResult? {
        guard let tracker else { return nil }
        do {
            let previous = try tracker.store.entry(id: entryId)
            let result = try tracker.reassignRunning(
                entryId: entryId, toProfileId: toProfileId, toProjectId: toProjectId,
                splitAt: splitAt, now: now
            )
            if let previous {
                record("Reassign time",
                    perform: { [weak self] in
                        guard let store = self?.tracker?.store else { return }
                        try? store.deleteEntry(id: result.moved.id)
                        try? store.deleteEntry(id: result.continuing.id)
                        try? store.updateEntry(
                            id: result.original.id,
                            projectId: .some(previous.projectId),
                            startedAt: previous.startedAt,
                            endedAt: .some(previous.endedAt),
                            idleSeconds: previous.idleSeconds,
                            status: previous.status
                        )
                    },
                    revert: { [weak self] in
                        guard let tracker = self?.tracker else { return }
                        _ = try? tracker.reassignRunning(
                            entryId: entryId, toProfileId: toProfileId, toProjectId: toProjectId,
                            splitAt: splitAt, now: now
                        )
                    })
            }
            refresh()
            return result
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    func clearAttention(profileId: Int64) {
        perform { try $0.clearAttention(profileId: profileId) }
    }

    // MARK: - Overview and corrections

    func reloadOverview() {
        guard let tracker else { return }
        do {
            let report = try Reporting.report(
                store: tracker.store, period: period, containing: anchor,
                profileId: profileFilter, tag: tagsEnabled ? tagFilter : nil
            )
            var entries = try tracker.store.entries(from: report.range.start, to: report.range.end, profileId: profileFilter)
            // Keep the full list's tags so a filter control never disappears when
            // the selected customer has no block with that tag.
            var tags: [String] = []
            var seenTags = Set<String>()
            for entry in entries where entry.kind == .work {
                for tag in entry.tags {
                    let key = tag.lowercased()
                    if seenTags.insert(key).inserted { tags.append(tag) }
                }
            }
            overviewTagOptions = tags.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            // The tag filter narrows the table and the footer totals only; the
            // tag breakdown keeps every tag, so the filter stays switchable.
            if tagsEnabled, let tagFilter {
                entries = entries.filter { entry in
                    entry.tags.contains { $0.caseInsensitiveCompare(tagFilter) == .orderedSame }
                }
            }
            // The automatic deduction belongs to a client-day and is shared over
            // that day's work blocks proportionally, exactly as the report, chart
            // and invoice split it. One day therefore has one answer everywhere.
            var workSecondsByDay: [ProfileDay: TimeInterval] = [:]
            for entry in entries where entry.kind == .work {
                let key = ProfileDay(profileId: entry.profileId, day: Formatting.calendar.startOfDay(for: entry.startedAt))
                workSecondsByDay[key, default: 0] += entry.duration()
            }
            overviewEntries = try entries.map { entry in
                let profile = try tracker.store.profile(id: entry.profileId)
                let key = ProfileDay(profileId: entry.profileId, day: Formatting.calendar.startOfDay(for: entry.startedAt))
                var breakDisplay = entry.breakDuration
                var breakIsAutomatic = false
                if entry.kind == .work, entry.breakDuration == 0,
                   let automatic = report.breakByProfileDay[key], automatic > 0 {
                    let dayTotal = workSecondsByDay[key] ?? 0
                    if dayTotal > 0 {
                        breakDisplay = automatic * entry.duration() / dayTotal
                        breakIsAutomatic = breakDisplay > 0
                    }
                }
                let base = try entry.projectId.flatMap { try tracker.store.project(id: $0) }?.label ?? "(no project)"
                var projectLabel = entry.kind == .work ? base : "\(base) · \(entry.kind.label)"
                if !entry.billable, entry.kind != .pause { projectLabel += " · not billed" }
                let rateCents: Int
                if !entry.billable || entry.kind == .pause {
                    rateCents = 0
                } else if entry.kind == .work {
                    let changes = (try? tracker.store.rateChanges(profileId: entry.profileId)) ?? []
                    rateCents = profile?.effectiveRateCents(on: entry.startedAt, changes: changes) ?? 0
                } else {
                    rateCents = profile?.rateCents(for: entry.kind) ?? 0
                }
                return EntryRow(
                    entry: entry,
                    profileName: profile?.name ?? "?",
                    projectLabel: projectLabel,
                    hourlyRateCents: rateCents,
                    currency: profile?.currency ?? .eur,
                    breakDisplay: breakDisplay,
                    breakIsAutomatic: breakIsAutomatic,
                    durationDisplay: max(0, entry.duration() - (breakIsAutomatic ? breakDisplay : 0))
                )
            }
            let currencies = Set(overviewEntries.map(\.currency))
            overviewCurrencies = currencies.sorted { $0.rawValue < $1.rawValue }
            // The personal goal stays stable while one customer is inspected.
            if profileFilter != nil || (tagsEnabled && tagFilter != nil) {
                let whole = try Reporting.report(store: tracker.store, range: report.range)
                overviewOverallTotal = whole.netTotal
            } else {
                overviewOverallTotal = report.netTotal
            }
            overviewTotal = report.netTotal
            overviewBreak = report.breakDeduction
            overviewByProject = report.byProjectNet
            overviewByProfile = report.byProfile
            overviewByTag = report.byTag
            overviewByKind = report.byKind
            overviewAmounts = report.amountsByCurrency
            overviewByDayProject = try chartRows(store: tracker.store, report: report, entries: entries)
            heatmapCells = Heatmap.cells(entries: entries)
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// The per-day, per-project hours and amounts the chart plots. Built from the
    /// same entries the table shows, so a tag or customer filter is reflected
    /// here too. Work uses the same net hours as the table and footer (automatic
    /// break charged to the day); travel and commute keep their own rate and
    /// currency, so the chart and footer always tell one story.
    private func chartRows(
        store: Store,
        report: Report,
        entries: [TimeEntry]
    ) throws -> [DayProjectTotal] {
        let calendar = Formatting.calendar
        var projectCache: [Int64: String] = [:]
        var profileCache: [Int64: Profile] = [:]
        let rateChanges = try store.allRateChanges()
        // Work seconds per client and day, the base for the automatic deduction.
        var workDayTotal: [ProfileDay: TimeInterval] = [:]
        for entry in entries where entry.kind == .work {
            let day = calendar.startOfDay(for: entry.startedAt)
            workDayTotal[ProfileDay(profileId: entry.profileId, day: day), default: 0] += entry.duration()
        }
        struct Key: Hashable { var label: String; var currency: Currency }
        var grouped: [Date: [Key: (seconds: TimeInterval, cents: Int)]] = [:]
        for entry in entries where entry.kind != .pause {
            let day = calendar.startOfDay(for: entry.startedAt)
            let profile: Profile?
            if let cached = profileCache[entry.profileId] {
                profile = cached
            } else {
                profile = try store.profile(id: entry.profileId)
                if let profile { profileCache[entry.profileId] = profile }
            }
            let baseLabel: String
            if let projectId = entry.projectId {
                if let cached = projectCache[projectId] {
                    baseLabel = cached
                } else {
                    let project = try store.project(id: projectId)
                    baseLabel = project?.label ?? "(no project)"
                    projectCache[projectId] = baseLabel
                }
            } else {
                baseLabel = "(no project)"
            }
            let label = entry.kind == .work ? baseLabel : "\(baseLabel) · \(entry.kind.label)"
            var seconds = entry.duration()
            if entry.kind == .work {
                let key = ProfileDay(profileId: entry.profileId, day: day)
                let dayTotal = workDayTotal[key] ?? 0
                let deducted = min(report.breakByProfileDay[key] ?? 0, dayTotal)
                let share = dayTotal > 0 ? max(0, dayTotal - deducted) / dayTotal : 1
                seconds *= share
            }
            let currency = profile?.currency ?? .eur
            let cents: Int
            if let profile, entry.billable {
                if entry.kind == .work {
                    let rate = profile.effectiveRateCents(
                        on: entry.startedAt, changes: rateChanges[entry.profileId] ?? []
                    )
                    cents = profile.amountCents(for: seconds, rateCents: rate)
                } else if entry.kind == .travel {
                    cents = profile.amountCents(for: seconds, rateCents: profile.rateCents(for: .travel))
                } else {
                    cents = profile.amountCents(for: seconds, rateCents: profile.rateCents(for: .commute))
                }
            } else {
                cents = 0
            }
            var bucket = grouped[day, default: [:]][Key(label: label, currency: currency), default: (0, 0)]
            bucket.seconds += seconds
            bucket.cents += cents
            grouped[day, default: [:]][Key(label: label, currency: currency)] = bucket
        }
        return grouped
            .flatMap { day, projects in
                projects.map { key, value in
                    DayProjectTotal(
                        day: day, project: key.label, seconds: value.seconds,
                        cents: value.cents, currency: key.currency
                    )
                }
            }
            .sorted { ($0.day, $0.project, $0.currency.rawValue) < ($1.day, $1.project, $1.currency.rawValue) }
    }

    /// The chart currency comes from the rows on screen. With several currencies
    /// the user picks one; amounts in different currencies are never added.
    var chartCurrency: Currency {
        if overviewCurrencies.count == 1, let only = overviewCurrencies.first { return only }
        if let preferredChartCurrency, overviewCurrencies.contains(preferredChartCurrency) {
            return preferredChartCurrency
        }
        return overviewCurrencies.first ?? .eur
    }

    /// The chart rows for one currency.
    func chartRows(for currency: Currency) -> [DayProjectTotal] {
        overviewByDayProject.filter { $0.currency == currency }
    }

    /// Whether the chart has any amount at all, so the "show amount" toggle only
    /// appears when there is something to show.
    var chartHasAmount: Bool {
        chartRows(for: chartCurrency).contains { $0.cents > 0 }
    }

    var overviewRange: DateRange {
        Reporting.range(period, containing: anchor)
    }

    func shiftPeriod(_ direction: Int) {
        let component: Calendar.Component
        switch period {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        }
        if let moved = Formatting.calendar.date(byAdding: component, value: direction, to: anchor) {
            anchor = moved
        }
    }

    func projects(for profileId: Int64) -> [Project] {
        projectsPerProfile[profileId] ?? []
    }

    /// The break rule of a customer, so the correction forms can default to the
    /// break that is configured for them.
    func breakRule(for profileId: Int64) -> BreakRule {
        profiles.first { $0.profile.id == profileId }?.profile.breakRule ?? .default
    }

    func updateEntry(
        id: Int64,
        projectId: Int64?,
        start: Date,
        end: Date?,
        breakStart: Date?,
        breakEnd: Date?,
        note: String,
        tags: [String]? = nil,
        status: EntryStatus,
        kind: EntryKind = .work,
        billable: Bool = true
    ) {
        guard let tracker else { return }
        let start = Formatting.minute(start)
        let end = end.map(Formatting.minute)
        let breakStart = breakStart.map(Formatting.minute)
        let breakEnd = breakEnd.map(Formatting.minute)
        guard end == nil || end! >= start else {
            errorMessage = "The end is before the start."
            return
        }
        do {
            let previous = try? tracker.store.entry(id: id)
            try tracker.store.updateEntry(
                id: id,
                projectId: .some(projectId),
                startedAt: start,
                endedAt: .some(end),
                tags: tags,
                status: status,
                kind: kind,
                billable: billable,
                note: .some(note.isEmpty ? nil : note)
            )
            // The store validates that the break falls within the block.
            if let breakStart, let breakEnd, end != nil {
                try tracker.store.setBreak(id: id, breakStart: breakStart, breakEnd: breakEnd)
            } else {
                try tracker.store.clearBreak(id: id)
            }
            if let previous {
                record("Edit block",
                    perform: { [weak self] in
                        try? self?.tracker?.store.updateEntry(
                            id: id,
                            projectId: .some(previous.projectId),
                            startedAt: previous.startedAt,
                            endedAt: .some(previous.endedAt),
                            breakStartedAt: .some(previous.breakStartedAt),
                            breakEndedAt: .some(previous.breakEndedAt),
                            tags: previous.tags,
                            status: previous.status,
                            kind: previous.kind,
                            billable: previous.billable,
                            note: .some(previous.note)
                        )
                    },
                    revert: { [weak self] in
                        try? self?.tracker?.store.updateEntry(
                            id: id,
                            projectId: .some(projectId),
                            startedAt: start,
                            endedAt: .some(end),
                            breakStartedAt: .some(breakStart),
                            breakEndedAt: .some(breakEnd),
                            tags: tags,
                            status: status,
                            kind: kind,
                            billable: billable,
                            note: .some(note.isEmpty ? nil : note)
                        )
                    })
            }
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Moves a block on the timeline: start and end shift together, break included.
    func shiftEntry(id: Int64, minutes: Int) {
        guard minutes != 0, let tracker, let entry = try? tracker.store.entry(id: id) else { return }
        let delta = TimeInterval(minutes * 60)
        updateEntry(
            id: id, projectId: entry.projectId,
            start: entry.startedAt.addingTimeInterval(delta),
            end: entry.endedAt?.addingTimeInterval(delta),
            breakStart: entry.breakStartedAt?.addingTimeInterval(delta),
            breakEnd: entry.breakEndedAt?.addingTimeInterval(delta),
            note: entry.note ?? "", status: entry.status, kind: entry.kind, billable: entry.billable
        )
    }

    /// Changes the end of a block on the timeline, for dragging its right edge.
    func resizeEntryEnd(id: Int64, minutes: Int) {
        guard minutes != 0, let tracker, let entry = try? tracker.store.entry(id: id), let currentEnd = entry.endedAt else {
            return
        }
        let delta = TimeInterval(minutes * 60)
        let lowest = max(entry.startedAt.addingTimeInterval(60), entry.breakEndedAt ?? entry.startedAt)
        let newEnd = max(lowest, currentEnd.addingTimeInterval(delta))
        updateEntry(
            id: id, projectId: entry.projectId,
            start: entry.startedAt, end: newEnd,
            breakStart: entry.breakStartedAt, breakEnd: entry.breakEndedAt,
            note: entry.note ?? "", status: entry.status, kind: entry.kind, billable: entry.billable
        )
    }

    @discardableResult
    func addEntry(
        profileId: Int64,
        projectId: Int64?,
        start: Date,
        end: Date,
        breakStart: Date? = nil,
        breakEnd: Date? = nil,
        note: String,
        tags: [String] = [],
        kind: EntryKind = .work,
        billable: Bool = true
    ) -> Int64? {
        guard let tracker else { return nil }
        let start = Formatting.minute(start)
        let end = Formatting.minute(end)
        let breakStart = breakStart.map(Formatting.minute)
        let breakEnd = breakEnd.map(Formatting.minute)
        guard end > start else {
            errorMessage = "The end must be after the start."
            return nil
        }
        guard breakStart == nil || breakEnd == nil
            || (breakStart! >= start && breakEnd! <= end && breakStart! < breakEnd!) else {
            errorMessage = "The break must fall within the block and have a positive duration."
            return nil
        }
        do {
            let entry = try tracker.store.createEntry(
                profileId: profileId, projectId: projectId, startedAt: start, endedAt: end,
                breakStartedAt: breakStart, breakEndedAt: breakEnd,
                tags: tags, status: .completed, source: .manual, kind: kind, billable: billable,
                note: note.isEmpty ? nil : note
            )
            record("Add block",
                perform: { [weak self] in
                    try? self?.tracker?.store.deleteEntry(id: entry.id)
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.store.createEntry(
                        profileId: entry.profileId,
                        projectId: entry.projectId,
                        startedAt: entry.startedAt,
                        endedAt: entry.endedAt,
                        breakStartedAt: entry.breakStartedAt,
                        breakEndedAt: entry.breakEndedAt,
                        tags: entry.tags,
                        status: entry.status,
                        source: entry.source,
                        kind: entry.kind,
                        billable: entry.billable,
                        note: entry.note
                    )
                })
            refresh()
            return entry.id
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    @discardableResult
    func duplicateEntry(id: Int64) -> Int64? {
        guard let tracker else { return nil }
        do {
            let duplicate = try tracker.store.duplicateEntry(id: id)
            record("Duplicate block",
                perform: { [weak self] in
                    try? self?.tracker?.store.deleteEntry(id: duplicate.id)
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.store.duplicateEntry(id: id)
                })
            refresh()
            return duplicate.id
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    @discardableResult
    func deleteEntry(id: Int64) -> Bool {
        guard let tracker else { return false }
        do {
            let previous = try? tracker.store.entry(id: id)
            try tracker.store.deleteEntry(id: id)
            if let previous {
                var restoredId: Int64?
                record("Delete block",
                    perform: { [weak self] in
                        restoredId = try? self?.tracker?.store.createEntry(
                            profileId: previous.profileId,
                            projectId: previous.projectId,
                            startedAt: previous.startedAt,
                            endedAt: previous.endedAt,
                            breakStartedAt: previous.breakStartedAt,
                            breakEndedAt: previous.breakEndedAt,
                            idleSeconds: previous.idleSeconds,
                            tags: previous.tags,
                            status: previous.status,
                            source: previous.source,
                            kind: previous.kind,
                            billable: previous.billable,
                            note: previous.note
                        ).id
                    },
                    revert: { [weak self] in
                        if let restoredId { try? self?.tracker?.store.deleteEntry(id: restoredId) }
                    })
            }
            refresh()
            return true
        } catch {
            errorMessage = "\(error)"
            return false
        }
    }

    /// CSV of the shown period, with the same customer and tag filters as the
    /// table on screen.
    func exportCSV() -> String? {
        guard let tracker else { return nil }
        do {
            let range = overviewRange
            return try CSVExport.export(
                store: tracker.store, from: range.start, to: range.end,
                profileId: profileFilter, tag: tagsEnabled ? tagFilter : nil
            )
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    func suggestedExportName() -> String {
        let range = overviewRange
        switch period {
        case .day: return "hours-\(Formatting.day(range.start)).csv"
        case .week: return "hours-week-\(Formatting.day(range.start)).csv"
        case .month: return "hours-\(String(Formatting.day(range.start).prefix(7))).csv"
        }
    }

    // MARK: - Invoicing

    /// The month the invoices window acts on. Can be moved to any month to
    /// invoice by hand; the reminder and the menu set the starting month.
    @Published var invoicePeriod: DateRange = Invoicing.previousMonthRange(containing: Date())

    /// Whether one invoice covers a month, a week or two weeks.
    @Published var invoicePeriodKind: InvoicePeriodKind = .month

    /// A document another pane asked to open, such as a VAT figure. The invoices
    /// view consumes it and clears it, so the same number can be requested again.
    @Published var focusedInvoiceNumber: String?
    /// True when the document was opened from the VAT return, so closing it
    /// returns to the same quarter, rate and currency.
    @Published var invoiceOpenedFromVAT = false
    /// The VAT return's own filters live on the model so switching to an invoice
    /// and back does not reset them.
    @Published var vatPeriod = VATPeriod.containing(Date())
    @Published var vatFilterRate: Int?
    @Published var vatFilterCurrency: Currency?
    /// Draft inputs per customer and exact period, so a PO number or attachment
    /// choice stays with the period it belongs to and survives tab switches.
    @Published var invoiceDraftPO: [String: String] = [:] { didSet { persistInvoiceDrafts() } }
    @Published var invoiceDraftEmail: [String: String] = [:] { didSet { persistInvoiceDrafts() } }
    @Published var invoiceDraftAttachCSV: [String: Bool] = [:] { didSet { persistInvoiceDrafts() } }
    @Published var invoiceDraftAttachHoursPDF: [String: Bool] = [:] { didSet { persistInvoiceDrafts() } }
    private static let invoiceDraftsKey = "invoice-drafts"
    /// The workspace tab a route asked for. The workspace consumes it.
    @Published var showReassignSheet = false
    @Published var requestedEntryId: Int64?
    @Published var requestedWorkspaceTab: String?
    /// The settings tab a route asked for, consumed by the settings pane.
    @Published var requestedSettingsTab: String?
    /// The invoicing section (documents, costs or VAT) a route asked for.
    @Published var requestedInvoicingSection: String?
    /// The customer whose projects should open in a sheet over the workspace.
    @Published var projectsSheetProfileId: Int64?
    /// A customer field to focus after routing, such as a missing billing address.
    @Published var customerFocusField: String?
    /// Present the welcome sheet over the work window.
    @Published var showWelcomeSheet = false
    /// Ask the menu-bar label to bring the one work window forward.
    @Published private(set) var shouldOpenMain = false

    /// Moves the invoices window one period forward or back.
    func shiftInvoicePeriod(_ direction: Int) {
        invoicePeriod = invoicePeriodKind.shifted(direction, from: invoicePeriod.start)
    }

    /// Switches the invoice length, keeping the same starting day.
    func setInvoicePeriodKind(_ kind: InvoicePeriodKind) {
        invoicePeriodKind = kind
        invoicePeriod = kind.range(containing: invoicePeriod.start)
    }

    /// The month that just ended: what the automatic reminder opens.
    func showPreviousInvoiceMonth() {
        invoicePeriodKind = .month
        invoicePeriod = Invoicing.previousMonthRange(containing: Date())
    }

    /// The period we are in now: the starting point when the window is opened by
    /// hand, so the hours booked so far can be invoiced right away. Keeps the
    /// chosen length (month, week or two weeks).
    func showCurrentInvoicePeriod() {
        invoicePeriod = invoicePeriodKind.range(containing: Date())
    }

    struct InvoiceCandidate: Identifiable {
        var profile: Profile
        var grossSeconds: TimeInterval
        var netSeconds: TimeInterval
        var expensesCents: Int = 0
        /// The amounts shown on the card. For an issued invoice these come from
        /// the frozen document, never from today's hours or rate.
        var amountCents: Int
        var subtotalCents: Int = 0
        var vatCents: Int = 0
        var totalCents: Int = 0
        var lines: [InvoiceLine] = []
        var number: String?
        var issuedAt: Date?
        /// The draft calculated from the data now, so a post-issue difference can
        /// be named separately instead of silently changing the issued amount.
        var currentSubtotalCents: Int = 0
        var currentVatCents: Int = 0
        var currentTotalCents: Int = 0
        var currentLines: [InvoiceLine] = []
        var postIssueDeltaCents: Int = 0
        /// Another issued invoice covering part of this period, if any. Export
        /// and send are refused before a second document is written.
        var overlapNumber: String? = nil
        var overlapRange: String? = nil
        var periodStart: Date
        var periodEnd: Date
        var highlights: Int = 0
        var id: Int64 { profile.id }
        var isIssued: Bool { number != nil }
        /// Stable key for draft inputs such as PO and attachment choices.
        var draftKey: String { Self.draftKey(profileId: profile.id, start: periodStart, end: periodEnd) }

        static func draftKey(profileId: Int64, start: Date, end: Date) -> String {
            "\(profileId)|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))"
        }
    }

    /// Every customer whose draft invoice for the period has content, or that
    /// already has a number for it. The draft is the same calculation the final
    /// document uses, so a retainer-only customer appears here too. Once a
    /// document is issued its frozen figures are shown, with any later change
    /// named separately as a post-issue difference.
    func invoiceCandidates() -> [InvoiceCandidate] {
        guard let tracker else { return [] }
        let period = invoicePeriod
        var result: [InvoiceCandidate] = []
        for profile in (try? tracker.store.profiles()) ?? [] {
            guard let draft = try? Invoicing.draft(
                store: tracker.store, profileId: profile.id, period: period
            ) else { continue }
            let number = try? tracker.store.issuedInvoiceNumber(
                profileId: profile.id, periodStart: period.start, periodEnd: period.end
            )
            if draft.grossSeconds <= 0 && !draft.hasAmounts && number == nil { continue }
            var subtotal = draft.subtotalCents
            var vat = draft.vatCents
            var total = draft.totalCents
            var lines = draft.lines
            var netSeconds = draft.netSeconds
            var issuedAt: Date?
            var overlapNumber: String?
            var overlapRange: String?
            if number == nil,
               let overlap = try? tracker.store.overlappingIssuedInvoice(
                   profileId: profile.id, periodStart: period.start, periodEnd: period.end
               ) {
                overlapNumber = overlap.number
                let last = Formatting.calendar.date(byAdding: .day, value: -1, to: overlap.periodEnd) ?? overlap.periodEnd
                overlapRange = "\(Formatting.day(overlap.periodStart)) – \(Formatting.day(last))"
            }
            if let number, let row = try? tracker.store.issuedInvoice(number: number) {
                let document = try? Invoicing.document(store: tracker.store, number: number)
                issuedAt = row.issuedAt
                if let document {
                    subtotal = document.subtotalCents
                    vat = document.vatCents
                    total = document.totalCents
                    lines = document.lines
                    netSeconds = document.netSeconds
                } else {
                    subtotal = row.totalCents
                    vat = 0
                    total = row.totalCents
                }
            }
            result.append(InvoiceCandidate(
                profile: draft.profile,
                grossSeconds: draft.grossSeconds,
                netSeconds: netSeconds,
                expensesCents: draft.expensesCents,
                amountCents: subtotal,
                subtotalCents: subtotal,
                vatCents: vat,
                totalCents: total,
                lines: lines,
                number: number,
                issuedAt: issuedAt,
                currentSubtotalCents: draft.subtotalCents,
                currentVatCents: draft.vatCents,
                currentTotalCents: draft.totalCents,
                currentLines: draft.lines,
                postIssueDeltaCents: draft.totalCents - total,
                overlapNumber: overlapNumber,
                overlapRange: overlapRange,
                periodStart: period.start,
                periodEnd: period.end
            ))
        }
        return result.sorted { $0.profile.name.localizedCaseInsensitiveCompare($1.profile.name) == .orderedAscending }
    }

    /// The live draft behind one candidate, with the per-project breakdown.
    func currentInvoiceDraft(for candidate: InvoiceCandidate) -> InvoiceDraft? {
        guard let tracker else { return nil }
        return try? Invoicing.draft(
            store: tracker.store,
            profileId: candidate.profile.id,
            period: DateRange(start: candidate.periodStart, end: candidate.periodEnd)
        )
    }

    /// Every invoice issued so far, for the history list.
    func issuedInvoices() -> [Store.IssuedInvoice] {
        (try? tracker?.store.issuedInvoices()) ?? []
    }

    /// Jumps the invoices window to the period a stored invoice covers.
    func showInvoicePeriod(_ range: DateRange) {
        invoicePeriodKind = InvoicePeriodKind.matching(start: range.start, end: range.end)
        invoicePeriod = range
    }

    /// Removes one invoice from the history. The hours remain.
    func deleteInvoice(_ invoice: Store.IssuedInvoice) {
        guard let tracker else { return }
        do {
            try tracker.store.deleteInvoice(number: invoice.number)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Records that an invoice was paid, or reopens it again.
    func setInvoicePaid(_ invoice: Store.IssuedInvoice, paid: Bool) {
        guard let tracker else { return }
        do {
            try tracker.store.setInvoicePaid(number: invoice.number, paidAt: paid ? Date() : nil)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Issued invoices that are still open: not paid, not a credit note and with
    /// something to pay.
    var outstandingInvoices: [Store.IssuedInvoice] {
        issuedInvoices().filter { !$0.isCredit && !$0.isPaid && $0.totalCents > 0 }
    }

    /// Open invoices that are past their due date.
    var overdueInvoices: [Store.IssuedInvoice] {
        outstandingInvoices.filter { $0.isOverdue() }
    }

    /// The open amount per currency. Several currencies are kept apart, since
    /// they cannot be added up into one figure.
    var outstandingTotals: [(currency: Currency, cents: Int)] {
        var totals: [Currency: Int] = [:]
        for invoice in outstandingInvoices { totals[invoice.currency, default: 0] += invoice.totalCents }
        return totals.map { ($0.key, $0.value) }.sorted { $0.cents > $1.cents }
    }

    /// Builds the invoice for one customer and the invoiced month. Allocates the
    /// number the first time and reuses it afterwards.
    func makeInvoice(profileId: Int64, poNumber: String?) -> Invoice? {
        makeInvoice(profileId: profileId, period: invoicePeriod, poNumber: poNumber)
    }

    /// The same, for any month: what the history list uses to rebuild an old one.
    func makeInvoice(profileId: Int64, period: DateRange, poNumber: String?) -> Invoice? {
        guard let tracker else { return nil }
        do {
            return try Invoicing.invoice(
                store: tracker.store, profileId: profileId, period: period, poNumber: poNumber
            )
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    /// A concept document with "CONCEPT" as its number. Nothing is stored and
    /// no invoice number is allocated.
    func makeConceptInvoice(profileId: Int64, period: DateRange, poNumber: String?) -> Invoice? {
        guard let tracker else { return nil }
        do {
            return try Invoicing.previewDocument(
                store: tracker.store, profileId: profileId, period: period, poNumber: poNumber
            )
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    /// Opens the blocks behind a project line in Hours, with the customer and
    /// period selected and the first block highlighted.
    func openInvoiceBreakdown(
        profileId: Int64,
        period: DateRange,
        entryIds: [Int64]
    ) {
        guard let tracker, !entryIds.isEmpty else { return }
        let first = entryIds.first.flatMap { try? tracker.store.entry(id: $0) }
        let kind = InvoicePeriodKind.matching(start: period.start, end: period.end)
        profileFilter = profileId
        tagFilter = nil
        switch kind {
        case .month:
            self.period = .month
            anchor = period.start
        case .week:
            self.period = .week
            anchor = period.start
        case .twoWeeks:
            self.period = .month
            anchor = first?.startedAt ?? period.start
        }
        requestedEntryId = first?.id ?? entryIds.first
        requestedWorkspaceTab = "hours"
    }

    /// The day check for all clients on one day. Empty issues/gaps when the
    /// database is unavailable.
    func dayReview(for day: Date) -> DayReview {
        guard let tracker else { return DayReview.review(entries: [], day: day) }
        return (try? DayReview.build(store: tracker.store, day: day))
            ?? DayReview.review(entries: [], day: day)
    }

    /// Fills a reviewed day gap with a pause, internal work or client work, and
    /// records it as one undoable step.
    @discardableResult
    func fillGap(
        _ gap: DayReview.Gap,
        with destination: DayReview.Destination,
        note: String? = nil
    ) -> Int64? {
        guard let tracker else { return nil }
        do {
            let entry = try DayReview.fill(
                gap, with: destination, store: tracker.store,
                fallbackProfileId: allProfiles.first?.id, note: note
            )
            record("Add gap block",
                perform: { [weak self] in
                    try? self?.tracker?.store.deleteEntry(id: entry.id)
                },
                revert: { [weak self] in
                    _ = try? self?.tracker?.store.createEntry(
                        profileId: entry.profileId, projectId: entry.projectId,
                        startedAt: entry.startedAt, endedAt: entry.endedAt,
                        status: entry.status, source: entry.source,
                        kind: entry.kind, billable: entry.billable, note: entry.note
                    )
                })
            refresh()
            return entry.id
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    /// Creates the credit note that reverses an issued invoice, with its own
    /// number and a reference to the original.
    func makeCredit(originalNumber: String) -> Invoice? {
        guard let tracker else { return nil }
        do {
            return try Invoicing.credit(store: tracker.store, originalNumber: originalNumber)
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    /// Rebuilds a stored credit note for its PDF or UBL export.
    func makeCredit(_ credit: Store.IssuedInvoice) -> Invoice? {
        guard let tracker else { return nil }
        do {
            return try Invoicing.restoredCredit(store: tracker.store, credit: credit)
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    /// The issued document exactly as it was frozen, or a reconstruction for
    /// rows from an older build. This is what history PDF, UBL and resend use.
    func issuedDocument(_ item: Store.IssuedInvoice) -> Invoice? {
        guard let tracker else { return nil }
        do {
            return try Invoicing.document(store: tracker.store, number: item.number)
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    func profile(id: Int64) -> Profile? {
        try? tracker?.store.profile(id: id)
    }

    func write(_ invoice: Invoice, to url: URL, includeHours: Bool = false) -> Bool {
        do {
            try InvoicePDF.data(for: invoice, hours: includeHours ? try invoiceHours(for: invoice) : nil)
                .write(to: url)
            return true
        } catch {
            errorMessage = "Could not write the invoice: \(error)"
            return false
        }
    }

    /// The hour sheet that can follow the invoice as extra PDF pages. The frozen
    /// sheet is used for an issued document, so its pages match what was sent.
    private func invoiceHours(for invoice: Invoice) throws -> InvoiceHours {
        guard let tracker else {
            throw TrackerError.invalidRange("the database is not open")
        }
        if let stored = try Invoicing.storedHours(store: tracker.store, number: invoice.number) {
            return stored
        }
        return try InvoiceHours.build(
            store: tracker.store,
            profileId: invoice.profile.id,
            from: invoice.periodStart,
            to: invoice.periodEnd
        )
    }

    /// Writes the UBL/Peppol XML for the invoice, for import in bookkeeping.
    func writeUBL(_ invoice: Invoice, to url: URL) -> Bool {
        do {
            try UBLExport.data(for: invoice).write(to: url)
            return true
        } catch {
            errorMessage = "Could not write the UBL file: \(error)"
            return false
        }
    }

    /// Sends the invoice as a PDF attachment, optionally with the hour sheet as
    /// extra PDF pages and/or the hours CSV. Blocking SMTP runs off the main
    /// thread; the Keychain supplies the password.
    func sendInvoice(
        _ invoice: Invoice,
        to recipient: String,
        attachCSV: Bool,
        includeHours: Bool = false
    ) async throws {
        let settings = invoiceSettings()
        guard settings.canSendEmail else {
            throw SMTPError.configuration("Set the SMTP server and sender address under Invoice settings first.")
        }
        let password = Keychain.smtpPassword()
        guard !password.isEmpty else {
            throw SMTPError.configuration("No SMTP password stored. Add it under Invoice settings.")
        }
        let configuration = SMTPConfiguration(
            host: settings.smtpHost,
            port: settings.smtpPort,
            username: settings.smtpUsername,
            password: password,
            from: settings.smtpFromEmail,
            useTLS: settings.smtpUseTLS
        )
        var csv: Data?
        if attachCSV, let tracker {
            // An issued invoice sends the frozen hour sheet; only a draft without
            // one falls back to the hours recorded now.
            if let frozen = try? Invoicing.storedHours(store: tracker.store, number: invoice.number),
               let profile = try? tracker.store.profile(id: invoice.profile.id) {
                csv = Data(CSVExport.export(hours: frozen, profile: profile).utf8)
            } else {
                let text = try CSVExport.export(
                    store: tracker.store, from: invoice.periodStart, to: invoice.periodEnd,
                    profileId: invoice.profile.id
                )
                csv = Data(text.utf8)
            }
        }
        let message = InvoiceEmail.message(
            for: invoice, to: recipient,
            pdf: InvoicePDF.data(for: invoice, hours: includeHours ? try invoiceHours(for: invoice) : nil),
            csv: csv, includeUBL: settings.attachUBL
        )
        do {
            try await Task.detached(priority: .userInitiated) {
                try SMTPClient.send(message, configuration: configuration)
            }.value
        } catch {
            try? tracker?.store.recordInvoiceSend(number: invoice.number, error: "\(error)")
            throw error
        }
        try? tracker?.store.recordInvoiceSend(number: invoice.number)
    }

    /// Sends a short message to yourself, to check the settings.
    func sendTestEmail(to recipient: String) async throws {
        let settings = invoiceSettings()
        guard settings.canSendEmail else {
            throw SMTPError.configuration("Set the SMTP server and sender address under Invoice settings first.")
        }
        let password = Keychain.smtpPassword()
        guard !password.isEmpty else {
            throw SMTPError.configuration("No SMTP password stored. Add it under Invoice settings.")
        }
        let configuration = SMTPConfiguration(
            host: settings.smtpHost,
            port: settings.smtpPort,
            username: settings.smtpUsername,
            password: password,
            from: settings.smtpFromEmail,
            useTLS: settings.smtpUseTLS
        )
        let message = EmailMessage(
            from: settings.smtpFromEmail,
            to: [recipient],
            subject: "Tickoala test message",
            body: "Your Tickoala email settings work.\r\n"
        )
        try await Task.detached(priority: .userInitiated) {
            try SMTPClient.send(message, configuration: configuration)
        }.value
    }

    func exportMonthlyCSV(profileId: Int64, to url: URL) -> Bool {
        exportMonthlyCSV(profileId: profileId, period: invoicePeriod, to: url)
    }

    func exportMonthlyCSV(profileId: Int64, period: DateRange, to url: URL) -> Bool {
        guard let tracker else { return false }
        do {
            let csv = try CSVExport.export(
                store: tracker.store, from: period.start, to: period.end, profileId: profileId
            )
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            errorMessage = "Could not export: \(error)"
            return false
        }
    }

    /// Exports the frozen hours of an issued document, so the history CSV matches
    /// the original attachment. An old document without a stored sheet falls back
    /// to the current export.
    func exportIssuedCSV(_ item: Store.IssuedInvoice, to url: URL) -> Bool {
        guard let tracker else { return false }
        do {
            if let stored = try Invoicing.storedHours(store: tracker.store, number: item.number),
               let profile = try? tracker.store.profile(id: item.profileId) {
                let csv = CSVExport.export(hours: stored, profile: profile)
                try csv.write(to: url, atomically: true, encoding: .utf8)
                return true
            }
            let csv = try CSVExport.export(
                store: tracker.store, from: item.periodStart, to: item.periodEnd, profileId: item.profileId
            )
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            errorMessage = "Could not export: \(error)"
            return false
        }
    }

    /// The Today screen exports today's blocks only; the general filtered export
    /// lives in Hours where its period, customer and tag are visible.
    func exportTodayCSV() -> String? {
        guard let tracker else { return nil }
        do {
            let range = Reporting.range(.day, containing: Date())
            return try CSVExport.export(store: tracker.store, from: range.start, to: range.end)
        } catch {
            errorMessage = "\(error)"
            return nil
        }
    }

    func suggestedTodayExportName() -> String {
        "hours-\(Formatting.day(Date())).csv"
    }

    func invoiceSettings() -> InvoiceSettings {
        (try? tracker?.store.invoiceSettings()) ?? .default
    }

    /// The quarterly VAT return for the given period, or `nil` on a read error.
    func vatReport(for period: VATPeriod) -> VATReport? {
        guard let tracker else { return nil }
        return try? VAT.report(store: tracker.store, period: period)
    }

    func saveInvoiceSettings(_ settings: InvoiceSettings) {
        guard let tracker else { return }
        do {
            try tracker.store.updateInvoiceSettings(settings)
        } catch {
            errorMessage = "\(error)"
        }
    }

    func updateCustomerInvoicing(
        id: Int64,
        billingAddress: String,
        vatNumber: String,
        vatRatePercent: Int,
        poNumber: String,
        billingEmail: String,
        billingCc: String
    ) {
        guard let tracker else { return }
        do {
            try tracker.store.updateProfileInvoicing(
                id: id, billingAddress: billingAddress, vatNumber: vatNumber,
                vatRatePercent: vatRatePercent, poNumber: poNumber,
                billingEmail: billingEmail, billingCc: billingCc
            )
            refreshSoon()
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Once per month: on the first weekday, ask to invoice the month before.
    private func checkInvoiceReminder() {
        guard !shouldOpenInvoices, let tracker else { return }
        guard Invoicing.isReminderDue() else { return }
        let period = Invoicing.previousMonthRange(containing: Date())
        let key = "invoice-reminder-shown"
        if UserDefaults.standard.string(forKey: key) == Formatting.day(period.start) { return }
        UserDefaults.standard.set(Formatting.day(period.start), forKey: key)

        let profiles = (try? tracker.store.profiles()) ?? []
        let hasHours = profiles.contains { profile in
            guard let report = try? Reporting.report(
                store: tracker.store, period: .month, containing: period.start, profileId: profile.id
            ) else { return false }
            return report.total > 0
        }
        if hasHours {
            showPreviousInvoiceMonth()
            shouldOpenInvoices = true
        }
    }

    /// The label opened the window; no need to ask again.
    func acknowledgeInvoiceReminder() {
        shouldOpenInvoices = false
    }

    /// Once a week, review the week that just ended. The week is remembered, so
    /// it fires once per week and not on every refresh; an empty week is skipped.
    private func checkWeeklySummary() {
        guard weeklySummaryEnabled, let tracker else { return }
        let weekStart = Formatting.day(Reporting.range(.week, containing: Date()).start)
        let key = "weekly-summary-shown"
        guard UserDefaults.standard.string(forKey: key) != weekStart else { return }
        // Mark it done before looking, so a week with no work is not retried all
        // week long.
        UserDefaults.standard.set(weekStart, forKey: key)
        do {
            let summary = try WeeklySummary.make(store: tracker.store)
            guard summary.report.total > 0 else { return }
            weeklySummaryNotice = WeeklySummaryNotice(
                title: "Your week in review", body: summary.notificationText
            )
            if weeklySummaryEmail { sendWeeklySummaryEmail(summary) }
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Emails the weekly review to yourself over the invoice SMTP settings.
    private func sendWeeklySummaryEmail(_ summary: WeeklySummary) {
        let settings = invoiceSettings()
        guard settings.canSendEmail else { return }
        let recipient = (settings.senderEmail.isEmpty ? settings.smtpFromEmail : settings.senderEmail)
            .trimmingCharacters(in: .whitespaces)
        guard !recipient.isEmpty else { return }
        let password = Keychain.smtpPassword()
        guard !password.isEmpty else { return }
        let configuration = SMTPConfiguration(
            host: settings.smtpHost,
            port: settings.smtpPort,
            username: settings.smtpUsername,
            password: password,
            from: settings.smtpFromEmail,
            useTLS: settings.smtpUseTLS
        )
        let message = EmailMessage(
            from: settings.smtpFromEmail.isEmpty ? settings.senderEmail : settings.smtpFromEmail,
            to: [recipient],
            subject: summary.subject,
            body: summary.body
        )
        // Silent on failure: the review is a nicety, not something to nag about.
        Task.detached(priority: .utility) {
            try? SMTPClient.send(message, configuration: configuration)
        }
    }

    /// Builds the review now and emails it, for the "Send now" button.
    func sendWeeklySummaryNow() {
        guard let tracker else { return }
        do {
            let summary = try WeeklySummary.make(store: tracker.store)
            guard invoiceSettings().canSendEmail else {
                errorMessage = "Set the SMTP server under Invoice settings to email the summary."
                return
            }
            sendWeeklySummaryEmail(summary)
            weeklySummaryNotice = WeeklySummaryNotice(
                title: "Your week in review", body: summary.notificationText
            )
        } catch {
            errorMessage = "\(error)"
        }
    }

    /// Once a day, announce the oldest invoice that is past its due date. The
    /// day is remembered, so it is a nudge and not a nag; marking the invoice
    /// paid clears it.
    private func checkOverdueReminder() {
        let overdue = overdueInvoices
        guard let oldest = overdue.max(by: { $0.daysLate() < $1.daysLate() }) else {
            if overdueAlert != nil { overdueAlert = nil }
            return
        }
        let key = "overdue-reminder-shown"
        let today = Formatting.day(Date())
        guard UserDefaults.standard.string(forKey: key) != today else { return }
        UserDefaults.standard.set(today, forKey: key)
        overdueAlert = OverdueAlert(
            count: overdue.count,
            oldestNumber: oldest.number,
            customerName: oldest.profileName,
            daysLate: oldest.daysLate()
        )
    }

    // MARK: - Import

    /// Opens a file picker and imports a Toggl Track, Harvest or Clockify CSV
    /// export. The picker carries the format and an optional client override; the
    /// result is shown in an alert. Running it twice skips what is already there.
    func importEntriesPanel() {
        guard let tracker else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.message = "Choose the CSV you exported from your old time tracker"

        let formatPopup = NSPopUpButton()
        for format in ImportFormat.allCases { formatPopup.addItem(withTitle: format.label) }
        formatPopup.selectItem(at: 0)
        let clientField = NSTextField(string: "")
        clientField.placeholderString = "use the file's client column"
        clientField.widthAnchor.constraint(equalToConstant: 160).isActive = true
        let userField = NSTextField(string: "")
        userField.placeholderString = "everyone in the file"
        userField.widthAnchor.constraint(equalToConstant: 130).isActive = true

        let stack = NSStackView(views: [
            NSTextField(labelWithString: "Format:"), formatPopup,
            NSTextField(labelWithString: "Client:"), clientField,
            NSTextField(labelWithString: "User:"), userField,
        ])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        panel.accessoryView = stack

        NSApp.activateForUI()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let index = max(0, min(formatPopup.indexOfSelectedItem, ImportFormat.allCases.count - 1))
        let format = ImportFormat.allCases[index]
        let override = clientField.stringValue.trimmingCharacters(in: .whitespaces)
        let user = userField.stringValue.trimmingCharacters(in: .whitespaces)

        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            var entries = try Importer.parse(text, format: format, user: user)
            if !override.isEmpty {
                entries = entries.map { var entry = $0; entry.client = override; return entry }
            }
            let summary = try Importer.apply(
                entries, to: tracker.store, tagsEnabled: tagsEnabled
            )
            refresh()
            presentAlert(title: "Import complete", message: "\(format.label): \(summary.description).")
        } catch {
            errorMessage = "\(error)"
            presentAlert(title: "Import failed", message: "\(error)")
        }
    }

    private func presentAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - Backup and restore

    /// Writes a full copy of the database to a file the user picks.
    func backupToFilePanel() {
        guard let tracker else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Backup.suggestedFileName()
        panel.message = "Save a full backup of your Tickoala data"
        NSApp.activateForUI()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Backup.write(store: tracker.store, to: url)
            let peeked = try? Backup.peek(at: url)
            let detail = peeked.map { "\n\nContains \($0.summary)." } ?? ""
            presentAlert(title: "Backup saved", message: "\(url.path)\(detail)")
        } catch {
            errorMessage = "\(error)"
            presentAlert(title: "Backup failed", message: "\(error)")
        }
    }

    /// Replaces the whole database with a backup file the user picks. This is a
    /// one-way door, so it asks for confirmation first and names what the backup
    /// holds. The current database is closed, replaced and reopened in place.
    func restoreFromFilePanel() {
        let open = NSOpenPanel()
        open.allowsMultipleSelection = false
        open.message = "Choose a Tickoala backup to restore"
        NSApp.activateForUI()
        guard open.runModal() == .OK, let url = open.url else { return }

        let peeked: Backup.Peek
        do {
            peeked = try Backup.peek(at: url)
        } catch {
            presentAlert(title: "Not a backup", message: "\(error)")
            return
        }
        let confirm = NSAlert()
        confirm.messageText = "Restore this backup?"
        confirm.informativeText = "This replaces everything currently in Tickoala with:\n\n"
            + "\(peeked.summary)\n\nYour current data is kept beside the database as a safety copy. "
            + "Tickoala's windows will close and reopen."
        confirm.addButton(withTitle: "Restore")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        do {
            let destination = URL(fileURLWithPath: try Store.defaultDatabasePath())
            // Close the live handle so the file can be replaced, then reopen.
            tracker = nil
            try Backup.restore(from: url, to: destination)
            tracker = Tracker(store: try Store(path: destination.path))
            clearOpenQuestions()
            refresh()
            presentAlert(title: "Restored", message: "Your data is back from \(url.lastPathComponent).")
        } catch {
            // Try to reopen the old database so the app keeps working.
            if let path = try? Store.defaultDatabasePath(), let store = try? Store(path: path) {
                tracker = Tracker(store: store)
            }
            errorMessage = "\(error)"
            presentAlert(title: "Restore failed", message: "\(error)")
        }
    }

    /// Drops any pending prompts whose subjects may no longer exist after a
    /// restore (a network switch, a project choice, an idle question).
    private func clearOpenQuestions() {
        pendingNetworkSwitch = nil
        pendingWifiProjectSelection = nil
        pendingIdle = nil
        undoStack.removeAll()
        redoStack.removeAll()
        updateUndoAvailability()
    }

    /// Every route into the app goes through the one work window. These helpers
    /// set the destination and ask the menu-bar label to bring that window up.
    func openWorkspace(tab: String, section: String? = nil, settingsTab: String? = nil) {
        requestedWorkspaceTab = tab
        requestedInvoicingSection = section
        requestedSettingsTab = settingsTab
    }

    /// Opens the workspace on the customer management pane.
    func showCustomers(newCustomer: Bool = false, focusField: String? = nil, profileId: Int64? = nil) {
        if let profileId { selectedCustomerId = profileId }
        if newCustomer { wantsNewCustomerForm = true }
        customerFocusField = focusField
        openWorkspace(tab: "customers")
    }

    /// Opens the workspace on the settings pane, optionally on one tab.
    func showSettings(tab: String? = nil) {
        openWorkspace(tab: "settings", settingsTab: tab)
    }

    /// The Dock icon was clicked while a window was open: show Settings again.
    func requestSettingsWindow() {
        openWorkspace(tab: "settings")
        shouldOpenSettings = true
    }

    /// The label opened the window; no need to ask again.
    func acknowledgeSettingsWindow() {
        shouldOpenSettings = false
    }

    /// Bring the work window forward without changing the shown destination.
    func requestMainWindow() {
        shouldOpenMain = true
    }

    func acknowledgeMainWindow() {
        shouldOpenMain = false
    }

    // MARK: - Undo

    /// A project or block change made from a window, with how to take it back and
    /// how to put it back. Only these are recorded; timer control and customer
    /// edits are not.
    private struct UndoStep {
        let title: String
        let perform: () -> Void
        let revert: () -> Void
    }

    private var undoStack: [UndoStep] = []
    private var redoStack: [UndoStep] = []

    /// Short name of what Cmd+Z would take back, for the menu.
    var undoTitle: String { undoStack.last?.title ?? "Undo" }
    /// Short name of what Shift+Cmd+Z would put back, for the menu.
    var redoTitle: String { redoStack.last?.title ?? "Redo" }

    private func record(_ title: String, perform: @escaping () -> Void, revert: @escaping () -> Void) {
        undoStack.append(UndoStep(title: title, perform: perform, revert: revert))
        // A new change makes the earlier redo history unreachable.
        redoStack.removeAll()
        // Keep the recent changes only; an unbounded stack is just memory.
        if undoStack.count > 50 { undoStack.removeFirst() }
        updateUndoAvailability()
    }

    /// Takes back the last project or block change.
    func undo() {
        guard let step = undoStack.popLast() else { return }
        step.perform()
        redoStack.append(step)
        updateUndoAvailability()
        refresh()
    }

    /// Puts back the last change that was taken back.
    func redo() {
        guard let step = redoStack.popLast() else { return }
        step.revert()
        undoStack.append(step)
        updateUndoAvailability()
        refresh()
    }

    private func updateUndoAvailability() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func perform(_ action: (Tracker) throws -> Void) {
        guard let tracker else { return }
        do {
            try action(tracker)
            refresh()
        } catch {
            errorMessage = "\(error)"
        }
    }
}
