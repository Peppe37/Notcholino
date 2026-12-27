// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The day's glass, and beside it the glasses of the week
struct SippyPage: View {
    @ObservedObject var water: SippyWater

    var body: some View {
        HStack(spacing: 16) {
            Glass(level: water.level, moving: water.total > 0, wave: 6, length: 180) {
                VStack(alignment: .leading, spacing: 0) {
                    Label("Sippy", systemImage: "drop").font(Level.font(16, .semibold))
                    Spacer(minLength: 0)
                    Text("\(water.count) of \(water.goal.formatted())").font(Level.font(72)).kerning(-1.4).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                    Text(water.total == 0 ? String(localized: "Click for each glass you drink") : water.isDone ? String(localized: "\(water.amount), that is all for today") : water.amount).font(Level.font(16)).lineLimit(1)
                }
                .padding(.leading, 24).padding(.trailing, 172).padding(.top, 20).padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .onTapGesture { water.drink(water.size) }
            .help("Click to add a glass")
            .overlay(alignment: .bottomTrailing) { buttons.frame(width: 140).padding(16) }
            week.frame(width: 208)
        }
    }

    /// What there is to drink from, and a way back
    private var buttons: some View {
        VStack(spacing: 8) {
            if water.total > 0 {
                Button { water.undo() } label: { row(Image(systemName: "arrow.uturn.backward"), String(localized: "Take back")) }
                    .buttonStyle(LevelButtonStyle(height: 44)).help("Take the last one back").accessibilityLabel("Take the last one back")
            }
            Button { water.drink(water.bottle) } label: { row(Image(systemName: "waterbottle"), "\(SippyWater.litres(water.bottle)) L") }
                .buttonStyle(LevelButtonStyle(height: 44)).help("Drink a bottle").accessibilityLabel("Drink a bottle")
            Button { water.drink(water.size) } label: { row(Image(nsImage: SippyTumbler.image), String(localized: "Glass")) }
                .buttonStyle(LevelButtonStyle(.ink, height: 44)).help("Drink a glass").accessibilityLabel("Drink a glass")
        }
    }

    private func row(_ icon: Image, _ text: String) -> some View {
        HStack(spacing: 8) { icon.frame(width: 18); Text(text); Spacer(minLength: 0) }
    }

    private var week: some View {
        let days = water.log.week(until: Date())
        return HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                VStack(spacing: 6) {
                    Glass(level: min(Double(day.total) / Double(water.goal * water.size), 1), moving: false, radius: 9) {
                        Text(water.glasses(day.total)).font(Level.font(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.bottom, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    Text(day.day.formatted(.dateTime.weekday(.narrow))).font(Level.font(13)).foregroundStyle(i == 6 ? Level.ink : Level.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.day.formatted(.dateTime.weekday(.wide))): \(water.glasses(day.total)) glasses")
            }
        }
    }
}
