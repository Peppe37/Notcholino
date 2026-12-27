// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Now on the left. On the right the next hours, each a glass as full as rain is likely.
struct DrizzlePage: View {
    @ObservedObject var weather: DrizzleWeather
    @State var searching = false
    @State private var query = ""
    @State private var found: [DrizzlePlace] = []
    @State private var note = ""
    @FocusState private var typing: Bool

    var body: some View {
        Group {
            if searching || weather.place == nil { search } else if let sky = weather.sky { forecast(sky) } else { waiting }
        }
        .onAppear { weather.refresh() }
    }

    private func forecast(_ sky: DrizzleSky) -> some View {
        let hours = Array(sky.hours.prefix(10))
        return HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                Button { searching = true } label: {
                    HStack(spacing: 6) { Text(weather.place?.name ?? "").lineLimit(1); Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Level.secondary) }
                        .font(Level.font(16, .semibold)).frame(height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Choose another place")
                Spacer(minLength: 0)
                HStack(alignment: .center, spacing: 12) {
                    Text(weather.degrees(sky.degrees)).font(Level.font(72)).kerning(-1.4)
                    Image(systemName: DrizzleSky.icon(sky.code, isDay: sky.isDay)).symbolRenderingMode(.monochrome).font(.system(size: 32, weight: .medium)).foregroundStyle(Level.accent)
                }
                Text(DrizzleSky.words(sky.code)).font(Level.font(16, .semibold))
                Text(line(sky)).font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(1)
            }
            .foregroundStyle(Level.ink).padding(.vertical, 8)
            .frame(width: 208, alignment: .leading)
            HStack(spacing: 4) {
                ForEach(Array(hours.enumerated()), id: \.offset) { i, hour in column(hour, first: i == 0) }
            }
            // The notch has its own two buttons in the corner
            .padding(.top, 44)
        }
    }

    /// The next thing the sun does, or how it feels when that is another story
    private func line(_ sky: DrizzleSky) -> String {
        if abs(sky.feels - sky.degrees) >= 3 { return String(localized: "Feels like \(weather.degrees(sky.feels)), \(weather.degrees(sky.low)) to \(weather.degrees(sky.high))") }
        let now = Date(), range = String(localized: "\(weather.degrees(sky.low)) to \(weather.degrees(sky.high))")
        if let up = sky.sunrise, up > now { return String(localized: "\(range), sunrise \(up.formatted(date: .omitted, time: .shortened))") }
        if let down = sky.sunset, down > now { return String(localized: "\(range), sunset \(down.formatted(date: .omitted, time: .shortened))") }
        return "\(range) today"
    }

    private func column(_ hour: DrizzleSky.Hour, first: Bool) -> some View {
        let wet = hour.rain >= 0.2
        return VStack(spacing: 6) {
            Glass(level: hour.rain, moving: wet && DrizzleSky.isWet(hour.code), wave: 3, length: 44, radius: 10) {
                VStack(spacing: 6) {
                    Image(systemName: DrizzleSky.icon(hour.code, isDay: hour.isDay)).symbolRenderingMode(.monochrome).font(.system(size: 15, weight: .medium)).frame(height: 20)
                    Text(weather.degrees(hour.degrees)).font(Level.font(15, .semibold))
                    Spacer(minLength: 0)
                    if wet { Text("\(Int((hour.rain * 100).rounded()))%").font(Level.font(12)) }
                }
                .padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(first ? String(localized: "Now") : hour.date.formatted(.dateTime.hour())).font(Level.font(12)).foregroundStyle(first ? Level.ink : Level.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(first ? String(localized: "Now") : hour.date.formatted(date: .omitted, time: .shortened)): \(weather.degrees(hour.degrees)), \(DrizzleSky.words(hour.code)), \(Int((hour.rain * 100).rounded()))% chance of rain")
    }

    private var waiting: some View {
        VStack(spacing: 12) {
            if weather.failed {
                Text("The weather did not arrive. Check the connection.").font(Level.font(15)).foregroundStyle(Level.secondary)
                Button("Try again") { weather.load() }.buttonStyle(LevelButtonStyle(.accent))
            } else { ProgressView().controlSize(.small) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Where are you?").font(Level.font(22, .semibold)).foregroundStyle(Level.ink)
                Spacer(minLength: 0)
                if weather.place != nil { Button("Cancel") { close() }.buttonStyle(LevelButtonStyle(height: 28)) }
            }
            .frame(height: 32).padding(.trailing, 72)
            TextField("", text: $query, prompt: Text("Town or city").foregroundStyle(Level.secondary))
                .textFieldStyle(.plain).font(Level.font(16)).foregroundStyle(Level.ink).tint(Level.accent).focused($typing)
                .onSubmit { if let first = found.first { pick(first) } }
                .onExitCommand { close() }
                .padding(.horizontal, 16).frame(height: 44)
                .background(Level.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(typing ? Level.accent : .clear, lineWidth: 1.5) }
                .accessibilityLabel("Town or city")
            if found.isEmpty {
                Text(note.isEmpty ? String(localized: "The name goes to Open-Meteo, which gives the weather. Your position is never read.") : note)
                    .font(Level.font(14)).foregroundStyle(Level.secondary).padding(.top, 4)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(found.prefix(4).enumerated()), id: \.element.id) { i, p in
                        Button { pick(p) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(Level.font(15, .semibold)).foregroundStyle(i == 0 ? Level.onAccent : Level.ink)
                                Text(p.region).font(Level.font(12)).foregroundStyle(i == 0 ? Level.onAccent : Level.secondary)
                            }
                            .lineLimit(1).padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading).frame(height: 56)
                            .background(i == 0 ? Level.accent : Level.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .onAppear { DispatchQueue.main.async { typing = true } }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespaces)
            guard text.count > 1 else { found = []; note = ""; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let answer = await DrizzleClient.places(text)
            guard !Task.isCancelled else { return }
            found = answer ?? []
            note = answer == nil ? String(localized: "No answer from Open-Meteo. Check the connection.") : found.isEmpty ? String(localized: "No place with that name") : ""
        }
    }

    private func pick(_ p: DrizzlePlace) { weather.choose(p); close() }
    private func close() { searching = false; query = ""; found = []; note = "" }
}
