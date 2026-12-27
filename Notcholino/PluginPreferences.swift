// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Stable actions for existing bundles. Live menu rows such as clipboard history and recent colours
/// are never offered as fixed shortcuts. Third-party plugins can opt in with their own static IDs.
struct PluginShortcutAction: Identifiable {
    enum Command { case open, button, menu(String), toggle(on: String, off: String) }

    let id: String
    let title: String
    let command: Command

    private static func menu(_ id: String, _ title: String) -> Self {
        Self(id: "menu:" + id, title: title, command: .menu(id))
    }

    static func actions(for plugin: NotcholinoPlugin) -> [Self] {
        let id = plugin.pluginIdentifier
        let title = id == "clippy" ? String(localized: "Open clipboard history") : String(localized: "Open in the notch")
        var result = [Self(id: "open", title: title, command: .open)]
        if plugin.responds(to: #selector(NotcholinoPlugin.controlCenterButtonTapped)) {
            let primary: String
            switch id {
            case "reader": primary = String(localized: "Select text on screen")
            case "scrolly": primary = String(localized: "Toggle reverse scrolling")
            case "tidy": primary = String(localized: "Toggle desktop icons")
            default: primary = String(localized: "Run primary action")
            }
            result.append(Self(id: "primary", title: primary, command: .button))
        }
        switch id {
        case "clippy": result.append(menu("copy:0", String(localized: "Copy most recent item")))
        case "picker": result.append(menu("pick", String(localized: "Pick a colour")))
        case "espresso": result.append(Self(id: "toggle", title: String(localized: "Toggle keep awake"), command: .toggle(on: "indefinite", off: "off")))
        case "tomato": result.append(Self(id: "toggle", title: String(localized: "Start or stop the timer"), command: .toggle(on: "start", off: "stop")))
        case "quicky":
            result += [menu("lock", String(localized: "Lock screen")), menu("display", String(localized: "Turn off the display")), menu("saver", String(localized: "Start screen saver"))]
        default: break
        }
        for entry in plugin.shortcutActions?() ?? [] {
            guard let id = entry["id"], !id.isEmpty, let title = entry["title"], !title.isEmpty,
                  !result.contains(where: { $0.id == "menu:" + id }) else { continue }
            result.append(menu(id, title))
        }
        return result
    }

    /// What one click on the function's tile does: switch it on or off, or its one action. Nil when it has to be opened (a history, a
    /// reading, a choice of how long). A plugin of any maker gets it by offering a shortcut action whose id is "toggle".
    static func quick(for plugin: NotcholinoPlugin) -> Self? {
        let all = actions(for: plugin)
        return all.first { $0.id == "primary" } ?? all.first { $0.id == "toggle" || $0.id == "menu:toggle" }
            ?? (plugin.pluginIdentifier == "picker" ? all.first { $0.id == "menu:pick" } : nil)
    }

    /// The line under the name while the quick action is not running
    var idle: String {
        switch title {
        case String(localized: "Select text on screen"): return String(localized: "Copy text")
        case String(localized: "Pick a colour"): return String(localized: "Pick")
        default: return String(localized: "Off")
        }
    }

    func perform(on plugin: NotcholinoPlugin, open: (String) -> Void) {
        switch command {
        case .open: open(plugin.pluginIdentifier)
        case .button: plugin.controlCenterButtonTapped?()
        case .menu(let id):
            if plugin.menuItems().contains(where: { $0["id"] as? String == id }) { plugin.performMenuAction(id) }
        case .toggle(let on, let off):
            let id = plugin.isActive ? off : on
            if plugin.menuItems().contains(where: { $0["id"] as? String == id }) { plugin.performMenuAction(id) }
        }
    }
}

/// What a shortcut of an extension can do: open its page, or one of the actions it offers
struct ExtensionShortcutAction: Identifiable {
    let id: String
    let title: String

    static func actions(for ext: NotcholinoExtension) -> [Self] {
        var result = [Self(id: "open", title: String(localized: "Open in the notch"))]
        for entry in ext.shortcutActions?() ?? [] {
            guard let id = entry["id"], !id.isEmpty, let title = entry["title"], !title.isEmpty,
                  !result.contains(where: { $0.id == id }) else { continue }
            result.append(Self(id: id, title: title))
        }
        return result
    }
}

enum PluginPreferences {
    /// How full a function's glass is: what the plugin says, a percentage it shows, or simply full while it is on
    static func level(own: Double?, reading: String, active: Bool) -> Double {
        if let own, own >= 0 { return min(own, 1) }
        if reading.hasSuffix("%"), let value = Double(reading.dropLast().trimmingCharacters(in: .whitespaces)) { return min(max(value / 100, 0), 1) }
        return active && reading.isEmpty ? 1 : 0
    }

    /// The line under a function's name: its reading, what it says of itself, or simply whether it is on
    static func status(reading: String, text: String, active: Bool, idle: String?) -> String {
        if !reading.isEmpty { return reading }
        if !text.isEmpty { return text }
        return active ? String(localized: "On") : (idle ?? String(localized: "Open"))
    }

    /// How full each option is when all of them are lengths of time ("5 s", "30 min", "2 hours"): the longest is a full glass.
    /// nil when they are anything else, or too few or too many to stand in a row.
    static func lengths(of titles: [String]) -> [Double]? {
        guard (3...8).contains(titles.count) else { return nil }
        let seconds = titles.compactMap { title -> Double? in
            let parts = title.lowercased().split(separator: " ")
            guard parts.count == 2, let n = Double(parts[0]), n > 0 else { return nil }
            switch parts[1] {
            case "s", "sec", "second", "seconds", "secondo", "secondi": return n
            case "m", "min", "minute", "minutes", "minuto", "minuti": return n * 60
            case "h", "hour", "hours", "ora", "ore": return n * 3600
            default: return nil
            }
        }
        guard seconds.count == titles.count, let longest = seconds.max() else { return nil }
        return seconds.map { $0 / longest }
    }

    /// What you could not find out by using the plugin; nil for most of them. Settings shows it, the notch never does.
    static func guide(for plugin: NotcholinoPlugin) -> String? {
        if let guide = plugin.pluginUsage, !guide.isEmpty { return guide }
        switch plugin.pluginIdentifier {
        case "closeme": return String(localized: "A closed Mac that is running gets hot. Turn CloseMe off before you put it in a bag.")
        case "dusty": return String(localized: "⌘⇧C ends it early.")
        default: return nil
        }
    }

    /// Use the same IDs and values as the notch. Never read a dynamic menu merely to build a
    /// settings page for a plugin without preferences (particularly clipboard history).
    static func settings(for plugin: NotcholinoPlugin) -> [[String: Any]] {
        if let own = plugin.settingsItems?() { return own }
        let keys: Set<String>
        switch plugin.pluginIdentifier {
        case "batlife": keys = ["graph"]
        case "hotter": keys = ["average", "highest", "graph", "fahrenheit"]
        case "picker": return plugin.menuItems().filter { ($0["id"] as? String)?.hasPrefix("format:") == true }
        case "pinger": keys = ["1.1.1.1", "8.8.8.8", "apple.com"]
        case "tomato": keys = ["work", "break", "sound"]
        default: return []
        }
        return plugin.menuItems().filter { ($0["id"] as? String).map(keys.contains) == true }
    }
}
