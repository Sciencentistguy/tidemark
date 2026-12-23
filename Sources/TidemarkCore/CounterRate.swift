import Foundation

/// Turns a monotonically increasing counter into a per-second rate.
struct CounterRate {
    /// Readings closer together than this are too noisy to give a useful rate.
    static let minimumInterval: TimeInterval = 0.25

    private var previous: (value: UInt64, time: TimeInterval)?
    private var rate = 0.0

    mutating func update(_ value: UInt64, at time: TimeInterval) -> Double {
        if let previous {
            let elapsed = time - previous.time
            guard elapsed >= Self.minimumInterval else { return rate }
            rate = value >= previous.value ? Double(value - previous.value) / elapsed : 0
        }
        previous = (value, time)
        return rate
    }
}
