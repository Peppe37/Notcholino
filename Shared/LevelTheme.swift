// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// How the notch looks: its colors, and what a level is made of. A theme is only data (themes/<id>/theme.json in the repository),
/// so one from the store cannot do anything but change the look.
public struct LevelTheme: Codable, Equatable, Identifiable {
    public enum Surface: String, Codable { case liquid, dots }

    public struct Colors: Codable, Equatable {
        public var accent = "#FFCF3F", onAccent = "#1C1700", ink = "#F4F3EF", secondary = "#B3B1AA"
        public var card = "#171716", raised = "#252523", calm = "#3A3A37"
    }

    public var id: String
    public var name: String
    public var description: String
    public var author: String
    public var version: String
    public var minAppVersion: String?
    public var surface: Surface
    /// How high the ripple is, compared to the usual one. 0 is flat.
    public var wave: Double?
    public var dotSize: Double?
    public var dotGap: Double?
    public var colors: Colors

    /// The one Notcholino comes with
    public static let liquid = LevelTheme(id: "liquid", name: "Liquid", description: "Glasses that fill, with a surface that moves.", author: "Notcholino",
                                          version: "1.0.0", surface: .liquid, colors: Colors())

    /// Whether a file someone wrote has what a theme needs
    public var isSound: Bool {
        let c = colors
        func fits(_ text: String, _ pattern: String) -> Bool { text.range(of: "\\A" + pattern + "\\z", options: .regularExpression) != nil }
        return id != Self.liquid.id && fits(id, "[a-z][a-z0-9]{1,23}") && !name.isEmpty
            && [c.accent, c.onAccent, c.ink, c.secondary, c.card, c.raised, c.calm].allSatisfy { fits($0, "#[0-9A-Fa-f]{6}") }
    }

    var ripple: CGFloat { CGFloat(min(max(wave ?? 1, 0), 2)) }
    var dot: CGFloat { CGFloat(min(max(dotSize ?? 4, 2), 12)) }
    var gap: CGFloat { CGFloat(min(max(dotGap ?? 4, 1), 12)) }

    public static func color(_ hex: String) -> Color {
        guard let v = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) else { return .white }
        return Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// The theme in use. The app and every plugin have their own copy of this code: what they share is the setting.
public final class LevelThemes: ObservableObject {
    public static let shared = LevelThemes()
    public static let key = "theme"
    public static let changed = Notification.Name("notcholinoThemeChanged")

    @Published public private(set) var current = LevelTheme.liquid { didSet { read() } }
    private(set) var accent = Color.white, onAccent = Color.black, ink = Color.white, secondary = Color.gray
    private(set) var card = Color.black, raised = Color.black, calm = Color.gray

    private init() {
        read()
        load()
        NotificationCenter.default.addObserver(forName: Self.changed, object: nil, queue: .main) { [weak self] _ in self?.load() }
    }

    private func load() {
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LevelTheme.self, from: $0) }
        if current != saved ?? .liquid { current = saved ?? .liquid }
    }

    private func read() {
        let c = current.colors
        accent = LevelTheme.color(c.accent); onAccent = LevelTheme.color(c.onAccent); ink = LevelTheme.color(c.ink)
        secondary = LevelTheme.color(c.secondary); card = LevelTheme.color(c.card); raised = LevelTheme.color(c.raised); calm = LevelTheme.color(c.calm)
    }

    /// For the app's Settings
    public static func use(_ theme: LevelTheme) {
        if theme.id == LevelTheme.liquid.id { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(try? JSONEncoder().encode(theme), forKey: key) }
        NotificationCenter.default.post(name: changed, object: nil)
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue: LevelTheme? = nil }
public extension EnvironmentValues {
    /// Draws the glasses in a theme that is not the one in use (its picture in Settings)
    var levelTheme: LevelTheme? {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Rows of round lights, centered in the box
struct DotBoard: Shape {
    let dot: CGFloat
    let gap: CGFloat
    /// How much of its place each light takes
    var part: CGFloat = 1

    func path(in r: CGRect) -> Path {
        var p = Path()
        let pitch = dot + gap
        let columns = Int((r.width - gap) / pitch), rows = Int((r.height - gap) / pitch)
        guard columns > 0, rows > 0 else { return p }
        let x = r.minX + (r.width - CGFloat(columns) * pitch + gap) / 2, y = r.minY + (r.height - CGFloat(rows) * pitch + gap) / 2
        let size = dot * part, inset = (dot - size) / 2
        for row in 0..<rows {
            for column in 0..<columns {
                p.addEllipse(in: CGRect(x: x + CGFloat(column) * pitch + inset, y: y + CGFloat(row) * pitch + inset, width: size, height: size))
            }
        }
        return p
    }
}
