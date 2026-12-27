// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Shorty runs the shortcuts you made in Apple's Shortcuts app
@objc(ShortyPlugin)
final class ShortyPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "shorty" }
    var pluginName: String { "Shorty" }
    var pluginVersion: String { Bundle(for: ShortyPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Runs the shortcuts you made in the Shortcuts app.") }

    let shelf = ShortyShelf()
    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { shelf.say = handler }

    // MARK: Button

    var isActive: Bool { !shelf.running.isEmpty }
    var controlCenterIcon: String { "square.2.layers.3d" }
    var statusText: String { shelf.running.first.map { String(localized: "Running \($0)") } ?? "" }
    func makePageView() -> NSView { LevelHost(rootView: ShortyPage(shelf: shelf)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        shelf.load()
        return shelf.sorted.map { ["id": "run:\($0)", "title": $0, "wide": true] } + [["id": "app", "title": String(localized: "Open Shortcuts")]]
    }
    func performMenuAction(_ id: String) {
        if id == "app" { shelf.openApp() } else if id.hasPrefix("run:") { shelf.run(String(id.dropFirst(4))) }
    }
    func pluginWillUnload() { shelf.say = { _ in } }
}

final class ShortyShelf: ObservableObject {
    @Published private(set) var names: [String]?
    @Published private(set) var running: Set<String> = []
    /// Those that finished a moment ago
    @Published private(set) var done: Set<String> = []
    @Published private(set) var pinned: [String] { didSet { UserDefaults.standard.set(pinned, forKey: "plugin.shorty.pinned") } }
    var say: ([String: Any]) -> Void = { _ in }

    private var loaded = Date.distantPast

    init(names: [String]? = nil) {
        pinned = UserDefaults.standard.stringArray(forKey: "plugin.shorty.pinned") ?? []
        self.names = names
        if names != nil { loaded = .distantFuture }
    }

    /// The pinned ones first
    var sorted: [String] { let all = names ?? []; return pinned.filter(all.contains) + all.filter { !pinned.contains($0) } }

    func pin(_ name: String) { if let i = pinned.firstIndex(of: name) { pinned.remove(at: i) } else { pinned.append(name) } }

    /// Asked again when the page opens, at most every few seconds
    func load() {
        guard Date().timeIntervalSince(loaded) > 5 else { return }
        loaded = Date()
        Self.shortcuts(["list"]) { [weak self] result in
            let list = result.out.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            if self?.names != list { self?.names = list }
        }
    }

    func run(_ name: String) {
        guard !running.contains(name) else { return }
        running.insert(name)
        Self.shortcuts(["run", name]) { [weak self] result in
            guard let self else { return }
            self.running.remove(name)
            if result.ok {
                self.done.insert(name)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.done.remove(name) }
            } else {
                let why = result.problem.replacingOccurrences(of: String(localized: "Error: "), with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                self.say(["title": String(localized: "\(name) did not finish"), "subtitle": why.isEmpty ? String(localized: "Open it in Shortcuts to see why") : why, "icon": "exclamationmark.triangle.fill", "color": "#FF9F0A", "seconds": 6.0])
            }
        }
    }

    func openApp() { NSWorkspace.shared.open(URL(string: "shortcuts://")!) }

    /// The system's own command. Its answer comes back on the main thread.
    private static func shortcuts(_ arguments: [String], then: @escaping ((ok: Bool, out: String, problem: String)) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), out = Pipe(), err = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = arguments
            p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = err
            do { try p.run() } catch { DispatchQueue.main.async { then((false, "", error.localizedDescription)) }; return }
            // Both are read while it runs: a full pipe would stop it
            var problem = Data()
            let reading = DispatchGroup()
            DispatchQueue.global(qos: .userInitiated).async(group: reading) { problem = err.fileHandleForReading.readDataToEndOfFile() }
            let text = out.fileHandleForReading.readDataToEndOfFile()
            reading.wait(); p.waitUntilExit()
            let answer = (p.terminationStatus == 0, String(decoding: text, as: UTF8.self), String(decoding: problem, as: UTF8.self))
            DispatchQueue.main.async { then(answer) }
        }
    }
}
