// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import NotcholinoSDK

/// Loads a built plugin or extension the way the app does, without the app
enum Runner {
    enum Loaded { case plugin(NotcholinoPlugin), ext(NotcholinoExtension) }

    static func load(_ built: Project.Built) throws -> Loaded {
        let info = built.project.info
        guard let bundle = Bundle(url: built.bundle) else { throw Problem("The bundle could not be opened.") }
        do { try bundle.loadAndReturnError() } catch { throw Problem("The bundle could not be loaded: \(error.localizedDescription)") }
        guard let type = bundle.principalClass as? NSObject.Type, NSStringFromClass(type) == info.principalClass else {
            throw Problem("No class called \(info.principalClass). Write @objc(\(info.principalClass)) above your class, and the same name in plugin.json.")
        }
        let object = type.init()
        let id: String, api: Int, wanted: Int, loaded: Loaded
        if info.isExtension {
            guard let e = object as? NotcholinoExtension else { throw Problem("\(info.principalClass) does not adopt NotcholinoExtension (plugin.json says it is an extension).") }
            (id, api, wanted, loaded) = (e.extensionIdentifier, e.apiVersion, notcholinoExtensionAPIVersion, .ext(e))
        } else {
            guard let p = object as? NotcholinoPlugin else { throw Problem("\(info.principalClass) does not adopt NotcholinoPlugin. For an extension, put \"kind\": \"extension\" in plugin.json.") }
            (id, api, wanted, loaded) = (p.pluginIdentifier, p.apiVersion, notcholinoPluginAPIVersion, .plugin(p))
        }
        guard api == wanted else { throw Problem("It says API version \(api), the app has \(wanted).") }
        guard id == info.id else { throw Problem("The code calls itself \"\(id)\", plugin.json \"\(info.id)\": they must be the same.") }
        return loaded
    }

    private static func say(_ what: String, _ info: [String: Any]) {
        print(what, info.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "  "))
    }

    private static func start(_ loaded: Loaded) {
        switch loaded {
        case .plugin(let p):
            p.setPopupHandler? { say("popup:", $0) }
        case .ext(let e):
            e.setHost?(PreviewHost.shared)
            e.setPopupHandler? { say("popup:", $0) }
            e.setAskHandler? { _, _, done in done(nil, "There is no AI outside the app.") }
            e.extensionDidEnable?()
        }
    }

    private static func describe(_ loaded: Loaded) {
        switch loaded {
        case .plugin(let p):
            print("\(p.pluginName) \(p.pluginVersion), a plugin by \(p.pluginAuthor)")
            if p.controlCenterHidden ?? false { print("button: none") } else {
                print("button: symbol \(p.controlCenterIcon), text \"\(p.controlCenterLabel ?? "")\", \(p.isActive ? "lit" : "not lit")")
            }
            if !p.statusText.isEmpty { print("status: \(p.statusText)") }
            p.menuItems().forEach { say("  ", $0) }
        case .ext(let e):
            print("\(e.extensionName) \(e.extensionVersion), an extension by \(e.extensionAuthor)")
            print("page: \(type(of: e.makePageView())), settings: \(e.makeSettingsView == nil ? "none" : "yes")")
            for action in e.shortcutActions?() ?? [] { print("shortcut: \(action["title"] ?? "?")") }
        }
    }

    static func check(_ built: Project.Built, actions: [String]) throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let loaded = try load(built)
        start(loaded)
        // A moment for it to read its first values
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        describe(loaded)
        for action in actions {
            print("\n> \(action)")
            switch loaded {
            case .plugin(let p): if action == "tap" { p.controlCenterButtonTapped?() } else { p.performMenuAction(action) }
            case .ext(let e): e.performShortcut?(action)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            describe(loaded)
        }
        stop(loaded)
        print("\nIt loads and answers as Notcholino expects.")
    }

    private static func stop(_ loaded: Loaded) {
        switch loaded {
        case .plugin(let p): p.pluginWillUnload?()
        case .ext(let e): e.extensionWillUnload?()
        }
    }

    // MARK: Preview

    /// A window of the size and the black of the open notch
    static func preview(_ built: Project.Built) throws {
        let loaded = try load(built)
        let view: NSView, height: CGFloat
        switch loaded {
        case .ext(let e): (view, height) = (e.makePageView(), 172)
        case .plugin(let p):
            guard let panel = p.makePanelView?() else {
                throw Problem("This plugin draws nothing of its own: the app draws its button and its options. See them with: notcholino check")
            }
            (view, height) = (panel, min(max(CGFloat(p.panelHeight ?? 130), 40), 200))
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let width: CGFloat = { if case .plugin = loaded { return 352 } else { return 400 } }()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = built.project.info.name
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        view.frame = window.contentLayoutRect
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in stop(loaded); exit(0) }
        start(loaded)
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        print("Close the window to end the preview.")
        app.run()
    }
}

/// What an extension gets in place of the app: it says what was asked, and answers that nothing is going on
final class PreviewHost: NSObject, NotcholinoHost {
    static let shared = PreviewHost()
    func showPopup(_ info: [String: Any]) { print("popup:", info) }
    func setWingVisible(_ visible: Bool) { print("beside the notch:", visible ? "shown" : "hidden") }
    func setNotchOpen(_ open: Bool) { print("notch:", open ? "held open" : "let go") }
    func dismissPopup() { print("popup: gone") }
    func hasCalendarAccess() -> Bool { false }
    func pagesChanged() {}
    func agendaLines() -> [String] { [] }
    func agenda(from: Date, to: Date, completion: @escaping ([String]) -> Void) { DispatchQueue.main.async { completion([]) } }
    func nextEventLine() -> String? { nil }
    func isMusicPlaying() -> Bool { false }
    func activePluginIDs() -> [String] { [] }
    func openSettings() { print("settings: asked for") }
}
