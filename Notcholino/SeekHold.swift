// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// After a move in the song, players go on reporting the old position for a moment (and an answer may already be on its way).
/// Until one agrees with where the song was sent, or a few seconds pass, what they say is not shown.
struct SeekHold {
    static let patience: TimeInterval = 4
    private var target: Double?
    private var since = Date.distantPast

    mutating func start(at position: Double, now: Date = Date()) { target = position; since = now }
    mutating func clear() { target = nil }

    mutating func accepts(_ reading: Double, playing: Bool, now: Date = Date()) -> Bool {
        guard let target else { return true }
        let waited = now.timeIntervalSince(since)
        let expected = target + (playing ? waited : 0)
        guard abs(reading - expected) < 1.5 || waited > Self.patience else { return false }
        self.target = nil
        return true
    }
}
