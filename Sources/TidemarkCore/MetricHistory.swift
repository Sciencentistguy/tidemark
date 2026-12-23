import Foundation

public enum HistoryRange: String, CaseIterable, Identifiable, Sendable {
    case live = "3 min", hour = "1 hour", day = "24 hours"

    public var id: Self { self }

    public var duration: TimeInterval {
        switch self {
        case .live: 180
        case .hour: 3600
        case .day: 86400
        }
    }

    /// Points further apart than this were interrupted, for example by sleep.
    public var maximumGap: TimeInterval { self == .live ? 15 : 180 }
}

/// Every sample for the last few minutes, and one-minute averages for the last day.
public struct MetricHistory: Sendable {
    public struct Point: Equatable, Sendable {
        public let date: Date
        public let value: Double

        public init(date: Date, value: Double) {
            self.date = date
            self.value = value
        }
    }

    private struct Bucket: Sendable {
        let minute: Int
        var sum = 0.0
        var count = 0

        var point: Point {
            Point(date: Date(timeIntervalSince1970: Double(minute) * 60 + 30), value: sum / Double(count))
        }
    }

    private var samples: [Point] = []
    private var averages: [Point] = []
    private var bucket: Bucket?

    public init() {}

    public var latest: Point? { samples.last }

    public mutating func append(_ value: Double, at date: Date) {
        samples.append(Point(date: date, value: value))
        samples.dropPoints(before: date - HistoryRange.live.duration)

        let minute = Int(date.timeIntervalSince1970 / 60)
        if let finished = bucket, finished.minute != minute {
            averages.append(finished.point)
            averages.dropPoints(before: date - HistoryRange.day.duration)
            bucket = nil
        }
        var current = bucket ?? Bucket(minute: minute)
        current.sum += value
        current.count += 1
        bucket = current
    }

    public func points(in range: HistoryRange, until now: Date) -> [Point] {
        let start = now - range.duration
        let source = range == .live ? samples : averages + (bucket.map { [$0.point] } ?? [])
        return source.filter { $0.date >= start }
    }
}

private extension [MetricHistory.Point] {
    mutating func dropPoints(before cutoff: Date) {
        removeFirst(firstIndex { $0.date >= cutoff } ?? count)
    }
}
