// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The day's glass, and beside it the glasses of the week
struct SippyPage: View {
    @ObservedObject var water: SippyWater

    var body: some View {
        HStack(spacing: 16) {
            Glass(level: min(Double(water.count) / Double(water.goal), 1), moving: water.count > 0, wave: 6, length: 180) {
                VStack(alignment: .leading, spacing: 0) {
                    Label("Sippy", systemImage: "drop").font(Level.font(16, .semibold))
                    Spacer(minLength: 0)
                    Text("\(water.count) of \(water.goal)").font(Level.font(72)).kerning(-1.4).contentTransition(.numericText())
                    Text(water.count == 0 ? String(localized: "Click for each glass you drink") : water.count >= water.goal ? String(localized: "\(water.amount), that is all for today") : water.amount).font(Level.font(16))
                }
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .onTapGesture { water.drink(1) }
            .help("Click to add a glass")
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 8) {
                    if water.count > 0 {
                        Button { water.drink(-1) } label: { Image(systemName: "minus") }.buttonStyle(LevelButtonStyle(height: 44)).help("Take one back").accessibilityLabel("Take one back")
                    }
                    Button("Drink a glass") { water.drink(1) }.buttonStyle(LevelButtonStyle(.ink, height: 44))
                }
                .padding(16)
            }
            week.frame(width: 208)
        }
    }

    private var week: some View {
        let days = water.log.week(until: Date())
        return HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                VStack(spacing: 6) {
                    Glass(level: min(Double(day.count) / Double(water.goal), 1), moving: false, radius: 9) {
                        Text("\(day.count)").font(Level.font(13, .semibold)).padding(.bottom, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    Text(day.day.formatted(.dateTime.weekday(.narrow))).font(Level.font(13)).foregroundStyle(i == 6 ? Level.ink : Level.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.day.formatted(.dateTime.weekday(.wide))): \(day.count) glasses")
            }
        }
        // The notch has its own two buttons in the corner
        .padding(.top, 48)
    }
}
