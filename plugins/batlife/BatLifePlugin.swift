// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import IOKit

/// BatLife shows how your battery is doing. The Control Center button is the charge level, colored by how full it is
/// (blue while charging). Click it for the details: health, charge cycles, power, time left and temperature.
@objc(BatLifePlugin)
final class BatLifePlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "batlife" }
    var pluginName: String { "BatLife" }
    var pluginVersion: String {
        Bundle(for: BatLifePlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Your battery's charge, health, cycles, temperature and power draw.") }

    // MARK: Readings

    struct Battery {
        var percent: Int
        var isCharging: Bool
        var isPluggedIn: Bool
        var isFull: Bool
        var healthPercent: Double?
        var cycles: Int?
        var designCycles: Int?
        var watts: Double?            // positive while charging, negative while discharging
        var minutes: Int?             // to empty, or to full while charging
        var temperature: Double?      // °C
        var adapterWatts: Int?
    }

    private static let graphKey = "plugin.batlife.graph"
    private var showGraph: Bool { UserDefaults.standard.bool(forKey: Self.graphKey) }

    private var battery: Battery?
    private var hasBattery = true
    private var powerHistory: [Double] = []
    private var timer: Timer?
    private static let interval: TimeInterval = 10
    private static let maxSamples = 36           // six minutes

    override init() {
        super.init()
        sample()
        for delay in [1.0, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.sample() }
        }
        let t = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in self?.sample() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func sample() {
        guard let b = Self.read() else { hasBattery = false; battery = nil; return }
        hasBattery = true
        if let old = battery?.percent { tell(from: old, to: b) }
        battery = b
        if let w = b.watts {
            powerHistory.append(w)
            if powerHistory.count > Self.maxSamples { powerHistory.removeFirst(powerHistory.count - Self.maxSamples) }
        }
    }

    // MARK: A word at the level you chose

    private static let alertKey = "plugin.batlife.alert"
    /// 0 is never
    private var alert: Int { UserDefaults.standard.integer(forKey: Self.alertKey) }
    private var popup: (([String: Any]) -> Void)?
    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { popup = handler }

    /// Only at the moment it gets there while charging, so it is said once
    static func reached(_ level: Int, from old: Int, to new: Int, charging: Bool) -> Bool { level > 0 && charging && old < level && new >= level }

    private func tell(from old: Int, to b: Battery) {
        guard Self.reached(alert, from: old, to: b.percent, charging: b.isPluggedIn) else { return }
        popup?(["title": String(localized: "Charged to \(b.percent)%"), "subtitle": String(localized: "You can unplug it now"), "icon": "battery.100", "color": "#30D158", "seconds": 6.0])
    }

    // MARK: Control Center

    var isActive: Bool { true }
    var controlCenterIcon: String { "battery.100" }
    var controlCenterLabel: String { battery.map { "\($0.percent)%" } ?? "--" }

    var controlCenterTintColor: String {
        guard let b = battery else { return "#6e6e73" }
        if b.isCharging { return "#0A84FF" }
        switch b.percent {
        case ...20: return "#FF453A"
        case ...40: return "#FF9F0A"
        default:    return "#30D158"
        }
    }

    var statusText: String { hasBattery ? "" : String(localized: "This Mac has no battery") }

    func menuItems() -> [[String: Any]] {
        guard let b = battery else { return [] }
        var items: [[String: Any]] = []
        if showGraph, powerHistory.count > 1, let lo = powerHistory.min(), let hi = powerHistory.max() {
            items.append([
                "graph": powerHistory,
                "caption": String(format: String(localized: "Power, last %.0f min  ·  %.0f to %.0f W"), max(Double(powerHistory.count) * Self.interval / 60, 1), lo, hi),
                "color": controlCenterTintColor
            ])
        }
        func row(_ label: String, _ value: String) { items.append(["info": label, "value": value]) }
        row(String(localized: "Health"), b.healthPercent.map { String(format: "%.0f %%", $0) } ?? "n/a")
        row(String(localized: "Cycles"), b.cycles.map { c in b.designCycles.map { String(localized: "\(c) of \($0)") } ?? "\(c)" } ?? "n/a")
        row(b.isCharging ? String(localized: "Charging") : String(localized: "Using"), b.watts.map { String(format: "%.1f W", abs($0)) } ?? "n/a")
        if b.isFull {
            row(String(localized: "Status"), String(localized: "Fully charged"))
        } else if b.isCharging {
            row(String(localized: "Until full"), b.minutes.map(Self.duration) ?? "calculating…")
        } else if b.isPluggedIn {
            row(String(localized: "Status"), String(localized: "Plugged in, not charging"))
        } else {
            row(String(localized: "Time left"), b.minutes.map(Self.duration) ?? "calculating…")
        }
        row(String(localized: "Temperature"), b.temperature.map { String(format: "%.1f °C", $0) } ?? "n/a")
        if let w = b.adapterWatts, b.isPluggedIn { row(String(localized: "Charger"), "\(w) W") }
        items.append(["id": "graph", "title": String(localized: "Power graph"), "checked": showGraph])
        return items
    }

    func settingsItems() -> [[String: Any]] {
        [["stepper": String(localized: "Tell me when it is charged to (0 is never)"), "id": "alert", "value": alert, "min": 0, "max": 100, "step": 5, "unit": "%"]]
    }

    func performMenuAction(_ id: String) {
        if id.hasPrefix("alert="), let level = Int(id.dropFirst(6)) { UserDefaults.standard.set(level, forKey: Self.alertKey) }
        if id == "graph" { UserDefaults.standard.set(!showGraph, forKey: Self.graphKey) }
    }

    func pluginWillUnload() { timer?.invalidate(); timer = nil }

    private static func duration(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    // MARK: IOKit

    /// The battery's registry entry, readable without admin rights
    static func read() -> Battery? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == kIOReturnSuccess,
              let d = props?.takeRetainedValue() as? [String: Any],
              (d["BatteryInstalled"] as? Bool) ?? true else { return nil }

        func int(_ key: String) -> Int? { (d[key] as? NSNumber)?.intValue }
        /// Signed values (like the current) are stored as unsigned 64-bit numbers
        func signed(_ key: String) -> Int64? { (d[key] as? NSNumber).map { Int64(bitPattern: $0.uint64Value) } }

        let current = int("CurrentCapacity") ?? 0
        let maxCapacity = int("MaxCapacity") ?? 100
        let percent = maxCapacity > 0 ? Int((Double(current) / Double(maxCapacity) * 100).rounded()) : current

        let design = int("DesignCapacity")
        let nominal = int("NominalChargeCapacity") ?? int("AppleRawMaxCapacity")
        let health = (design != nil && nominal != nil && design! > 0) ? Double(nominal!) / Double(design!) * 100 : nil

        var watts: Double?
        if let mv = int("Voltage"), let ma = signed("InstantAmperage") ?? signed("Amperage") {
            watts = Double(mv) / 1000 * Double(ma) / 1000
        }
        let charging = (d["IsCharging"] as? Bool) ?? false
        let minutesKey = charging ? "AvgTimeToFull" : "AvgTimeToEmpty"
        let minutes = int(minutesKey).flatMap { $0 > 0 && $0 < 65535 ? $0 : nil }
        let temperature = int("Temperature").map { Double($0) / 100 }
        let adapter = (d["AdapterDetails"] as? [String: Any]).flatMap { ($0["Watts"] as? NSNumber)?.intValue }

        return Battery(
            percent: min(max(percent, 0), 100),
            isCharging: charging,
            isPluggedIn: (d["ExternalConnected"] as? Bool) ?? false,
            isFull: (d["FullyCharged"] as? Bool) ?? false,
            healthPercent: health,
            cycles: int("CycleCount"),
            designCycles: int("DesignCycleCount9C"),
            watts: watts,
            minutes: minutes,
            temperature: temperature,
            adapterWatts: adapter)
    }
}
