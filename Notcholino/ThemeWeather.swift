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
            case .fireworks: fireworks()
            case .eggs:      eggs()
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

    /// One after the other, in the upper part of the page: a spark goes up, opens, and falls a little as it goes out
    private func fireworks() {
        guard !still else { return }
        var dice = Dice(state: 19)
        let colors = [0xFFD98A, 0xFF8FA3, 0x9CC4FF, 0xFFF4D6, 0x9FE8C8].map(Self.color), count = 5, round = 9.0
        for i in 0..<count {
            // Spread from side to side, not in order
            let x = bounds.width * (CGFloat((i * 3) % count) + dice.roll(0.25...0.75)) / CGFloat(count), y = bounds.height * dice.roll(0.16...0.5)
            let color = colors[i], reach = dice.roll(26...44), start = CACurrentMediaTime() + Double(i) * round / Double(count) - (i == 0 ? 0.5 : 0)
            let up = CALayer()
            up.bounds = CGRect(x: 0, y: 0, width: 1.6, height: 9)
            up.cornerRadius = 0.8
            up.backgroundColor = color.cgColor
            up.position = CGPoint(x: x, y: bounds.height + 10)
            up.opacity = 0
            layer?.addSublayer(up)
            let rise = CABasicAnimation(keyPath: "position.y")
            rise.fromValue = bounds.height + 6; rise.toValue = y
            rise.timingFunction = CAMediaTimingFunction(name: .easeOut)
            let trail = CAKeyframeAnimation(keyPath: "opacity")
            trail.values = [0, 0.7, 0.5, 0]; trail.keyTimes = [0, 0.15, 0.8, 1]
            once([rise, trail], on: up, from: 0, lasting: 0.8, every: round, start: start)
            for k in 0..<22 {
                let outer = k % 2 == 0, angle = CGFloat(k) / 22 * 2 * .pi, far = reach * (outer ? 1 : 0.58) * dice.roll(0.9...1.1)
                let spark = CALayer(), long: CGFloat = outer ? 7 : 4
                spark.bounds = CGRect(x: 0, y: 0, width: long, height: 1.8)
                spark.cornerRadius = 0.9
                spark.backgroundColor = (k % 4 == 0 ? NSColor.white : color).cgColor
                spark.position = CGPoint(x: x, y: y)
                spark.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
                spark.opacity = 0
                layer?.addSublayer(spark)
                let end = CGPoint(x: x + cos(angle) * far, y: y + sin(angle) * far), way = CGMutablePath()
                way.move(to: CGPoint(x: x + cos(angle) * 3, y: y + sin(angle) * 3))
                way.addQuadCurve(to: CGPoint(x: end.x, y: end.y + 12), control: end)
                let burst = CAKeyframeAnimation(keyPath: "position")
                burst.path = way
                burst.timingFunction = CAMediaTimingFunction(controlPoints: 0.1, 0.75, 0.4, 1)
                let out = CAKeyframeAnimation(keyPath: "opacity")
                out.values = [0, 0.9, 0.75, 0]; out.keyTimes = [0, 0.04, 0.5, 1]
                let shrink = CABasicAnimation(keyPath: "bounds.size.width")
                shrink.fromValue = long; shrink.toValue = 1.8
                once([burst, out, shrink], on: spark, from: 0.75, lasting: 1.7, every: round, start: start)
            }
        }
    }

    /// Changes that happen together at one point of a longer round, over and over
    private func once(_ changes: [CAAnimation], on layer: CALayer, from: Double, lasting: Double, every: Double, start: CFTimeInterval) {
        for c in changes { c.beginTime = from; c.duration = lasting }
        let group = CAAnimationGroup()
        group.animations = changes
        group.duration = every
        group.repeatCount = .infinity
        group.beginTime = start
        group.isRemovedOnCompletion = false
        group.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 60, preferred: 30)
        layer.add(group, forKey: "round")
    }

    /// Painted eggs in the grass along the bottom of the page, and now and then a rabbit
    private func eggs() {
        var dice = Dice(state: 23)
        let ground = bounds.height - 3, nests = max(Int((bounds.width / 105).rounded()), 3), wide = (bounds.width - 48) / CGFloat(nests)
        func blades(from x: CGFloat, count: Int) {
            let grass = CAShapeLayer(), path = CGMutablePath()
            for i in 0..<count {
                let foot = x + CGFloat(i) * 3.4, tall = dice.roll(5...10), lean = dice.roll(-3...3)
                path.move(to: CGPoint(x: foot - 1.2, y: ground))
                path.addQuadCurve(to: CGPoint(x: foot + lean, y: ground - tall), control: CGPoint(x: foot - 0.8, y: ground - tall * 0.6))
                path.addQuadCurve(to: CGPoint(x: foot + 1.2, y: ground), control: CGPoint(x: foot + 1, y: ground - tall * 0.5))
            }
            grass.path = path
            grass.fillColor = Self.color(0x5FA36B).cgColor
            layer?.addSublayer(grass)
        }
        var n = 0
        for i in 0..<nests {
            let middle = 24 + wide * (CGFloat(i) + dice.roll(0.3...0.7)), pair = i % 2 == 0
            for x in pair ? [middle - 6, middle + 6] : [middle] {
                let egg = CALayer(), side = dice.roll(12...14)
                egg.contents = Self.eggs[n % Self.eggs.count]
                egg.bounds = CGRect(x: 0, y: 0, width: side * 0.78, height: side)
                egg.anchorPoint = CGPoint(x: 0.5, y: 1)
                egg.position = CGPoint(x: x, y: ground)
                let lean = dice.roll(-0.16...0.16)
                egg.transform = CATransform3DMakeRotation(lean, 0, 0, 1)
                layer?.addSublayer(egg)
                n += 1
                guard !still else { continue }
                // It rocks for a moment, as if something was inside
                let rock = CAKeyframeAnimation(keyPath: "transform.rotation.z")
                rock.values = [lean, lean + 0.22, lean - 0.2, lean + 0.12, lean - 0.06, lean]
                once([rock], on: egg, from: Double(dice.roll(0.5...7)), lasting: 0.9, every: 9, start: CACurrentMediaTime())
            }
            blades(from: middle - 14, count: 9)
        }
        guard !still else { return }
        let rabbit = CALayer()
        rabbit.contents = Self.rabbit
        rabbit.bounds = CGRect(x: 0, y: 0, width: 22, height: 19)
        rabbit.anchorPoint = CGPoint(x: 0.5, y: 1)
        rabbit.position = CGPoint(x: -30, y: ground)
        layer?.insertSublayer(rabbit, at: 0)
        let hops = max(Int(bounds.width / 38), 6), hop = (bounds.width + 60) / CGFloat(hops), way = CGMutablePath()
        way.move(to: CGPoint(x: -30, y: ground))
        for i in 0..<hops {
            let x = -30 + CGFloat(i) * hop
            way.addQuadCurve(to: CGPoint(x: x + hop, y: ground), control: CGPoint(x: x + hop / 2, y: ground - 20))
        }
        let run = CAKeyframeAnimation(keyPath: "position")
        run.path = way
        run.calculationMode = .paced
        once([run], on: rabbit, from: 1.2, lasting: Double(hops) * 0.42, every: Double(hops) * 0.42 + 14, start: CACurrentMediaTime())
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
    /// Stripes, dots and zigzags on an egg
    private static let eggs: [CGImage] = [(0xFFB3C7, 0xFFFFFF, 0), (0xFFE08A, 0xE8804F, 1), (0x9CCBFF, 0xFFF6C9, 2), (0xC9B3F5, 0xFFFFFF, 1), (0xF7F1E3, 0xEE7F96, 0)].map { shell, paint, kind in
        drawing(CGSize(width: 22, height: 28), color: color(shell)) { c in
            let egg = CGMutablePath()
            egg.move(to: CGPoint(x: 11, y: 27))
            egg.addCurve(to: CGPoint(x: 11, y: 1), control1: CGPoint(x: 23, y: 25), control2: CGPoint(x: 25, y: 1))
            egg.addCurve(to: CGPoint(x: 11, y: 27), control1: CGPoint(x: -3, y: 1), control2: CGPoint(x: -1, y: 25))
            c.addPath(egg); c.clip(); c.fill(CGRect(x: 0, y: 0, width: 22, height: 28))
            c.setFillColor(color(paint).cgColor); c.setStrokeColor(color(paint).cgColor); c.setLineWidth(2.6); c.setLineJoin(.round)
            switch kind {
            case 0: for y in [8.0, 15, 21] { c.fill(CGRect(x: 0, y: y - 1.4, width: 22, height: 2.8)) }
            case 1: for (x, y) in [(6.0, 8.0), (15, 7), (11, 14), (4, 16), (18, 15), (9, 21), (14.5, 20.5)] { c.fillEllipse(in: CGRect(x: x - 1.9, y: y - 1.9, width: 3.8, height: 3.8)) }
            default:
                for y in [8.0, 16] {
                    c.move(to: CGPoint(x: -1, y: y))
                    for i in 0..<6 { c.addLine(to: CGPoint(x: Double(i) * 4.4 + 1.2, y: i % 2 == 0 ? y + 4 : y)) }
                    c.strokePath()
                }
            }
        }
    }
    /// Facing right, ears back
    private static let rabbit = drawing(CGSize(width: 34, height: 29), color: color(0xF4EDE4)) { c in
        c.fillEllipse(in: CGRect(x: 5, y: 3, width: 19, height: 14))
        c.fillEllipse(in: CGRect(x: 1.5, y: 7, width: 7, height: 7))
        c.fillEllipse(in: CGRect(x: 19, y: 10, width: 12.5, height: 11))
        c.fillEllipse(in: CGRect(x: 6, y: 1, width: 13, height: 5))
        c.fillEllipse(in: CGRect(x: 20, y: 1, width: 7, height: 5))
        for (x, tilt) in [(22.0, 0.5), (25, 0.22)] {
            c.saveGState(); c.translateBy(x: x, y: 18); c.rotate(by: tilt); c.fillEllipse(in: CGRect(x: -2, y: 0, width: 4.2, height: 11)); c.restoreGState()
        }
        c.setFillColor(color(0x2E2440).cgColor); c.fillEllipse(in: CGRect(x: 26, y: 15, width: 2.4, height: 2.4))
        c.setFillColor(color(0xF09AAE).cgColor); c.fillEllipse(in: CGRect(x: 30, y: 13.6, width: 2, height: 1.8))
    }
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
