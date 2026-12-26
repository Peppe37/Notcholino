// SPDX-License-Identifier: GPL-3.0-only
// What Hotter remembers. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        let start = Date(timeIntervalSince1970: 1_000_000)
        var log = HotterLog()
        for i in 0..<1440 { log.add(average: 40, highest: i == 1000 ? 90 : 60, at: start.addingTimeInterval(Double(i) * 5)) }
        check(log.points.count <= 121 && log.minutes > 58 && log.minutes <= 60, "two hours of readings leave the last one")
        check(log.line(highest: false).allSatisfy { abs($0 - 40) < 0.001 }, "the averages")
        check(log.line(highest: true).max() == 90, "and the peaks, of the same moments")
        let end = start.addingTimeInterval(7200)
        check(HotterLog(saved: log.saved, now: end).points.count >= 119, "it survives a restart")
        check(HotterLog(saved: log.saved, now: end.addingTimeInterval(4000)).points.isEmpty, "but not when it is old")
        exit(failed == 0 ? 0 : 1)
    }
}
