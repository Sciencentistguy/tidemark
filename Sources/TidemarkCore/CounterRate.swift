import Foundation

/// Turns a monotonically increasing counter into a per-second rate.
struct CounterRate {
    private var previous: (value: UInt64, time: TimeInterval)?

    mutating func update(_ value: UInt64, at time: TimeInterval) -> Double {
        defer { previous = (value, time) }
        guard let previous, value >= previous.value, time > previous.time else { return 0 }
        return Double(value - previous.value) / (time - previous.time)
    }
}
