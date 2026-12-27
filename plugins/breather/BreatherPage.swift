// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// While you work, the time to the next break drains away. During a break the glass breathes, and you with it.
struct BreatherPage: View {
    @ObservedObject var breaks: BreatherBreaks
    @Environment(\.accessibilityReduceMotion) private var still

    /// Seconds in, and seconds out
    private static let breath = 5.0

    var body: some View {
        HStack(spacing: 16) {
            if breaks.isResting { resting } else { working }
            VStack(alignment: .leading, spacing: 8) {
                Spacer(minLength: 0)
                stepper(String(localized: "A break every"), BreatherBreaks.length(breaks.clock.work), step: 300, value: breaks.clock.work, in: 600...10800) { breaks.set(work: $0) }
                stepper(String(localized: "It lasts"), BreatherBreaks.length(breaks.clock.rest), step: 20, value: breaks.clock.rest, in: 20...600) { breaks.set(rest: $0) }
            }
            .frame(width: 248)
        }
    }

    private var working: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let on = breaks.clock.phase != .off, left = breaks.clock.left(context.date) ?? 0
            Glass(level: breaks.level(context.date), moving: on, wave: 6, length: 180) {
                VStack(alignment: .leading, spacing: 0) {
                    Label("Breather", systemImage: "leaf").font(Level.font(16, .semibold))
                    Spacer(minLength: 0)
                    Text(on ? (left < 60 ? String(localized: "Soon") : String(localized: "\(Int((left / 60).rounded(.up))) min")) : String(localized: "Off")).font(Level.font(72)).kerning(-1.4)
                    Text(on ? String(localized: "To the next break. Time away from the Mac counts as one.") : String(localized: "A short break now and then rests your eyes")).font(Level.font(16)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 8) {
                    Button("A break now") { breaks.breathe() }.buttonStyle(LevelButtonStyle(height: 30))
                    Button(on ? String(localized: "Stop") : String(localized: "Start")) { breaks.toggle() }.buttonStyle(LevelButtonStyle(on ? .plain : .accent, height: 30))
                }
                .padding(14)
            }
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

    private func stepper(_ name: String, _ text: String, step: Double, value: Double, in range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(Level.font(13)).foregroundStyle(Level.secondary)
                Text(text).font(Level.font(16, .semibold)).foregroundStyle(Level.ink)
            }
            Spacer(minLength: 0)
            ForEach([("minus", -step), ("plus", step)], id: \.0) { icon, by in
                Button { set(min(max(value + by, range.lowerBound), range.upperBound)) } label: {
                    Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Level.ink).frame(width: 40, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(icon == "minus" ? String(localized: "Less") : String(localized: "More"))
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(height: 68)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
