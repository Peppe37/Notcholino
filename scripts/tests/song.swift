// SPDX-License-Identifier: GPL-3.0-only
// Moving in a song, and the colors of its cover. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        let t = Date()
        var hold = SeekHold()
        check(hold.accepts(12, playing: true, now: t), "with no move, the player is believed")
        hold.start(at: 100, now: t)
        check(!hold.accepts(21, playing: true, now: t + 0.5), "the old position does not bring the song back")
        check(!hold.accepts(23, playing: true, now: t + 3), "nor does a late answer")
        check(hold.accepts(103.4, playing: true, now: t + 3.2), "the new position is believed")
        check(hold.accepts(21, playing: true, now: t + 3.4), "and from then on, everything")
        hold.start(at: 100, now: t)
        check(hold.accepts(21, playing: true, now: t + 5), "a player that did not move wins after a while")
        hold.start(at: 100, now: t)
        check(hold.accepts(100, playing: false, now: t + 3.5), "a paused song stays where it was put")
        hold.start(at: 100, now: t); hold.clear()
        check(hold.accepts(0, playing: true, now: t + 0.1), "another song starts from its beginning")

        func cover(_ parts: [(Int, [UInt8])]) -> [UInt8] { parts.flatMap { n, c in (0..<n).flatMap { _ in c + [255] } } }
        let red: [UInt8] = [210, 40, 40], blue: [UInt8] = [40, 80, 200], grey: [UInt8] = [120, 120, 122]
        let two = CoverPalette.hues(rgba: cover([(900, red), (700, blue)]))
        check(two.count == 2 && (two[0].hue < 0.03 || two[0].hue > 0.97) && abs(two[1].hue - 0.625) < 0.03, "two colors, the larger first")
        check(CoverPalette.hues(rgba: cover([(1600, grey)])).isEmpty, "black and white has none")
        check(CoverPalette.hues(rgba: cover([(1597, grey), (3, red)])).isEmpty, "a speck is not a color")
        check(CoverPalette.hues(rgba: cover([(1300, grey), (300, red)])).count == 1, "one color on grey is one")
        check(CoverPalette.hues(rgba: cover([(500, red), (500, [215, 60, 35]), (600, blue)])).count == 2, "two reds are one red")
        exit(failed == 0 ? 0 : 1)
    }
}
