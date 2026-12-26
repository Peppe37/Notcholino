// SPDX-License-Identifier: GPL-3.0-only
// The themes of the store, and the one that follows the day. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() throws {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        func theme(_ id: String) throws -> LevelTheme { try JSONDecoder().decode(LevelTheme.self, from: Data(contentsOf: URL(fileURLWithPath: "themes/\(id)/theme.json"))) }
        for id in try FileManager.default.contentsOfDirectory(atPath: "themes").sorted() where !id.contains(".") {
            check((try? theme(id))?.isSound == true, "\(id) can be read")
        }
        let day = try theme("daylight"), hours = day.hours!
        for h in hours { check(day.look(at: h.at).colors == h.colors, "at \(h.at) it has the colors of that hour") }
        check(day.look(at: 23).colors == day.look(at: 3).colors, "the night is one, across midnight")
        check(day.look(at: 23).effects == [.stars] && day.look(at: 12).effects == nil, "stars only at night")
        let between = day.look(at: 7.5).colors
        check(between != hours[2].colors && between != hours[3].colors, "between two hours it is on its way")
        check(day.look(at: 7.5).look(at: 12) == day.look(at: 12), "from any time it can go to any other")
        check(try theme("winter").look(at: 4) == theme("winter"), "the others never change")
        var broken = day
        broken.hours = hours.reversed(); check(!broken.isSound, "hours out of order are refused")
        broken.hours = []; check(!broken.isSound, "and so are none")
        broken = day; broken.colors.top = "red"; check(!broken.isSound, "a color has to be one")
        var other = LevelTheme.Colors(), end = other
        other.accent = "#000000"; end.accent = "#FFFFFF"
        check(other.toward(end, 0.5).accent == "#808080" && other.toward(end, 0).accent == "#000000", "halfway is halfway")
        exit(failed == 0 ? 0 : 1)
    }
}
