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
        exit(failed == 0 ? 0 : 1)
    }
}
