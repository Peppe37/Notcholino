// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation

/// The things Nudge can tell you about
enum Habit: String, CaseIterable {
    case nails, face, hair, posture

    var isHand: Bool { self != .posture }
}

/// What the camera saw in one picture. Points have their origin at the bottom left and one unit is the height of the picture on both
/// axes, so distances mean the same in every direction.
struct Sighting {
    var face: CGRect?
    var mouth: CGPoint?
    /// Tilt of the head, in radians
    var roll: Double = 0
    /// The ends of the fingers, and the joints next to them: a fingertip in the mouth cannot be seen
    var fingertips: [CGPoint] = []
}

/// Where the face is when you sit well
struct GoodPosture: Equatable {
    var y: CGFloat, height: CGFloat, roll: Double
}

/// How much something has been going on. It fills while it happens and empties while it does not, so one picture where the fingers
/// were missed changes little, and one long time stays one.
private struct Meter {
    private(set) var level = 0.0
    /// It lasted long enough, and is not over yet
    private(set) var isOn = false
    private(set) var isFilling = false
    private var quietFor = 0.0
    private var nextReminder = Double.infinity
    private var reminders = 0

    enum Event { case began, stillGoing }

    /// `now` is nil when it cannot be told: nothing moves
    mutating func step(_ now: Bool?, dt: Double, at t: Double, needed: Double, over: Double, pause: Double) -> Event? {
        guard let now else { return nil }
        isFilling = now
        level = now ? min(level + dt, needed) : max(level - dt, 0)
        quietFor = now ? 0 : quietFor + dt
        if isOn, quietFor >= over { self = Meter(); return nil }
        if !isOn, now, level >= needed - 0.001 {
            isOn = true
            nextReminder = t + pause
            return .began
        }
        if isOn, now, t >= nextReminder {
            reminders += 1
            // Each reminder waits twice as long as the one before
            nextReminder = t + pause * pow(2, Double(min(reminders, 5)))
            return .stillGoing
        }
        return nil
    }
}



/// Decides, from a sequence of sightings, when a habit has lasted long enough. It counts times, not messages: from when it starts to
/// when it is really over is one time, however long. No camera and no clock of its own, so it can be tested with made-up pictures.
struct NudgeDetector {
    enum Sensitivity: Int { case low, normal, high }
    struct Result: Equatable {
        /// What to say now
        var say: Habit?
        /// What has just begun, to be counted once
        var began: Habit?
    }

    var watching: Set<Habit> = Set(Habit.allCases)
    /// Seconds a hand must stay there: scratching your nose or fixing your glasses is not a habit
    var handSeconds: Double = 2
    var postureSeconds: Double = 10
    /// Seconds between two messages about the same thing
    var pauseSeconds: Double = 30
    var sensitivity = Sensitivity.normal
    /// Nil until it is learnt
    var good: GoodPosture? { didSet { samples = []; smooth = nil; posture = Meter(); slouching = false } }

    /// What is happening right now, whether or not it has been said
    var ongoing: Set<Habit> {
        var now = Set<Habit>()
        if hand.isOn || hand.isFilling, let h = handNow { now.insert(h) }
        if posture.isOn { now.insert(.posture) }
        return now
    }
    var isLearningPosture: Bool { good == nil }
    /// 0 is the posture it learnt, 1 is where a slouch begins
    private(set) var slouch = 0.0
    /// How you sit now, next to `good`
    var now: GoodPosture? { smooth }

    private var face: (rect: CGRect, mouth: CGPoint, time: Double)?
    private var last: Double?
    private var hand = Meter(), posture = Meter()
    /// Which place the hand was seen at, and how often, since it came up
    private var votes: [Habit: Int] = [:]
    private var handNow: Habit?
    private var lastSaid: [Habit: Double] = [:]
    private var slouching = false
    private var samples: [GoodPosture] = []
    private var smooth: GoodPosture?

    private static let samplesNeeded = 12
    /// A hand in front of the face hides it: the last place it was seen is good for this long, and longer once the hand is there
    private static let faceMemory = 1.5, faceMemoryWithHand = 8.0
    /// The hand must be away for this long before the next time counts as another one
    private static let handOver = 3.0, postureOver = 4.0

    private var memory: Double { hand.level > 0 ? Self.faceMemoryWithHand : Self.faceMemory }

    /// Whether it is worth looking for hands at time `t`
    func hasFace(at t: Double) -> Bool { face.map { t - $0.time <= memory } ?? false }

    mutating func learnPosture() { good = nil }

    mutating func see(_ s: Sighting, at t: Double) -> Result {
        // Nothing was looked at for a while (the screen was asleep): what happened before does not count
        if let last, t - last > 5 { hand = Meter(); posture = Meter(); votes = [:]; smooth = nil; slouching = false; face = nil }
        let dt = last.map { min(max(t - $0, 0), 1) } ?? 0
        last = t
        if let rect = s.face {
            face = (rect, s.mouth ?? CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.22), t)
        }
        var result = Result()

        let place = face.flatMap { f in t - f.time <= memory ? touch(s.fingertips, face: f.rect, mouth: f.mouth) : nil }
        if let place { votes[place, default: 0] += 1; if !hand.isOn { handNow = mostSeen } }
        let event = hand.step(place != nil, dt: dt, at: t, needed: handSeconds, over: Self.handOver, pause: pauseSeconds)
        if let event, let habit = handNow { note(event, habit, t, &result) }
        if hand.level == 0, !hand.isOn { votes = [:]; handNow = nil }

        if watching.contains(.posture) {
            let bad = s.face.flatMap { isSlouching($0, roll: s.roll, dt: dt) }
            if let event = posture.step(bad, dt: dt, at: t, needed: postureSeconds, over: Self.postureOver, pause: pauseSeconds) {
                note(event, .posture, t, &result)
            }
        } else {
            posture = Meter()
        }
        return result
    }

    private mutating func note(_ event: Meter.Event, _ habit: Habit, _ t: Double, _ result: inout Result) {
        if event == .began { result.began = habit }
        // A new time right after the last message is counted without another message
        guard event == .stillGoing || t - (lastSaid[habit] ?? -.infinity) >= pauseSeconds else { return }
        lastSaid[habit] = t
        result.say = habit
    }

    /// A hand at the mouth is also seen on the face now and then, so the mouth needs only a good part of the pictures
    private var mostSeen: Habit? {
        let all = votes.values.reduce(0, +)
        if let n = votes[.nails], Double(n) >= Double(all) * 0.4 { return .nails }
        return votes.filter { $0.key != .nails }.max { ($0.value, $0.key.rawValue) < ($1.value, $1.key.rawValue) }?.key ?? votes.keys.first
    }

    /// Where the fingers are, nearest thing first: at the mouth, on the face, in the hair
    private func touch(_ tips: [CGPoint], face: CGRect, mouth: CGPoint) -> Habit? {
        // Once it is there a little more room, so a finger at the edge does not come and go
        let reach = hand.level > 0 ? 0.32 : 0.27
        let atMouth = tips.contains { hypot($0.x - mouth.x, $0.y - mouth.y) < face.width * reach }
        if atMouth, watching.contains(.nails) { return .nails }
        if watching.contains(.face), tips.contains(where: { face.insetBy(dx: face.width * 0.04, dy: 0).contains($0) }) { return .face }
        if watching.contains(.hair), tips.contains(where: { isInHair($0, face: face) }) { return .hair }
        return nil
    }

    /// The face the Mac finds goes from the chin to the forehead: the hair is above it, and beside its upper half
    private func isInHair(_ p: CGPoint, face: CGRect) -> Bool {
        let above = CGRect(x: face.minX - face.width * 0.2, y: face.maxY, width: face.width * 1.4, height: face.height * 0.55)
        let beside = CGRect(x: face.minX - face.width * 0.25, y: face.midY, width: face.width * 1.5, height: face.height * 0.5)
        return above.contains(p) || (beside.contains(p) && !face.contains(p))
    }

    /// Lower, closer to the screen or more tilted than when the good posture was learnt. A little of each adds up, as it does when you
    /// sink. Nil while it is learning.
    private mutating func isSlouching(_ rect: CGRect, roll: Double, dt: Double) -> Bool? {
        let now = GoodPosture(y: rect.midY, height: rect.height, roll: roll)
        guard let good else { learn(now); return nil }
        // The box around a face jumps a little from one picture to the next
        let k = smooth == nil ? 1 : min(1, dt / 1.5)
        let was = smooth ?? now
        let s = GoodPosture(y: was.y + (now.y - was.y) * k, height: was.height + (now.height - was.height) * k, roll: was.roll + (now.roll - was.roll) * k)
        smooth = s
        let lower = max(0, Double((good.y - s.y) / good.height)), closer = max(0, Double(s.height / good.height) - 1), tilt = abs(s.roll - good.roll)
        // Below these it is just moving
        func part(_ v: Double, _ free: Double, _ limit: Double) -> Double { max(0, v - free) / (limit - free) }
        let scale = sensitivity == .low ? 1.5 : sensitivity == .high ? 0.7 : 1
        slouch = part(lower, 0.04, 0.22 * scale) + part(closer, 0.04, 0.2 * scale) + part(tilt, 0.08, 0.3 * scale)
        // Sitting up again means really going back
        slouching = slouch >= (slouching ? 0.65 : 1)
        return slouching
    }

    /// Learns from about four seconds in which you sit still
    private mutating func learn(_ now: GoodPosture) {
        samples.append(now)
        if samples.count > Self.samplesNeeded { samples.removeFirst() }
        guard samples.count == Self.samplesNeeded else { return }
        func median<T: Comparable>(_ v: [T]) -> T { v.sorted()[v.count / 2] }
        let ys = samples.map(\.y), heights = samples.map(\.height), height = median(heights)
        guard ys.max()! - ys.min()! < height * 0.2, heights.max()! - heights.min()! < height * 0.2 else { return }
        good = GoodPosture(y: median(ys), height: height, roll: median(samples.map(\.roll)))
    }
}
