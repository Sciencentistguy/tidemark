import AppKit
import TidemarkCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private lazy var store = MonitorStore(preferences: preferences)
    private lazy var settingsWindow = SettingsWindowController(preferences: preferences)
    private var statusItems: [Monitor: StatusItemController] = [:]
    private let alerts = AlertNotifier()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--render-previews"), index + 1 < arguments.count {
            Task {
                do {
                    try await PreviewRenderer.render(to: URL(filePath: arguments[index + 1], directoryHint: .isDirectory))
                    exit(EXIT_SUCCESS)
                } catch {
                    FileHandle.standardError.write(Data("\(error)\n".utf8))
                    exit(EXIT_FAILURE)
                }
            }
            return
        }

        store.onUpdate = { [weak self] in self?.storeDidUpdate() }
        preferences.onChange = { [weak self] in self?.preferencesDidChange() }
        preferencesDidChange()
        store.start()
    }

    /// Opening the app again is the way back in if every menu bar item is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow.show()
        return false
    }

    private func storeDidUpdate() {
        statusItems.values.forEach { $0.refresh() }
        alerts.process(preferences.settings, snapshot: store.snapshot)
    }

    private func preferencesDidChange() {
        let enabled = preferences.settings.enabledMonitors
        for monitor in statusItems.keys where !enabled.contains(monitor) {
            statusItems.removeValue(forKey: monitor)?.remove()
        }
        // New items appear on the left, so add them in reverse to match the order in Settings.
        for monitor in Monitor.allCases.reversed() where enabled.contains(monitor) && statusItems[monitor] == nil {
            statusItems[monitor] = StatusItemController(monitor: monitor, store: store, preferences: preferences) {
                [weak self] in self?.settingsWindow.show()
            }
        }
        statusItems.values.forEach { $0.refresh() }
        alerts.requestAuthorisationIfNeeded(for: preferences.settings)
        if enabled.isEmpty { settingsWindow.show() }
    }
}
