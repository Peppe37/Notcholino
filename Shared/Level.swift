// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// The look of Notcholino: things that run are liquid in a glass. Compiled into the app and into every plugin (like the plugin API),
/// so a plugin that draws its own page can look at home in the notch. None of it is required.
///
///     Glass(level: left / total) { Text("12 min").font(Level.font(32)).frame(maxWidth: .infinity, maxHeight: .infinity) }
public enum Level {
    /// The liquid, and what is written on it
    public static let accent = Color(red: 1, green: 0.812, blue: 0.247)
    public static let onAccent = Color(red: 0.11, green: 0.09, blue: 0)
    public static let ink = Color(red: 0.957, green: 0.953, blue: 0.937)
    public static let onInk = Color(white: 0.067)
    public static let secondary = Color(red: 0.702, green: 0.694, blue: 0.667)
    /// An empty glass, and a button on black
    public static let card = Color(red: 0.09, green: 0.09, blue: 0.086)
    public static let raised = Color(red: 0.145, green: 0.145, blue: 0.137)
    /// Time that passed, when it is nothing to look at
    public static let calm = Color(red: 0.227, green: 0.227, blue: 0.216)

    /// Bricolage Grotesque, with digits as wide as each other. The app brings the typeface; without it this is the system's.
    public static func font(_ size: CGFloat, _ weight: Weight = .medium) -> Font { Font(nsFont(size, weight)) }

    public enum Weight: CGFloat { case regular = 400, medium = 500, semibold = 600 }

    private static var fonts: [String: NSFont] = [:]
    public static func nsFont(_ size: CGFloat, _ weight: Weight = .medium) -> NSFont {
        let key = "\(size)-\(weight.rawValue)"
        if let known = fonts[key] { return known }
        let axes: [NSNumber: NSNumber] = [
            0x7767_6874: NSNumber(value: weight.rawValue),              // wght
            0x6f70_737a: NSNumber(value: min(max(size, 12), 96)),       // opsz
            0x7764_7468: 100                                            // wdth
        ]
        let digits: [[NSFontDescriptor.FeatureKey: Int]] = [[.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]]
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: "Bricolage Grotesque", .variation: axes, .featureSettings: digits
        ])
        let system: NSFont.Weight = weight == .semibold ? .semibold : (weight == .medium ? .medium : .regular)
        let made = NSFont(descriptor: descriptor, size: size)
        guard let made, made.familyName == "Bricolage Grotesque" else { return .monospacedDigitSystemFont(ofSize: size, weight: system) }
        fonts[key] = made
        return made
    }
}

/// Everything under the surface (`.bottom`), or before it (`.leading`). `wave` is the height of the ripple: 0 is still.
public struct LevelShape: Shape {
    public var level: Double
    public var edge: Edge
    public var wave: CGFloat
    public var length: CGFloat

    public init(level: Double, edge: Edge = .bottom, wave: CGFloat = 4, length: CGFloat = 70) {
        self.level = level; self.edge = edge; self.wave = wave; self.length = length
    }

    public var animatableData: AnimatablePair<Double, CGFloat> {
        get { .init(level, wave) }
        set { level = newValue.first; wave = newValue.second }
    }

    public func path(in r: CGRect) -> Path {
        var p = Path()
        let across = edge == .leading ? r.height : r.width
        // Empty is empty and full is full, whatever the ripple
        if level <= 0 { return p }
        if level >= 1 { p.addRect(r); return p }
        let steps = max(Int(across / 5), 2)
        // The ripple settles near the bottom and the top, where there is no room for it
        let depth = edge == .leading ? r.width : r.height
        let wave = min(self.wave, depth * min(level, 1 - level) * 0.6)
        p.move(to: edge == .leading ? .init(x: r.minX, y: r.minY) : .init(x: r.minX, y: r.maxY))
        for i in 0...steps {
            let along = across * CGFloat(i) / CGFloat(steps)
            let ripple = wave * sin(along / length * 2 * .pi)
            p.addLine(to: edge == .leading
                ? .init(x: r.minX + r.width * level + ripple, y: r.minY + along)
                : .init(x: r.minX + along, y: r.maxY - r.height * level + ripple))
        }
        p.addLine(to: edge == .leading ? .init(x: r.minX, y: r.maxY) : .init(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A rounded box holding liquid up to `level` (0 to 1). What is in it is drawn twice, light on the empty part and dark on the liquid,
/// so it reads on both sides of the surface: let it take its color from the glass, and do not set one.
/// `fill` is for a liquid of more than one color. While the level follows a finger, `animated` is false: it has to keep up.
public struct Glass<Content: View>: View {
    private let level: Double
    private let edge: Edge
    private let moving: Bool
    private let wave: CGFloat
    private let length: CGFloat
    private let radius: CGFloat
    private let color: Color
    private let onColor: Color
    private let empty: Color
    private let fill: AnyShapeStyle?
    private let animated: Bool
    private let content: Content
    @Environment(\.accessibilityReduceMotion) private var still

    public init(level: Double, edge: Edge = .bottom, moving: Bool = true, wave: CGFloat = 4, length: CGFloat = 70, radius: CGFloat = 16,
                color: Color = Level.accent, onColor: Color = Level.onAccent, empty: Color = Level.card,
                fill: AnyShapeStyle? = nil, animated: Bool = true, @ViewBuilder content: () -> Content) {
        self.level = level; self.edge = edge; self.moving = moving; self.wave = wave; self.length = length; self.radius = radius
        self.color = color; self.onColor = onColor; self.empty = empty; self.fill = fill; self.animated = animated; self.content = content()
    }

    public var body: some View {
        let box = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(Level.ink)
            .background(empty)
            .overlay {
                ZStack {
                    if let fill { Rectangle().fill(fill) } else { color }
                    content.foregroundStyle(onColor)
                }
                    .mask(LevelShape(level: level, edge: edge, wave: moving ? wave : 0, length: length))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .clipShape(box)
            .contentShape(box)
            // Only a jump is animated: a song or a timer moves by a hair every second, and animating each step costs for nothing
            .animation(still || !animated ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26), value: (level * 20).rounded())
            .animation(still ? nil : .easeOut(duration: 0.26), value: moving)
    }
}

/// The one shape of button in the notch
public struct LevelButtonStyle: ButtonStyle {
    public enum Kind { case plain, ink, accent }
    private let kind: Kind
    private let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still

    public init(_ kind: Kind = .plain, height: CGFloat = 36) { self.kind = kind; self.height = height }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Level.font(height < 32 ? 13 : 14, .semibold))
            .lineLimit(1)
            .foregroundStyle(kind == .plain ? Level.ink : (kind == .ink ? Level.onInk : Level.onAccent))
            .padding(.horizontal, height < 32 ? 12 : 16)
            .frame(height: height)
            .background(kind == .plain ? Level.raised : (kind == .ink ? Level.ink : Level.accent),
                        in: RoundedRectangle(cornerRadius: height / 3, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Hosts a plugin's own page: `func makePageView() -> NSView { LevelHost(rootView: MyPage()) }`.
/// The notch never becomes the active app, so the first click has to count.
public final class LevelHost<Content: View>: NSHostingView<Content> {
    public required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
    }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
