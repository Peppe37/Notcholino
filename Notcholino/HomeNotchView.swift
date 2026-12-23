// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// The colors and sizes shared by the notch's pages and by its preview in Settings
enum NotchStyle {
    static let ink = Color(white: 0.95)
    static let secondary = Color(white: 0.71)
    static let card = Color(white: 0.09)
    static let raised = Color(white: 0.145)
    static let onInk = Color(white: 0.07)
    static let accent = Color(red: 0.486, green: 0.576, blue: 1)
    static let gap: CGFloat = 8
}

/// The first page of the notch: what is playing, what comes next, and every function, each started by one click
struct HomeNotchView: View {
    @ObservedObject var music: MusicManager
    let showsMusic: Bool
    let showsCalendar: Bool
    let showsTiles: Bool
    let openPage: (NotchTab) -> Void
    let openOptions: (String) -> Void
    @ObservedObject private var plugins = PluginManager.shared
    /// Bumped after a click so the new state shows at once, not at the next one-second refresh
    @State private var refresh = 0

    // MARK: Size (the notch needs it before the page is drawn)

    static let cardHeight: CGFloat = 104
    static let tileHeight: CGFloat = 76
    static let margin: CGFloat = 16

    static func columns(for count: Int) -> Int { min(6, max(4, count)) }

    /// Two rows at most, then the third one peeks out so it is clear that there is more
    static func tilesHeight(count: Int) -> CGFloat {
        guard count > 0 else { return 44 }
        let rows = (count + columns(for: count) - 1) / columns(for: count)
        if rows > 2 { return tileHeight * 2.4 + NotchStyle.gap * 2 }
        return tileHeight * CGFloat(rows) + NotchStyle.gap * CGFloat(rows - 1)
    }

    static func height(cards: Bool, tiles: Int?) -> CGFloat {
        let parts = [cards ? cardHeight : nil, tiles.map(tilesHeight)].compactMap { $0 }
        return 8 + parts.reduce(0, +) + NotchStyle.gap * CGFloat(max(parts.count - 1, 0)) + margin
    }

    var body: some View {
        VStack(spacing: NotchStyle.gap) {
            if showsMusic || showsCalendar {
                GeometryReader { geo in
                    let both = showsMusic && showsCalendar
                    HStack(spacing: NotchStyle.gap) {
                        if showsMusic {
                            MusicCard(music: music) { openPage(.music) }
                                .frame(width: both ? (geo.size.width - NotchStyle.gap) * 0.55 : geo.size.width)
                        }
                        if showsCalendar { NextEventCard { openPage(.calendar) } }
                    }
                }
                .frame(height: Self.cardHeight)
            }
            if showsTiles { tiles }
        }
        .padding(.top, 8)
        .padding(.horizontal, 12 + Self.margin)
        .padding(.bottom, Self.margin)
    }

    @ViewBuilder private var tiles: some View {
        let list = plugins.buttonPlugins
        if list.isEmpty {
            Button { SettingsRouter.shared.open(.add) } label: {
                Label("Add functions", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(NotchStyle.ink)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(NotchStyle.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        } else {
            let columns = Array(repeating: GridItem(.flexible(), spacing: NotchStyle.gap), count: Self.columns(for: list.count))
            // Countdowns and states are read again every second
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let _ = refresh
                let grid = LazyVGrid(columns: columns, spacing: NotchStyle.gap) {
                    ForEach(list, id: \.pluginIdentifier) { plugin in
                        FunctionTile(plugin: plugin, start: { start(plugin) }, options: { openOptions(plugin.pluginIdentifier) })
                    }
                }
                if list.count > 12 { ScrollView(.vertical, showsIndicators: false) { grid } } else { grid }
            }
            .frame(height: Self.tilesHeight(count: list.count))
        }
    }

    private func start(_ plugin: NotcholinoPlugin) {
        guard let quick = PluginShortcutAction.quick(for: plugin) else { return openOptions(plugin.pluginIdentifier) }
        quick.perform(on: plugin, open: openOptions)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { refresh += 1 }
    }
}

// MARK: - One function

/// A click starts or stops it. Its options are behind the small button in the corner; a function with nothing to switch on opens them itself.
private struct FunctionTile: View {
    let plugin: NotcholinoPlugin
    let start: () -> Void
    let options: () -> Void
    @State private var hovered = false

    var body: some View {
        let look = FunctionLook(plugin)
        let hasOptions = look.quick != nil && !plugin.responds(to: #selector(NotcholinoPlugin.controlCenterButtonTapped))
        let ink = look.filled ? NotchStyle.onInk : NotchStyle.ink
        let quiet = look.filled ? Color(white: 0.29) : NotchStyle.secondary
        Button(action: start) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: look.icon).font(.system(size: 16, weight: .medium)).frame(height: 20)
                Spacer(minLength: 4)
                Text(plugin.pluginName).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(look.status).font(.system(size: 11)).monospacedDigit().lineLimit(1).foregroundStyle(quiet)
            }
            .foregroundStyle(ink)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: HomeNotchView.tileHeight)
            .background(look.filled ? NotchStyle.ink : (hovered ? Color(white: 0.2) : NotchStyle.raised),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(look.status)
        .accessibilityLabel(plugin.pluginName)
        .accessibilityValue(look.status)
        .accessibilityAddTraits(look.filled ? .isSelected : [])
        .overlay(alignment: .topTrailing) {
            if hasOptions {
                Button(action: options) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(quiet)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("\(plugin.pluginName) options")
                .accessibilityLabel("\(plugin.pluginName) options")
            }
        }
        .onHover { hovered = $0 }
        .contextMenu { Button("Options", action: options) }
        .animation(.easeOut(duration: 0.15), value: look.filled)
        .animation(.easeOut(duration: 0.12), value: hovered)
    }
}

/// How a function presents itself: its icon, the line under its name, and whether it is lit
struct FunctionLook {
    let icon: String
    let status: String
    let filled: Bool
    let quick: PluginShortcutAction?

    init(_ plugin: NotcholinoPlugin) {
        let icon = plugin.controlCenterIcon
        self.icon = NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil ? "puzzlepiece.extension" : icon
        quick = PluginShortcutAction.quick(for: plugin)
        let reading = plugin.controlCenterLabel ?? ""
        // A reading (a temperature, a charge) is always "active": it is a number to look at, not something that is on
        filled = plugin.isActive && reading.isEmpty
        status = PluginPreferences.status(reading: reading, text: plugin.statusText, active: plugin.isActive, idle: quick?.idle)
    }
}

/// A press is a small step back, nothing more
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Music

private struct MusicCard: View {
    @ObservedObject var music: MusicManager
    let open: () -> Void
    @ObservedObject private var permissions = PermissionsManager.shared

    private var hasTrack: Bool { music.activePlayer != "None" && !music.trackName.isEmpty }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: open) {
                ZStack {
                    NotchStyle.raised
                    if hasTrack, let art = music.albumArt {
                        Image(nsImage: art).resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note").font(.system(size: 22)).foregroundStyle(NotchStyle.secondary)
                    }
                }
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .help("Open the player")
            .accessibilityLabel("Open the player")

            VStack(alignment: .leading, spacing: 4) {
                if !hasTrack, let blocked = permissions.blockedPlayer {
                    title("\(blocked.name) needs permission")
                    AuthorizeButton(title: blocked.state == .denied ? "Open Settings" : "Authorize") {
                        permissions.requestAutomation(bundleID: blocked.bundleID)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        title(hasTrack ? music.trackName : "Nothing playing")
                        Text(hasTrack ? music.artistName : "Open Spotify or Music")
                            .font(.system(size: 12)).foregroundStyle(NotchStyle.secondary).lineLimit(1)
                    }
                    if hasTrack { controls }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .background(NotchStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(NotchStyle.ink).lineLimit(1)
    }

    private var controls: some View {
        HStack(spacing: 4) {
            side("backward.fill", "Previous") { music.previousTrack() }
            Button { music.playPause() } label: {
                Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(NotchStyle.onInk)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                    .background(NotchStyle.ink, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
            side("forward.fill", "Next") { music.nextTrack() }
        }
        .padding(.leading, -8)
    }

    private func side(_ icon: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(NotchStyle.ink)
                .frame(width: 36, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
    }
}

// MARK: - What comes next

private struct NextEventCard: View {
    let open: () -> Void
    @EnvironmentObject private var calendar: CalendarManager
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    Spacer()
                    Image(systemName: "calendar").font(.system(size: 13)).accessibilityHidden(true)
                }
                .font(.system(size: 12))
                .foregroundStyle(NotchStyle.secondary)
                Spacer(minLength: 0)
                content(now: context.date)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(NotchStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        if !calendar.hasAccess {
            title("Calendar access needed")
            AuthorizeButton(title: permissions.calendar == .denied ? "Open Settings" : "Authorize") { permissions.requestCalendar() }
                .padding(.top, 6)
        } else {
            let left = calendar.todayEvents.filter { !$0.isAllDay && $0.endDate > now }
            let reminders = calendar.showsReminders && calendar.hasRemindersAccess ? calendar.todayReminders : []
            if let next = left.first {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        title(next.title ?? "Event")
                        Text(Self.when(start: next.startDate, end: next.endDate, now: now, clock: calendar.formatTime))
                            .font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(NotchStyle.accent).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let meeting = MeetingLink.find(in: next), next.startDate.timeIntervalSince(now) < 10 * 60 {
                        AuthorizeButton(title: "Join") { NSWorkspace.shared.open(meeting.url) }
                            .help("Join the \(meeting.service) meeting")
                    }
                }
                Spacer(minLength: 0)
                line(left.count > 1 ? "Then \(left[1].title ?? "event") at \(calendar.formatTime(left[1].startDate))"
                     : (reminders.isEmpty ? "Nothing after that" : Self.count(reminders.count)))
            } else if let first = reminders.first {
                title(first.title ?? "Reminder")
                line(calendar.dueTime(of: first).map { "Due at \($0)" } ?? (calendar.isOverdue(first) ? "Overdue" : "Due today"))
                Spacer(minLength: 0)
                line(reminders.count > 1 ? "\(Self.count(reminders.count - 1)) more" : "No more events today")
            } else {
                title(calendar.todayEvents.first(where: \.isAllDay)?.title ?? "No more events today")
                line("The rest of the day is free")
            }
        }
    }

    private static func count(_ n: Int) -> String { "\(n) reminder\(n == 1 ? "" : "s")" }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(NotchStyle.ink).lineLimit(1)
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(NotchStyle.secondary).lineLimit(1)
    }

    /// "11:00, in 18 minutes", or "Now, until 12:00"
    static func when(start: Date, end: Date, now: Date, clock: (Date) -> String) -> String {
        if start <= now { return "Now, until \(clock(end))" }
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes < 60 { return "\(clock(start)), in \(minutes) minute\(minutes == 1 ? "" : "s")" }
        let hours = Int((Double(minutes) / 60).rounded())
        return "\(clock(start)), in \(hours) hour\(hours == 1 ? "" : "s")"
    }
}

// MARK: - The icons at the top

/// The pages, beside the hardware notch: the app's own on its left, extensions and Settings on its right.
/// They sit against the notch, so they stay under the pointer when a page is narrower than the first one.
struct NotchBar: View {
    struct Entry: Identifiable {
        let id: NotchTab
        let icon: String
        let name: String
        var badge = 0
    }

    let left: [Entry]
    let right: [Entry]
    let shown: NotchTab?
    let middle: CGFloat
    let height: CGFloat
    let select: (NotchTab) -> Void

    static let edge: CGFloat = 10

    static func pitch(_ count: Int) -> CGFloat { min(32, 224 / CGFloat(max(count, 1))) }

    /// The narrowest notch that still holds every icon
    static func width(left: Int, right: Int, middle: CGFloat) -> CGFloat {
        let side = max(CGFloat(left) * pitch(left), CGFloat(right + 1) * pitch(right + 1))
        return middle + 2 * (side + edge + 12 + 12)
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) { ForEach(left) { button($0, count: left.count) } }
                .frame(maxWidth: .infinity, alignment: .trailing)
            Color.clear.frame(width: middle + Self.edge * 2)
            HStack(spacing: 0) {
                ForEach(right) { button($0, count: right.count + 1) }
                BarButton(icon: "gearshape", name: "Settings", selected: false, badge: 0, width: Self.pitch(right.count + 1)) {
                    SettingsRouter.shared.open(.notch)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
    }

    private func button(_ entry: Entry, count: Int) -> some View {
        BarButton(icon: entry.icon, name: entry.name, selected: shown == entry.id, badge: entry.badge, width: Self.pitch(count)) { select(entry.id) }
    }
}

private struct BarButton: View {
    let icon: String
    let name: String
    let selected: Bool
    let badge: Int
    let width: CGFloat
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected || hovered ? NotchStyle.ink : NotchStyle.secondary)
                .frame(width: min(width - 2, 30), height: 26)
                .background(selected ? NotchStyle.raised : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text("\(badge)").font(.system(size: 9, weight: .bold)).monospacedDigit()
                            .foregroundStyle(NotchStyle.onInk)
                            .padding(.horizontal, 3).frame(minWidth: 13, minHeight: 13)
                            .background(NotchStyle.ink, in: Capsule())
                    }
                }
                .frame(width: width, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hovered = $0 }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityValue(badge > 0 ? "\(badge)" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
