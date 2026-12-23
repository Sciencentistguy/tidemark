import Foundation
import Observation
import TidemarkCore

struct ItemStyle: Codable, Equatable {
    var isEnabled = false
    var showsIcon = true
    var showsGraph = false
    var showsText = true
}

struct AppSettings: Codable, Equatable {
    var items: [Monitor: ItemStyle] = [
        .cpu: ItemStyle(isEnabled: true, showsGraph: true),
        .memory: ItemStyle(isEnabled: true),
        .network: ItemStyle(isEnabled: true, showsIcon: false),
        .sensors: ItemStyle(isEnabled: true),
        .clock: ItemStyle(showsIcon: false),
    ]
    var updateInterval = 2.0
    var temperatureUnit = TemperatureUnit.celsius
    var networkRatesInBits = false
    var clockFormat = "EEE d MMM HH:mm"
    var worldClocks: [String] = []
    var alerts: [AlertRule] = []

    var enabledMonitors: Set<Monitor> {
        Set(items.filter(\.value.isEnabled).keys)
    }

    subscript(monitor: Monitor) -> ItemStyle {
        get { items[monitor] ?? ItemStyle() }
        set { items[monitor] = newValue }
    }

    init() {}

    /// Falls back to defaults for missing keys, so that settings survive upgrades.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, into value: inout Value) {
            if let stored = try? container.decode(Value.self, forKey: key) { value = stored }
        }
        read(.items, into: &items)
        read(.updateInterval, into: &updateInterval)
        read(.temperatureUnit, into: &temperatureUnit)
        read(.networkRatesInBits, into: &networkRatesInBits)
        read(.clockFormat, into: &clockFormat)
        read(.worldClocks, into: &worldClocks)
        read(.alerts, into: &alerts)
    }
}

@MainActor @Observable
final class Preferences {
    private static let key = "settings"

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { defaults?.set(data, forKey: Self.key) }
            onChange?()
        }
    }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults?

    /// Pass `nil` to use the default settings and never save them.
    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        settings = defaults?.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(AppSettings.self, from: $0) } ?? AppSettings()
    }
}
