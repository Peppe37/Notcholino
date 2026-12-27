// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine

/// Sippy counts the water you drink. Its button is the day's glass: it fills up as you go.
@objc(SippyPlugin)
final class SippyPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "sippy" }
    var pluginName: String { "Sippy" }
    var pluginVersion: String { Bundle(for: SippyPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Counts the water you drink, and fills up as you go.") }

    // MARK: State

    let water = SippyWater()
    private var popup: (([String: Any]) -> Void)?
    private var bell: Timer?
    private var watching: AnyCancellable?

    override init() {
        super.init()
        watching = water.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.setBell() }
        setBell()
    }

    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { popup = handler }

    /// One system timer, for the next time there is something to say
    private func setBell() {
        bell?.invalidate(); bell = nil
        guard let next = SippyLog.next(after: water.last, minutes: water.every, done: water.isDone, now: Date()) else { return }
        let t = Timer(fire: max(next, Date().addingTimeInterval(1)), interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            if !self.water.isDone, self.water.every > 0 {
                self.popup?(["title": String(localized: "Time for some water"), "subtitle": String(localized: "\(self.water.count) of \(self.water.goal.formatted()) glasses today"), "icon": "drop.fill", "seconds": 5.0])
            }
            self.water.last = Date()
        }
        t.tolerance = 20
        RunLoop.main.add(t, forMode: .common)
        bell = t
    }

    // MARK: Button

    var isActive: Bool { water.total > 0 }
    var controlCenterIcon: String { water.isDone ? "drop.fill" : "drop" }
    var controlCenterLevel: Double { water.level }
    var controlCenterLevelMoves: Bool { water.total > 0 }
    var statusText: String { String(localized: "\(water.count) of \(water.goal.formatted())") }
    /// A glass to click, without opening the page (Notcholino 1.15.0)
    var controlCenterAction: [String: Any] { ["id": "drink", "title": String(localized: "Drink a glass"), "image": SippyTumbler.image] }
    func makePageView() -> NSView { LevelHost(rootView: SippyPage(water: water)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        [["id": "drink", "title": String(localized: "A glass of water")], ["id": "bottle", "title": String(localized: "A bottle of water")], ["id": "back", "title": String(localized: "Take one back")]] + settingsItems()
    }

    func settingsItems() -> [[String: Any]] {
        [["stepper": String(localized: "Glasses a day"), "id": "goal", "value": water.goal, "min": 1, "max": 20],
         ["stepper": String(localized: "Size of a glass"), "id": "size", "value": water.size, "min": 50, "max": 1000, "step": 50, "unit": "ml"],
         ["stepper": String(localized: "Size of a bottle"), "id": "bottleSize", "value": water.bottle, "min": 250, "max": 2000, "step": 50, "unit": "ml"],
         ["stepper": String(localized: "Remind me every (0 is never)"), "id": "every", "value": water.every, "min": 0, "max": 240, "step": 15, "unit": "min"]]
    }

    func shortcutActions() -> [[String: String]] { [["id": "drink", "title": String(localized: "A glass of water")], ["id": "bottle", "title": String(localized: "A bottle of water")]] }

    func performMenuAction(_ id: String) {
        let parts = id.split(separator: "="), value = parts.count == 2 ? Int(parts[1]) : nil
        switch parts.first.map(String.init) ?? id {
        case "drink", "bottle":
            if water.drink(id == "bottle" ? water.bottle : water.size) { popup?(["title": String(localized: "That is all your water for today"), "subtitle": water.amount, "icon": "drop.fill", "seconds": 4.0]) }
        case "back": water.undo()
        case "goal": if let value { water.goal = value }
        case "size": if let value { water.size = value }
        case "bottleSize": if let value { water.bottle = value }
        case "every": if let value { water.every = value }
        default: break
        }
    }

    func pluginWillUnload() { bell?.invalidate(); bell = nil; watching = nil }
}

/// What the button, the page and the options share
final class SippyWater: ObservableObject {
    private let d = UserDefaults.standard
    @Published private(set) var log: SippyLog { didSet { d.set(try? JSONEncoder().encode(log), forKey: "plugin.sippy.log") } }
    @Published var goal: Int { didSet { d.set(goal, forKey: "plugin.sippy.goal") } }
    @Published var size: Int { didSet { d.set(size, forKey: "plugin.sippy.size") } }
    @Published var bottle: Int { didSet { d.set(bottle, forKey: "plugin.sippy.bottle") } }
    @Published var every: Int { didSet { d.set(every, forKey: "plugin.sippy.every") } }
    /// The last glass, or the last time it was mentioned
    @Published var last = Date()

    init() {
        let size = d.object(forKey: "plugin.sippy.size") as? Int ?? 250, saved = d.data(forKey: "plugin.sippy.log") ?? Data()
        log = (try? JSONDecoder().decode(SippyLog.self, from: saved))
            ?? (try? JSONDecoder().decode([String: [String: Int]].self, from: saved)["days"]).map { SippyLog(glasses: $0, size: size) } ?? SippyLog()
        self.size = size
        goal = d.object(forKey: "plugin.sippy.goal") as? Int ?? 8
        bottle = d.object(forKey: "plugin.sippy.bottle") as? Int ?? 500
        every = d.object(forKey: "plugin.sippy.every") as? Int ?? 0
    }

    var total: Int { log.total(on: Date()) }
    var isDone: Bool { total >= goal * size }
    var level: Double { min(Double(total) / Double(goal * size), 1) }
    /// In glasses, which a bottle may fill only by half: "2.5"
    func glasses(_ ml: Int) -> String { (Double(ml) / Double(size)).formatted(.number.precision(.fractionLength(0...1))) }
    var count: String { glasses(total) }

    /// True when this one reaches the goal
    @discardableResult func drink(_ ml: Int) -> Bool {
        let before = isDone
        log.add(ml, on: Date()); last = Date()
        return !before && isDone
    }
    func undo() { log.undo(on: Date()) }

    /// "1.25 litres"
    var amount: String {
        total == 1000 ? String(localized: "1 litre") : String(localized: "\(Self.litres(total)) litres")
    }
    static func litres(_ ml: Int) -> String { (Double(ml) / 1000).formatted(.number.precision(.fractionLength(0...2))) }
}

/// A plain drinking glass, half full. SF Symbols has cups, mugs and wine glasses, not this one.
enum SippyTumbler {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 16, height: 18), flipped: true) { _ in
            let glass = NSBezierPath()
            glass.move(to: NSPoint(x: 2, y: 2)); glass.line(to: NSPoint(x: 3.5, y: 14.6))
            glass.curve(to: NSPoint(x: 5.1, y: 16), controlPoint1: NSPoint(x: 3.6, y: 15.4), controlPoint2: NSPoint(x: 4.3, y: 16))
            glass.line(to: NSPoint(x: 10.9, y: 16))
            glass.curve(to: NSPoint(x: 12.5, y: 14.6), controlPoint1: NSPoint(x: 11.7, y: 16), controlPoint2: NSPoint(x: 12.4, y: 15.4))
            glass.line(to: NSPoint(x: 14, y: 2)); glass.close()
            glass.lineWidth = 1.6; glass.lineJoinStyle = .round
            let water = NSBezierPath()
            water.move(to: NSPoint(x: 3.2, y: 8)); water.line(to: NSPoint(x: 12.8, y: 8))
            water.line(to: NSPoint(x: 11.9, y: 15.2)); water.line(to: NSPoint(x: 4.1, y: 15.2)); water.close()
            NSColor.black.set(); glass.stroke(); water.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
