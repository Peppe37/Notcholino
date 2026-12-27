// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import CoreBluetooth

/// Devices shows the battery of what is connected: AirPods (each earbud and the case), a mouse, a keyboard, a trackpad, a controller,
/// a dial. The button is the lowest of them, colored by how low it is; its page has them all, also those that keep their charge to
/// themselves. It looks in the background when the page opens, and every few minutes.
@objc(DevicesPlugin)
final class DevicesPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "devices" }
    var pluginName: String { "Devices" }
    var pluginVersion: String {
        Bundle(for: DevicesPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Battery levels for your AirPods, mouse, keyboard and other devices.") }

    // MARK: Readings

    private let store = DevicesStore()
    private var timer: Timer?

    override init() {
        super.init()
        store.refresh()
        let t = Timer(timeInterval: 300, repeats: true) { [weak self] _ in self?.store.refresh() }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func pluginWillUnload() { timer?.invalidate(); timer = nil }

    private var lowest: Device? { store.devices.first { $0.lowest != nil } }

    // MARK: Control Center

    var isActive: Bool { lowest != nil }
    var controlCenterIcon: String { (lowest ?? store.devices.first)?.icon ?? "airpodspro" }

    var controlCenterLabel: String { lowest?.lowest.map { "\($0)%" } ?? "" }

    var controlCenterTintColor: String {
        guard let level = lowest?.lowest else { return "" }
        return level <= 20 ? "#FF453A" : level <= 40 ? "#FF9F0A" : "#30D158"
    }

    var statusText: String { lowest != nil ? String(localized: "lowest battery") : store.devices.isEmpty ? "" : String(localized: "\(store.devices.count) connected") }

    func makePageView() -> NSView { LevelHost(rootView: DevicesPage(store: store)) }

    /// For an app that has no plugin pages yet
    func menuItems() -> [[String: Any]] {
        store.refresh(ifOlderThan: 30)
        if !store.loaded { return [["header": String(localized: "Looking for devices…")]] }
        if store.devices.isEmpty { return [["header": String(localized: "Nothing is connected")]] }
        return store.devices.map { device in
            let value = device.parts.map { $0.label.isEmpty ? "\($0.percent)%" : "\($0.label) \($0.percent)%" }.joined(separator: " · ")
            return ["info": device.name, "value": value.isEmpty ? String(localized: "Connected") : value]
        }
    }

    func performMenuAction(_ id: String) {}
}

/// What the button and the page share
final class DevicesStore: ObservableObject {
    @Published private(set) var devices: [Device] = []
    @Published private(set) var loaded = false
    private var refreshing = false
    private var last = Date.distantPast
    private var asker: CBCentralManager?

    /// Something keeps its charge to itself, and asking it needs a permission that is not there
    var needsBluetooth: Bool { loaded && devices.contains { $0.parts.isEmpty } && CBCentralManager.authorization != .allowedAlways }

    func refresh(ifOlderThan seconds: TimeInterval = 0) {
        guard !refreshing, Date().timeIntervalSince(last) >= seconds else { return }
        refreshing = true
        last = Date()
        DispatchQueue.global(qos: .utility).async {
            let found = DevicesReader.read()
            DispatchQueue.main.async { self.devices = found; self.loaded = true; self.refreshing = false }
        }
    }

    func allowBluetooth() {
        if CBCentralManager.authorization == .notDetermined {
            // Making one is what makes macOS ask
            asker = CBCentralManager(delegate: nil, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
            NSWorkspace.shared.open(url)
        }
        last = .distantPast
    }
}
