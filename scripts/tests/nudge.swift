// SPDX-License-Identifier: GPL-3.0-only
// Tests Nudge's decisions with made-up pictures (no camera). Run by scripts/test.sh.
import CoreGraphics
import Foundation

@main
struct NudgeTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }

    static let face = CGRect(x: 0.5, y: 0.4, width: 0.3, height: 0.3)
    static let mouth = CGPoint(x: 0.65, y: 0.47), cheek = CGPoint(x: 0.75, y: 0.6), hair = CGPoint(x: 0.65, y: 0.8), desk = CGPoint(x: 0.2, y: 0.1)

    /// Plays `seconds` of the same picture, three a second, and returns what was said and when
    static func play(_ d: inout NudgeDetector, from start: Double = 0, _ seconds: Double, _ s: Sighting) -> [(Habit, Double)] {
        stride(from: start, to: start + seconds, by: 1.0 / 3).flatMap { t in d.see(s, at: t).map { ($0, t) } }
    }
    static func seen(_ tips: [CGPoint], face: CGRect? = face, roll: Double = 0) -> Sighting {
        Sighting(face: face, mouth: face.map { _ in mouth }, roll: roll, fingertips: tips)
    }

    static func main() {
        for (name, point, habit) in [("mouth", mouth, Habit.nails), ("cheek", cheek, .face), ("hair", hair, .hair)] {
            var d = NudgeDetector()
            let said = play(&d, 4, seen([point]))
            check(said.map(\.0) == [habit], "fingers at the \(name) say \(habit.rawValue), once")
            check((said.first?.1 ?? 0) >= 2, "\(name): not before two seconds")
        }
        var d = NudgeDetector()
        check(play(&d, 10, seen([desk])).isEmpty, "a hand on the desk says nothing")
        d = NudgeDetector()
        check(play(&d, 1.4, seen([cheek])).isEmpty && play(&d, from: 3, 1.4, seen([cheek])).isEmpty, "two short touches do not add up")
        d = NudgeDetector(); d.pauseSeconds = 10
        check(play(&d, 14, seen([mouth])).count == 2, "it is said again after the pause, not before")

        d = NudgeDetector(); d.watching = [.hair]
        check(play(&d, 5, seen([mouth, cheek])).isEmpty, "only hair: mouth and face say nothing")
        check(play(&d, from: 10, 5, seen([hair])).map(\.0) == [.hair], "only hair: hair does")
        d = NudgeDetector(); d.watching = [.face]
        check(play(&d, 5, seen([mouth])).map(\.0) == [.face], "without nails, the mouth is part of the face")

        d = NudgeDetector()
        _ = play(&d, 1, seen([]))
        check(play(&d, from: 1, 1.2, seen([mouth], face: nil)).isEmpty && d.ongoing == [.nails], "a hand hiding the face is still seen for a moment")
        d = NudgeDetector()
        check(play(&d, 10, seen([mouth], face: nil)).isEmpty, "no face, nothing to touch")

        func posture(_ bad: Sighting) -> [Habit] {
            var d = NudgeDetector()
            _ = play(&d, 6, seen([]))
            guard !d.isLearningPosture else { return [] }
            return play(&d, from: 6, 20, bad).map(\.0)
        }
        check(posture(seen([], face: face.offsetBy(dx: 0, dy: -0.15))) == [.posture], "sinking into the chair")
        check(posture(seen([], face: face.insetBy(dx: -0.07, dy: -0.07))) == [.posture], "leaning into the screen")
        check(posture(seen([], roll: 0.5)) == [.posture], "head on one side")
        check(posture(seen([], face: face.offsetBy(dx: 0.1, dy: -0.04))).isEmpty, "moving a little is fine")
        exit(failures == 0 ? 0 : 1)
    }
}
