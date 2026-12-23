import AppKit
import SwiftUI
import TidemarkCore

/// Renders the interface to PNG files from live data. Stands in for Xcode previews.
@MainActor
enum PreviewRenderer {
    static func render(to directory: URL) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let preferences = Preferences(defaults: nil)
        for monitor in Monitor.allCases {
            preferences.settings[monitor].isEnabled = true
            preferences.settings[monitor].showsGraph = true
        }
        preferences.settings.worldClocks = ["Asia/Tokyo", "America/New_York"]
        preferences.settings.alerts = [AlertRule(metric: .cpu), AlertRule(metric: .diskFree)]

        let store = MonitorStore(preferences: preferences)
        for _ in 0..<12 {
            await store.update()
            try await Task.sleep(for: .milliseconds(400))
        }

        for monitor in Monitor.allCases {
            store.openMonitor = monitor
            if monitor == .cpu || monitor == .memory { try await Task.sleep(for: .seconds(3)) }
            let panel = MonitorPanel(monitor: monitor, store: store, preferences: preferences, openSettings: {})
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                let suffix = appearance == .aqua ? "light" : "dark"
                try await write(panel, appearance, to: directory.appending(path: "\(monitor.rawValue)-\(suffix).png"))
            }
        }
        for tab in SettingsView.Tab.allCases {
            let view = SettingsView(preferences: preferences, tab: tab)
            try await write(view, .aqua, to: directory.appending(path: "settings-\(tab.rawValue).png"))
        }
        let menuBar = HStack(spacing: 16) {
            ForEach(Monitor.allCases) { monitor in
                Image(nsImage: StatusItemContent(monitor: monitor, store: store, settings: preferences.settings).image())
            }
        }
        try await write(menuBar.padding(6), .darkAqua, to: directory.appending(path: "menu-bar.png"))
    }

    private static func write(_ view: some View, _ name: NSAppearance.Name, to url: URL) async throws {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: name)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
