import Foundation

public struct ItemStyle: Codable, Equatable, Sendable {
    public var isEnabled = false
    public var showsIcon = true
    public var showsGraph = false
    public var showsText = true

    init(isEnabled: Bool = false, showsIcon: Bool = true, showsGraph: Bool = false) {
        self.isEnabled = isEnabled
        self.showsIcon = showsIcon
        self.showsGraph = showsGraph
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        container.read(.isEnabled, into: &isEnabled)
        container.read(.showsIcon, into: &showsIcon)
        container.read(.showsGraph, into: &showsGraph)
        container.read(.showsText, into: &showsText)
    }
}

/// Decodes leniently, so that settings survive upgrades and downgrades: anything missing or unknown is left at its default.
public struct AppSettings: Codable, Equatable, Sendable {
    public var items: [Monitor: ItemStyle] = [
        .cpu: ItemStyle(isEnabled: true, showsGraph: true),
        .memory: ItemStyle(isEnabled: true),
        .network: ItemStyle(isEnabled: true, showsIcon: false),
        .sensors: ItemStyle(isEnabled: true),
        .clock: ItemStyle(showsIcon: false),
    ]
    public var updateInterval = 2.0
    public var temperatureUnit = TemperatureUnit.celsius
    public var networkRatesInBits = false
    public var animatesDropdowns = true
    public var clockFormat = "EEE d MMM HH:mm"
    public var worldClocks: [String] = []

    public var enabledMonitors: Set<Monitor> {
        Set(items.filter(\.value.isEnabled).keys)
    }

    public subscript(monitor: Monitor) -> ItemStyle {
        get { items[monitor] ?? ItemStyle() }
        set { items[monitor] = newValue }
    }

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var storedItems: [String: ItemStyle] = [:]
        container.read(.items, into: &storedItems)
        for (name, style) in storedItems {
            if let monitor = Monitor(rawValue: name) { items[monitor] = style }
        }
        container.read(.updateInterval, into: &updateInterval)
        container.read(.temperatureUnit, into: &temperatureUnit)
        container.read(.networkRatesInBits, into: &networkRatesInBits)
        container.read(.animatesDropdowns, into: &animatesDropdowns)
        container.read(.clockFormat, into: &clockFormat)
        container.read(.worldClocks, into: &worldClocks)
    }
}

private extension KeyedDecodingContainer {
    func read<Value: Decodable>(_ key: Key, into value: inout Value) {
        if let stored = try? decode(Value.self, forKey: key) { value = stored }
    }
}
