import Foundation

public enum AlertMetric: String, CaseIterable, Codable, Identifiable, Sendable {
    case cpu, memory, temperature, diskFree, battery

    public var id: Self { self }

    public var title: String {
        switch self {
        case .cpu: "CPU usage"
        case .memory: "Memory usage"
        case .temperature: "Processor temperature"
        case .diskFree: "Startup disk free space"
        case .battery: "Battery charge"
        }
    }

    public var firesWhenBelow: Bool { self == .diskFree || self == .battery }

    public var monitor: Monitor {
        switch self {
        case .cpu: .cpu
        case .memory: .memory
        case .temperature: .sensors
        case .diskFree: .disk
        case .battery: .battery
        }
    }

    public var defaultThreshold: Double {
        switch self {
        case .cpu, .memory, .temperature: 90
        case .diskFree: 10
        case .battery: 20
        }
    }

    /// Percentages from 0 to 100, and temperatures in degrees Celsius.
    public func value(in snapshot: Snapshot) -> Double? {
        switch self {
        case .cpu: snapshot.cpu.map { $0.total * 100 }
        case .memory: snapshot.memory.map { $0.usedFraction * 100 }
        case .temperature: snapshot.sensors?.headlineTemperature
        case .diskFree: snapshot.disk?.startupVolume.map { (1 - $0.usedFraction) * 100 }
        case .battery: snapshot.battery.flatMap { $0.isOnMains ? nil : $0.charge * 100 }
        }
    }
}

public struct AlertRule: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var metric: AlertMetric
    public var threshold: Double
    public var sustainedSeconds: Double
    public var isEnabled = true

    public init(metric: AlertMetric, threshold: Double? = nil, sustainedSeconds: Double = 30) {
        self.metric = metric
        self.threshold = threshold ?? metric.defaultThreshold
        self.sustainedSeconds = sustainedSeconds
    }

    func isBreached(by value: Double) -> Bool {
        metric.firesWhenBelow ? value <= threshold : value >= threshold
    }
}

/// Fires each rule once per breach; it rearms when the value recovers.
public struct AlertEvaluator: Sendable {
    private struct Breach {
        let start: Date
        var hasFired = false
    }

    private var breaches: [UUID: Breach] = [:]

    public init() {}

    public mutating func evaluate(_ rules: [AlertRule], snapshot: Snapshot, at now: Date) -> [AlertRule] {
        rules.filter { rule in
            guard rule.isEnabled, let value = rule.metric.value(in: snapshot), rule.isBreached(by: value) else {
                breaches[rule.id] = nil
                return false
            }
            var breach = breaches[rule.id] ?? Breach(start: now)
            defer { breaches[rule.id] = breach }
            guard !breach.hasFired, now.timeIntervalSince(breach.start) >= rule.sustainedSeconds else { return false }
            breach.hasFired = true
            return true
        }
    }
}
