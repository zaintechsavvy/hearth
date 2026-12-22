import Foundation

/// Paces updates that arrive in bursts: the first after a quiet `interval` applies at once, and the rest within it
/// collapse into one at its end, so a burst redraws at most once per interval and a lone change is never delayed.
struct UpdateThrottle {
    enum Decision: Equatable {
        case now
        /// Apply after this many seconds, then call `fired(at:)`.
        case after(TimeInterval)
        /// One is already waiting, and will apply the latest.
        case waiting
    }

    let interval: TimeInterval
    private var last = Date.distantPast
    private var scheduled = false

    init(interval: TimeInterval) { self.interval = interval }

    mutating func request(at now: Date) -> Decision {
        if scheduled { return .waiting }
        let wait = last.addingTimeInterval(interval).timeIntervalSince(now)
        if wait <= 0 {
            last = now
            return .now
        }
        scheduled = true
        return .after(wait)
    }

    mutating func fired(at now: Date) {
        scheduled = false
        last = now
    }
}
