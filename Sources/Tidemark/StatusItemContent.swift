import AppKit
import TidemarkCore

/// What a menu bar item shows, compared between updates to avoid needless redrawing.
struct StatusItemContent: Equatable {
    private static let height = 18.0
    private static let graphWidth = 30.0
    private static let spacing = 4.0

    private var symbolName: String?
    private var graph: [Double]?
    private var lines: [String] = []
    /// The widest text expected, so that items to the left do not shift as values change.
    private var widestLine = ""
    let accessibilityLabel: String

    @MainActor
    init(monitor: Monitor, store: MonitorStore, settings: AppSettings, now: Date = .now) {
        let style = settings[monitor]
        let snapshot = store.snapshot
        let text = Self.text(for: monitor, snapshot: snapshot, settings: settings, now: now)
        accessibilityLabel = "\(monitor.title): \(text.lines.joined(separator: ", "))"

        if style.showsText {
            lines = text.lines
            widestLine = text.widest
        }
        if style.showsGraph, monitor.supportsGraph {
            graph = Self.graph(for: monitor, store: store)
        }
        if style.showsIcon || (lines.isEmpty && graph == nil) {
            symbolName = monitor == .battery ? Self.batterySymbol(snapshot.battery) : monitor.symbolName
        }
    }

    private static func text(
        for monitor: Monitor, snapshot: Snapshot, settings: AppSettings, now: Date
    ) -> (lines: [String], widest: String) {
        func rates(_ first: (String, Double?), _ second: (String, Double?), inBits: Bool) -> (lines: [String], widest: String) {
            let lines = [first, second].map { arrow, rate in
                "\(arrow) \(rate.map { Format.rate($0, inBits: inBits) } ?? "–")"
            }
            return (lines, "↓ 888 MB/s")
        }
        switch monitor {
        case .cpu: return ([snapshot.cpu.map { Format.percent($0.total) } ?? "–"], "100%")
        case .gpu: return ([snapshot.gpu.map { Format.percent($0.usage) } ?? "–"], "100%")
        case .memory: return ([snapshot.memory.map { Format.percent($0.usedFraction) } ?? "–"], "100%")
        case .disk:
            return rates(("R", snapshot.disk?.readRate), ("W", snapshot.disk?.writeRate), inBits: false)
        case .network:
            return rates(
                ("↑", snapshot.network?.uploadRate), ("↓", snapshot.network?.downloadRate),
                inBits: settings.networkRatesInBits
            )
        case .sensors:
            let temperature = snapshot.sensors?.headlineTemperature
            let text = temperature.map { Format.temperature($0, unit: settings.temperatureUnit) } ?? "–"
            return ([text], settings.temperatureUnit == .celsius ? "88°" : "188°")
        case .battery: return ([snapshot.battery.map { Format.percent($0.charge) } ?? "–"], "100%")
        case .clock:
            let formatter = DateFormatter()
            formatter.dateFormat = settings.clockFormat
            return ([formatter.string(from: now)], "")
        }
    }

    /// Values from 0 to 1. Rates are scaled to their recent peak.
    @MainActor
    private static func graph(for monitor: Monitor, store: MonitorStore) -> [Double] {
        func values(_ metric: Metric) -> [Double] {
            store.points(metric, in: .live).suffix(Int(graphWidth / 2)).map(\.value)
        }
        func scaled(_ first: Metric, _ second: Metric) -> [Double] {
            let totals = zip(values(first), values(second)).map(+)
            let peak = max(totals.max() ?? 0, 10_000)
            return totals.map { $0 / peak }
        }
        return switch monitor {
        case .cpu: values(.cpuTotal)
        case .gpu: values(.gpu)
        case .memory: values(.memory)
        case .disk: scaled(.diskRead, .diskWrite)
        case .network: scaled(.networkDown, .networkUp)
        case .sensors: values(.temperature).map { min(max(($0 - 20) / 90, 0), 1) }
        case .battery, .clock: []
        }
    }

    private static func batterySymbol(_ battery: BatterySample?) -> String {
        guard let battery else { return "battery.0percent" }
        if battery.isOnMains { return "battery.100percent.bolt" }
        return switch battery.charge {
        case ..<0.13: "battery.0percent"
        case ..<0.38: "battery.25percent"
        case ..<0.63: "battery.50percent"
        case ..<0.88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    /// A template image, so that macOS colours it to suit the menu bar.
    @MainActor
    func image() -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: lines.count > 1 ? 9 : 12.5, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let texts = lines.map { NSAttributedString(string: $0, attributes: attributes) }
        let widest = NSAttributedString(string: widestLine, attributes: attributes)
        let textWidth = ceil((texts + [widest]).map { $0.size().width }.max() ?? 0)
        let symbol = symbolName.flatMap { name in
            NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 12.5, weight: .medium))
        }

        var widths: [Double] = []
        if let symbol { widths.append(symbol.size.width) }
        if graph != nil { widths.append(Self.graphWidth) }
        if !texts.isEmpty { widths.append(textWidth) }
        let width = widths.reduce(0, +) + Self.spacing * Double(max(widths.count - 1, 0))
        let graph = graph

        let image = NSImage(size: NSSize(width: ceil(width), height: Self.height), flipped: false) { _ in
            var x = 0.0
            if let symbol {
                symbol.draw(at: NSPoint(x: x, y: (Self.height - symbol.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
                x += symbol.size.width + Self.spacing
            }
            if let graph {
                Self.draw(graph, at: x)
                x += Self.graphWidth + Self.spacing
            }
            let lineHeight = texts.count > 1 ? Self.height / 2 : Self.height
            for (index, text) in texts.enumerated() {
                let size = text.size()
                let bottom = Self.height - lineHeight * Double(index + 1)
                text.draw(at: NSPoint(x: x + textWidth - size.width, y: bottom + (lineHeight - size.height) / 2))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func draw(_ values: [Double], at x: Double) {
        let inset = 2.0
        NSColor.black.withAlphaComponent(0.18).setFill()
        NSBezierPath(
            roundedRect: NSRect(x: x, y: inset, width: graphWidth, height: height - inset * 2), xRadius: 2, yRadius: 2
        ).fill()
        NSColor.black.setFill()
        let start = x + graphWidth - Double(values.count) * 2
        for (index, value) in values.enumerated() {
            let barHeight = max(value * (height - inset * 2), 1)
            NSRect(x: start + Double(index) * 2, y: inset, width: 1.5, height: barHeight).fill()
        }
    }
}
