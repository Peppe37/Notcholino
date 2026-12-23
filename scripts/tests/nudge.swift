// SPDX-License-Identifier: GPL-3.0-only
// Tests Nudge's decisions with made-up pictures (no camera). Run by scripts/test.sh.
import CoreGraphics
import Foundation

@main
struct NudgeTests {
    static var failures = 0
    static var counted: [Habit] = []
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }

    static let face = CGRect(x: 0.5, y: 0.4, width: 0.3, height: 0.3)
    static let mouth = CGPoint(x: 0.65, y: 0.47), cheek = CGPoint(x: 0.75, y: 0.6), hair = CGPoint(x: 0.65, y: 0.8), desk = CGPoint(x: 0.2, y: 0.1)

    /// Plays `seconds` of the same picture, three a second, and returns what was said and when
    static func play(_ d: inout NudgeDetector, from start: Double = 0, _ seconds: Double, _ s: Sighting) -> [(Habit, Double)] {
        stride(from: start, to: start + seconds, by: 1.0 / 3).compactMap { t in
            let r = d.see(s, at: t)
            if let b = r.began { counted.append(b) }
            return r.say.map { ($0, t) }
        }
    }
    static let good = GoodPosture(y: face.midY, height: face.height, roll: 0)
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
        check(play(&d, 1.4, seen([cheek])).isEmpty && play(&d, from: 1.4, 2.6, seen([])).isEmpty && play(&d, from: 4, 1.4, seen([cheek])).isEmpty, "two short touches do not add up")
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

        // Counting: times, not messages
        func count(_ play: (inout NudgeDetector) -> Void) -> [Habit] { var d = NudgeDetector(); d.good = good; counted = []; play(&d); return counted }
        check(count { d in _ = play(&d, 120, seen([mouth])) } == [.nails], "two minutes of it is one time")
        check(count { d in for i in 0..<4 { let t = Double(i) * 8; _ = play(&d, from: t, 3, seen([mouth])); _ = play(&d, from: t + 3, 5, seen([])) } }.count == 4,
              "four times in half a minute are four, with one message")
        check(count { d in for i in 0..<30 { let t = Double(i) / 3; _ = d.see(seen(i % 4 == 3 ? [] : [mouth]), at: t).began.map { counted.append($0) } } } == [.nails],
              "fingers missed in one picture out of four")
        check(count { d in for i in 0..<30 { let t = Double(i) / 3; _ = d.see(seen(i % 2 == 0 ? [mouth] : [cheek]), at: t).began.map { counted.append($0) } } } == [.nails],
              "moving between mouth and cheek is one time, not two")
        check(count { d in _ = play(&d, 3, seen([mouth])); _ = play(&d, from: 3, 5, seen([mouth], face: nil)); _ = play(&d, from: 8, 3, seen([mouth])) } == [.nails],
              "a hand that hides the face for five seconds is still the same time")
        d = NudgeDetector(); d.pauseSeconds = 10
        check(play(&d, 75, seen([mouth])).count == 4, "reminders come further and further apart")

        // Posture
        d = NudgeDetector()
        check(play(&d, 6, seen([])).isEmpty && !d.isLearningPosture, "it learns in a few seconds")
        d = NudgeDetector()
        for i in 0..<20 { _ = d.see(seen([], face: face.offsetBy(dx: 0, dy: i % 2 == 0 ? 0 : -0.1)), at: Double(i) / 3) }
        check(d.isLearningPosture, "not while you are moving")
        func posture(_ bad: Sighting, _ level: NudgeDetector.Sensitivity = .normal) -> [Habit] {
            var d = NudgeDetector(); d.good = good; d.sensitivity = level
            _ = play(&d, 6, seen([]))
            return play(&d, from: 6, 20, bad).map(\.0)
        }
        func down(_ v: CGFloat, _ grow: CGFloat = 0) -> CGRect { face.insetBy(dx: -grow / 2, dy: -grow / 2).offsetBy(dx: 0, dy: -v) }
        check(posture(seen([], face: down(0.08))) == [.posture], "sinking by a quarter of your face")
        check(posture(seen([], face: down(0.04, 0.04))) == [.posture], "a little lower and a little closer together")
        check(posture(seen([], face: down(0, 0.075))) == [.posture], "leaning into the screen")
        check(posture(seen([], roll: 0.4)) == [.posture], "head on one side")
        check(posture(seen([], face: down(0.025))).isEmpty && posture(seen([], face: face.offsetBy(dx: 0.1, dy: 0.05))).isEmpty, "moving a little is fine")
        check(posture(seen([], face: down(0.055)), .high) == [.posture] && posture(seen([], face: down(0.055))).isEmpty && posture(seen([], face: down(0.08)), .low).isEmpty, "as strict as you choose")
        check(count { d in for i in 0..<60 { let t = Double(i) / 3; let s = i % 5 == 4 ? Sighting() : seen([], face: down(0.09)); _ = d.see(s, at: t).began.map { counted.append($0) } } } == [.posture],
              "a face missed now and then does not start again")
        check(count { d in _ = play(&d, 90, seen([], face: down(0.09))) } == [.posture], "slouching for a minute and a half is one time")
        check(count { d in _ = play(&d, 15, seen([], face: down(0.09))); _ = play(&d, from: 15, 10, seen([])); _ = play(&d, from: 25, 15, seen([], face: down(0.09))) } == [.posture, .posture],
              "sitting up and sinking again is another")
        exit(failures == 0 ? 0 : 1)
    }
}
