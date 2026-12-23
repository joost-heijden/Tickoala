import AppKit
import SwiftUI
import TickoalaCore

/// Today: the active timer first, then recent work and a compact customer list.
/// The menu bar stays the fastest way to start and stop; this is the calm place
/// to see what is running and switch.
struct MainWindow: View {
    @ObservedObject var model: AppModel
    var onOpenHours: (() -> Void)? = nil
    var onOpenInvoicing: (() -> Void)? = nil
    var onOpenHoursFor: ((Int64) -> Void)? = nil
    var onOpenCustomers: (() -> Void)? = nil
    var onOpenSettings: (() -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    @State private var search = ""
    @State private var onboardingMode: StartMode = .manual
    /// Recent projects keep their order while Today is open, so starting one
    /// never moves the next row under the pointer.
    @State private var recentOrder: [AppModel.QuickStart] = []

    private enum StartMode: String, CaseIterable, Identifiable {
        case manual, automatic
        var id: String { rawValue }
        var label: String { self == .manual ? "Start manually" : "Start automatically" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if model.profiles.isEmpty {
                        onboarding
                    } else {
                        nowPanel
                        recentWork
                        customerList
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        .onAppear { snapshotRecentOrder() }
    }

    private func snapshotRecentOrder() {
        let favorites = model.favoriteStarts
        let recents = model.recentStarts.filter { recent in
            !favorites.contains(where: { $0.id == recent.id })
        }
        recentOrder = Array((favorites + recents).prefix(6))
    }

    private var header: some View {
        HStack(spacing: 12) {
            koala
            VStack(alignment: .leading, spacing: 1) {
                Text("Today")
                    .font(.title2.bold())
                Text(summaryLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
    }

    private var summaryLine: String {
        let worked = Formatting.duration(model.profiles.reduce(0) { $0 + $1.todayTotal })
        if model.profiles.contains(where: { $0.runningEntry != nil }) {
            return "Working · today \(worked)"
        }
        return "No timer active · today \(worked)"
    }

    private var koala: some View {
        Group {
            if let image = koalaImage {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "clock.badge.checkmark")
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 32, height: 32)
        .foregroundStyle(Color.accentColor)
    }

    private var koalaImage: NSImage? {
        let theme = colorScheme == .dark ? "dark" : "light"
        guard let url = Bundle.tickoalaURL(
            forResource: "tickoala-menu-working-\(theme)",
            withExtension: "svg"
        ), let image = NSImage(contentsOf: url) else {
            return nil
        }
        image.isTemplate = true
        return image
    }

    // MARK: - First run

    private var onboarding: some View {
        FormSection(title: "Welcome to Tickoala") {
            Text("Tickoala lives in the menu bar and can start tracking by itself when you join a customer's Wi-Fi, or you can start a timer by hand. Pick how you want to begin.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Picker("", selection: $onboardingMode) {
                ForEach(StartMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(onboardingMode == .manual
                 ? "Add a customer, then its first project, then press Start. You can link Wi-Fi or a location later."
                 : "Add a customer with its Wi-Fi network or location, then its first project. Tickoala starts when you arrive.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Add your first customer") {
                model.wantsNewCustomerForm = true
                onOpenCustomers?()
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: - Active work

    /// One fixed-height Now panel: starting, pausing or stopping swaps only its
    /// contents, so the projects and customer list below never jump down.
    private var nowPanel: some View {
        let running = model.profiles.first { $0.runningEntry != nil }
        let paused = model.profiles.first { $0.mode == .paused }
        return Group {
            if let running {
                activeTimerCard(running)
            } else if let paused {
                pausedCard(paused)
            } else {
                idleCard
            }
        }
        .frame(height: 158, alignment: .topLeading)
    }

    private var idleCard: some View {
        FormSection {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "circle")
                        .foregroundStyle(.secondary)
                    Text("No timer active")
                        .font(.headline)
                    Spacer()
                    Text("Today \(Formatting.duration(model.profiles.reduce(0) { $0 + $1.todayTotal }))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text("0:00")
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let suggestion = model.temporarySuggestion {
                    HStack(spacing: 8) {
                        Text("Continue with \(suggestion.label)")
                            .font(.callout)
                            .lineLimit(1)
                        Button("Continue") { model.resumeTemporary() }
                            .controlSize(.small)
                        Button("Not now") { model.dismissTemporarySuggestion() }
                            .controlSize(.small)
                    }
                } else {
                    Text("Start a recent project or pick a customer below.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func activeTimerCard(_ item: ProfileStatus) -> some View {
        FormSection {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(item.profile.name) · \(item.project?.label ?? "no project")")
                            .font(.headline)
                        HStack(spacing: 6) {
                            Text("Working since \(Formatting.clock(item.runningEntry?.startedAt ?? Date()))")
                            if let remaining = item.includedRemainingSeconds {
                                Text("· Bundle \(Formatting.duration(remaining)) left")
                            }
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Circle()
                        .fill(Color.green)
                        .frame(width: 9, height: 9)
                }
                Text(Formatting.duration(item.elapsedCurrent))
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("Elapsed \(Formatting.duration(item.elapsedCurrent))")
                HStack(spacing: 8) {
                    Button("Pause") { model.pause(profileId: item.profile.id) }
                    Button("Stop") { model.stop(profileId: item.profile.id) }
                    Button("Assign last minutes…") {
                        model.showReassignSheet = true
                    }
                    Spacer()
                    Button("Today \(Formatting.duration(item.todayTotal))") {
                        onOpenHoursFor?(item.profile.id)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .help("Show this customer's blocks for today")
                }
            }
        }
    }

    private func pausedCard(_ item: ProfileStatus) -> some View {
        FormSection {
            HStack(spacing: 10) {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(item.profile.name) · Paused")
                        .font(.headline)
                    Text("Today \(Formatting.duration(item.todayTotal))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Resume") { model.resume(profileId: item.profile.id) }
                Button("End workday") { model.stop(profileId: item.profile.id) }
            }
        }
    }

    // MARK: - Recent work

    @ViewBuilder
    private var recentWork: some View {
        let starts = recentOrder
        if !starts.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Recent projects")
                    .font(.headline)
                VStack(spacing: 4) {
                    ForEach(starts) { start in
                        recentRow(start)
                    }
                }
            }
        }
    }

    private func recentRow(_ start: AppModel.QuickStart) -> some View {
        let otherRunning = model.status?.profiles.contains { $0.runningEntry != nil && $0.profile.id != start.profileId } ?? false
        let running = model.status?.profiles.contains { item in
            guard item.profile.id == start.profileId, let entry = item.runningEntry else { return false }
            return start.projectId == nil || entry.projectId == start.projectId
        } ?? false
        return HStack(spacing: 8) {
            Text(start.label)
                .lineLimit(1)
            Spacer()
            if running {
                Label("Loopt", systemImage: "record.circle")
                    .font(.callout)
                    .foregroundStyle(.green)
                    .labelStyle(.titleAndIcon)
            } else {
                Button {
                    model.toggleFavoriteStart(profileId: start.profileId, projectId: start.projectId)
                } label: {
                    Image(systemName: start.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(start.isFavorite ? Color.yellow : Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(start.isFavorite ? "Unpin \(start.label)" : "Pin \(start.label)")
                .help(start.isFavorite ? "Unpin from recent projects" : "Pin as favorite")
                Button(otherRunning ? "Switch" : "Start") {
                    model.startQuick(profileId: start.profileId, projectId: start.projectId)
                }
                .controlSize(.small)
                .help(otherRunning ? "Switch to \(start.label)" : "Start tracking \(start.label)")
            }
        }
        .padding(.vertical, 3)
    }

    // MARK: - Customers

    private var customerList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Customers")
                    .font(.headline)
                Spacer()
                TextField("", text: $search, prompt: Text("Search customers"))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .multilineTextAlignment(.leading)
            }
            let shown = model.profiles.filter {
                search.trimmingCharacters(in: .whitespaces).isEmpty
                    || $0.profile.name.localizedCaseInsensitiveContains(search)
            }
            if shown.isEmpty {
                Text("No customer matches ‘\(search)’.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(shown, id: \.profile.id) { item in
                        compactCustomerRow(item)
                    }
                }
            }
        }
    }

    private func compactCustomerRow(_ item: ProfileStatus) -> some View {
        let projects = model.projects(for: item.profile.id)
        let anyOtherRunning = model.profiles.contains { $0.runningEntry != nil && $0.profile.id != item.profile.id }
        let fixedFeeOnly = (model.retainer(for: item.profile.id)?.isSet == true) && projects.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color(for: item.mode))
                    .frame(width: 8, height: 8)
                Text(item.profile.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if let attention = item.attention {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help(attention)
                }
                if let onOpenHoursFor {
                    Button("Today \(Formatting.duration(item.todayTotal))") {
                        onOpenHoursFor(item.profile.id)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .help("Show this customer's blocks for today")
                } else {
                    Text("Today \(Formatting.duration(item.todayTotal))")
                }
                Text("· Week \(Formatting.duration(item.weekTotal))")
                    .foregroundStyle(.secondary)
                if let remaining = item.includedRemainingSeconds {
                    Text("· Bundle \(Formatting.duration(remaining)) left")
                        .foregroundStyle(remaining > 0 ? Color.secondary : Color.orange)
                        .help("Included hours remaining this month before extra work starts")
                }
            }
            .font(.subheadline)

            HStack(spacing: 8) {
                if fixedFeeOnly {
                    Text("Fixed fee · no project needed")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                } else if projects.isEmpty {
                    Text("No active projects")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Create project") {
                        model.selectedCustomerId = item.profile.id
                        onOpenCustomers?()
                    }
                    .controlSize(.small)
                } else {
                    Picker("Project", selection: projectBinding(item, projects: projects)) {
                        if item.project == nil {
                            Text("Choose a project").tag(Int64?.none)
                        }
                        ForEach(projects) { project in
                            Text(project.label).tag(Int64?.some(project.id))
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280)
                    Spacer()
                    HStack(spacing: 6) {
                        controls(item, anyOtherRunning: anyOtherRunning)
                    }
                    .frame(width: 176, alignment: .trailing)
                }
            }

            if let attention = item.attention {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(attention)
                        .font(.caption)
                    Button("Clear") { model.clearAttention(profileId: item.profile.id) }
                        .controlSize(.mini)
                }
            }
        }
        .padding(10)
        .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.06)))
    }

    @ViewBuilder
    private func controls(_ item: ProfileStatus, anyOtherRunning: Bool) -> some View {
        if item.runningEntry != nil {
            Button("Pause") { model.pause(profileId: item.profile.id) }
                .controlSize(.small)
            Button("Stop") { model.stop(profileId: item.profile.id) }
                .controlSize(.small)
        } else if item.mode == .paused {
            Button("Resume") { model.resume(profileId: item.profile.id) }
                .controlSize(.small)
            Button("End workday") { model.stop(profileId: item.profile.id) }
                .controlSize(.small)
        } else {
            Button(anyOtherRunning ? "Switch" : "Start") { model.start(profileId: item.profile.id) }
                .controlSize(.small)
                .disabled(item.project == nil)
                .help(anyOtherRunning
                      ? "Close the running timer and start \(item.profile.name)"
                      : "Start tracking \(item.profile.name)")
        }
    }

    private func projectBinding(_ item: ProfileStatus, projects: [Project]) -> Binding<Int64?> {
        Binding(
            get: { item.project?.id },
            set: { id in
                guard let id, id != item.project?.id else { return }
                model.selectProject(profileId: item.profile.id, projectId: id)
            }
        )
    }

    private func color(for mode: TrackerMode) -> Color {
        switch mode {
        case .working: .green
        case .paused: .orange
        case .attention: .red
        case .stopped: .secondary
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Hours") {
                onOpenHours?()
            }
            Button("Invoicing") {
                onOpenInvoicing?()
            }
            Button("Export today") { exportToday() }
                .help("Exports today's blocks for every customer")
            Spacer()
            Button("Settings") { onOpenSettings?() }
        }
        .padding(12)
    }

    private func exportToday() {
        guard let csv = model.exportTodayCSV() else { return }
        NSApp.activateForUI()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = model.suggestedTodayExportName()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.message = "Export today's blocks"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            model.errorMessage = "Could not export: \(error)"
        }
    }
}

/// "Working 3:42 (no signal since 12:00)" or a short status word; shared by the
/// menu and the hub window.
extension ProfileStatus {
    var statusHeadline: String {
        switch mode {
        case .working:
            let pending = pendingStopAt.map { " (no signal since \(Formatting.clock($0)))" } ?? ""
            return "\(mode.label) \(Formatting.duration(elapsedCurrent))\(pending)"
        case .paused, .stopped, .attention:
            return mode.label
        }
    }
}
