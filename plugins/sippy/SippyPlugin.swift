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
        guard let next = SippyLog.next(after: water.last, minutes: water.every, count: water.count, goal: water.goal, now: Date()) else { return }
        let t = Timer(fire: max(next, Date().addingTimeInterval(1)), interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.water.count < self.water.goal, self.water.every > 0 {
                self.popup?(["title": String(localized: "Time for some water"), "subtitle": String(localized: "\(self.water.count) of \(self.water.goal) glasses today"), "icon": "drop.fill", "seconds": 5.0])
            }
            self.water.last = Date()
        }
        t.tolerance = 20
        RunLoop.main.add(t, forMode: .common)
        bell = t
    }

    // MARK: Button

    var isActive: Bool { water.count > 0 }
    var controlCenterIcon: String { water.count >= water.goal ? "drop.fill" : "drop" }
    var controlCenterLevel: Double { min(Double(water.count) / Double(water.goal), 1) }
    var controlCenterLevelMoves: Bool { water.count > 0 }
    var statusText: String { "\(water.count) of \(water.goal)" }
    func makePageView() -> NSView { LevelHost(rootView: SippyPage(water: water)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        [["id": "drink", "title": String(localized: "A glass of water")], ["id": "back", "title": String(localized: "Take one back")]] + settingsItems()
    }

    func settingsItems() -> [[String: Any]] {
        [["stepper": String(localized: "Glasses a day"), "id": "goal", "value": water.goal, "min": 1, "max": 20],
         ["stepper": String(localized: "Size of a glass"), "id": "size", "value": water.size, "min": 50, "max": 1000, "step": 50, "unit": "ml"],
         ["stepper": String(localized: "Remind me every (0 is never)"), "id": "every", "value": water.every, "min": 0, "max": 240, "step": 15, "unit": "min"]]
    }

    func shortcutActions() -> [[String: String]] { [["id": "drink", "title": String(localized: "A glass of water")]] }

    func performMenuAction(_ id: String) {
        let parts = id.split(separator: "="), value = parts.count == 2 ? Int(parts[1]) : nil
        switch parts.first.map(String.init) ?? id {
        case "drink":
            water.drink(1)
            if water.count == water.goal { popup?(["title": String(localized: "That is all your water for today"), "subtitle": water.amount, "icon": "drop.fill", "seconds": 4.0]) }
        case "back": water.drink(-1)
        case "goal": if let value { water.goal = value }
        case "size": if let value { water.size = value }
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
    @Published var every: Int { didSet { d.set(every, forKey: "plugin.sippy.every") } }
    /// The last glass, or the last time it was mentioned
    @Published var last = Date()

    init() {
        log = d.data(forKey: "plugin.sippy.log").flatMap { try? JSONDecoder().decode(SippyLog.self, from: $0) } ?? SippyLog()
        goal = d.object(forKey: "plugin.sippy.goal") as? Int ?? 8
        size = d.object(forKey: "plugin.sippy.size") as? Int ?? 250
        every = d.object(forKey: "plugin.sippy.every") as? Int ?? 0
    }

    var count: Int { log.count(on: Date()) }
    func drink(_ glasses: Int) { log.add(glasses, on: Date()); if glasses > 0 { last = Date() } }

    /// "1.25 litres"
    var amount: String {
        let litres = Double(count * size) / 1000
        return litres == 1 ? String(localized: "1 litre") : String(localized: "\(litres.formatted(.number.precision(.fractionLength(0...2)))) litres")
    }
}
