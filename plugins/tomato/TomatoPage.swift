// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Four rounds of work, four glasses. The thin ones between them are the breaks.
struct TomatoPage: View {
    let plugin: TomatoPlugin
    @State private var refresh = 0

    private static let names = ["First", "Second", "Third", "Fourth"]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(title).font(Level.font(26, .semibold)).kerning(-0.3).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 16)
                    if !plugin.isActive {
                        button("Start", "start", .accent)
                    } else {
                        if plugin.isPaused { button("Stop", "stop") } else { button("Skip", "skip") }
                        button(plugin.isPaused ? "Resume" : "Pause", "pause", .ink)
                    }
                }
                .frame(height: 48)
                HStack(spacing: 0) {
                    ForEach(1...TomatoPlugin.rounds, id: \.self) { n in
                        glass(n)
                        if n < TomatoPlugin.rounds {
                            Spacer(minLength: 0)
                            Glass(level: rest(after: n), moving: false, radius: 8, color: Color(red: 0.541, green: 0.537, blue: 0.51)) {
                                Color.clear.frame(width: 20, height: 150)
                            }
                            .accessibilityHidden(true)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    private var title: String {
        guard plugin.isActive else { return "Four rounds of \(plugin.minutesOfWork) minutes" }
        if plugin.isPaused { return plugin.isWorking ? "\(Self.names[plugin.round - 1]) round, on pause" : "Break, on pause" }
        if plugin.isWorking { return "\(Self.names[plugin.round - 1]) round, then a short break" }
        let left = TomatoPlugin.clock(plugin.left)
        return plugin.round == TomatoPlugin.rounds ? "All four done, \(left) of break" : "Break, \(left) left"
    }

    private func button(_ title: String, _ id: String, _ kind: LevelButtonStyle.Kind = .plain) -> some View {
        Button(title) { plugin.performMenuAction(id); refresh += 1 }.buttonStyle(LevelButtonStyle(kind))
    }

    private func rest(after n: Int) -> Double {
        guard plugin.isActive else { return 0 }
        if n < plugin.round { return 1 }
        return n == plugin.round && !plugin.isWorking ? plugin.controlCenterLevel : 0
    }

    private func glass(_ n: Int) -> some View {
        let now = plugin.isActive && plugin.isWorking && n == plugin.round
        let done = plugin.doneAt.indices.contains(n - 1) ? plugin.doneAt[n - 1] : nil
        return Glass(level: now ? plugin.controlCenterLevel : (done != nil ? 1 : 0), moving: now && !plugin.isPaused, length: 90) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(n)").font(Level.font(16, .semibold))
                Spacer(minLength: 0)
                if now { Text(TomatoPlugin.clock(plugin.left)).font(Level.font(32)).kerning(-0.6).lineLimit(1).minimumScaleFactor(0.7) }
                Text(now ? "left" : (done.map { "Done at \($0.formatted(date: .omitted, time: .shortened))" } ?? "\(plugin.minutesOfWork) min"))
                    .font(Level.font(14)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(width: 136, height: 150, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
