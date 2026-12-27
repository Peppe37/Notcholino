// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// A kitchen timer. Turn its dial to choose the minutes; while it runs the dial comes back to zero by itself.
struct TomatoPage: View {
    let plugin: TomatoPlugin
    @State private var refresh = 0
    /// Which of the two lengths the dial sets
    @State private var choosesBreak = false
    /// The minutes under the pointer while the dial turns, with the part of a minute that is not one yet
    @State private var turning: Double?
    @State private var lastAngle: Double?
    @State private var wheel: Double = 0

    private static let names = [String(localized: "First"), String(localized: "Second"), String(localized: "Third"), String(localized: "Fourth")]
    private static let dialSize = CGSize(width: 400, height: 208)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            HStack(spacing: 24) {
                dial
                VStack(alignment: .leading, spacing: 0) {
                    Text(reading).font(Level.font(64)).kerning(-1.3).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(line).font(Level.font(16)).foregroundStyle(Level.secondary).lineLimit(2)
                    Spacer(minLength: 8)
                    HStack(spacing: 8) {
                        if plugin.isActive {
                            button(plugin.isPaused ? String(localized: "Resume") : String(localized: "Pause"), "pause", .ink)
                            button(String(localized: "Skip"), "skip")
                            button(String(localized: "Stop"), "stop")
                        } else {
                            button(String(localized: "Start"), "start", .accent)
                            choice(String(localized: "Work"), rest: false)
                            choice(String(localized: "Break"), rest: true)
                        }
                    }
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Level.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: Words

    private var resting: Bool { plugin.isActive ? !plugin.isWorking : choosesBreak }
    private var chosen: Int { choosesBreak ? plugin.minutesOfBreak : plugin.minutesOfWork }
    private var reading: String {
        plugin.isActive ? TomatoPlugin.clock(plugin.left) : String(localized: "\(turning.map { Int($0.rounded()) } ?? chosen) min")
    }
    private var line: String {
        guard plugin.isActive else { return choosesBreak ? String(localized: "Break, after \(plugin.minutesOfWork) min of work") : String(localized: "Work, then \(plugin.minutesOfBreak) min of break") }
        let name = plugin.isWorking ? String(localized: "\(Self.names[plugin.round - 1]) round of four") : (plugin.round == TomatoPlugin.rounds ? String(localized: "Break, all four done") : String(localized: "Break"))
        return plugin.isPaused ? String(localized: "\(name), paused") : name
    }

    private func button(_ title: String, _ id: String, _ kind: LevelButtonStyle.Kind = .plain) -> some View {
        Button(title) { plugin.performMenuAction(id); refresh += 1 }.buttonStyle(LevelButtonStyle(kind))
    }

    private func choice(_ title: String, rest: Bool) -> some View {
        Button(title) { choosesBreak = rest; turning = nil }
            .buttonStyle(LevelButtonStyle(choosesBreak == rest ? .ink : .plain))
            .accessibilityHint("The dial sets this")
            .accessibilityAddTraits(choosesBreak == rest ? .isSelected : [])
    }

    // MARK: The dial

    private var dial: some View {
        let value = plugin.isActive ? plugin.left / 60 : (turning ?? Double(chosen))
        return ZStack {
            TomatoDial(minutes: value, resting: resting)
            Canvas { context, size in
                var mark = Path()
                mark.move(to: CGPoint(x: size.width / 2 - 8, y: 8))
                mark.addLine(to: CGPoint(x: size.width / 2 + 8, y: 8))
                mark.addLine(to: CGPoint(x: size.width / 2, y: 28))
                mark.closeSubpath()
                context.fill(mark, with: .color(Level.ink))
            }
        }
        .frame(width: Self.dialSize.width, height: Self.dialSize.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1).onChanged { drag($0) }.onEnded { _ in letGo() }, including: plugin.isActive ? .none : .all)
        .background(DialWheel { turned($0) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(resting ? String(localized: "Minutes of break") : String(localized: "Minutes of work"))
        .accessibilityValue(reading)
        .accessibilityAdjustableAction { way in if !plugin.isActive { set(Double(chosen + (way == .increment ? 1 : -1))); letGo() } }
    }

    private func drag(_ value: DragGesture.Value) {
        func angle(_ p: CGPoint) -> Double { atan2(p.x - TomatoDial.center.x, max(TomatoDial.center.y - p.y, 1)) * 180 / .pi }
        let now = angle(value.location), before = lastAngle ?? angle(value.startLocation)
        lastAngle = now
        set((turning ?? Double(chosen)) - (now - before) / TomatoDial.degrees)
    }

    /// The wheel of the mouse, or two fingers in any direction
    private func turned(_ minutes: Double) {
        guard !plugin.isActive else { return }
        wheel += minutes
        let whole = wheel.rounded(.towardZero)
        guard whole != 0 else { return }
        wheel -= whole
        set(Double(chosen) + whole)
        turning = nil
    }

    private func set(_ minutes: Double) {
        let range = choosesBreak ? TomatoPlugin.breakRange : TomatoPlugin.workRange
        let kept = min(max(minutes, Double(range.lowerBound)), Double(range.upperBound))
        let whole = Int(kept.rounded())
        turning = kept
        if whole != chosen {
            plugin.performMenuAction("\(choosesBreak ? "break" : "work")=\(whole)")
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            refresh += 1
        }
    }

    private func letGo() { turning = nil; lastAngle = nil }
}

/// The disc with its minutes: the one under the mark is the one that counts
private struct TomatoDial: View {
    let minutes: Double
    let resting: Bool

    static let center = CGPoint(x: 200, y: 194)
    static let degrees = 6.0

    var body: some View {
        Canvas { context, _ in
            let c = Self.center
            func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
            let face = resting ? Color(red: 0.604, green: 0.596, blue: 0.565) : Color(red: 0.886, green: 0.322, blue: 0.227)
            let hub = resting ? Color(red: 0.52, green: 0.514, blue: 0.486) : Color(red: 0.812, green: 0.255, blue: 0.161)
            let ink = resting ? Color(white: 0.1) : Color(red: 0.29, green: 0.055, blue: 0.027)
            context.fill(disc(164), with: .color(face))
            for m in max(0, Int(minutes) - 17)...(Int(minutes) + 18) where m <= 180 {
                var turned = context
                turned.translateBy(x: c.x, y: c.y)
                turned.rotate(by: .degrees((Double(m) - minutes) * Self.degrees))
                var tick = Path()
                tick.move(to: CGPoint(x: 0, y: -150)); tick.addLine(to: CGPoint(x: 0, y: m % 5 == 0 ? -132 : -140))
                turned.stroke(tick, with: .color(ink.opacity(m % 5 == 0 ? 1 : 0.7)), lineWidth: 2.5)
                if m % 5 == 0 { turned.draw(Text("\(m)").font(Level.font(20, .semibold)).foregroundColor(ink), at: CGPoint(x: 0, y: -117)) }
            }
            context.fill(disc(78), with: .color(hub))
        }
    }
}

/// Scrolling over the dial turns it. The notch gives a hosted view no scroll events of its own, so they are read on their way in.
private struct DialWheel: NSViewRepresentable {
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
                // The coasting after the fingers left would run past the minute you wanted
                if event.momentumPhase.isEmpty { self.turn?(event.hasPreciseScrollingDeltas ? by / 10 : (by > 0 ? 1 : by < 0 ? -1 : 0)) }
                return nil
            }
        }
        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
