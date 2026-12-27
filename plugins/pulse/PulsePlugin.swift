// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Pulse shows how busy the Mac is: processor, memory, disk and network. One of them, the one you choose, is the button.
@objc(PulsePlugin)
final class PulsePlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "pulse" }
    var pluginName: String { "Pulse" }
    var pluginVersion: String { Bundle(for: PulsePlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Processor, memory, disk and network of your Mac at a glance.") }

    let stats = PulseStats()

    override init() { super.init(); stats.run() }

    // MARK: Button

    var isActive: Bool { true }
    var controlCenterIcon: String { "waveform.path.ecg" }
    var controlCenterLabel: String {
        guard let r = stats.last else { return "--" }
        switch stats.shown {
        case .cpu: return Self.percent(r.cpu)
        case .memory: return Self.percent(r.memory)
        case .disk: return Self.percent(r.disk)
        case .network: return PulseMeter.size(r.down).replacingOccurrences(of: " ", with: "")
        }
    }
    var controlCenterLevel: Double {
        guard let r = stats.last else { return 0 }
        switch stats.shown { case .cpu: return r.cpu; case .memory: return r.memory; case .disk: return r.disk; case .network: return -1 }
    }
    var controlCenterLevelMoves: Bool { stats.shown == .cpu }
    var statusText: String { stats.shown.name }
    func makePageView() -> NSView { LevelHost(rootView: PulsePage(stats: stats)) }

    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        guard let r = stats.last else { return settingsItems() }
        return [["info": String(localized: "Processor"), "value": Self.percent(r.cpu)],
                ["info": String(localized: "Memory"), "value": "\(Self.percent(r.memory)), \(PulseMeter.size(Double(r.memoryUsed)))"],
                ["info": String(localized: "Disk"), "value": String(localized: "\(PulseMeter.size(Double(r.diskFree))) free")],
                ["info": String(localized: "Network"), "value": String(localized: "\(PulseMeter.size(r.down))/s down, \(PulseMeter.size(r.up))/s up")]] + settingsItems()
    }
    func settingsItems() -> [[String: Any]] {
        [["header": String(localized: "On the button")]] + PulseStats.Kind.allCases.map { ["id": $0.rawValue, "title": $0.name, "checked": stats.shown == $0] }
    }
    func performMenuAction(_ id: String) { if let kind = PulseStats.Kind(rawValue: id) { stats.shown = kind } }
    func pluginWillUnload() { stats.close() }
}

final class PulseStats: ObservableObject {
    enum Kind: String, CaseIterable { case cpu, memory, disk, network
        var name: String { switch self { case .cpu: String(localized: "Processor"); case .memory: String(localized: "Memory"); case .disk: String(localized: "Disk"); case .network: String(localized: "Network") } }
    }

    @Published private(set) var last: PulseMeter.Reading?
    /// Download speeds, for the line
    @Published private(set) var history: [Double] = []
    @Published private(set) var busiest: [(name: String, percent: Double)] = []
    @Published var shown: Kind { didSet { UserDefaults.standard.set(shown.rawValue, forKey: "plugin.pulse.shown") } }

    private var meter = PulseMeter()
    private var timer: Timer?
    private var open = false
    private let queue = DispatchQueue(label: "pulse.busiest", qos: .utility)

    init() { shown = UserDefaults.standard.string(forKey: "plugin.pulse.shown").flatMap(Kind.init) ?? .cpu }

    /// Every ten seconds for the button, every two while the page is in front of you
    func run(open: Bool = false) {
        self.open = open
        timer?.invalidate()
        sample()
        let t = Timer(timeInterval: open ? 2 : 10, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = open ? 0.2 : 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // The processor needs two looks to say anything
        if last == nil || open { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.sample() } }
    }
    func close() { timer?.invalidate(); timer = nil }

    private func sample() {
        last = meter.read()
        history = Array((history + [last?.down ?? 0]).suffix(40))
        guard open else { return }
        queue.async { [weak self] in
            let found = PulseMeter.busiest()
            DispatchQueue.main.async { if let self, self.open { self.busiest = found } }
        }
    }

    #if DEBUG
    func demo(_ r: PulseMeter.Reading, history: [Double], busiest: [(name: String, percent: Double)]) { close(); open = false; last = r; self.history = history; self.busiest = busiest }
    #endif
}
