// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// One glass for each city, as full as its day is, in color while people there are up. Dragging sideways moves the time everywhere.
struct JetlagPage: View {
    @ObservedObject var cities: JetlagCities
    /// Minutes from now
    @State private var shift = 0
    @State private var start: Int?
    @State private var adding = false
    @State private var query = ""
    @FocusState private var typing: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            let date = Self.moved(context.date, by: shift)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text(adding ? String(localized: "Add a city") : shift == 0 ? String(localized: "Now") : String(localized: "When it is \(date.formatted(date: .omitted, time: .shortened)) here")).font(Level.font(22, .semibold)).foregroundStyle(Level.ink)
                    if shift != 0 && !adding { Button("Now") { withAnimation(.easeOut(duration: 0.2)) { shift = 0 } }.buttonStyle(LevelButtonStyle(height: 28)) }
                    Spacer(minLength: 0)
                    if adding { Button("Cancel") { show(false) }.buttonStyle(LevelButtonStyle(height: 28)) }
                    else if cities.list.count < JetlagCities.most { Button("Add a city") { show(true) }.buttonStyle(LevelButtonStyle(height: 28)) }
                }
                .frame(height: 32).padding(.trailing, 72)
                if adding { search } else if cities.list.isEmpty { empty } else { rows(date) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// In steps of a quarter of an hour, on the quarter
    static func moved(_ now: Date, by minutes: Int) -> Date {
        guard minutes != 0 else { return now }
        let quarter = 900.0
        return Date(timeIntervalSinceReferenceDate: (now.addingTimeInterval(Double(minutes) * 60).timeIntervalSinceReferenceDate / quarter).rounded() * quarter)
    }

    private func rows(_ date: Date) -> some View {
        VStack(spacing: 4) {
            ForEach(cities.list) { city in
                CityRow(city: city, date: date, following: start != nil, isFirst: cities.list.first == city, cities: cities)
            }
        }
        .frame(maxHeight: cities.list.count > 2 ? .infinity : CGFloat(cities.list.count) * 68)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 3)
            .onChanged { value in
                if start == nil { start = shift }
                // The whole width is a day
                shift = min(max((start ?? 0) + Int(value.translation.width / 720 * 1440 / 15) * 15, -1440), 1440)
            }
            .onEnded { _ in start = nil })
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cities")
        .accessibilityAdjustableAction { shift += $0 == .increment ? 60 : -60 }
        .help("Drag sideways to see another time")
    }

    private var empty: some View {
        Text("Add the cities of the people you talk to. Drag sideways to find an hour that suits everybody.")
            .font(Level.font(15)).foregroundStyle(Level.secondary).multilineTextAlignment(.center).frame(maxWidth: 420, maxHeight: .infinity)
    }

    private func show(_ on: Bool) { adding = on; query = ""; if on { DispatchQueue.main.async { typing = true } } }

    private var search: some View {
        let found = JetlagCity.find(query)
        return VStack(spacing: 8) {
            TextField("", text: $query, prompt: Text("San Francisco").foregroundStyle(Level.secondary))
                .textFieldStyle(.plain).font(Level.font(16)).foregroundStyle(Level.ink).tint(Level.accent).focused($typing)
                .onSubmit { if let city = found.first { cities.add(city); show(false) } }
                .onExitCommand { show(false) }
                .padding(.horizontal, 16).frame(height: 44)
                .background(Level.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Level.accent, lineWidth: 1.5) }
                .accessibilityLabel("City")
            HStack(spacing: 8) {
                ForEach(Array(found.enumerated()), id: \.element.id) { i, city in
                    Button { cities.add(city); show(false) } label: { Text(city.name) }.buttonStyle(LevelButtonStyle(i == 0 ? .accent : .plain))
                }
                if found.isEmpty && !query.isEmpty { Text("No city with that name. Try a larger one nearby.").font(Level.font(14)).foregroundStyle(Level.secondary) }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct CityRow: View {
    let city: JetlagCity, date: Date, following: Bool, isFirst: Bool
    let cities: JetlagCities
    @State private var over = false

    var body: some View {
        let up = city.isUp(at: date), day = city.day(at: date)
        Glass(level: city.hour(at: date) / 24, edge: .leading, moving: false, radius: 14, color: up ? Level.accent : Level.calm, onColor: up ? Level.onAccent : Level.ink, animated: !following) {
            HStack(spacing: 10) {
                Text(city.name).font(Level.font(17, .semibold))
                Text(city.difference(at: date) + (day == 1 ? String(localized: ", tomorrow") : day == -1 ? String(localized: ", yesterday") : "")).font(Level.font(14)).opacity(0.8)
                Spacer(minLength: 0)
                Text(JetlagCities.time(date, in: city)).font(Level.font(24, .semibold)).opacity(over ? 0 : 1)
            }
            .lineLimit(1).padding(.horizontal, 16).frame(maxHeight: .infinity)
        }
        .overlay(alignment: .trailing) {
            if over {
                HStack(spacing: 8) {
                    Text(JetlagCities.time(date, in: city)).font(Level.font(17, .semibold)).foregroundStyle(Level.ink).padding(.horizontal, 12).frame(height: 28)
                        .background(Level.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    if !isFirst { Button("On the button") { cities.first(city) }.buttonStyle(LevelButtonStyle(height: 28)) }
                    Button("Remove") { cities.remove(city) }.buttonStyle(LevelButtonStyle(height: 28))
                }
                .padding(.trailing, 8)
            }
        }
        .onHover { over = $0 }
        .contextMenu {
            Button("Show on the Button") { cities.first(city) }
            Button("Remove \(city.name)") { cities.remove(city) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Show on the Button")) { cities.first(city) }
        .accessibilityAction(named: Text("Remove \(city.name)")) { cities.remove(city) }
    }
}
