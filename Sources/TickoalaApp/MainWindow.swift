import AppKit
import SwiftUI
import TickoalaCore

/// The hub: the status of every customer with direct control, and the way into
/// the overview, invoices and the lists. Opened with "Open Tickoala" from the menu.
struct MainWindow: View {
    @ObservedObject var model: AppModel
    /// When the window is embedded in the workspace, opening hours or invoicing
    /// switches the workspace tab instead of opening a second window.
    var onOpenHours: (() -> Void)? = nil
    var onOpenInvoicing: (() -> Void)? = nil
    var onOpenHoursFor: ((Int64) -> Void)? = nil
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    quickStart
                    if model.profiles.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No customer configured yet.")
                                .foregroundStyle(.secondary)
                            Button("Add customer") { open("customers") }
                        }
                    }
                    ForEach(model.profiles, id: \.profile.id) { item in
                        CustomerCard(
                            model: model, item: item,
                            onOpenHours: onOpenHoursFor.map { open in { open(item.profile.id) } }
                        )
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer
        }
        .frame(minWidth: 560, minHeight: 500)
        .tickoalaWindowBackground()
    }

    private var header: some View {
        HStack(spacing: 12) {
            koala
            VStack(alignment: .leading, spacing: 1) {
                Text("Tickoala")
                    .font(.title2.bold())
                Text("Background time tracking")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("v\(model.updateChecker.currentVersion)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(14)
    }

    private var koala: some View {        Group {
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
        .frame(width: 36, height: 36)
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

    /// Favourite and recent customer+project pairs, one click each, so a stopped
    /// day can pick up where it left off without hunting through the projects.
    @ViewBuilder
    private var quickStart: some View {
        let favorites = model.favoriteStarts
        let recents = model.recentStarts
        let starts = favorites + recents.filter { recent in
            !favorites.contains(where: { $0.id == recent.id })
        }
        if !starts.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Start again").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(starts.prefix(8)) { start in
                            quickStartButton(start)
                        }
                    }
                }
            }
        }
    }

    private func quickStartButton(_ start: AppModel.QuickStart) -> some View {
        Button {
            model.startQuick(profileId: start.profileId, projectId: start.projectId)
        } label: {
            Text(start.label)
                .lineLimit(1)
        }
        .help("Start tracking \(start.label)")
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Overview") {
                if let onOpenHours { onOpenHours() } else { open("overview") }
            }
            Button("Invoices") {
                if let onOpenInvoicing {
                    onOpenInvoicing()
                } else {
                    NSApp.activateForUI()
                    model.showCurrentInvoicePeriod()
                    openWindow(id: "invoices")
                }
            }
            // Grouped in a menu: seven buttons in one row overflow the window at
            // its minimum width and clip the last ones.
            Menu("Manage") {
                Button("Projects") { open("projects") }
                Button("Customers") { open("customers") }
                Button("Expenses") { open("expenses") }
            }
            .fixedSize()
            Spacer()
            Button("Export CSV") { exportCSV() }
            Button("Settings") { open("settings") }
        }
        .padding(12)
    }

    private func open(_ id: String) {
        NSApp.activateForUI()
        openWindow(id: id)
    }

    private func exportCSV() {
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
}

/// One customer: status, totals, project and the start/pause/stop controls.
private struct CustomerCard: View {
    @ObservedObject var model: AppModel
    let item: ProfileStatus
    var onOpenHours: (() -> Void)? = nil

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 9, height: 9)
                Text(item.profile.name)
                    .font(.headline)
                Spacer()
                Text(item.statusHeadline)
                    .font(.headline)
                    .monospacedDigit()
            }

            HStack(spacing: 6) {
                if let onOpenHours {
                    Button {
                        onOpenHours()
                    } label: {
                        Text("Today \(Formatting.duration(item.todayTotal))")
                    }
                    .buttonStyle(.plain)
                    .help("Show this customer's blocks for today")
                } else {
                    Text("Today \(Formatting.duration(item.todayTotal))")
                }
                Text("· Week \(Formatting.duration(item.weekTotal))")
                if item.todayBreak > 0 {
                    Text("· break −\(Formatting.duration(item.todayBreak))")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            HStack {
                Picker("Project", selection: projectBinding) {
                    if projects.isEmpty {
                        Text("No active projects").tag(Int64?.none)
                    }
                    ForEach(projects) { project in
                        Text(project.label).tag(Int64?.some(project.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 320)
                .disabled(projects.isEmpty)

                Spacer()
                controls
            }

            if let attention = item.attention {
                HStack {
                    Text("⚠︎ \(attention)")
                        .foregroundStyle(.orange)
                    Button("Clear notice") {
                        model.clearAttention(profileId: item.profile.id)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.gray.opacity(contrast == .increased ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.primary.opacity(contrast == .increased ? 0.3 : 0), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var controls: some View {
        if item.runningEntry != nil {
            Button("Pause") { model.pause(profileId: item.profile.id) }
            Button("Stop") { model.stop(profileId: item.profile.id) }
        } else if item.mode == .paused {
            Button("Resume") { model.resume(profileId: item.profile.id) }
        } else {
            Button("Start") { model.start(profileId: item.profile.id) }
                .disabled(item.project == nil)
        }
    }

    private var projects: [Project] {
        model.projects(for: item.profile.id)
    }

    private var projectBinding: Binding<Int64?> {
        Binding(
            get: { item.project?.id },
            set: { id in
                guard let id, id != item.project?.id else { return }
                model.selectProject(profileId: item.profile.id, projectId: id)
            }
        )
    }

    private var color: Color {
        switch item.mode {
        case .working: .green
        case .paused: .orange
        case .attention: .red
        case .stopped: .secondary
        }
    }
}
