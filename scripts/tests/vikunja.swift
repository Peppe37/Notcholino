// SPDX-License-Identifier: GPL-3.0-only
// What a Vikunja board becomes in the notch. Run by scripts/test.sh.
import Foundation

@main struct Tests {
    static func main() throws {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        let json = #"""
        [{"id": 1, "title": "Doing", "tasks": [
          {"id": 7, "title": "Print", "done": false, "identifier": "#7", "description": "<p>One &amp; two</p><ul><li><p>three</p></li><li data-checked=\"true\"><p>four</p></li></ul>",
           "due_date": "2026-12-28T17:00:00Z", "priority": 4, "percent_done": 0.5, "labels": [{"id": 1, "title": "Shop", "hex_color": "ff0000"}],
           "assignees": [{"id": 1, "name": "", "username": "anna"}]},
          {"id": 8, "title": "Bare", "done": false, "description": "", "due_date": "0001-01-01T00:00:00Z", "priority": 0, "labels": null, "assignees": null}]},
         {"id": 2, "title": "Done", "tasks": null}]
        """#
        let buckets = try VikunjaClient.decoder.decode([VikunjaBucket].self, from: Data(json.utf8))
        let task = buckets[0].tasks![0], bare = buckets[0].tasks![1]
        check(task.text == "One & two\n\n• three\n✓ four", "a description without its HTML: \(task.text.debugDescription)")
        check(task.due == Date(timeIntervalSince1970: 1_798_477_200), "the due date")
        check(task.priorityName == "Urgent" && task.people == ["anna"] && task.labels?.first?.title == "Shop", "priority, people and labels")
        check(bare.due == nil && bare.priorityName == nil && bare.people.isEmpty && bare.text.isEmpty, "a task with only a title")
        check(VikunjaText.plain("<script>alert(1)</script>a &amp;lt; b") == "a &lt; b", "no scripts, and entities once only")
        exit(failed == 0 ? 0 : 1)
    }
}
