// SPDX-License-Identifier: GPL-3.0-only
// What Clippy thinks a copied text is. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        check(ClipKind("#fff", from: "") == .color(red: 1, green: 1, blue: 1), "a short color")
        check(ClipKind(" rgb(255, 0, 0) ", from: "") == .color(red: 1, green: 0, blue: 0), "an rgb color")
        check(ClipKind("#winter", from: "") == .words && ClipKind("rgb(300, 0, 0)", from: "") == .words, "not every # is a color")
        check(ClipKind("https://www.example.com/a/b?c=1", from: "") == .link(site: "example.com", rest: "/a/b?c=1"), "a web address shows its site")
        check(ClipKind("https://example.com/", from: "Terminal") == .link(site: "example.com", rest: ""), "wherever it comes from")
        check(ClipKind("see https://example.com", from: "") == .words && ClipKind("file:///etc", from: "") == .words, "only an address alone")
        check(ClipKind("ls", from: "Terminal") == .code, "what comes from a terminal is code")
        check(ClipKind("func a() {\n  return 1\n}", from: "Safari") == .code, "code from a page")
        check(ClipKind("Dear Marta,\nsee you tomorrow.\nBye", from: "Mail") == .words, "a letter is not code")
        check(ClipKind.needsDarkText(1, 0.81, 0.25) && !ClipKind.needsDarkText(0.05, 0.1, 0.4), "text you can read on it")
        exit(failed == 0 ? 0 : 1)
    }
}
