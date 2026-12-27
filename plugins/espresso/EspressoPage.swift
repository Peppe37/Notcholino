// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// One glass, eight hours tall. Drag the surface to choose how long the Mac stays awake.
struct EspressoPage: View {
    let plugin: EspressoPlugin
    /// Minutes under the finger, while it drags
    @State private var dragged: Int?
    @State private var refresh = 0

    static let hours = 8
    private static let full = Double(hours * 60)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let _ = refresh
            let forever = dragged == nil && plugin.isActive && plugin.minutesLeft == nil
            let minutes = dragged ?? (plugin.minutesLeft.map { Int($0.rounded(.up)) } ?? 0)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Glass(level: forever ? 1 : min(Double(minutes) / Self.full, 1), moving: minutes > 0, wave: 6, length: 180) {
                        ZStack(alignment: .topLeading) {
                            Color.clear
                            Label("Espresso", systemImage: "cup.and.saucer").font(Level.font(16, .semibold)).padding(.top, 20).padding(.leading, 24)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(forever ? String(localized: "Awake") : (minutes > 0 ? Self.length(minutes) : String(localized: "Off"))).font(Level.font(72)).kerning(-1.4)
                                Text(line(minutes, forever: forever, now: context.date)).font(Level.font(16))
                            }
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .padding(.leading, 24).padding(.bottom, 16)
                            ForEach([8, 6, 4, 2], id: \.self) { h in
                                Text("\(h) h").font(Level.font(13))
                                    .frame(width: geo.size.width - 20, height: 16, alignment: .trailing)
                                    .offset(y: h == Self.hours ? 6 : geo.size.height * (1 - Double(h) / Double(Self.hours)) - 8)
                            }
                        }
                    }
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { dragged = Self.minutes(at: $0.location.y, height: geo.size.height) }
                        .onEnded {
                            plugin.stayAwake(minutes: Self.minutes(at: $0.location.y, height: geo.size.height))
                            dragged = nil
                        })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("How long to stay awake")
                    .accessibilityValue(forever ? String(localized: "Until you turn it off") : (minutes > 0 ? Self.length(minutes) : String(localized: "Off")))
                    .accessibilityAdjustableAction { way in
                        plugin.stayAwake(minutes: min(max(minutes + (way == .increment ? 30 : -30), 0), Self.hours * 60)); refresh += 1
                    }
                    HStack(spacing: 8) {
                        if plugin.isActive { button(String(localized: "Turn off"), "off") }
                        if !forever { button(String(localized: "No end"), "indefinite") }
                        button(String(localized: "Until…"), "until")
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 14).padding(.trailing, 72)
                    .opacity(dragged == nil ? 1 : 0)
                }
            }
        }
    }

    private func button(_ title: String, _ id: String) -> some View {
        Button(title) { plugin.performMenuAction(id); refresh += 1 }.buttonStyle(LevelButtonStyle(.plain, height: 30))
    }

    private func line(_ minutes: Int, forever: Bool, now: Date) -> String {
        if forever { return String(localized: "Until you turn it off") }
        guard minutes > 0 else { return String(localized: "Drag up to keep your Mac awake") }
        let end = dragged != nil ? now.addingTimeInterval(Double(minutes) * 60) : (plugin.end ?? now)
        return String(localized: "Awake until \(end.formatted(date: .omitted, time: .shortened))")
    }

    /// In steps of ten minutes; the last few points at the bottom are off
    static func minutes(at y: CGFloat, height: CGFloat) -> Int {
        let raw = Double(1 - y / height) * full
        return min(max(Int((raw / 10).rounded()) * 10, 0), hours * 60)
    }

    static func length(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60)h \(String(format: "%02d", minutes % 60))"
    }
}
