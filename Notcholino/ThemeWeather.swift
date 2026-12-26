// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// What moves in the open notch with some themes: snow, leaves, a few bats. It is drawn over the page, small and see-through, and lets
/// every click pass. The system's render server moves it, and it is there only while the notch is open.
struct ThemeWeather: View {
    let effects: [LevelTheme.Effect]
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if !effects.isEmpty {
            Weather(effects: effects, still: still).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct Weather: NSViewRepresentable {
    let effects: [LevelTheme.Effect]
    let still: Bool
    func makeNSView(context: Context) -> WeatherView { WeatherView() }
    func updateNSView(_ view: WeatherView, context: Context) { view.show(effects, still: still) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WeatherView, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions(by: .zero) }
}

private final class WeatherView: NSView {
    private var effects: [LevelTheme.Effect] = []
    private var still = false
    private var drawn = CGSize.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ effects: [LevelTheme.Effect], still: Bool) {
        guard (effects, still) != (self.effects, self.still) else { return }
        self.effects = effects; self.still = still
        draw()
    }
    override func layout() {
        super.layout()
        if bounds.size != drawn { draw() }
    }
    /// Animations are dropped when the view leaves its window
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        draw()
    }

    private func draw() {
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        drawn = bounds.size
        for effect in effects {
            switch effect {
            case .snow:      fall(64, [Self.flake, Self.dot], sizes: 3.5...8, speed: 24, turn: 0.8, seed: 3)
            case .petals:    fall(24, [Self.petal], sizes: 6...9, speed: 20, turn: 2.2, seed: 5)
            case .leaves:    fall(18, Self.leaves, sizes: 9...13, speed: 24, turn: 2.4, seed: 11)
            case .bats:      bats()
            case .fireflies: scatter(20, color: Self.color(0xFFE27A), sizes: 2.5...4.5, glow: true)
            case .stars:     scatter(70, color: .white, sizes: 1...2.6, glow: false)
            case .lights:    lights()
            }
        }
    }

    private static func color(_ v: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    // MARK: What falls

    /// Each one falls on its own, over and over, and is already somewhere on its way when the page opens
    private func fall(_ count: Int, _ kinds: [CGImage], sizes: ClosedRange<CGFloat>, speed: CGFloat, turn: CGFloat, seed: UInt64) {
        guard !still else { return }
        var dice = Dice(state: seed)
        for i in 0..<max(Int(CGFloat(count) * bounds.width * bounds.height / (760 * 270)), 5) {
            let kind = kinds[i % kinds.count], one = CALayer(), side = dice.roll(sizes)
            // A plain dot is smaller than a flake with its arms
            let height = kinds.count == 2 && i % 2 == 1 ? side * 0.5 : side
            one.contents = kind
            one.bounds = CGRect(x: 0, y: 0, width: height * CGFloat(kind.width) / CGFloat(kind.height), height: height)
            one.opacity = Float(dice.roll(0.5...0.85))
            one.position = CGPoint(x: dice.roll(0...bounds.width), y: -16)
            layer?.addSublayer(one)
            let drop = CABasicAnimation(keyPath: "position.y")
            drop.fromValue = -16; drop.toValue = bounds.height + 16
            let seconds = Double((bounds.height + 32) / (speed * dice.roll(0.7...1.3)))
            forever(drop, on: one, "drop", seconds, late: seconds * Double(dice.roll(0...1)), back: false)
            let sway = CABasicAnimation(keyPath: "position.x")
            sway.byValue = dice.roll(-26...26)
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            forever(sway, on: one, "sway", Double(dice.roll(2.2...4.5)), late: Double(dice.roll(0...4)))
            let spin = CABasicAnimation(keyPath: "transform.rotation.z"), start = dice.roll(0...6)
            spin.fromValue = start; spin.toValue = start + turn * dice.roll(0.5...1.5) * (i % 2 == 0 ? 1 : -1)
            spin.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            forever(spin, on: one, "spin", Double(dice.roll(2.5...5)), late: Double(dice.roll(0...4)))
        }
    }

    // MARK: What stays, or wanders

    /// The same places every time, so the sky does not change at each opening
    private struct Dice {
        var state: UInt64
        mutating func roll(_ range: ClosedRange<CGFloat>) -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return range.lowerBound + CGFloat(state >> 33) / CGFloat(UInt64(1) << 31) * (range.upperBound - range.lowerBound)
        }
    }

    private func scatter(_ count: Int, color: NSColor, sizes: ClosedRange<CGFloat>, glow: Bool) {
        var dice = Dice(state: 7)
        for _ in 0..<max(Int(CGFloat(count) * bounds.width / 720), 6) {
            let light = CALayer(), side = dice.roll(sizes)
            light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            light.cornerRadius = side / 2
            light.position = CGPoint(x: dice.roll(8...max(bounds.width - 8, 9)), y: dice.roll(6...max(bounds.height - 6, 7)))
            light.backgroundColor = color.cgColor
            if glow { light.shadowColor = color.cgColor; light.shadowOpacity = 0.9; light.shadowRadius = 4; light.shadowOffset = .zero }
            light.opacity = Float(dice.roll(0.5...0.95))
            layer?.addSublayer(light)
            guard !still else { continue }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = light.opacity; pulse.toValue = glow ? 0 : light.opacity * 0.3
            forever(pulse, on: light, "pulse", Double(dice.roll(1.4...3.8)), late: Double(dice.roll(0...4)))
            guard glow else { continue }
            let walk = CABasicAnimation(keyPath: "position")
            walk.toValue = CGPoint(x: light.position.x + dice.roll(-46...46), y: light.position.y + dice.roll(-26...26))
            walk.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            forever(walk, on: light, "walk", Double(dice.roll(5...9)), late: Double(dice.roll(0...5)))
        }
    }

    private func forever(_ change: CABasicAnimation, on layer: CALayer, _ key: String, _ seconds: Double, late: Double = 0, back: Bool = true) {
        change.duration = seconds
        change.autoreverses = back
        change.repeatCount = .infinity
        change.timeOffset = late
        change.isRemovedOnCompletion = false
        change.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 60, preferred: 30)
        layer.add(change, forKey: key)
    }

    /// Now and then one crosses the page
    private func bats() {
        guard !still else { return }
        var dice = Dice(state: 31)
        for i in 0..<4 {
            let bat = CALayer(), side = dice.roll(17...27), y = dice.roll(20...max(bounds.height * 0.7, 21)), back = i % 2 == 1
            bat.contents = Self.bat
            bat.bounds = CGRect(x: 0, y: 0, width: side, height: side / 2)
            bat.position = CGPoint(x: -40, y: y)
            bat.opacity = 0.85
            layer?.addSublayer(bat)
            let way = CGMutablePath(), w = bounds.width + 60
            way.move(to: CGPoint(x: back ? w : -30, y: y))
            for step in 1...4 {
                let x = -30 + (w + 30) * CGFloat(step) / 4, lift = dice.roll(-24...24)
                let from = way.currentPoint.x, to = back ? w - 30 - x : x
                way.addCurve(to: CGPoint(x: to, y: y + lift), control1: CGPoint(x: from + (to - from) / 3, y: way.currentPoint.y),
                             control2: CGPoint(x: from + (to - from) * 2 / 3, y: y + lift))
            }
            let flight = CAKeyframeAnimation(keyPath: "position"), seconds = Double(dice.roll(6...9))
            flight.path = way
            flight.calculationMode = .paced
            flight.duration = seconds
            let trip = CAAnimationGroup()
            trip.animations = [flight]
            trip.duration = seconds + Double(dice.roll(5...12))
            trip.repeatCount = .infinity
            trip.beginTime = CACurrentMediaTime() + Double(i) * 2.2 - 1.5
            trip.isRemovedOnCompletion = false
            bat.add(trip, forKey: "trip")
            let flap = CABasicAnimation(keyPath: "transform.scale.x")
            flap.fromValue = 1; flap.toValue = 0.5
            forever(flap, on: bat, "flap", 0.13)
        }
    }

    /// A string of bulbs along the bottom of the page, under the glasses
    private func lights() {
        let wire = CAShapeLayer(), path = CGMutablePath(), colors = [0xFF5A4D, 0xFFD166, 0x5FD38D, 0x6FB7FF].map(Self.color)
        let swags = max(Int((bounds.width / 120).rounded()), 2), inset: CGFloat = 24, wide = (bounds.width - inset * 2) / CGFloat(swags)
        let y = bounds.height - 15, sag: CGFloat = 7
        path.move(to: CGPoint(x: inset, y: y))
        for i in 0..<swags {
            let x = inset + CGFloat(i) * wide
            path.addQuadCurve(to: CGPoint(x: x + wide, y: y), control: CGPoint(x: x + wide / 2, y: y + sag * 2))
        }
        wire.path = path
        wire.fillColor = nil
        wire.strokeColor = Self.color(0x4F6B59).cgColor
        layer?.addSublayer(wire)
        for i in 0..<swags * 4 {
            let part = (CGFloat(i % 4) + 0.5) / 4, bulb = CALayer(), color = colors[i % colors.count]
            bulb.bounds = CGRect(x: 0, y: 0, width: 4, height: 5.5)
            bulb.cornerRadius = 2
            bulb.position = CGPoint(x: inset + (CGFloat(i / 4) + part) * wide, y: y + sag * 4 * part * (1 - part) + 3)
            bulb.backgroundColor = color.cgColor
            bulb.shadowColor = color.cgColor; bulb.shadowOpacity = 1; bulb.shadowRadius = 3.5; bulb.shadowOffset = .zero
            layer?.addSublayer(bulb)
            guard !still else { continue }
            let blink = CABasicAnimation(keyPath: "opacity")
            blink.fromValue = 1; blink.toValue = 0.3
            // Every other color is lit while the rest are low
            forever(blink, on: bulb, "blink", 1.5, late: i % 2 == 0 ? 0 : 1.5)
        }
    }

    // MARK: Little drawings

    private static func drawing(_ size: CGSize, color: NSColor = .white, _ draw: (CGContext) -> Void) -> CGImage {
        let c = CGContext(data: nil, width: Int(size.width * 4), height: Int(size.height * 4), bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: 4, y: 4)
        c.setFillColor(color.cgColor); c.setStrokeColor(color.cgColor)
        draw(c)
        return c.makeImage()!
    }

    private static let dot = drawing(CGSize(width: 12, height: 12)) { $0.fillEllipse(in: CGRect(x: 1, y: 1, width: 10, height: 10)) }
    private static let flake = drawing(CGSize(width: 24, height: 24)) { c in
        c.translateBy(x: 12, y: 12)
        c.setLineWidth(1.8); c.setLineCap(.round)
        for _ in 0..<6 {
            c.move(to: .zero); c.addLine(to: CGPoint(x: 0, y: 10.5))
            c.move(to: CGPoint(x: -3, y: 9)); c.addLine(to: CGPoint(x: 0, y: 6)); c.addLine(to: CGPoint(x: 3, y: 9))
            c.strokePath()
            c.rotate(by: .pi / 3)
        }
    }
    private static let petal = drawing(CGSize(width: 14, height: 16), color: color(0xFFC4D8)) { c in
        c.move(to: CGPoint(x: 7, y: 1))
        c.addCurve(to: CGPoint(x: 5, y: 15), control1: CGPoint(x: -1, y: 5), control2: CGPoint(x: 0, y: 13))
        c.addLine(to: CGPoint(x: 7, y: 12.8)); c.addLine(to: CGPoint(x: 9, y: 15))
        c.addCurve(to: CGPoint(x: 7, y: 1), control1: CGPoint(x: 14, y: 13), control2: CGPoint(x: 15, y: 5))
        c.fillPath()
    }
    private static let leaves = [0xE8902F, 0xC2512B, 0xE5B53F].map { tint in drawing(CGSize(width: 14, height: 20), color: color(tint)) { c in
        c.move(to: CGPoint(x: 7, y: 19))
        c.addCurve(to: CGPoint(x: 7, y: 4), control1: CGPoint(x: -2, y: 14), control2: CGPoint(x: 0, y: 6))
        c.addCurve(to: CGPoint(x: 7, y: 19), control1: CGPoint(x: 14, y: 6), control2: CGPoint(x: 16, y: 14))
        c.fillPath()
        c.setLineWidth(1.2); c.setLineCap(.round)
        c.move(to: CGPoint(x: 7, y: 5)); c.addLine(to: CGPoint(x: 6, y: 1)); c.strokePath()
        c.setBlendMode(.clear); c.setLineWidth(0.9)
        c.move(to: CGPoint(x: 7, y: 6)); c.addLine(to: CGPoint(x: 7, y: 15)); c.strokePath()
    } }
    private static let bat = drawing(CGSize(width: 32, height: 16), color: color(0xA98BDB)) { c in
        // The page is drawn from the top down, the picture from the bottom up: the layer turns it over
        c.move(to: CGPoint(x: 16, y: 3))
        for side in [1.0, -1.0] as [CGFloat] {
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 16 + x * side, y: y) }
            c.move(to: p(0, 3))
            c.addQuadCurve(to: p(5, 7), control: p(3, 4))
            c.addQuadCurve(to: p(10, 6), control: p(7.5, 8.5))
            c.addQuadCurve(to: p(15.5, 4), control: p(12.5, 7))
            c.addQuadCurve(to: p(6, 13), control: p(14, 13.5))
            c.addQuadCurve(to: p(2.6, 11), control: p(4, 12))
            c.addLine(to: p(2.2, 14.5)); c.addLine(to: p(0.8, 12.4)); c.addLine(to: p(0, 12.4))
            c.closePath()
        }
        c.fillPath()
    }
}
