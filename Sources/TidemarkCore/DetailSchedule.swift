import Foundation

/// Decides when to refresh figures that only a dropdown shows: always while it is open, and occasionally while it is
/// closed, so that it never opens with nothing to show.
struct DetailSchedule {
    static let closedInterval: TimeInterval = 30

    private var lastRefresh: TimeInterval?

    mutating func isDue(at time: TimeInterval, isOpen: Bool) -> Bool {
        if !isOpen, let lastRefresh, time - lastRefresh < Self.closedInterval { return false }
        lastRefresh = time
        return true
    }
}
