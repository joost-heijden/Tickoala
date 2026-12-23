import AppKit
import SwiftUI
import TickoalaCore

/// The menu bar menu: the fastest way to start, pause, stop and switch. It stays
/// compact no matter how many customers exist; everything configured once lives
/// in the one work window under Settings.
struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.canUndo || model.canRedo {
            if model.canUndo {
                Button("Undo \(model.undoTitle)") { model.undo() }
                    .keyboardShortcut("z", modifiers: .command)
            }
            if model.canRedo {
                Button("Redo \(model.redoTitle)") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            Divider()
        }

        if model.profiles.isEmpty {
            Text("No customer configured yet")
            Button("Add customer…") {
                model.wantsNewCustomerForm = true
                open("customers")
            }
        }

        idlePrompt
        networkPrompts
        runningSection
        temporarySection
        quickStartSection
        warningsSection

        Divider()

        Button("Open Tickoala") {
            NSApp.activateForUI()
            openWindow(id: "main")
        }

        Button("Hours") {
            open("hours")
        }
        .keyboardShortcut("o")

        Button("Invoicing") {
            open("invoicing", section: "documents")
        }
        .keyboardShortcut("i")

        Button("Settings…") {
            model.showSettings()
            open("settings")
        }
        .keyboardShortcut(",", modifiers: .command)

        if let error = model.errorMessage {
            Divider()
            Text("Error: \(error)")
        }

        if let version = model.updateChecker.availableVersion {
            Divider()
            Text("Version \(version) available")
            Button("View the new version") {
                NSWorkspace.shared.open(UpdateChecker.releasesURL)
            }
        }

        Divider()

        Button("Quit Tickoala") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func open(_ tab: String, section: String? = nil) {
        NSApp.activateForUI()
        model.openWorkspace(tab: tab, section: section)
        openWindow(id: "main")
    }

    // MARK: - Running work

    @ViewBuilder
    private var runningSection: some View {
        let running = model.profiles.filter { $0.runningEntry != nil }
        let paused = model.profiles.filter { $0.mode == .paused }
        ForEach(running, id: \.profile.id) { item in
            Section(item.profile.name) {
                Text(item.statusHeadline)
                if model.showEarningsInMenu {
                    Text("Month \(Formatting.money(cents: item.monthAmountCents, currency: item.profile.currency))")
                        .monospacedDigit()
                }
                if item.todayBreak > 0 {
                    Text("Net, break today -\(Formatting.duration(item.todayBreak))")
                }
                Button("Pause") { model.pause(profileId: item.profile.id) }
                Button("Stop") { model.stop(profileId: item.profile.id) }
                Button("Assign last minutes…") {
                    model.showReassignSheet = true
                    open("today")
                }
                Menu("Switch temporarily…") {
                    ForEach(model.profiles.filter { $0.profile.id != item.profile.id && $0.runningEntry == nil }, id: \.profile.id) { other in
                        let projects = model.projects(for: other.profile.id)
                        if projects.isEmpty {
                            Button(other.profile.name) {
                                model.startTemporary(profileId: other.profile.id, projectId: nil)
                            }
                        } else {
                            Menu(other.profile.name) {
                                ForEach(projects) { project in
                                    Button(project.label) {
                                        model.startTemporary(profileId: other.profile.id, projectId: project.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        ForEach(paused, id: \.profile.id) { item in
            Section(item.profile.name) {
                Text("Paused")
                Text("Today \(Formatting.duration(item.todayTotal))")
                Button("Resume") { model.resume(profileId: item.profile.id) }
                Button("End workday") { model.stop(profileId: item.profile.id) }
            }
        }
    }

    /// Work interrupted by a temporary switch, ready to continue in one click.
    @ViewBuilder
    private var temporarySection: some View {
        if let suggestion = model.temporarySuggestion {
            Section("Temporary switch") {
                Button("Continue with \(suggestion.label)") {
                    model.resumeTemporary()
                }
                Button("Not now") {
                    model.dismissTemporarySuggestion()
                }
            }
        }
    }

    // MARK: - Quick start

    /// At most three recent or pinned combinations stay one click away; the rest
    /// lives behind "Other customer or project…" so the menu never scrolls away
    /// from Stop and Open Tickoala.
    @ViewBuilder
    private var quickStartSection: some View {
        let favorites = model.favoriteStarts
        let recents = model.recentStarts.filter { recent in
            !favorites.contains(where: { $0.id == recent.id })
        }
        let recent = Array((favorites + recents).prefix(3))
        if !recent.isEmpty || !model.activeProfiles.isEmpty {
            Section("Start") {
                ForEach(recent) { start in
                    quickStartButton(start)
                }
                if !model.activeProfiles.isEmpty {
                    Menu("Other customer or project…") {
                        ForEach(model.profiles, id: \.profile.id) { item in
                            let projects = model.projects(for: item.profile.id)
                            if projects.isEmpty {
                                Text("\(item.profile.name) — no active projects")
                            } else {
                                Menu(item.profile.name) {
                                    ForEach(projects) { project in
                                        Button(project.id == item.project?.id
                                               ? "✓ \(project.label)"
                                               : project.label) {
                                            model.startQuick(profileId: item.profile.id, projectId: project.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// One quick-start row: start or switch on click, with a context menu to pin.
    @ViewBuilder
    private func quickStartButton(_ start: AppModel.QuickStart) -> some View {
        let otherRunning = model.profiles.contains {
            $0.runningEntry != nil && $0.profile.id != start.profileId
        }
        Button(otherRunning ? "Switch to \(start.label)" : "Start \(start.label)") {
            model.startQuick(profileId: start.profileId, projectId: start.projectId)
        }
        .contextMenu {
            Button(start.isFavorite ? "Unpin" : "Pin as favorite") {
                model.toggleFavoriteStart(profileId: start.profileId, projectId: start.projectId)
            }
        }
    }

    // MARK: - Warnings

    @ViewBuilder
    private var warningsSection: some View {
        let attention = model.profiles.filter { $0.attention != nil }
        if !attention.isEmpty {
            Section("Needs attention") {
                ForEach(attention, id: \.profile.id) { item in
                    if let notice = item.attention {
                        Text("\(item.profile.name): \(notice)")
                        Button("Open Today") {
                            model.selectedCustomerId = item.profile.id
                            open("today")
                        }
                        Button("Clear notice") { model.clearAttention(profileId: item.profile.id) }
                    }
                }
            }
        }

        if model.showBudgetWarnings {
            let warned = model.profiles.flatMap { item in
                model.budgetedProjects(for: item.profile.id).compactMap { project -> String? in
                    guard let budget = model.budget(for: project.id), budget.level != .ok && budget.level != .none else { return nil }
                    return budgetLine(project: project, budget: budget)
                }
            }
            if !warned.isEmpty {
                Section("Budgets") {
                    ForEach(warned, id: \.self) { line in
                        Text(line)
                    }
                }
            }
        }

        let totals = model.outstandingTotals
        if !totals.isEmpty {
            let overdue = model.overdueInvoices.count
            Section("Invoices") {
                ForEach(totals.indices, id: \.self) { index in
                    Text("Outstanding \(Formatting.money(cents: totals[index].cents, currency: totals[index].currency))")
                }
                if overdue > 0 {
                    Text("\(overdue) overdue")
                }
                Button("Open invoices") {
                    open("invoicing", section: "documents")
                }
            }
        }
    }

    /// The idle question, kept in the menu so it can still be answered after the
    /// notification has gone.
    @ViewBuilder
    private var idlePrompt: some View {
        if let pending = model.pendingIdle {
            Section("Away from the Mac") {
                Text("Away for \(Formatting.duration(pending.seconds))")
                    .font(.headline)
                Text("Discard that time from the block, or keep it?")
                Button("Discard the idle time") { model.discardIdleTime() }
                Button("Keep it") { model.keepIdleTime() }
            }
            Divider()
        }
    }

    /// A question the user has to answer right now, so it stays in the menu.
    @ViewBuilder
    private var networkPrompts: some View {
        if let selection = model.pendingWifiProjectSelection {
            Section("Network") {
                Text("Multiple projects for \(selection.ssid)")
                    .font(.headline)
                Text("Choose the right project to start.")
                ForEach(selection.projects) { project in
                    Button(project.label) {
                        model.chooseWifiProject(selection, projectId: project.id)
                    }
                }
                Button("Cancel") { model.cancelWifiProjectSelection() }
            }
            Divider()
        }

        if let pending = model.pendingNetworkSwitch {
            Section("Network") {
                Text("Network changed to \(model.displayContext(pending.context))")
                    .font(.headline)
                Text("Now running: \(pending.runningLabel)")
                Button("Keep \(pending.runningLabel) running") {
                    model.keepRunningAfterNetworkSwitch()
                }
                Button("Start a new block at \(model.displayContext(pending.context))") {
                    model.startNewBlockAfterNetworkSwitch()
                }
                Button("Stop \(pending.runningLabel)") {
                    model.stopAfterNetworkSwitch()
                }
            }
            Divider()
        }
    }

    /// A burn-down line for the menu: how much is left, or how far over.
    private func budgetLine(project: Project, budget: ProjectBudget) -> String {
        if budget.isOver {
            return "\(project.label): over budget by \(Formatting.duration(budget.overSeconds))"
        }
        return "\(project.label): \(Formatting.duration(budget.remainingSeconds)) of \(Formatting.duration(budget.budgetSeconds)) left"
    }
}
