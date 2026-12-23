// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine

/// When the notch keeps out of the way: while an app fills the screen, or while one of the apps chosen in Settings is in front.
struct HideRules: Equatable {
    var inFullScreen = false
    var apps: [String] = []

    var isEmpty: Bool { !inFullScreen && apps.isEmpty }

    func hides(display: String, fullScreen: Set<String>, frontApp: String?) -> Bool {
        if inFullScreen, fullScreen.contains(display) { return true }
        return frontApp.map(apps.contains) ?? false
    }
}

enum FullScreen {
    /// Displays showing a full screen space (Split View too), from what the window server says of the spaces. With "Displays have
    /// separate Spaces" off there is one entry for all of them, called "Main".
    static func displays(inSpaces info: [[String: Any]], all: [String]) -> Set<String> {
        var found = Set<String>()
        for entry in info {
            guard let id = entry["Display Identifier"] as? String,
                  let type = (entry["Current Space"] as? [String: Any])?["type"] as? Int, type == 4 else { continue }
            if id == "Main" { found.formUnion(all) } else { found.insert(id) }
        }
        return found
    }

    /// Displays covered from edge to edge by a window of the app in front: games and some video players fill the screen without a
    /// space of their own. Bounds are in the window server's coordinates, as are the displays'.
    static func displays(coveredBy windows: [[String: Any]], ofProcess pid: pid_t, among bounds: [String: CGRect]) -> Set<String> {
        var found = Set<String>()
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? Int ?? 0) >= 0,          // the desktop is a window too, below zero
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dictionary) else { continue }
            for (id, display) in bounds where frame.contains(display) { found.insert(id) }
        }
        return found
    }
}

/// Tells each notch whether it is hidden now. It watches only while there is a rule, and never polls: macOS says when the space,
/// the app in front or the menu bar changes.
final class NotchHider: ObservableObject {
    static let shared = NotchHider()

    @Published var rules: HideRules {
        didSet {
            guard rules != oldValue else { return }
            UserDefaults.standard.set(rules.inFullScreen, forKey: "hideInFullScreen")
            UserDefaults.standard.set(rules.apps, forKey: "hideInApps")
            watch()
        }
    }
    /// Identifiers of the displays whose notch is hidden
    @Published private(set) var hidden = Set<String>()

    private var observers: [NSObjectProtocol] = []
    private var menuBar: NSKeyValueObservation?
    private var again: DispatchWorkItem?

    init() {
        rules = HideRules(inFullScreen: UserDefaults.standard.bool(forKey: "hideInFullScreen"),
                          apps: UserDefaults.standard.stringArray(forKey: "hideInApps") ?? [])
    }

    static func identifier(of screen: NSScreen) -> String {
        guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Start, change or stop watching, as the rules ask
    func watch() {
        let center = NSWorkspace.shared.notificationCenter
        guard !rules.isEmpty else {
            observers.forEach(center.removeObserver)
            observers = []
            menuBar = nil
            again?.cancel()
            if !hidden.isEmpty { hidden = [] }
            return
        }
        if observers.isEmpty {
            for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
                observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.changed() })
            }
            menuBar = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
                DispatchQueue.main.async { self?.changed() }
            }
        }
        changed()
    }

    /// Now, and once more when the animation of the space or of the window is over
    func changed() {
        guard !rules.isEmpty else { return }
        update()
        again?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.update() }
        again = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func update() {
        let front = NSWorkspace.shared.frontmostApplication
        var bounds: [String: CGRect] = [:]
        for screen in NSScreen.screens {
            guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { continue }
            bounds[Self.identifier(of: screen)] = CGDisplayBounds(number)
        }
        let full = rules.inFullScreen ? fullScreenDisplays(bounds, front: front) : []
        let now = Set(bounds.keys.filter { rules.hides(display: $0, fullScreen: full, frontApp: front?.bundleIdentifier) })
        if now != hidden { hidden = now }
    }

    private func fullScreenDisplays(_ bounds: [String: CGRect], front: NSRunningApplication?) -> Set<String> {
        var found = FullScreen.displays(inSpaces: Self.spaces(), all: Array(bounds.keys))
        // Only an app that also put the menu bar away: a borderless window as large as the screen is not enough
        if let front, front != .current, !NSApp.currentSystemPresentationOptions.isDisjoint(with: [.hideMenuBar, .autoHideMenuBar]),
           let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            found.formUnion(FullScreen.displays(coveredBy: windows, ofProcess: front.processIdentifier, among: bounds))
        }
        return found
    }

    /// The spaces of each display. There is no public way to ask; looked up by name, so if a future macOS drops it the option just stops
    /// seeing them instead of the app failing to start.
    private static func spaces() -> [[String: Any]] {
        typealias Connection = @convention(c) () -> Int32
        typealias Copy = @convention(c) (Int32) -> Unmanaged<CFArray>?
        let all = UnsafeMutableRawPointer(bitPattern: -2)      // every library already loaded
        guard let connection = dlsym(all, "CGSMainConnectionID"), let copy = dlsym(all, "CGSCopyManagedDisplaySpaces") else { return [] }
        let list = unsafeBitCast(copy, to: Copy.self)(unsafeBitCast(connection, to: Connection.self)())?.takeRetainedValue()
        return list as? [[String: Any]] ?? []
    }
}
