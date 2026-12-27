// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// One thing connected to the Mac, with every charge it tells: one for most, three for a pair of earbuds and their case.
struct Device: Equatable {
    enum Kind: Int { case other, earbuds, headphones, mouse, trackpad, keyboard, controller, dial }
    struct Part: Equatable { let label: String; let percent: Int }

    var name: String
    var kind = Kind.other
    var parts: [Part] = []

    var lowest: Int? { parts.map(\.percent).min() }

    var icon: String {
        switch kind {
        case .earbuds: return "airpodspro"
        case .headphones: return "headphones"
        case .mouse: return "computermouse"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .keyboard: return "keyboard"
        case .controller: return "gamecontroller"
        case .dial: return "dial.medium"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }

    /// What the name says, when nothing else does
    static func kind(of name: String) -> Kind {
        let n = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        if has("airpods max", "headphone", "headset") { return .headphones }
        if has("airpods", "buds", "earphone") { return .earbuds }
        if has("trackpad", "touchpad") { return .trackpad }
        if has("keyboard", "keys", "tastiera") { return .keyboard }
        if has("mouse", "mx master", "mx anywhere", "trackball", "ergo m") { return .mouse }
        if has("controller", "gamepad", "dualsense", "joy-con") { return .controller }
        if has("dial", "knob") { return .dial }
        return .other
    }
}

/// macOS keeps the charge of what is connected in several places, and each device shows up in some of them. These read the answers;
/// asking the questions is in DevicesReader. Pure text and dictionaries, so it can be tested.
enum DevicesList {
    /// The Bluetooth report of `system_profiler`
    static func report(_ data: Data, caseName: String) -> [Device] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let all = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        let connected = all.flatMap { $0["device_connected"] as? [[String: [String: Any]]] ?? [] }
        return connected.flatMap { $0 }.map { name, info in
            var d = Device(name: name, kind: kind(minor: info["device_minorType"] as? String, name: name))
            for (key, label) in [("Left", "L"), ("Right", "R"), ("Case", caseName), ("Main", ""), ("", "")] {
                if let text = info["device_batteryLevel" + key] as? String, let value = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) {
                    d.parts.append(.init(label: label, percent: value))
                }
            }
            return d
        }
    }

    private static func kind(minor: String?, name: String) -> Device.Kind {
        let named = Device.kind(of: name)
        if named != .other { return named }
        switch minor?.lowercased() {
        case "mouse": return .mouse
        case "keyboard": return .keyboard
        case "trackpad": return .trackpad
        case "headphones", "headset": return .headphones
        case "gamepad", "joystick": return .controller
        default: return .other
        }
    }

    /// `pmset -g accps`, the accessories macOS shows a battery for:
    /// ` -MX Master 3S (id=1234)	85%; discharging present: true`
    static func accessories(_ text: String) -> [Device] {
        text.split(separator: "\n").compactMap { line in
            guard let m = line.firstMatch(of: #/^\s*-(.+?)\s+\(id=-?\d+\)\s+(\d+)%/#), !m.1.hasPrefix("InternalBattery"), let percent = Int(m.2) else { return nil }
            return Device(name: String(m.1), kind: Device.kind(of: String(m.1)), parts: [.init(label: "", percent: percent)])
        }
    }

    /// Mice, keyboards and dials, as the driver of macOS knows them. `properties` are those of one IOHIDDevice.
    static func input(_ p: [String: Any]) -> Device? {
        guard let name = (p["Product"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty, p["Built-In"] as? Bool != true,
              let transport = p["Transport"] as? String, transport.hasPrefix("Bluetooth") || transport == "USB" else { return nil }
        // Things one uses with a hand: screens, sound cards and power supplies talk the same language about themselves
        let page = p["PrimaryUsagePage"] as? Int, usage = p["PrimaryUsage"] as? Int
        guard page == 1 || page == 12 else { return nil }
        var d = Device(name: name, kind: Device.kind(of: name))
        if d.kind == .other, page == 1 {
            switch usage { case 1, 2: d.kind = .mouse; case 4, 5: d.kind = .controller; case 6, 7: d.kind = .keyboard; case 0x0E, 0x37: d.kind = .dial; default: break }
        }
        if let percent = p["BatteryPercent"] as? Int, (0...100).contains(percent) { d.parts = [.init(label: "", percent: percent)] }
        return d
    }

    /// The same thing under the same name is one: what tells a charge wins over what does not, and more parts over one.
    /// The lowest comes first, those that keep it to themselves last.
    static func merge(_ lists: [Device]...) -> [Device] {
        var found: [Device] = []
        for d in lists.joined() {
            guard let i = found.firstIndex(where: { same($0.name, d.name) }) else { found.append(d); continue }
            if d.parts.count > found[i].parts.count { found[i].parts = d.parts }
            if found[i].kind == .other { found[i].kind = d.kind }
        }
        return found.sorted { ($0.lowest ?? 101, $0.name) < ($1.lowest ?? 101, $1.name) }
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespaces).lowercased() }
        return plain(a) == plain(b)
    }
}
