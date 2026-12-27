// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// A kitchen timer. Turn its dial to choose the minutes; while it runs the dial comes back to zero by itself.
struct TomatoPage: View {
    let plugin: TomatoPlugin
    @State private var refresh = 0
    /// Which of the two lengths the dial sets
    @State private var choosesBreak = false

    private static let names = [String(localized: "First"), String(localized: "Second"), String(localized: "Third"), String(localized: "Fourth")]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            HStack(spacing: 24) {
                dial
                VStack(alignment: .leading, spacing: 0) {
                    Text(reading).font(Level.font(64)).kerning(-1.3).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(line).font(Level.font(16)).foregroundStyle(Level.secondary).lineLimit(2)
                    Spacer(minLength: 8)
                    HStack(spacing: 8) {
                        if plugin.isActive {
                            button(plugin.isPaused ? String(localized: "Resume") : String(localized: "Pause"), "pause", .ink)
                            button(String(localized: "Skip"), "skip")
                            button(String(localized: "Stop"), "stop")
                        } else {
                            button(String(localized: "Start"), "start", .accent)
                            choice(String(localized: "Work"), rest: false)
                            choice(String(localized: "Break"), rest: true)
                        }
                    }
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Level.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: Words

    private var resting: Bool { plugin.isActive ? !plugin.isWorking : choosesBreak }
    private var chosen: Int { choosesBreak ? plugin.minutesOfBreak : plugin.minutesOfWork }
    private var reading: String {
        plugin.isActive ? TomatoPlugin.clock(plugin.left) : String(localized: "\(chosen) min")
    }
    private var line: String {
        guard plugin.isActive else { return choosesBreak ? String(localized: "Break, after \(plugin.minutesOfWork) min of work") : String(localized: "Work, then \(plugin.minutesOfBreak) min of break") }
        let name = plugin.isWorking ? String(localized: "\(Self.names[plugin.round - 1]) round of four") : (plugin.round == TomatoPlugin.rounds ? String(localized: "Break, all four done") : String(localized: "Break"))
        return plugin.isPaused ? String(localized: "\(name), paused") : name
    }

    private func button(_ title: String, _ id: String, _ kind: LevelButtonStyle.Kind = .plain) -> some View {
        Button(title) { plugin.performMenuAction(id); refresh += 1 }.buttonStyle(LevelButtonStyle(kind))
    }

    private func choice(_ title: String, rest: Bool) -> some View {
        Button(title) { choosesBreak = rest }
            .buttonStyle(LevelButtonStyle(choosesBreak == rest ? .ink : .plain))
            .accessibilityHint("The dial sets this")
            .accessibilityAddTraits(choosesBreak == rest ? .isSelected : [])
    }

    // MARK: The dial

    private static let red = LevelDialColors(face: Color(red: 0.886, green: 0.322, blue: 0.227), hub: Color(red: 0.812, green: 0.255, blue: 0.161), ink: Color(red: 0.29, green: 0.055, blue: 0.027))
    private static let gray = LevelDialColors(face: Color(red: 0.604, green: 0.596, blue: 0.565), hub: Color(red: 0.52, green: 0.514, blue: 0.486), ink: Color(white: 0.1))

    private var dial: some View {
        LevelDial(value: plugin.isActive ? plugin.left / 60 : Double(chosen), in: choosesBreak ? TomatoPlugin.breakRange : TomatoPlugin.workRange,
                  degrees: 6, every: 5, radius: 164, colors: resting ? Self.gray : Self.red, locked: plugin.isActive) {
            plugin.performMenuAction("\(choosesBreak ? "break" : "work")=\($0)")
            refresh += 1
        } hub: { EmptyView() }
        .accessibilityLabel(resting ? String(localized: "Minutes of break") : String(localized: "Minutes of work"))
        .accessibilityValue(reading)
        .padding(.top, 8)
        .frame(width: 400, height: 208, alignment: .top)
        .clipped()
    }
}
