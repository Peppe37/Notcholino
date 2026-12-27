// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Three glasses, as full as the Mac is, and the network beside them. Click one to put it on the button.
struct PulsePage: View {
    @ObservedObject var stats: PulseStats

    var body: some View {
        let r = stats.last ?? .init()
        HStack(spacing: 8) {
            Glass(level: r.cpu, moving: true, wave: 5, length: 140) {
                card(.cpu, PulsePlugin.percent(r.cpu)) {
                    ForEach(Array(stats.busiest.enumerated()), id: \.offset) { _, app in
                        HStack { Text(app.name).lineLimit(1); Spacer(minLength: 8); Text("\(Int(app.percent.rounded()))%") }
                    }
                }
            }
            .frame(width: 236).onTapGesture { stats.shown = .cpu }
            Glass(level: r.memory, moving: false) {
                card(.memory, PulsePlugin.percent(r.memory)) { Text("\(PulseMeter.size(Double(r.memoryUsed))) used") }
            }
            .onTapGesture { stats.shown = .memory }
            Glass(level: r.disk, moving: false) {
                card(.disk, PulsePlugin.percent(r.disk)) { Text("\(PulseMeter.size(Double(r.diskFree))) free") }
            }
            .onTapGesture { stats.shown = .disk }
            network(r).frame(width: 176)
                .onTapGesture { stats.shown = .network }
        }
        .onAppear { stats.run(open: true) }
        .onDisappear { stats.run() }
    }

    private func card(_ kind: PulseStats.Kind, _ value: String, @ViewBuilder detail: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            name(kind)
            Text(value).font(Level.font(44)).kerning(-0.8)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2) { detail() }.font(Level.font(13))
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .help("Show it on the button")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(stats.shown == kind ? [.isButton, .isSelected] : .isButton)
    }

    private func name(_ kind: PulseStats.Kind) -> some View {
        HStack(spacing: 6) {
            Text(kind.name).font(Level.font(14, .semibold))
            if stats.shown == kind { Image(systemName: "pin.fill").font(.system(size: 10)).help("On the button") }
        }
    }

    private func network(_ r: PulseMeter.Reading) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            name(.network).foregroundStyle(Level.ink)
            line("arrow.down", r.down)
            line("arrow.up", r.up)
            Spacer(minLength: 0)
            Spark(values: stats.history).fill(Level.accent).frame(height: 80)
        }
        .padding(.horizontal, 16).padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Level.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .help("Show it on the button")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func line(_ icon: String, _ speed: Double) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(Level.secondary)
            Text("\(PulseMeter.size(speed))/s").font(Level.font(18, .semibold)).foregroundStyle(Level.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(icon == "arrow.down" ? String(localized: "Download \(PulseMeter.size(speed)) a second") : String(localized: "Upload \(PulseMeter.size(speed)) a second"))
    }
}

/// The last speeds as a landscape, from the bottom of the card
private struct Spark: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        // A quiet network stays low: nothing under 100 KB a second fills the card
        let top = max(values.max() ?? 0, 100_000)
        // To the edges of the card, over its padding
        let wide = r.insetBy(dx: -16, dy: 0), step = wide.width / CGFloat(values.count - 1)
        let points = values.enumerated().map { CGPoint(x: wide.minX + CGFloat($0) * step, y: r.maxY - 3 - (r.height - 3) * $1 / top) }
        var p = Path()
        p.move(to: CGPoint(x: wide.minX, y: r.maxY))
        p.addLine(to: points[0])
        for (a, b) in zip(points, points.dropFirst()) {
            let mid = (a.x + b.x) / 2
            p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
        }
        p.addLine(to: CGPoint(x: wide.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
