import AppKit
import SwiftUI
import TickoalaCore

/// Everything that is configured once and rarely changed, in one window: start at
/// login, presence detection, breaks, invoices and updates. The menu keeps the
/// daily work.
struct SettingsWindow: View {
    @ObservedObject var model: AppModel
    @State private var tab = "General"

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings(model: model)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("General")
            DetectionSettings(model: model)
                .tabItem { Label("Detection", systemImage: "wifi") }
                .tag("Detection")
            BreakWindow(model: model)
                .tabItem { Label("Workday", systemImage: "sun.max") }
                .tag("Workday")
            InvoiceSettingsWindow(model: model)
                .tabItem { Label("Invoices", systemImage: "doc.text") }
                .tag("Invoices")
            UpdateSettings(model: model)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
                .tag("Updates")
        }
        // macOS draws the tab strip flush against the title bar; a little top
        // margin keeps it clear of the window title.
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tickoalaWindowBackground()
        .onAppear(perform: applyRequestedTab)
        .onChange(of: model.requestedSettingsTab) { _ in applyRequestedTab() }
    }

    private func applyRequestedTab() {
        guard let requested = model.requestedSettingsTab else { return }
        tab = requested
        model.requestedSettingsTab = nil
    }
}

/// Start at login, the welcome screen and the version.
private struct GeneralSettings: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FormSection(title: "Start automatically") {
                    Toggle(isOn: Binding(
                        get: { model.launchAtLogin.isEnabled },
                        set: { model.launchAtLogin.setEnabled($0) }
                    )) {
                        Text("Start Tickoala automatically at login")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let error = model.launchAtLogin.errorMessage {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(error).foregroundStyle(.primary)
                        }
                        Button("Open Login Items") {
                            model.launchAtLogin.openLoginItemsSettings()
                        }
                    }
                }

                FormSection(title: "Menu bar") {
                    Toggle(isOn: $model.showTimerInIcon) {
                        Text("Show the running timer next to the menu bar icon")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                FormSection(title: "Month revenue") {
                    Toggle(isOn: $model.showEarningsInIcon) {
                        Text("Show this month's revenue next to the menu bar icon")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Toggle(isOn: $model.showEarningsInMenu) {
                        Text("Show this month's revenue per customer in the menu")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                FormSection(title: "Weekly summary") {
                    Toggle(isOn: $model.weeklySummaryEnabled) {
                        Text("Review last week once a week")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Toggle(isOn: $model.weeklySummaryEmail) {
                        Text("Also email it to me")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .disabled(!model.weeklySummaryEnabled)
                    if model.weeklySummaryEnabled && model.weeklySummaryEmail {
                        if model.invoiceSettings().canSendEmail {
                            HStack {
                                Text("Sent over the SMTP server from Invoice settings, to your sender address.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Send now") { model.sendWeeklySummaryNow() }
                            }
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text("Set the SMTP server under Invoice settings first.")
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }

                FormSection(title: "Project budgets") {
                    Toggle(isOn: $model.showBudgetWarnings) {
                        Text("Warn when a project reaches 80% and 100% of its hour budget")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                FormSection(title: "Data") {
                    HStack {
                        Button("Import time entries…") { model.importEntriesPanel() }
                        Button("Back up everything…") { model.backupToFilePanel() }
                        Button("Restore a backup…") { model.restoreFromFilePanel() }
                        Spacer()
                    }
                }

                FormSection(title: "About") {
                    LabeledContent("Version", value: model.updateChecker.currentVersion)
                    HStack {
                        Button("Show welcome screen") {
                            model.showWelcomeSheet = true
                        }
                        Button("View on GitHub") {
                            NSWorkspace.shared.open(UpdateChecker.repositoryURL)
                        }
                        Spacer()
                    }
                }
            }
            .padding(16)
            .toggleStyle(.switch)
        }
    }
}

/// How Tickoala knows where you are, and what it sees right now.
private struct DetectionSettings: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FormSection(title: "Detect by") {
                    Picker("Detect by", selection: $model.presenceSource) {
                        ForEach(PresenceSource.allCases, id: \.self) { source in
                            Text(source.label).tag(source)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                FormSection(title: "Status") {
                    Text(currentStatus)
                    if let outcome = model.lastWifiOutcome {
                        Text(outcome)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if model.wifi.access.needsAttention {
                    FormSection(title: "Location Services") {
                        Text(model.wifi.access.explanation
                             ?? "Tickoala only reads the Wi-Fi network name, nothing else.")
                        Button("Grant Location Services access") {
                            NSApp.activateForUI()
                            model.wifi.requestAccess()
                        }
                    }
                }

                if model.presenceSource == .wifi, let ssid = model.wifi.currentSSID, !model.isKnownNetwork(ssid) {
                    FormSection(title: "This network") {
                        Text("Network: \(ssid) (not linked)")
                        Menu("Link \(ssid) to") {
                            ForEach(model.profiles, id: \.profile.id) { item in
                                Button(item.profile.name) {
                                    model.linkCurrentNetwork(to: item.profile.id)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private var currentStatus: String {
        if model.presenceSource == .location {
            if let name = model.currentLocationName { return "Location: \(name)" }
            if model.wifi.latitude != nil { return "Not at a stored location" }
            return "Waiting for a location fix…"
        }
        if let ssid = model.wifi.currentSSID {
            return "Network: \(ssid)\(model.isKnownNetwork(ssid) ? "" : " (not linked)")"
        }
        return "No network connection"
    }
}

/// The daily version check and the escape hatch to turn it off.
private struct UpdateSettings: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FormSection(title: "Version") {
                    LabeledContent("Current version", value: model.updateChecker.currentVersion)
                    if let version = model.updateChecker.availableVersion {
                        Text("Version \(version) is available.")
                        Button("View the new version") {
                            NSWorkspace.shared.open(UpdateChecker.releasesURL)
                        }
                    } else {
                        Text(model.updateChecker.statusText)
                            .foregroundStyle(.secondary)
                    }
                }

                FormSection(title: "Automatic check") {
                    Toggle("Check for a new version once a day", isOn: Binding(
                        get: { model.updateChecker.isEnabled },
                        set: { enabled in
                            if enabled {
                                model.updateChecker.enable()
                            } else {
                                model.updateChecker.disable()
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                    HStack {
                        Button("Check now") { model.updateChecker.checkNow() }
                            .disabled(model.updateChecker.isChecking)
                        if model.updateChecker.isChecking {
                            ProgressView().controlSize(.small)
                        }
                    }
                    if let error = model.updateChecker.lastError {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Last check failed: \(error)")
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}
