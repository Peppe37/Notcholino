// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// When to stop for a moment. It is told the time and how long the Mac has not been touched, and says what changes: no timers and no
/// screen in here, so it can be tested.
struct BreatherClock: Equatable {
    enum Phase: Equatable { case off, working(since: Date), resting(until: Date) }
    enum Event: Equatable { case rest, back }

    var phase = Phase.off
    /// Seconds
    var work: TimeInterval = 50 * 60, rest: TimeInterval = 60

    mutating func start(_ now: Date) { phase = .working(since: now) }
    mutating func stop() { phase = .off }
    mutating func breathe(_ now: Date) { phase = .resting(until: now.addingTimeInterval(rest)) }

    /// Time to the next break, or to the end of this one
    func left(_ now: Date) -> TimeInterval? {
        switch phase {
        case .off: return nil
        case .working(let since): return max(work - now.timeIntervalSince(since), 0)
        case .resting(let until): return max(until.timeIntervalSince(now), 0)
        }
    }

    mutating func tick(_ now: Date, idle: TimeInterval) -> Event? {
        switch phase {
        case .off: return nil
        case .working(let since):
            // Away for a while is a break already (and so is a Mac that was asleep)
            if idle >= max(rest, 180) { phase = .working(since: now); return nil }
            guard now.timeIntervalSince(since) >= work else { return nil }
            phase = .resting(until: now.addingTimeInterval(rest))
            return .rest
        case .resting(let until):
            guard now >= until else { return nil }
            phase = .working(since: now)
            return .back
        }
    }
}
