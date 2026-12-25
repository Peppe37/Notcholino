// SPDX-License-Identifier: GPL-3.0-only
// What one click on a function does, and the line under its name. Run by scripts/test.sh.
import Foundation

class Fake: NSObject, NotcholinoPlugin {
    let id: String
    var on = false
    init(_ id: String) { self.id = id }
    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { id }
    var pluginName: String { id }
    var pluginDescription: String { "" }
    var pluginVersion: String { "1" }
    var pluginAuthor: String { "" }
    var isActive: Bool { on }
    var controlCenterIcon: String { "" }
    var statusText: String { "" }
    func menuItems() -> [[String: Any]] { [["id": on ? "off" : "indefinite", "title": ""], ["id": "toggle", "title": ""]] }
    func performMenuAction(_ id: String) { on = id == "toggle" ? !on : id == "indefinite" }
}
final class Toggling: Fake { func shortcutActions() -> [[String: String]] { [["id": "toggle", "title": "Start or stop"]] } }
final class Button: Fake { func controlCenterButtonTapped() { on.toggle() } }

@main struct Tests {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok" : "FAILED", what); if !ok { failed += 1 } }
        func click(_ p: Fake) -> Bool {
            guard let quick = PluginShortcutAction.quick(for: p) else { return false }
            quick.perform(on: p) { _ in }
            return true
        }
        for p in [Fake("espresso"), Toggling("someone-elses"), Button("scrolly")] {
            check(click(p) && p.on, "\(p.id): one click starts it")
            check(click(p) && !p.on, "\(p.id): another one stops it")
        }
        for id in ["clippy", "mirror", "dusty", "closeme", "quicky", "hotter"] {
            check(PluginShortcutAction.quick(for: Fake(id)) == nil, "\(id): a click opens it, nothing runs by surprise")
        }
        check(PluginPreferences.status(reading: "42°", text: "x", active: true, idle: nil) == "42°", "a reading comes first")
        check(PluginPreferences.status(reading: "", text: "24:10", active: true, idle: "Off") == "24:10", "then what it says of itself")
        check(PluginPreferences.status(reading: "", text: "", active: true, idle: "Off") == "On", "on")
        check(PluginPreferences.status(reading: "", text: "", active: false, idle: "Off") == "Off", "off")
        check(PluginPreferences.status(reading: "", text: "", active: false, idle: nil) == "Open", "something to open")
        let level = PluginPreferences.level
        check(level(0.4, "82%", true) == 0.4, "a level of its own comes first")
        check(level(3, "", true) == 1, "never more than full")
        check(level(-1, "82%", false) == 0.82, "then the percentage it shows")
        check(level(-1, "", true) == 1 && level(nil, "", false) == 0, "otherwise full while it is on")
        check(level(-1, "42°", true) == 0, "a reading that is no percentage has no level")
        let lengths = PluginPreferences.lengths
        check(lengths(["15 s", "30 s", "60 s"]) == [0.25, 0.5, 1], "lengths of time fill in proportion")
        check(lengths(["30 min", "1 hour", "2 hours"]) == [0.25, 0.5, 1], "whatever their unit")
        check(lengths(["Average", "Highest", "Graph"]) == nil && lengths(["5 s", "10 s"]) == nil, "anything else stays a button")
        exit(failed == 0 ? 0 : 1)
    }
}
