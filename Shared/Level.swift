// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// The look of Notcholino: things that run are liquid in a glass. Compiled into the app and into every plugin (like the plugin API),
/// so a plugin that draws its own page can look at home in the notch. None of it is required.
///
///     Glass(level: left / total) { Text("12 min").font(Level.font(32)).frame(maxWidth: .infinity, maxHeight: .infinity) }
public enum Level {
    private static var theme: LevelThemes { .shared }
    /// The liquid, and what is written on it. All of them come from the theme in use (LevelTheme.swift).
    public static var accent: Color { theme.accent }
    public static var onAccent: Color { theme.onAccent }
    public static var ink: Color { theme.ink }
    public static let onInk = Color(white: 0.067)
    public static var secondary: Color { theme.secondary }
    /// An empty glass, and a button on black
    public static var card: Color { theme.card }
    public static var raised: Color { theme.raised }
    /// Time that passed, when it is nothing to look at
    public static var calm: Color { theme.calm }
    /// What is written on a glass that is full: on lights it stays light
    public static var onLiquid: Color { theme.current.surface == .dots ? ink : onAccent }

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
    @ObservedObject private var themes = LevelThemes.shared
    @Environment(\.levelTheme) private var chosen
    @Environment(\.accessibilityReduceMotion) private var still

    public init(level: Double, edge: Edge = .bottom, moving: Bool = true, wave: CGFloat = 4, length: CGFloat = 70, radius: CGFloat = 16,
                color: Color = Level.accent, onColor: Color = Level.onAccent, empty: Color = Level.card,
                fill: AnyShapeStyle? = nil, animated: Bool = true, @ViewBuilder content: () -> Content) {
        self.level = level; self.edge = edge; self.moving = moving; self.wave = wave; self.length = length; self.radius = radius
        self.color = color; self.onColor = onColor; self.empty = empty; self.fill = fill; self.animated = animated; self.content = content()
    }

    public var body: some View {
        let theme = chosen ?? themes.current
        let box = theme.square > 0 ? AnyShape(StepBox(step: theme.square)) : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        // Only the liquid of the theme goes from one color to another: a song keeps the colors of its cover
        let brim = color == LevelTheme.color(theme.colors.accent) ? theme.colors.top : nil
        let fill = fill ?? brim.map { AnyShapeStyle(LinearGradient(colors: [color, LevelTheme.color($0)], startPoint: edge == .leading ? .leading : .bottom,
                                                                   endPoint: edge == .leading ? .trailing : .top)) }
        let surface = LiquidSurface(level: level, edge: edge, wave: moving ? wave * theme.ripple : 0, length: length, still: still,
                                    dot: theme.surface == .dots ? theme.dot : 0, gap: theme.gap, square: theme.surface == .liquid ? theme.square : 0)
        Group {
            switch theme.surface {
            case .liquid:
                content
                    .foregroundStyle(LevelTheme.color(theme.colors.ink))
                    .background(empty)
                    .overlay {
                        Liquid(surface: surface, animated: animated) {
                            ZStack {
                                Rectangle().fill(fill ?? AnyShapeStyle(color))
                                content.foregroundStyle(onColor)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
            case .dots:
                // What is written stays light, and puts out the lights around it
                content
                    .foregroundStyle(LevelTheme.color(theme.colors.ink))
                    .shadow(color: empty, radius: 1.5).shadow(color: empty, radius: 1.5).shadow(color: empty, radius: 3).shadow(color: empty, radius: 3)
                    .background {
                        ZStack {
                            empty
                            DotBoard(dot: theme.dot, gap: theme.gap, part: 0.5).fill(LevelTheme.color(theme.colors.ink).opacity(0.16))
                            Liquid(surface: surface, animated: animated) {
                                ZStack {
                                    empty
                                    DotBoard(dot: theme.dot, gap: theme.gap).fill(fill ?? AnyShapeStyle(color))
                                }
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
            }
        }
        .clipShape(box)
        .overlay {
            if theme.effects?.contains(.snow) == true {
                SnowCap(radius: radius).fill(Color(red: 0.95, green: 0.975, blue: 1)).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .contentShape(box)
    }
}

/// What the surface of the liquid is doing
private struct LiquidSurface: Equatable {
    var level: Double, edge: Edge, wave: CGFloat, length: CGFloat, still: Bool
    /// With lights instead of liquid, a surface at rest never cuts a row of them in half
    var dot: CGFloat = 0, gap: CGFloat = 0
    /// Made of squares: everything stops on their grid
    var square: CGFloat = 0
    /// One ripple is a whole number of squares, so it can move by one of them at a time
    var step: CGFloat { square > 0 ? max((length / square).rounded(), 4) * square : length }

    func level(in depth: CGFloat) -> Double {
        let level = min(max(self.level, 0), 1), pitch = dot + gap
        if square > 0, level > 0, level < 1 { return min(max((depth * level / square).rounded(), 1) * square / depth, 1) }
        guard dot > 0, wave == 0, level > 0, level < 1 else { return level }
        let rows = ((depth - gap) / pitch).rounded(.down)
        guard rows > 0 else { return level }
        let margin = (depth - rows * pitch + gap) / 2
        let lit = max((rows * level).rounded(), 1)
        return min((margin + lit * pitch - gap / 2) / depth, 1)
    }
}

/// The liquid, cut along its surface. The ripple runs along it for as long as there is one: the system's render server moves it,
/// so the app does nothing for it, not even once a second.
private struct Liquid<Content: View>: NSViewRepresentable {
    let surface: LiquidSurface
    let animated: Bool
    let content: Content

    init(surface: LiquidSurface, animated: Bool, @ViewBuilder content: () -> Content) {
        self.surface = surface; self.animated = animated; self.content = content()
    }
    func makeNSView(context: Context) -> LiquidView<Content> { LiquidView(content, surface: surface) }
    func updateNSView(_ view: LiquidView<Content>, context: Context) { view.show(content, surface: surface, animated: animated) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LiquidView<Content>, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}

private final class LiquidView<Content: View>: NSView {
    private let host: NSHostingView<Content>
    /// Moves up and down with the level; the sheet in it moves along the surface
    private let cut = CALayer()
    private let sheet = CAShapeLayer()
    private var surface: LiquidSurface
    private var drawn: (size: CGSize, wave: CGFloat, square: CGFloat)?

    init(_ content: Content, surface: LiquidSurface) {
        host = NSHostingView(rootView: content)
        self.surface = surface
        super.init(frame: .zero)
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        wantsLayer = true
        cut.addSublayer(sheet)
        cut.anchorPoint = .zero; sheet.anchorPoint = .zero
        layer?.mask = cut
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        host.frame = bounds
        place(.none)
    }

    /// Animations are dropped when the view leaves its window
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        run()
    }

    func show(_ content: Content, surface: LiquidSurface, animated: Bool) {
        host.rootView = content
        guard surface != self.surface else { return }
        let before = self.surface
        self.surface = surface
        let move = !animated || surface.still ? Move.none
            // A song goes on by a few points every second: the surface takes the whole second to get there, so it never stops
            : before.edge == surface.edge && before.wave == surface.wave && abs(before.level - surface.level) <= 0.02 ? .glide : .jump
        place(move)
        if (before.edge, before.step, before.square, before.still) != (surface.edge, surface.step, surface.square, surface.still) { run() }
    }

    private var sideways: Bool { surface.edge == .leading }

    private enum Move { case none, jump, glide }

    private func place(_ move: Move) {
        let animated = move != .none
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let depth = sideways ? size.width : size.height
        let level = surface.level(in: depth)
        // The ripple settles near the bottom and the top, where there is no room for it. Empty is empty and full is full.
        let wave: CGFloat = min(surface.wave, depth * CGFloat(min(level, 1 - level)) * 0.6)
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(move == .glide ? 1.1 : 0.6)
        CATransaction.setAnimationTimingFunction(move == .glide ? CAMediaTimingFunction(name: .linear) : CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1))
        let drawnBefore = drawn != nil
        if drawn == nil || drawn!.square != surface.square || drawn!.size != size || abs(drawn!.wave - wave) > 0.05 {
            let path = path(size: size, wave: wave)
            if animated, let old = sheet.path {
                let change = CABasicAnimation(keyPath: "path")
                change.fromValue = old
                sheet.add(change, forKey: "path")
            }
            sheet.path = path
            drawn = (size, wave, surface.square)
        }
        // AppKit keeps the layers of a flipped view flipped too: y goes down
        let place = sideways ? CGPoint(x: size.width * level, y: 0) : CGPoint(x: 0, y: size.height * (1 - level))
        if place != cut.position {
            let from = cut.presentation()?.position ?? cut.position
            cut.removeAnimation(forKey: "place")
            // Less than a fifth of a point is not seen: a long timer does without
            if animated, drawnBefore, hypot(place.x - from.x, place.y - from.y) > 0.2 {
                let slide = CABasicAnimation(keyPath: "position")
                slide.fromValue = from; slide.toValue = place
                slide.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
                cut.add(slide, forKey: "place")
            }
            CATransaction.setDisableActions(true)
            cut.position = place
        }
        CATransaction.commit()
    }

    /// The surface at 0 with the liquid behind it, one ripple longer than what shows: moved by one ripple, it looks the same
    private func path(size: CGSize, wave: CGFloat) -> CGPath {
        let across = sideways ? size.height : size.width, depth = (sideways ? size.width : size.height) + 20
        let end = across + surface.step
        let p = CGMutablePath()
        func add(_ along: CGFloat, _ out: CGFloat, first: Bool = false) {
            // Sideways the liquid is on the left of its surface, otherwise under it
            let point = sideways ? CGPoint(x: out, y: along) : CGPoint(x: along, y: out)
            if first { p.move(to: point) } else { p.addLine(to: point) }
        }
        add(0, sideways ? -depth : depth, first: true)
        let square = surface.square
        if square > 0 {
            for i in 0..<Int((end / square).rounded(.up)) {
                let along = CGFloat(i) * square
                let out = (max(wave, wave > 0 ? square : 0) * sin((along + square / 2) / surface.step * 2 * .pi) / square).rounded() * square
                add(along, out); add(along + square, out)
            }
            add(end, sideways ? -depth : depth)
            p.closeSubpath()
            return p
        }
        let steps = max(Int(end / 3), 2)
        for i in 0...steps {
            let along = end * CGFloat(i) / CGFloat(steps)
            add(along, wave * sin(along / surface.step * 2 * .pi))
        }
        add(end, sideways ? -depth : depth)
        p.closeSubpath()
        return p
    }

    private func run() {
        sheet.removeAnimation(forKey: "ripple")
        guard window != nil, !surface.still, surface.step > 0 else { return }
        let path = sideways ? "transform.translation.y" : "transform.translation.x"
        let ripple: CAPropertyAnimation
        if surface.square > 0 {
            let jumps = CAKeyframeAnimation(keyPath: path)
            jumps.values = (0..<Int(surface.step / surface.square)).map { -CGFloat($0) * surface.square }
            jumps.calculationMode = .discrete
            ripple = jumps
        } else {
            let slide = CABasicAnimation(keyPath: path)
            slide.fromValue = 0
            slide.toValue = -surface.step
            ripple = slide
        }
        ripple.duration = Double(surface.step) / 26
        ripple.repeatCount = .infinity
        ripple.isRemovedOnCompletion = false
        ripple.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        sheet.add(ripple, forKey: "ripple")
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
