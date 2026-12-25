// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Where the record is: every place that shows it (the closed notch, the first page, the player) turns together, and it stops and
/// starts again from where it was
final class Turntable {
    static let shared = Turntable()
    /// Seconds for a turn: calmer than a real record, which would be dizzying at this size
    static let turn: CFTimeInterval = 6
    private(set) var angle: Double = 0
    private(set) var started: CFTimeInterval?

    func set(playing: Bool) {
        let now = CACurrentMediaTime()
        if playing, started == nil { started = now }
        if !playing, let from = started {
            angle = (angle + (now - from) / Self.turn * 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
            started = nil
        }
    }
}

/// A round cover that turns while the song plays. The turning is left to the system's render server: the app does nothing for it.
struct SpinningCover: View {
    /// `lp` is the record seen from close: a smaller label and all its grooves
    enum Style { case label, record, lp }
    let image: NSImage?
    let size: CGFloat
    let playing: Bool
    var style = Style.label
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Disc(image: image, size: size, playing: playing, style: style, still: still)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private struct Disc: NSViewRepresentable {
        let image: NSImage?
        let size: CGFloat
        let playing: Bool
        let style: Style
        let still: Bool

        func makeNSView(context: Context) -> DiscView { DiscView() }
        func updateNSView(_ view: DiscView, context: Context) {
            view.show(image, size: size, style: style)
            view.turn(playing: playing, still: still)
        }
    }
}

final class DiscView: NSView {
    private let disc = CALayer()
    private var shown: (image: NSImage?, size: CGFloat, style: SpinningCover.Style)?
    private var turning: (playing: Bool, still: Bool)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        disc.contentsGravity = .resizeAspect
        disc.allowsEdgeAntialiasing = true
        layer?.addSublayer(disc)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    /// Animations are dropped when the view leaves its window
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let turning { self.turning = nil; turn(playing: turning.playing, still: turning.still) }
    }

    func show(_ image: NSImage?, size: CGFloat, style: SpinningCover.Style) {
        if let shown, shown.image === image, shown.size == size, shown.style == style { return }
        shown = (image, size, style)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        disc.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        disc.contentsScale = 2
        disc.contents = Self.draw(image, size: size, style: style)
        CATransaction.commit()
    }

    func turn(playing: Bool, still: Bool) {
        if let turning, turning == (playing, still) { return }
        turning = (playing, still)
        Turntable.shared.set(playing: playing)
        disc.removeAnimation(forKey: "turn")
        let angle = still ? 0 : -Turntable.shared.angle
        CATransaction.begin(); CATransaction.setDisableActions(true)
        disc.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        CATransaction.commit()
        guard playing, !still, let started = Turntable.shared.started else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = angle
        spin.toValue = angle - 2 * .pi
        spin.duration = Turntable.turn
        spin.beginTime = disc.convertTime(started, from: nil)
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        spin.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        disc.add(spin, forKey: "turn")
    }

    private static func draw(_ image: NSImage?, size: CGFloat, style: SpinningCover.Style) -> CGImage? {
        let pixels = Int(size * 2)
        guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: 2, y: 2)
        context.interpolationQuality = .high
        let whole = CGRect(x: 0, y: 0, width: size, height: size)
        func ring(_ radius: CGFloat) -> CGRect { CGRect(x: size / 2 - radius, y: size / 2 - radius, width: radius * 2, height: radius * 2) }
        // The vinyl, with its grooves
        var label = whole
        if style != .label {
            let hole = style == .lp ? 0.18 : 0.33
            context.setFillColor(CGColor(gray: style == .lp ? 0.03 : 0.055, alpha: 1)); context.fillEllipse(in: whole)
            label = ring(size * hole)
            context.setLineWidth(0.5)
            for (i, r) in stride(from: size * (hole + 0.025), to: size * 0.485, by: max(size * 0.016, 1.5)).enumerated() {
                context.setStrokeColor(CGColor(gray: 1, alpha: i % 3 == 0 ? 0.2 : 0.09)); context.strokeEllipse(in: ring(r))
            }
        }
        context.saveGState()
        context.addEllipse(in: label); context.clip()
        context.setFillColor(CGColor(gray: 0.2, alpha: 1)); context.fill(label)
        if let cover = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let scale = max(label.width / CGFloat(cover.width), label.height / CGFloat(cover.height))
            let w = CGFloat(cover.width) * scale, h = CGFloat(cover.height) * scale
            context.draw(cover, in: CGRect(x: label.midX - w / 2, y: label.midY - h / 2, width: w, height: h))
        }
        context.restoreGState()
        if style != .label {
            context.setFillColor(CGColor(gray: 0.055, alpha: 1)); context.fillEllipse(in: ring(max(size * (style == .lp ? 0.016 : 0.022), 1.5)))
        }
        return context.makeImage()
    }
}

/// The turntable of the music page: a record too large for it, and an arm that crosses it as the song goes by
struct TurntableDeck: View {
    let image: NSImage?
    let playing: Bool
    /// From 0 to 1; nil when there is no song, and the arm rests beside the record
    let level: Double?
    @Environment(\.accessibilityReduceMotion) private var still

    static let size = CGSize(width: 380, height: 208)
    private static let pivot = CGPoint(x: 344, y: 34)

    var body: some View {
        ZStack(alignment: .topLeading) {
            SpinningCover(image: image, size: 312, playing: playing, style: .lp).offset(x: 14, y: -28)
            Canvas { context, _ in
                let p = Self.pivot
                var arm = Path()
                arm.move(to: p); arm.addLine(to: CGPoint(x: 336, y: 130)); arm.addLine(to: CGPoint(x: 286, y: 172))
                context.stroke(arm, with: .color(Level.ink), style: .init(lineWidth: 5, lineCap: .round, lineJoin: .round))
                var head = context
                head.translateBy(x: 282, y: 175); head.rotate(by: .degrees(-40))
                head.fill(Path(roundedRect: CGRect(x: -14, y: -7, width: 28, height: 14), cornerRadius: 3), with: .color(Level.ink))
            }
            // From the first groove to the label
            .rotationEffect(.degrees(level.map { -9 + 33 * $0 } ?? -24), anchor: UnitPoint(x: Self.pivot.x / Self.size.width, y: Self.pivot.y / Self.size.height))
            .animation(still ? nil : .easeOut(duration: 0.3), value: level)
            Circle().fill(Level.raised).frame(width: 30, height: 30).offset(x: Self.pivot.x - 15, y: Self.pivot.y - 15)
            Circle().fill(Level.ink).frame(width: 8, height: 8).offset(x: Self.pivot.x - 4, y: Self.pivot.y - 4)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipped()
        .accessibilityHidden(true)
    }
}
