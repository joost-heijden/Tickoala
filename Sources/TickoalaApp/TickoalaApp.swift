import AppKit
import SwiftUI
import TickoalaCore

extension Bundle {
    /// Finds a resource in the packaged app first (`Contents/Resources`), then in
    /// the SwiftPM resource bundle for `swift run`. The packaged app must not use
    /// the latter: its resource bundle sat at the app root as a symlink, which
    /// makes `codesign` refuse to sign the bundle.
    static func tickoalaURL(forResource name: String, withExtension ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
            ?? Bundle.module.url(forResource: name, withExtension: ext)
    }
}

@main
struct TickoalaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: appDelegate.model)
        } label: {
            MenuBarLabel(model: appDelegate.model)
        }
        .menuBarExtraStyle(.menu)

        Window("Tickoala", id: "main") {
            WorkspaceWindow(model: appDelegate.model)
        }
        .defaultSize(width: 1180, height: 760)
    }
}

/// The menu bar icon. On first launch it also opens the welcome screen, so that
/// no hand-made `NSWindow` is needed (that crashed when reopened).
private struct MenuBarLabel: View {
    @ObservedObject var model: AppModel

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 4) {
            TickoalaMenuBarIcon(mode: model.status?.mode ?? .stopped)
            // The timer wins when both options are on, so the clock is not pushed
            // out by the revenue; the revenue is still in the menu per customer.
            if let timer = model.menuBarTimer {
                Text(timer)
                    .monospacedDigit()
            } else if let earnings = model.menuBarEarnings {
                Text(earnings)
                    .monospacedDigit()
            }
        }
        .task {
            guard !UserDefaults.standard.bool(forKey: AppDelegate.welcomeSeenKey) else { return }
            UserDefaults.standard.set(true, forKey: AppDelegate.welcomeSeenKey)
            // Give the scenes a beat to come up before opening a window.
            try? await Task.sleep(nanoseconds: 300_000_000)
            NSApp.activateForUI()
            model.openWorkspace(tab: "today")
            model.showWelcomeSheet = true
            openWindow(id: "main")
        }
        // On the first weekday of the month the model asks for the invoices
        // section; open the one work window there once, then acknowledge.
        .onChange(of: model.shouldOpenInvoices) { shouldOpen in
            guard shouldOpen else { return }
            NSApp.activateForUI()
            model.openWorkspace(tab: "invoicing", section: "documents")
            openWindow(id: "main")
            model.acknowledgeInvoiceReminder()
        }
        // The Dock click or a route asks for the same work window.
        .onChange(of: model.shouldOpenSettings) { shouldOpen in
            guard shouldOpen else { return }
            NSApp.activateForUI()
            openWindow(id: "main")
            model.acknowledgeSettingsWindow()
        }
        .onChange(of: model.shouldOpenMain) { shouldOpen in
            guard shouldOpen else { return }
            NSApp.activateForUI()
            openWindow(id: "main")
            model.acknowledgeMainWindow()
        }
        // A project to choose opens the question over the work window; the same
        // choice stays available in the menu.
        .onChange(of: model.pendingWifiProjectSelection) { selection in
            guard selection != nil else { return }
            NSApp.activateForUI()
            openWindow(id: "main")
        }
    }
}

private struct TickoalaMenuBarIcon: View {
    let mode: TrackerMode

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let image = menuBarImage {
            Image(nsImage: image)
                .renderingMode(.original)
                .accessibilityLabel(accessibilityLabel)
        } else {
            Image(systemName: fallbackSymbol)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private var menuBarImage: NSImage? {
        guard let url = Bundle.tickoalaURL(
            forResource: resourceName,
            withExtension: "svg"
        ) else {
            return nil
        }
        guard let image = NSImage(contentsOf: url) else { return nil }
        // The menu bar goes by the size of the image itself; a frame in SwiftUI
        // does nothing there. Without this line the icon arrives at the size from
        // the SVG (about 150 points wide) and runs far outside the bar. Only the
        // height is fixed, the width follows the ratio.
        let ratio = image.size.height > 0 ? image.size.width / image.size.height : 1
        image.size = NSSize(width: Self.menuBarHeight * ratio, height: Self.menuBarHeight)
        return image
    }

    /// Height in points; the menu bar itself is 22 points tall.
    private static let menuBarHeight: CGFloat = 17

    private var resourceName: String {
        "tickoala-menu-\(modeName)-\(themeName)"
    }

    private var modeName: String {
        switch mode {
        case .working: "working"
        case .paused: "paused"
        case .stopped: "stopped"
        case .attention: "attention"
        }
    }

    private var themeName: String {
        colorScheme == .dark ? "dark" : "light"
    }

    private var fallbackSymbol: String {
        switch mode {
        case .working: "clock.fill"
        case .paused: "pause.circle.fill"
        case .stopped: "circle"
        case .attention: "exclamationmark.circle.fill"
        }
    }

    private var accessibilityLabel: Text {
        switch mode {
        case .working: Text("Tickoala is tracking time")
        case .paused: Text("Tickoala is paused")
        case .stopped: Text("Tickoala is stopped")
        case .attention: Text("Tickoala needs attention")
        }
    }
}
