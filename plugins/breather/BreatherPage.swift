// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// While you work, the time to the next break drains away. During a break the glass breathes, and you with it.
struct BreatherPage: View {
    @ObservedObject var breaks: BreatherBreaks
    @Environment(\.accessibilityReduceMotion) private var still

    /// Seconds in, and seconds out
    private static let breath = 5.0

    var body: some View {
        if breaks.isResting { resting } else { dials }
    }

    /// One dial for how often, one for how long. While it is on, the first comes back to zero by itself.
    private var dials: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let on = breaks.clock.phase != .off, left = breaks.clock.left(context.date) ?? 0
            HStack(alignment: .top, spacing: 16) {
                HStack(spacing: 16) {
                    LevelDial(value: (on ? left : breaks.clock.work) / 60, in: 10...180, degrees: 6, every: 5, radius: 112,
                              colors: LevelDialColors(face: Level.accent, hub: Level.onAccent.opacity(0.14), ink: Level.onAccent), locked: on) {
                        breaks.set(work: Double($0) * 60)
                    } hub: { hub(String(localized: "Every"), String(localized: "\(Int(breaks.clock.work / 60)) min")) }
                    .accessibilityLabel("A break every").accessibilityValue(BreatherBreaks.length(breaks.clock.work))
                    // Ten seconds a step
                    LevelDial(value: breaks.clock.rest / 10, in: 2...60, degrees: 12, every: 3, radius: 112,
                              colors: LevelDialColors(face: Level.calm, hub: Level.ink.opacity(0.14), ink: Level.ink),
                              number: { BreatherBreaks.clock(Double($0) * 10) }) {
                        breaks.set(rest: Double($0) * 10)
                    } hub: { hub(String(localized: "For"), BreatherBreaks.clock(breaks.clock.rest)) }
                    .accessibilityLabel("It lasts").accessibilityValue(BreatherBreaks.length(breaks.clock.rest))
                }
                .padding(.top, 8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(on ? (left < 60 ? String(localized: "Soon") : String(localized: "\(Int((left / 60).rounded(.up))) min")) : String(localized: "Off"))
                        .font(Level.font(52)).kerning(-1).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(on ? String(localized: "To the next break. Time away from the Mac counts as one.") : String(localized: "A short break now and then rests your eyes"))
                        .font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(3)
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        Button(on ? String(localized: "Stop") : String(localized: "Start")) { breaks.toggle() }.buttonStyle(LevelButtonStyle(on ? .plain : .accent))
                        Button("A break now") { breaks.breathe() }.buttonStyle(LevelButtonStyle())
                    }
                    .fixedSize()
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 16)
            .frame(height: 208, alignment: .top)
            .background(Level.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func hub(_ name: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Text(name).font(Level.font(13)).opacity(0.8)
            Text(value).font(Level.font(22, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var resting: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let left = breaks.clock.left(context.date) ?? 0
            let into = (breaks.clock.rest - left).truncatingRemainder(dividingBy: Self.breath * 2)
            let inhaling = into < Self.breath
            // The level is where the breath is going: the glass takes its time to get there
            let part = inhaling ? into / Self.breath : 2 - into / Self.breath
            Glass(level: still ? 0.5 : 0.18 + 0.64 * (0.5 - 0.5 * cos(part * .pi)), wave: 8, length: 220) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BreatherBreaks.clock(left)).font(Level.font(16, .semibold))
                    Spacer(minLength: 0)
                    Text(inhaling ? String(localized: "Breathe in") : String(localized: "Breathe out")).font(Level.font(56)).kerning(-1)
                    Text("Look at something far away").font(Level.font(16))
                }
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .overlay(alignment: .topTrailing) { Button("Skip") { breaks.skip() }.buttonStyle(LevelButtonStyle(height: 30)).padding(14) }
        }
    }
}
