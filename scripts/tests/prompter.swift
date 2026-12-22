// SPDX-License-Identifier: GPL-3.0-only
// Tests how Prompter moves through a script, with a made-up clock. Run by scripts/test.sh.
import Foundation

@main
struct PrompterTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }
    static var now = 100.0
    static func run(_ s: PrompterStore, _ seconds: Double, step: Double = 1.0 / 60) {
        s.tick(now)
        for _ in 0..<Int((seconds / step).rounded()) { now += step; s.tick(now) }
    }

    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("prompter-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("script.txt")
        let suite = "prompter-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        var held: [Bool] = [], said = 0
        func make() -> PrompterStore {
            let s = PrompterStore(file: file, defaults: d)
            s.holdOpen = { held.append($0) }; s.say = { _, _ in said += 1 }
            return s
        }

        let s = make()
        s.toggle()
        check(s.mode == .writing && said == 1 && held.isEmpty, "with no text it says so and does not open")
        s.speed = 120
        s.setText(Array(repeating: "word", count: 60).joined(separator: " "))
        check(s.words == 60 && s.secondsLeft == 30, "60 words at 120 a minute take 30 seconds")
        s.toggle()
        check(s.mode == .counting(3) && held == [true], "it counts down and holds the notch open")
        run(s, 2.5); check(s.mode == .counting(1) && s.read == 0, "nothing moves during the countdown")
        run(s, 0.6); check(s.mode == .rolling, "then it rolls")
        run(s, 10); check(abs(s.read - 20) < 0.5, "10 seconds are 20 words")
        s.toggle(); let place = s.read
        run(s, 5); check(s.mode == .paused && s.read == place, "pause stops it where it is")
        s.toggle(); check(s.mode == .rolling && s.read == place, "going on does not start over")
        now += 3600; s.tick(now); check(s.read == place, "a sleeping Mac does not skip ahead")
        let before = s.read
        for _ in 0..<60 { now += 1.0 / 60; s.tick(now); s.tick(now) }
        check(abs(s.read - before - 2) < 0.1, "two displays do not double the speed")
        s.back(); check(s.read < before, "back goes back")
        s.move(byWords: -1000); check(s.read == 0, "and never before the start")
        s.move(byWords: 30); s.stop()
        check(s.mode == .writing && held.last == false, "closing lets the notch go")
        s.setText(s.text + " and more")
        check(s.read == 30, "writing more keeps the place")
        d.set(0, forKey: PrompterStore.Key.countdown)
        s.start(); check(s.mode == .rolling && s.read == 30, "it continues from there, with no countdown if none is wanted")
        run(s, 20); check(s.mode == .ended && s.secondsLeft == 0, "at the end it stops and waits")
        s.toggle(); check(s.mode == .rolling && s.read < 1, "and starts again from the top")
        s.stop(); s.speed = 5; check(s.speed == 60, "speed stays within reason")
        check(PrompterStore.count("Ciao, come va?\n\n— bene") == 4, "punctuation and empty lines are not words")
        check(PrompterStore.count("今天天气很好") > 1, "languages without spaces have words too")
        check(PrompterStore.clock(125) == "2:05", "time reads as minutes and seconds")

        s.flush(); check(make().text == s.text, "the script is there after a restart")
        try Data([0xFF, 0xFE, 0xFA]).write(to: file)
        let broken = make(); broken.setText("new"); broken.flush()
        let kept = try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.contains("unreadable") }
        check(kept && make().text == "new", "a script that cannot be read is kept, not overwritten")
        exit(failures == 0 ? 0 : 1)
    }
}
