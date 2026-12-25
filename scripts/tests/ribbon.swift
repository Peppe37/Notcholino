// SPDX-License-Identifier: GPL-3.0-only
// Where the events of a day go on the ribbon of the calendar. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        let empty = DayRibbon(events: [])
        check(empty.first == 8 && empty.last == 22 && empty.items.isEmpty, "an empty day is 8 to 22")
        check(empty.level(at: 15) == 0.5 && empty.level(at: 3) == 0 && empty.level(at: 23) == 1, "it fills up to now")
        let long = DayRibbon(events: [(start: 6.5, end: 7), (start: 21, end: 25)])
        check(long.first == 6 && long.last == 24, "early and late events stretch it, never past midnight")
        check(long.items[1].end == 1, "what goes on tomorrow ends with the day")
        let clash = DayRibbon(events: [(start: 9, end: 11), (start: 10, end: 12), (start: 12, end: 13)])
        check(clash.items.map(\.lane) == [0, 1, 0] && clash.items.map(\.lanes) == [2, 2, 1], "two at once sit one above the other, touching ones do not")
        check(DayRibbon(events: [(start: 9, end: 9.25), (start: 9.25, end: 10)]).rooms(width: 720)[0] == nil, "no room, no name")
        check(empty.hours == [8, 10, 12, 14, 16, 18, 20] && long.hours.allSatisfy { $0 % 3 == 0 }, "round hours")
        exit(failed == 0 ? 0 : 1)
    }
}
