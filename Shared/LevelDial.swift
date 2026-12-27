// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// A disc to turn, with its numbers around it: the one under the mark is the one that counts. Drag it, scroll over it, or let it turn by
/// itself while something runs. It gives whole steps; what a step is (a minute, ten seconds) is up to you.
public struct LevelDial<Hub: View>: View {
    private let value: Double
    private let range: ClosedRange<Int>
    private let degrees: Double
    private let every: Int
    private let radius: CGFloat
    private let colors: LevelDialColors
    private let locked: Bool
    private let number: (Int) -> String
    private let set: (Int) -> Void
    private let hub: Hub

    /// Where the disc is under the pointer, with the part of a step that is not one yet
    @State private var turning: Double?
    @State private var lastAngle: Double?
    @State private var wheel = 0.0

    /// - Parameters:
    ///   - value: in steps. While `locked` it may have a fraction, so that it turns slowly.
    ///   - degrees: how far apart two steps are
    ///   - every: a number, and a longer line, each so many steps
    ///   - number: what is written there
    public init(value: Double, in range: ClosedRange<Int>, degrees: Double, every: Int, radius: CGFloat, colors: LevelDialColors, locked: Bool = false,
                number: @escaping (Int) -> String = { "\($0)" }, set: @escaping (Int) -> Void, @ViewBuilder hub: () -> Hub) {
        self.value = value; self.range = range; self.degrees = degrees; self.every = every; self.radius = radius
        self.colors = colors; self.locked = locked; self.number = number; self.set = set; self.hub = hub()
    }

    /// Of the hub, which does not turn
    private var hubRadius: CGFloat { radius * 0.476 }

    public var body: some View {
        ZStack(alignment: .top) {
            LevelDisc(value: locked ? value : (turning ?? value), steps: (locked ? 0 : range.lowerBound)...range.upperBound, degrees: degrees, every: every, radius: radius, hub: hubRadius, colors: colors, number: number)
                .frame(width: radius * 2, height: radius * 2)
                .padding(.top, 22)
            hub.foregroundStyle(colors.ink).frame(width: hubRadius * 1.7, height: hubRadius * 2).padding(.top, 22 + radius - hubRadius)
            Path { p in
                p.move(to: CGPoint(x: radius - 8, y: 0)); p.addLine(to: CGPoint(x: radius + 8, y: 0)); p.addLine(to: CGPoint(x: radius, y: 20)); p.closeSubpath()
            }
            .fill(Level.ink).frame(width: radius * 2, height: 20)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1).onChanged(drag).onEnded { _ in letGo() }, including: locked ? .none : .all)
        .background(LevelWheel { turned($0) })
        .accessibilityElement(children: .ignore)
        .accessibilityAdjustableAction { way in if !locked { move(to: value + (way == .increment ? 1 : -1)); letGo() } }
    }

    private func drag(_ drag: DragGesture.Value) {
        func angle(_ p: CGPoint) -> Double { atan2(p.x - radius, 22 + radius - p.y) * 180 / .pi }
        let now = angle(drag.location), before = lastAngle ?? angle(drag.startLocation)
        lastAngle = now
        // Past the bottom the angle jumps from one side to the other: the short way round is the one taken
        let by = (now - before).remainder(dividingBy: 360)
        move(to: (turning ?? value) - by / degrees)
    }

    /// The wheel of the mouse, or two fingers in any direction
    private func turned(_ steps: Double) {
        guard !locked else { return }
        wheel += steps
        let whole = wheel.rounded(.towardZero)
        guard whole != 0 else { return }
        wheel -= whole
        move(to: value + whole)
        turning = nil
    }

    private func move(to wanted: Double) {
        let kept = min(max(wanted, Double(range.lowerBound)), Double(range.upperBound)), whole = Int(kept.rounded())
        turning = kept
        if whole != Int(value.rounded()) {
            set(whole)
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func letGo() { turning = nil; lastAngle = nil }
}

public struct LevelDialColors {
    let face: Color, hub: Color, ink: Color
    public init(face: Color, hub: Color, ink: Color) { self.face = face; self.hub = hub; self.ink = ink }
}

private struct LevelDisc: View {
    let value: Double
    let steps: ClosedRange<Int>
    let degrees: Double
    let every: Int
    let radius: CGFloat
    let hub: CGFloat
    let colors: LevelDialColors
    let number: (Int) -> String

    var body: some View {
        Canvas { context, _ in
            func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: radius - r, y: radius - r, width: r * 2, height: r * 2)) }
            context.fill(disc(radius), with: .color(colors.face))
            // Never so many that the first would meet the last at the bottom
            let around = Int(150 / degrees), size = min(max(radius * 0.122, 13), 20)
            for step in steps.clamped(to: (Int(value) - around)...(Int(value) + around)) {
                var turned = context
                turned.translateBy(x: radius, y: radius)
                turned.rotate(by: .degrees((Double(step) - value) * degrees))
                let long = step % every == 0
                var tick = Path()
                tick.move(to: CGPoint(x: 0, y: -radius + 10)); tick.addLine(to: CGPoint(x: 0, y: -radius + (long ? 24 : 18)))
                turned.stroke(tick, with: .color(colors.ink.opacity(long ? 1 : 0.6)), lineWidth: 2)
                if long { turned.draw(Text(number(step)).font(Level.font(size, .semibold)).foregroundColor(colors.ink), at: CGPoint(x: 0, y: -radius + 27 + size * 0.62)) }
            }
            context.fill(disc(hub), with: .color(colors.hub))
        }
    }
}

/// Scrolling over the dial turns it. The notch gives a hosted view no scroll events of its own, so they are read on their way in.
private struct LevelWheel: NSViewRepresentable {
    let turn: (Double) -> Void

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.turn = turn }

    final class Reader: NSView {
        var turn: ((Double) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window, self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else { return event }
                // Sideways the dial goes with the fingers, like when it is dragged
                let by = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) ? event.scrollingDeltaY : -event.scrollingDeltaX
                // The coasting after the fingers left would run past the number you wanted
                if event.momentumPhase.isEmpty { self.turn?(event.hasPreciseScrollingDeltas ? by / 10 : (by > 0 ? 1 : by < 0 ? -1 : 0)) }
                return nil
            }
        }
        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
