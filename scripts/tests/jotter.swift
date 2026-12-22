// SPDX-License-Identifier: GPL-3.0-only
// Tests Jotter's file and what it hands to Apple Notes (Notes itself is not touched). Run by scripts/test.sh.
import Foundation

@main
struct JotterTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }

    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jotter-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("notes.json")

        let store = JotterStore(file: file)
        store.create(); store.setText("Milk\nBread", of: store.openID!); store.close()
        store.create(); store.close()
        check(store.notes.count == 1, "a note left blank goes away")
        let again = JotterStore(file: file)
        check(again.notes.map(\.text) == ["Milk\nBread"], "notes are there after a restart")
        again.delete(again.notes[0].id)
        check(JotterStore(file: file).notes.isEmpty, "a deleted note is gone from the file")
        again.undoDelete()
        check(JotterStore(file: file).notes.count == 1, "undo brings it back")

        try Data("not json".utf8).write(to: file)
        let broken = JotterStore(file: file)
        broken.create(); broken.setText("new", of: broken.openID!); broken.close()
        let kept = try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.contains("unreadable") }
        check(kept && JotterStore(file: file).notes.map(\.text) == ["new"], "a file that cannot be read is kept, not overwritten")

        check(AppleNotes.html("Title\n\na < b & c") == "<h1>Title</h1><div><br></div><div>a &lt; b &amp; c</div>", "lines and symbols become safe HTML")

        // The hardest text there is must come out of AppleScript as it went in
        let nasty = "\"} & (do shell script \"echo no\") & {\"\\ \\\" end tell"
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "return " + AppleNotes.literal(nasty)]
        p.standardOutput = out
        try p.run(); p.waitUntilExit()
        let back = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        check(back == nasty + "\n", "text cannot break out of the script")

        for folder in [nil, "Notcholino"] as [String?] {
            let source = dir.appendingPathComponent("s.applescript")
            try AppleNotes.script(for: nasty + "\nline", folder: folder).write(to: source, atomically: true, encoding: .utf8)
            let c = Process()
            c.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile")
            c.arguments = ["-o", dir.appendingPathComponent("s.scpt").path, source.path]
            try c.run(); c.waitUntilExit()
            check(c.terminationStatus == 0, "the script for Notes compiles (\(folder ?? "default folder"))")
        }
        exit(failures == 0 ? 0 : 1)
    }
}
