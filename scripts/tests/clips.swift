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
        check(ClipKind("https://example.com/", from: "com.apple.Terminal") == .link(site: "example.com", rest: ""), "wherever it comes from")
        check(ClipKind("see https://example.com", from: "") == .words && ClipKind("file:///etc", from: "") == .words, "only an address alone")
        check(ClipKind("ls", from: "com.apple.Terminal") == .code, "what comes from a terminal is code")
        check(ClipKind("func a() {\n  return 1\n}", from: "Safari") == .code, "code from a page")
        check(ClipKind("Dear Marta,\nsee you tomorrow.\nBye", from: "Mail") == .words, "a letter is not code")
        for code in ["brew install xcodegen\ngit clone https://github.com/someone/something.git\ncd something", "scripts/benchmark.sh /path/to/Some.app 30", "npm i react",
                     "marta@mac ~ % ls", "const a = b.map(c => c.d)", "print(\"hello\")", "<div class=\"card\">Hello</div>", "{\"a\": 1, \"b\": [2]}", "for x in y:\n    print(x)",
                     "SELECT name FROM people WHERE age > 3", ".card {\n  color: red;\n}", "make -j8", "open -a Safari", "x = compute(3)", "import SwiftUI", "docker compose up -d"] {
            check(ClipKind(code, from: "com.google.Chrome") == .code, "code: \(code.prefix(24).replacingOccurrences(of: "\n", with: " "))")
        }
        for words in ["Let me know when you are free", "make sure the door is closed", "Go home and rest.", "git is a tool for versions", "Import taxes are high; so are prices.", "I <3 you",
                      "@marta are you coming?", "Buy: milk, bread", "find me a table for two", "Return the book (the red one) tomorrow", "Marta, 12/03/2026", "code review at 5", "open the window",
                      "If you can, come at eight", "Dear all,\nthe class starts at 9:\nbring a pen.", "Ciao, ci vediamo domani alle 8?", "and/or", "marta@example.com"] {
            check(ClipKind(words, from: "com.google.Chrome") == .words, "words: \(words.prefix(24).replacingOccurrences(of: "\n", with: " "))")
        }
        let at = URL(string: "https://example.com/a/b")!
        let page = SitePage(html: "<html><head><title>Plain</title><meta property=\"og:title\" content=\"Tea &amp; cake\"><meta content='/pic.png' property='og:image'></head>", at: at)
        check(page.title == "Tea & cake" && page.picture?.absoluteString == "https://example.com/pic.png", "a page with a title and a picture")
        check(SitePage(html: "<title>\n Only  this </title>", at: at) .title == "Only this", "a page with a title only")
        for fine in ["https://github.com/someone/something", "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "https://example.com/2026/a-long-title-with-many-words-in-it"] {
            check(SitePage.canLook(URL(string: fine)!), "it can look at \(fine)")
        }
        for not in ["http://example.com", "https://localhost/a", "https://192.168.1.4/a", "https://nas.local/a", "https://example.com/reset/abc", "https://example.com/?token=1",
                    "https://example.com/i/a8f3b2c1d4e5f6a7b8c9d0", "https://a:b@example.com/", "https://example.com:8443/"] {
            check(!SitePage.canLook(URL(string: not)!), "it leaves alone \(not)")
        }
        check(ClipKind.needsDarkText(1, 0.81, 0.25) && !ClipKind.needsDarkText(0.05, 0.1, 0.4), "text you can read on it")
        exit(failed == 0 ? 0 : 1)
    }
}
