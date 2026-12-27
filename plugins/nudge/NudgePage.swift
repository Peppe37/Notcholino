// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// You, against the way you want to sit
struct NudgePage: View {
    let plugin: NudgePlugin
    @State private var refresh = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let _ = refresh
            let look = plugin.look
            HStack(spacing: 24) {
                figure(look)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(look.title).font(Level.font(26, .semibold)).kerning(-0.3).foregroundStyle(Level.ink)
                            Text(look.line).font(Level.font(16)).foregroundStyle(Level.secondary)
                        }
                        .lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        button(look.running ? String(localized: "Stop") : String(localized: "Start"), "toggle", look.running ? .plain : .accent)
                        if look.running { button(String(localized: "Learn my posture again"), "learn") }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 10) {
                        ForEach(look.counts, id: \.name) { item in
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(item.count)").font(Level.font(40)).kerning(-0.8).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.6)
                                Spacer(minLength: 0)
                                Text(item.name).font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: 94)
                            .background(Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(item.name) today")
                            .accessibilityValue("\(item.count)")
                        }
                    }
                }
            }
        }
    }

    private func button(_ title: String, _ id: String, _ kind: LevelButtonStyle.Kind = .plain) -> some View {
        Button(title) { plugin.performMenuAction(id); refresh += 1 }.buttonStyle(LevelButtonStyle(kind, height: 30))
    }

    private func figure(_ look: NudgePlugin.Look) -> some View {
        // A head is 120 points tall here
        let drop = min(max((look.drop ?? 0) * 120, -30), 70), size = min(max(look.size, 0.75), 1.35), tilt = min(max(look.tilt, -25), 25)
        return ZStack {
            Level.card
            if look.running, look.drop != nil || !look.knowsPosture {
                Bust().fill(Level.accent)
                    .scaleEffect(size, anchor: .bottom)
                    .rotationEffect(.degrees(-tilt), anchor: .bottom)
                    .offset(y: drop)
                    .animation(still ? nil : .easeOut(duration: 0.45), value: drop)
                    .animation(still ? nil : .easeOut(duration: 0.45), value: size)
                    .animation(still ? nil : .easeOut(duration: 0.45), value: tilt)
            }
            if look.knowsPosture || !look.running {
                Bust().stroke(style: StrokeStyle(lineWidth: 1.6, dash: [5, 5]))
                    .foregroundStyle(look.running && look.drop != nil ? Color(white: 0.55) : Level.secondary)
            }
        }
        .frame(width: 300, height: 208)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(look.title)
    }
}

/// Head and shoulders, 208 points tall in its box
private struct Bust: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.minY + 84), s = 1.2
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: c.x + x * s, y: c.y + y * s) }
        var path = Path()
        path.move(to: p(-78, 110))
        path.addLine(to: p(-78, 104))
        path.addCurve(to: p(-18, 50), control1: p(-78, 62), control2: p(-44, 56))
        path.addLine(to: p(-18, 34))
        path.addCurve(to: p(-36, -8), control1: p(-32, 24), control2: p(-36, 8))
        path.addCurve(to: p(0, -50), control1: p(-36, -36), control2: p(-20, -50))
        path.addCurve(to: p(36, -8), control1: p(20, -50), control2: p(36, -36))
        path.addCurve(to: p(18, 34), control1: p(36, 8), control2: p(32, 24))
        path.addLine(to: p(18, 50))
        path.addCurve(to: p(78, 104), control1: p(44, 56), control2: p(78, 62))
        path.addLine(to: p(78, 110))
        path.closeSubpath()
        return path
    }
}
