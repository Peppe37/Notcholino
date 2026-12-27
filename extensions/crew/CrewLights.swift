// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import SwiftUI

/// One light for each agent: white and breathing while it works, amber when it waits for you, green for a moment when it has finished, red until you look when it stopped with an error.
/// The breathing is done by the system's own animations, so the app does nothing while it goes on.
final class CrewLightsView: NSView {
    private var dots: [CALayer] = []
    private var shown: [CrewSession.State] = []
    private var watching: AnyCancellable?

    /// The lights beside the closed notch
    convenience init(following store: CrewStore) {
        self.init(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
        watching = store.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self, weak store] in
            if let store { self?.show(store.lights) }
        }
        show(store.lights)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(again), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { NSWorkspace.shared.notificationCenter.removeObserver(self) }

    @objc private func again() { let s = shown; shown = []; show(s) }

    func show(_ states: [CrewSession.State]) {
        // Four fit. Those who wait come first, so they are never the ones left out.
        let new = Array(states.prefix(4))
        guard new != shown else { return }
        shown = new
        dots.forEach { $0.removeFromSuperlayer() }
        dots = new.map { state in
            let dot = CALayer()
            dot.backgroundColor = NSColor(CrewLight.color(state)).cgColor
            if state == .working, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let breath = CABasicAnimation(keyPath: "opacity")
                breath.fromValue = 1
                breath.toValue = 0.3
                breath.duration = 1.2
                breath.autoreverses = true
                breath.repeatCount = .infinity
                breath.isRemovedOnCompletion = false
                breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                dot.add(breath, forKey: "breath")
            }
            layer?.addSublayer(dot)
            return dot
        }
        let waiting = states.filter { $0 == .waiting }.count, working = states.filter { $0 == .working }.count
        setAccessibilityLabel(waiting == 1 ? String(localized: "An agent needs you") : waiting > 0 ? String(localized: "\(waiting) agents need you")
            : working == 1 ? String(localized: "An agent is working") : working > 0 ? String(localized: "\(working) agents working") : String(localized: "Agents finished"))
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size: CGFloat = dots.count == 1 ? 8 : 6, gap: CGFloat = 3
        let columns = min(dots.count, 2), rows = (dots.count + 1) / 2
        let w = CGFloat(columns) * size + CGFloat(max(columns - 1, 0)) * gap, h = CGFloat(rows) * size + CGFloat(max(rows - 1, 0)) * gap
        for (i, dot) in dots.enumerated() {
            dot.cornerRadius = size / 2
            dot.frame = CGRect(x: (bounds.width - w) / 2 + CGFloat(i % 2) * (size + gap),
                               y: (bounds.height + h) / 2 - size - CGFloat(i / 2) * (size + gap), width: size, height: size)
        }
        CATransaction.commit()
    }
}

struct CrewLight: NSViewRepresentable {
    let state: CrewSession.State
    func makeNSView(context: Context) -> CrewLightsView { let v = CrewLightsView(frame: .zero); v.show([state]); return v }
    func updateNSView(_ view: CrewLightsView, context: Context) { view.show([state]) }

    static func color(_ state: CrewSession.State) -> Color {
        switch state {
        case .idle: return .white.opacity(0.35)
        case .working: return .white
        case .waiting: return .crew(CrewColor.waitingHex)
        case .done: return .crew(CrewColor.doneHex)
        case .failed: return .crew(CrewColor.failedHex)
        }
    }

    static func word(_ state: CrewSession.State) -> String {
        switch state {
        case .idle: return String(localized: "Ready")
        case .working: return String(localized: "Working")
        case .waiting: return String(localized: "Needs you")
        case .done: return String(localized: "Finished")
        case .failed: return String(localized: "Stopped with an error")
        }
    }
}

extension Color {
    static func crew(_ hex: String) -> Color {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0xFFFFFF
        return Color(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}
