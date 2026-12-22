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
    var fingertips: [CGPoint] = []
}

/// Decides, from a sequence of sightings, when a habit has lasted long enough to say something. No camera and no clock of its own,
/// so it can be tested with made-up pictures.
struct NudgeDetector {
    var watching: Set<Habit> = Set(Habit.allCases)
    /// Seconds a hand must stay there: scratching your nose or fixing your glasses is not a habit
    var handSeconds: Double = 2
    var postureSeconds: Double = 15
    /// Seconds before the same thing is said again
    var pauseSeconds: Double = 30

    /// What is happening right now, whether or not it has been said
    private(set) var ongoing: Set<Habit> = []
    private(set) var isLearningPosture = true

    private var face: (rect: CGRect, mouth: CGPoint, time: Double)?
    private var since: [Habit: Double] = [:]
    private var lastSeen: [Habit: Double] = [:]
    private var lastSaid: [Habit: Double] = [:]
    private var samples: [(y: CGFloat, height: CGFloat, roll: Double)] = []
    private var baseline: (y: CGFloat, height: CGFloat, roll: Double)?

    private static let samplesNeeded = 12
    /// A hand in front of the face hides it: the last place it was seen is good for this long
    private static let faceMemory = 1.5
    /// One picture where the fingers were missed does not start the count again
    private static let gap = 0.9

    /// Whether it is worth looking for hands at time `t`
    func hasFace(at t: Double) -> Bool { face.map { t - $0.time <= Self.faceMemory } ?? false }

    mutating func learnPosture() {
        samples = []; baseline = nil; isLearningPosture = true
        since[.posture] = nil; ongoing.remove(.posture)
    }

    /// Returns what to say now
    mutating func see(_ s: Sighting, at t: Double) -> [Habit] {
        if let rect = s.face {
            face = (rect, s.mouth ?? CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.22), t)
        }
        var now = Set<Habit>()
        if let f = face, t - f.time <= Self.faceMemory, let hand = touch(s.fingertips, face: f.rect, mouth: f.mouth) { now.insert(hand) }
        if watching.contains(.posture), let rect = s.face, isSlouching(rect, roll: s.roll) { now.insert(.posture) }

        var say: [Habit] = []
        for habit in Habit.allCases {
            if now.contains(habit) {
                // Nothing was looked at for a while (the screen was asleep): what happened before does not count
                if t - (lastSeen[habit] ?? t) > Self.gap { since[habit] = nil }
                lastSeen[habit] = t
                let start = since[habit] ?? t
                since[habit] = start
                let needed = habit.isHand ? handSeconds : postureSeconds
                if t - start >= needed, t - (lastSaid[habit] ?? -.infinity) >= pauseSeconds {
                    lastSaid[habit] = t
                    say.append(habit)
                }
            } else if t - (lastSeen[habit] ?? -.infinity) > Self.gap {
                since[habit] = nil
            }
        }
        ongoing = Set(since.keys)
        return say
    }

    /// Where the fingers are, nearest thing first: at the mouth, on the face, in the hair
    private func touch(_ tips: [CGPoint], face: CGRect, mouth: CGPoint) -> Habit? {
        let atMouth = tips.contains { hypot($0.x - mouth.x, $0.y - mouth.y) < face.width * 0.25 }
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

    /// Lower, closer to the screen or more tilted than when the good posture was learnt
    private mutating func isSlouching(_ rect: CGRect, roll: Double) -> Bool {
        guard let good = baseline else {
            samples.append((rect.midY, rect.height, roll))
            if samples.count >= Self.samplesNeeded {
                func median<T: Comparable>(_ v: [T]) -> T { v.sorted()[v.count / 2] }
                baseline = (median(samples.map(\.y)), median(samples.map(\.height)), median(samples.map(\.roll)))
                samples = []
                isLearningPosture = false
            }
            return false
        }
        return good.y - rect.midY > good.height * 0.35 || rect.height > good.height * 1.35 || abs(roll - good.roll) > 0.35
    }
}
