// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// How the notch looks: its colors, and what a level is made of. A theme is only data (themes/<id>/theme.json in the repository),
/// so one from the store cannot do anything but change the look.
public struct LevelTheme: Codable, Equatable, Identifiable {
    public enum Surface: String, Codable { case liquid, dots }

    public struct Colors: Codable, Equatable {
        public var accent = "#FFCF3F", onAccent = "#1C1700", ink = "#F4F3EF", secondary = "#B3B1AA"
        public var card = "#171716", raised = "#252523", calm = "#3A3A37"
        /// The liquid near its brim, when it is not all of one color
        public var top: String?

        /// `part` of the way from these colors to others
        func toward(_ other: Colors, _ part: Double) -> Colors {
            func mix(_ a: String, _ b: String) -> String {
                guard let x = LevelTheme.channels(a), let y = LevelTheme.channels(b) else { return a }
                return "#" + zip(x, y).map { String(format: "%02X", Int(($0 + ($1 - $0) * part).rounded())) }.joined()
            }
            return Colors(accent: mix(accent, other.accent), onAccent: mix(onAccent, other.onAccent), ink: mix(ink, other.ink),
                          secondary: mix(secondary, other.secondary), card: mix(card, other.card), raised: mix(raised, other.raised),
                          calm: mix(calm, other.calm), top: top == nil && other.top == nil ? nil : mix(top ?? accent, other.top ?? other.accent))
        }
    }

    /// Something that moves in the open notch
    public enum Effect: String, Codable, CaseIterable { case snow, leaves, petals, bats, fireflies, stars, lights, fireworks, eggs }

    /// How the theme looks at one time of the day. Between two of them the colors go slowly from one to the other.
    public struct Hour: Codable, Equatable {
        public var at: Double
        public var colors: Colors
        public var effects: [Effect]?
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
    /// The side of the squares the liquid is made of. Without it the liquid is smooth.
    public var pixel: Double?
    public var effects: [Effect]?
    public var colors: Colors
    /// For a theme that follows the day, in order. `colors` and `effects` are then only what an app too old for this shows.
    public var hours: [Hour]?

    /// The one Notcholino comes with
    public static let liquid = LevelTheme(id: "liquid", name: "Liquid", description: "Glasses that fill, with a surface that moves.", author: "Notcholino",
                                          version: "1.0.0", surface: .liquid, colors: Colors())

    /// The theme as it is at an hour of the day (0 to 24)
    public func look(at hour: Double) -> LevelTheme {
        guard let hours, let last = hours.last, let first = hours.first else { return self }
        let next = hours.first { $0.at > hour } ?? first, now = hours.last { $0.at <= hour } ?? last
        // Past the last one, and before the first, the way is around midnight
        let span = (next.at - now.at + 24).truncatingRemainder(dividingBy: 24), gone = (hour - now.at + 24).truncatingRemainder(dividingBy: 24)
        var look = self
        look.colors = now.colors.toward(next.colors, span > 0 ? gone / span : 0)
        look.effects = now.effects
        return look
    }

    public static func hour(of date: Date = Date()) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
    }

    /// Whether a file someone wrote has what a theme needs
    public var isSound: Bool {
        func fits(_ text: String, _ pattern: String) -> Bool { text.range(of: "\\A" + pattern + "\\z", options: .regularExpression) != nil }
        return id != Self.liquid.id && fits(id, "[a-z][a-z0-9]{1,23}") && !name.isEmpty
            && ([colors] + (hours ?? []).map(\.colors)).allSatisfy { c in
                ([c.accent, c.onAccent, c.ink, c.secondary, c.card, c.raised, c.calm] + (c.top.map { [$0] } ?? [])).allSatisfy { fits($0, "#[0-9A-Fa-f]{6}") }
            }
            && (hours.map { h in !h.isEmpty && h.allSatisfy { (0..<24).contains($0.at) } && zip(h, h.dropFirst()).allSatisfy { $0.at < $1.at } } ?? true)
    }

    var ripple: CGFloat { CGFloat(min(max(wave ?? 1, 0), 2)) }
    var dot: CGFloat { CGFloat(min(max(dotSize ?? 4, 2), 12)) }
    var gap: CGFloat { CGFloat(min(max(dotGap ?? 4, 1), 12)) }

    var square: CGFloat { pixel.map { CGFloat(min(max($0.rounded(), 2), 8)) } ?? 0 }

    fileprivate static func channels(_ hex: String) -> [Double]? {
        guard hex.count == 7, let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return [16, 8, 0].map { Double(v >> UInt32($0) & 255) }
    }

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

    /// The app calls it now and then, for the themes that follow the day
    public static func follow() {
        guard shared.current.hours != nil, shared.current.look(at: LevelTheme.hour()) != shared.current else { return }
        use(shared.current)
    }

    /// For the app's Settings. A theme that follows the day is saved as it is now, so plugins of any age show the same colors.
    public static func use(_ chosen: LevelTheme) {
        let theme = chosen.look(at: LevelTheme.hour())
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

/// A box with corners in steps, for liquid made of squares
struct StepBox: Shape {
    let step: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        // How far in each row of the corner starts
        let corner: [CGFloat] = r.height >= step * 8 ? [3, 1, 1] : [1]
        for (row, cut) in corner.enumerated() {
            let y = CGFloat(row) * step, width = r.width - cut * step * 2
            p.addRect(CGRect(x: r.minX + cut * step, y: r.minY + y, width: width, height: step))
            p.addRect(CGRect(x: r.minX + cut * step, y: r.maxY - y - step, width: width, height: step))
        }
        let rows = CGFloat(corner.count) * step
        p.addRect(CGRect(x: r.minX, y: r.minY + rows, width: r.width, height: r.height - rows * 2))
        return p
    }
}

/// Snow that settled along the top of a glass
struct SnowCap: Shape {
    let radius: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        guard r.height >= 56, r.width >= 60 else { return p }
        let start = r.minX + radius * 0.35, end = r.maxX - radius * 0.35, steps = max(Int((end - start) / 3), 2)
        p.move(to: CGPoint(x: start, y: r.minY + 2))
        p.addQuadCurve(to: CGPoint(x: start + radius * 0.6, y: r.minY - 1.5), control: CGPoint(x: start + radius * 0.15, y: r.minY - 1))
        p.addLine(to: CGPoint(x: end - radius * 0.6, y: r.minY - 1.5))
        p.addQuadCurve(to: CGPoint(x: end, y: r.minY + 2), control: CGPoint(x: end - radius * 0.15, y: r.minY - 1))
        // Two ripples of different lengths never line up, so it does not look like a pattern
        for i in 0...steps {
            let part = CGFloat(i) / CGFloat(steps), x = end - (end - start) * part
            let ends = min(1, min(part, 1 - part) * (end - start) / 14)
            p.addLine(to: CGPoint(x: x, y: r.minY + 2 + ends * (2 + 1.3 * sin(x / 7.3) + 1.1 * sin(x / 17 + r.width))))
        }
        p.closeSubpath()
        return p
    }
}
