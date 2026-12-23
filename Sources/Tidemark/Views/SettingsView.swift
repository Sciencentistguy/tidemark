import ServiceManagement
import SwiftUI
import TidemarkCore

struct SettingsView: View {
    enum Tab: String, CaseIterable { case menuBar, general, clock, alerts }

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
            AlertSettings(settings: $preferences.settings)
                .tabItem { Label("Alerts", systemImage: "bell") }.tag(Tab.alerts)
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
                            Image(systemName: monitor.symbolName).frame(width: 24)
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
    @ViewState private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, isEnabled in setOpensAtLogin(isEnabled) }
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
        }
    }

    private func setOpensAtLogin(_ isEnabled: Bool) {
        let service = SMAppService.mainApp
        guard isEnabled != (service.status == .enabled) else { return }
        do {
            try isEnabled ? service.register() : service.unregister()
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            opensAtLogin = service.status == .enabled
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

private struct AlertSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Form {
            Section {
                ForEach($settings.alerts) { $rule in
                    AlertRow(rule: $rule, unit: settings.temperatureUnit) {
                        settings.alerts.removeAll { $0.id == rule.id }
                    }
                }
                Menu("Add alert") {
                    ForEach(AlertMetric.allCases) { metric in
                        Button(metric.title) { settings.alerts.append(AlertRule(metric: metric)) }
                    }
                }
                .fixedSize()
            } footer: {
                Text("Each alert notifies you once, then again only after the value has recovered.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AlertRow: View {
    @Binding var rule: AlertRule
    let unit: TemperatureUnit
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle(rule.metric.title, isOn: $rule.isEnabled)
                RemoveButton(action: remove)
            }
            HStack {
                let direction = rule.metric.firesWhenBelow ? "Below" : "Above"
                Text("\(direction) \(rule.metric.describe(rule.threshold, unit: unit))")
                    .monospacedDigit().frame(width: 90, alignment: .leading)
                Slider(value: $rule.threshold, in: 5...(rule.metric == .temperature ? 110 : 100)) {
                    Text("Threshold")
                }
                .labelsHidden()
                .onChange(of: rule.threshold) { _, threshold in rule.threshold = (threshold / 5).rounded() * 5 }
                Text("for")
                Picker("Duration", selection: $rule.sustainedSeconds) {
                    Text("0 seconds").tag(0.0)
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(300.0)
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!rule.isEnabled)
        }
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
