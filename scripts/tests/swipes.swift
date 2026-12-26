// SPDX-License-Identifier: GPL-3.0-only
// Who a two-finger gesture is for: the pages, or what is under the pointer. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        var s = SwipeSorter()
        check(s.sort(.resting, dx: 0, dy: 0) == .drop, "fingers at rest do nothing")
        check(s.sort(.began, dx: 1, dy: 0) == .hold, "one point is too early")
        check(s.sort(.changed, dx: 4, dy: 1) == .page(dx: 5, first: true), "sideways is for the pages, with nothing lost")
        check(s.sort(.changed, dx: 1, dy: 9) == .page(dx: 1, first: false), "and stays so to the end")
        check(s.sort(.ended, dx: 0, dy: 0) == .page(dx: 0, first: false) && s.sort(.momentum, dx: 9, dy: 0) == .drop, "its inertia is dropped")
        check(s.sort(.began, dx: 0, dy: -1) == .hold && s.sort(.changed, dx: 0, dy: -5) == .content(first: true), "up and down is for the content")
        check(s.sort(.changed, dx: 20, dy: 0) == .content(first: false), "a list does not turn the page halfway")
        check(s.sort(.momentum, dx: 0, dy: -5) == .content(first: false), "and keeps its inertia")
        check(s.sort(.began, dx: 0, dy: 0) == .hold && s.sort(.ended, dx: 0, dy: 0) == .drop, "a touch is nothing")
        check(s.sort(.wheel, dx: 3, dy: 0) == .page(dx: 3, first: false) && s.sort(.wheel, dx: 0, dy: 3) == .content(first: false), "a wheel has no phases")
        check(s.sort(.began, dx: 1, dy: 0, sideways: true) == .hold && s.sort(.changed, dx: 9, dy: 1, sideways: true) == .content(first: true),
              "sideways over a row that scrolls moves the row")
        check(s.sort(.momentum, dx: 9, dy: 0) == .content(first: false) && s.sort(.wheel, dx: 3, dy: 0, sideways: true) == .content(first: false), "with its inertia, and with a wheel")
        exit(failed == 0 ? 0 : 1)
    }
}
