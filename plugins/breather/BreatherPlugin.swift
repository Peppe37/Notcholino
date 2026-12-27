// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine

/// Breather says when to look away from the screen, and breathes with you while you do.
@objc(BreatherPlugin)
final class BreatherPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "breather" }
    var pluginName: String { "Breather" }
    var pluginVersion: String { Bundle(for: BreatherPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Reminds you to look away from the screen, and breathes with you.") }

    // MARK: State

    let breaks = BreatherBreaks()
    private var popup: (([String: Any]) -> Void)?

    override init() {
        super.init()
        breaks.changed = { [weak self] event in
            guard let self else { return }
            let rest = BreatherBreaks.length(self.breaks.clock.rest)
            self.popup?(event == .rest
                ? ["title": String(localized: "Look away for a moment"), "subtitle": String(localized: "\(rest), at something far from you"), "icon": "leaf.fill", "seconds": 6.0]
                : ["title": String(localized: "Done"), "subtitle": String(localized: "The next one is in \(BreatherBreaks.length(self.breaks.clock.work))"), "icon": "leaf.fill", "seconds": 3.0])
        }
    }

    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { popup = handler }

    // MARK: Button

    var isActive: Bool { breaks.clock.phase != .off }
    var controlCenterIcon: String { isActive ? "leaf.fill" : "leaf" }
    var controlCenterLevel: Double { breaks.level(Date()) }
    var statusText: String { breaks.clock.left(Date()).map { (breaks.isResting ? String(localized: "Breathe, ") : String(localized: "In ")) + BreatherBreaks.length($0) } ?? String(localized: "Off") }
    /// Only during a break: the time left, beside the notch
    var notchExtensionText: String { breaks.isResting ? BreatherBreaks.clock(breaks.clock.left(Date()) ?? 0) : "" }
    func makePageView() -> NSView { LevelHost(rootView: BreatherPage(breaks: breaks)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        [["id": "switch", "title": isActive ? String(localized: "Stop") : String(localized: "Start"), "checked": isActive], ["id": "now", "title": String(localized: "A break now")]] + settingsItems()
    }
    func settingsItems() -> [[String: Any]] {
        [["stepper": String(localized: "A break every"), "id": "work", "value": Int(breaks.clock.work / 60), "min": 10, "max": 180, "step": 5, "unit": "min"],
         ["stepper": String(localized: "It lasts"), "id": "rest", "value": Int(breaks.clock.rest), "min": 20, "max": 600, "step": 20, "unit": "s"]]
    }
    func shortcutActions() -> [[String: String]] { [["id": "now", "title": String(localized: "A break now")], ["id": "switch", "title": String(localized: "Start or stop the reminders")]] }

    func performMenuAction(_ id: String) {
        let parts = id.split(separator: "="), value = parts.count == 2 ? Double(parts[1]) : nil
        switch parts.first.map(String.init) ?? id {
        case "switch": breaks.toggle()
        case "now": breaks.breathe()
        case "work": if let value { breaks.set(work: value * 60) }
        case "rest": if let value { breaks.set(rest: value) }
        default: break
        }
    }

    func pluginWillUnload() { breaks.close() }
}

final class BreatherBreaks: ObservableObject {
    @Published private(set) var clock = BreatherClock()
    var changed: (BreatherClock.Event) -> Void = { _ in }
    /// A break asked for while the reminders are off ends in nothing
    private var once = false
    private var timer: Timer?
    private let d = UserDefaults.standard

    init() {
        if let work = d.object(forKey: "plugin.breather.work") as? Double { clock.work = work }
        if let rest = d.object(forKey: "plugin.breather.rest") as? Double { clock.rest = rest }
        if d.bool(forKey: "plugin.breather.on") { clock.start(Date()); run() }
    }

    var isResting: Bool { if case .resting = clock.phase { return true } else { return false } }

    /// Full after a break, empty when the next one is due. During a break, the break itself.
    func level(_ now: Date) -> Double {
        guard let left = clock.left(now) else { return 0 }
        return min(max(left / (isResting ? clock.rest : clock.work), 0), 1)
    }

    func toggle() {
        if clock.phase == .off { clock.start(Date()) } else { clock.stop() }
        once = false
        d.set(clock.phase != .off, forKey: "plugin.breather.on")
        run()
    }
    func breathe() { once = clock.phase == .off || (once && isResting); clock.breathe(Date()); run() }
    func skip() { if once { clock.stop(); once = false } else { clock.start(Date()) }; run() }
    func set(work: TimeInterval) { clock.work = work; d.set(work, forKey: "plugin.breather.work") }
    func set(rest: TimeInterval) { clock.rest = rest; d.set(rest, forKey: "plugin.breather.rest") }
    func close() { timer?.invalidate(); timer = nil }

    /// Every second during a break, every ten while working, never when it is off
    private func run() {
        timer?.invalidate(); timer = nil
        guard clock.phase != .off else { return }
        let t = Timer(timeInterval: isResting ? 1 : 10, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = isResting ? 0.1 : 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        var next = clock
        let event = next.tick(Date(), idle: idle)
        guard next != clock else { return }
        if event == .back, once { next.stop(); once = false }
        clock = next
        run()
        if let event { if event == .rest || next.phase != .off { changed(event) } }
    }

    static func length(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s < 60 ? String(localized: "\(s) seconds") : s < 120 && s % 60 == 0 ? String(localized: "1 minute") : String(localized: "\(Int((Double(s) / 60).rounded(.up))) minutes")
    }
    static func clock(_ t: TimeInterval) -> String { let s = Int(t.rounded(.up)); return String(format: "%d:%02d", s / 60, s % 60) }
}
