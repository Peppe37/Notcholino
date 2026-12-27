// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Fetchy says when a download is finished
@objc(FetchyPlugin)
final class FetchyPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "fetchy" }
    var pluginName: String { "Fetchy" }
    var pluginVersion: String { Bundle(for: FetchyPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Tells you when a download is finished, and keeps the last ones at hand.") }

    let files = FetchyFiles()
    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { files.say = handler }

    // MARK: Button

    var isActive: Bool { files.isOn }
    var controlCenterIcon: String { files.isOn ? "arrow.down.circle.fill" : "arrow.down.circle" }
    var controlCenterLevel: Double { -1 }
    var statusText: String { files.isOn ? files.list.first?.name ?? "" : String(localized: "Off") }
    func makePageView() -> NSView { LevelHost(rootView: FetchyPage(files: files)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] { [["id": "switch", "title": files.isOn ? String(localized: "Stop") : String(localized: "Start"), "checked": files.isOn], ["id": "folder", "title": String(localized: "Open Downloads")]] }
    func settingsItems() -> [[String: Any]] { [["id": "switch", "title": String(localized: "Tell me when a download is finished"), "checked": files.isOn, "wide": true]] }
    func shortcutActions() -> [[String: String]] { [["id": "folder", "title": String(localized: "Open Downloads")]] }
    func performMenuAction(_ id: String) {
        switch id {
        case "switch": files.set(!files.isOn)
        case "folder": files.openFolder()
        default: break
        }
    }
    func pluginWillUnload() { files.close() }
}

final class FetchyFiles: ObservableObject {
    @Published private(set) var isOn = false
    @Published private(set) var refused = false
    @Published private(set) var list: [FetchyFile] = []
    var say: ([String: Any]) -> Void = { _ in }
    private var watch: FetchyWatch?
    private static let key = "plugin.fetchy.on"
    static let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")

    /// It starts by itself only after you started it once: macOS asks for permission then, and not out of the blue
    init() { if UserDefaults.standard.bool(forKey: Self.key) { set(true) } }

    func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.key)
        close(); isOn = false; refused = false; list = []
        guard on else { return }
        let w = FetchyWatch(folder: Self.folder)
        w.latest = { [weak self] in if self?.list != $0 { self?.list = $0 } }
        w.arrived = { [weak self] in self?.tell($0) }
        // The question of macOS waits for an answer: not on the main thread
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = w.start()
            DispatchQueue.main.async {
                guard let self, UserDefaults.standard.bool(forKey: Self.key) else { w.stop(); return }
                if ok { self.watch = w; self.isOn = true } else { self.refused = true }
            }
        }
    }
    func close() { watch?.stop(); watch = nil }

    private func tell(_ new: [FetchyFile]) {
        guard let f = new.first else { return }
        say(["title": new.count == 1 ? f.name : String(localized: "\(new.count) files downloaded"), "subtitle": new.count == 1 ? Self.detail(f, String(localized: "Downloaded")) : f.name + String(localized: " and more"), "icon": "arrow.down.circle.fill", "seconds": 5.0])
    }
    static func detail(_ f: FetchyFile, _ word: String) -> String { f.size > 1 ? "\(word), \(ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file))" : word }

    func openFolder() { NSWorkspace.shared.open(Self.folder) }
    func allow() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!) }

    #if DEBUG
    func demo(_ files: [FetchyFile]) { isOn = true; list = files }
    #endif
}
