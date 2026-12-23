import ServiceManagement
import SwiftUI
import TidemarkCore

struct SettingsView: View {
    enum Tab: String, CaseIterable { case menuBar, general, clock }

    @Bindable var preferences: Preferences
    @ViewState private var tab: Tab

    init(preferences: Preferences, tab: Tab = .menuBar) {
        self.preferences = preferences
        _tab = ViewState(initialValue: tab)
    }

    var body: some View {
        TabView(selection: $tab) {
            MenuBarSettings(settings: $preferences.settings)
                .tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }.tag(Tab.menuBar)
            GeneralSettings(settings: $preferences.settings)
                .tabItem { Label("General", systemImage: "gearshape") }.tag(Tab.general)
            ClockSettings(settings: $preferences.settings)
                .tabItem { Label("Clock", systemImage: "clock") }.tag(Tab.clock)
        }
        .formStyle(.grouped)
        .padding(.top, 10)
        .frame(width: 520, height: 480)
    }
}

private struct MenuBarSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Form {
            Section {
                ForEach(Monitor.allCases) { monitor in
                    let style = $settings[monitor]
                    LabeledContent {
                        HStack(spacing: 14) {
                            Group {
                                Toggle("Icon", isOn: style.showsIcon)
                                if monitor.supportsGraph { Toggle("Graph", isOn: style.showsGraph) }
                                Toggle("Text", isOn: style.showsText)
                            }
                            .toggleStyle(.checkbox)
                            .disabled(!style.wrappedValue.isEnabled)
                            Toggle("Show \(monitor.title)", isOn: style.isEnabled).labelsHidden().toggleStyle(.switch)
                        }
                    } label: {
                        HStack {
                            MonitorImage(monitor: monitor).frame(width: 24)
                            Text(monitor.title)
                        }
                    }
                }
            } footer: {
                Text("Hold ⌘ and drag an item to move it in the menu bar.").foregroundStyle(.secondary)
            }
        }
    }
}

private struct GeneralSettings: View {
    @Binding var settings: AppSettings
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @ViewState private var loginError: String?

    /// macOS ties a login item to the signature of the copy that registered it. Copies in the store are signed ad hoc, so
    /// registering one can stop other copies from registering.
    private static let runsFromNixStore = Bundle.main.bundleURL.resolvingSymlinksInPath().path.hasPrefix("/nix/store/")

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: opensAtLogin)
                    .disabled(Self.runsFromNixStore && !opensAtLogin.wrappedValue)
                if Self.runsFromNixStore {
                    Text("To open Tidemark at login, install it in Applications and open that copy.")
                        .foregroundStyle(.secondary)
                }
                if loginStatus == .requiresApproval {
                    LabeledContent("Waiting for your approval in System Settings") {
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginError { Text(loginError).foregroundStyle(Theme.critical) }
            }
            Section {
                Picker("Update every", selection: $settings.updateInterval) {
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("5 seconds").tag(5.0)
                    Text("10 seconds").tag(10.0)
                }
                Picker("Temperature", selection: $settings.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases, id: \.self) { Text($0.rawValue) }
                }
                Picker("Network speed", selection: $settings.networkRatesInBits) {
                    Text("Bytes per second").tag(false)
                    Text("Bits per second").tag(true)
                }
            }
            Section {
                Toggle("Animate dropdowns", isOn: $settings.animatesDropdowns)
            }
        }
        // The user may have just come back from approving it.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
    }

    /// On while approval is pending too, so that turning it off withdraws the request.
    private var opensAtLogin: Binding<Bool> {
        Binding {
            loginStatus == .enabled || loginStatus == .requiresApproval
        } set: { isOn in
            let service = SMAppService.mainApp
            loginError = nil
            do {
                try isOn ? service.register() : service.unregister()
            } catch {
                // Registering reports an error when it needs approval, which has its own message.
                if service.status != .requiresApproval { loginError = error.localizedDescription }
            }
            loginStatus = service.status
        }
    }
}

private struct ClockSettings: View {
    @Binding var settings: AppSettings
    @ViewState private var newZone = TimeZone.current.identifier

    private static let formats = [
        "HH:mm", "HH:mm:ss", "h:mm a", "EEE HH:mm", "EEE d MMM HH:mm", "EEE d MMM h:mm a", "yyyy-MM-dd HH:mm",
    ]

    var body: some View {
        Form {
            Section {
                Picker("Menu bar format", selection: $settings.clockFormat) {
                    ForEach(Self.formats, id: \.self) { Text(Self.example(of: $0)).tag($0) }
                }
            }
            Section("World clocks") {
                ForEach(settings.worldClocks, id: \.self) { identifier in
                    LabeledContent(TimeZone(identifier: identifier)?.city ?? identifier) {
                        RemoveButton { settings.worldClocks.removeAll { $0 == identifier } }
                    }
                }
                HStack {
                    Picker("Add", selection: $newZone) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) {
                            Text($0.replacing("_", with: " ")).tag($0)
                        }
                    }
                    Button("Add") { settings.worldClocks.append(newZone) }
                        .disabled(settings.worldClocks.contains(newZone))
                }
            }
        }
    }

    private static func example(of format: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: .now)
    }
}

private struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button("Remove", systemImage: "minus.circle", role: .destructive, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
    }
}
