// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// The sizes of the notch's pages, which are all as wide as each other. Its colors and typeface are in Level.swift, shared with plugins.
enum NotchStyle {
    static var ink: Color { Level.ink }
    static var secondary: Color { Level.secondary }
    static var card: Color { Level.card }
    static var raised: Color { Level.raised }
    static let onInk = Level.onInk
    static var accent: Color { Level.accent }
    static let gap: CGFloat = 10
    static let margin: CGFloat = 20
    /// What a page draws in: 720 by 208 points
    static let pageWidth: CGFloat = 720
    static let pageHeight: CGFloat = 208
    /// With the margins and the curves of the notch's sides
    static let notchWidth: CGFloat = pageWidth + (margin + 12) * 2
    static let fullHeight: CGFloat = 8 + pageHeight + margin
}

extension View {
    /// Where a page sits under the icons
    func pageMargins() -> some View {
        frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.horizontal, 12 + NotchStyle.margin)
            .padding(.bottom, NotchStyle.margin)
    }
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
    static let tileHeight: CGFloat = 84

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
        return 8 + parts.reduce(0, +) + NotchStyle.gap * CGFloat(max(parts.count - 1, 0)) + NotchStyle.margin
    }

    var body: some View {
        VStack(spacing: NotchStyle.gap) {
            if showsMusic || showsCalendar {
                GeometryReader { geo in
                    let both = showsMusic && showsCalendar
                    HStack(spacing: NotchStyle.gap) {
                        if showsMusic {
                            MusicCard(music: music) { openPage(.music) }
                                .frame(width: both ? (geo.size.width - NotchStyle.gap) * 0.563 : geo.size.width)
                        }
                        if showsCalendar { NextEventCard { openPage(.calendar) } }
                    }
                }
                .frame(height: Self.cardHeight)
            }
            if showsTiles { tiles }
        }
        .pageMargins()
    }

    @ViewBuilder private var tiles: some View {
        let list = plugins.buttonPlugins
        if list.isEmpty {
            Button { SettingsRouter.shared.open(.add) } label: {
                Label("Add functions", systemImage: "plus")
                    .font(Level.font(14, .semibold))
                    .foregroundStyle(NotchStyle.ink)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(NotchStyle.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                        FunctionTile(plugin: plugin, start: { start(plugin) }, options: { openOptions(plugin.pluginIdentifier) }, act: { act($0, on: plugin) })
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

    private func act(_ id: String, on plugin: NotcholinoPlugin) {
        plugin.performMenuAction(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { refresh += 1 }
    }
}

// MARK: - One function

/// A click starts or stops it, and its glass fills. Its options are behind the small button that shows under the pointer; a function
/// with nothing to switch on opens them itself.
private struct FunctionTile: View {
    let plugin: NotcholinoPlugin
    let start: () -> Void
    let options: () -> Void
    let act: (String) -> Void
    @State private var hovered = false

    var body: some View {
        let look = FunctionLook(plugin)
        let hasOptions = look.quick != nil && !plugin.responds(to: #selector(NotcholinoPlugin.controlCenterButtonTapped))
        Button(action: start) {
            Glass(level: look.level, moving: look.moving, wave: 3, length: 60, empty: hovered ? NotchStyle.raised : NotchStyle.card) {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: look.icon).symbolRenderingMode(.monochrome).font(.system(size: 16, weight: .medium)).frame(height: 20)
                    Spacer(minLength: 0)
                    Text(plugin.pluginName).font(Level.font(14, .semibold)).lineLimit(1)
                    Text(look.status).font(Level.font(12)).lineLimit(1).minimumScaleFactor(0.85)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: HomeNotchView.tileHeight)
            }
        }
        .buttonStyle(PressStyle())
        .help(look.status)
        .accessibilityLabel(plugin.pluginName)
        .accessibilityValue(look.status)
        .accessibilityAddTraits(look.running ? .isSelected : [])
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
            if hasOptions {
                Button(action: options) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        // The surface may be above or below it
                        .foregroundStyle(look.level > 0.8 ? Level.onLiquid : NotchStyle.ink)
                        .frame(width: 36, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .opacity(hovered ? 1 : 0)
                .help("\(plugin.pluginName) options")
                .accessibilityLabel("\(plugin.pluginName) options")
            }
            if let own = OwnAction(plugin) {
                Button { act(own.id) } label: {
                    own.image
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NotchStyle.ink)
                        .frame(width: 28, height: 28)
                        // Its own ground, so it reads whatever the surface behind it does
                        .background(hovered ? NotchStyle.card : NotchStyle.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help(own.title)
                .accessibilityLabel(own.title)
            }
            }
        }
        .onHover { hovered = $0 }
        .contextMenu { Button("Options", action: options) }
        .animation(.easeOut(duration: 0.12), value: hovered)
    }
}

/// The one thing a plugin offers to do straight from its button (`controlCenterAction`)
private struct OwnAction {
    let id: String
    let title: String
    let image: Image

    init?(_ plugin: NotcholinoPlugin) {
        guard let own = plugin.controlCenterAction, let id = own["id"] as? String, let title = own["title"] as? String else { return nil }
        self.id = id
        self.title = translated(title)
        if let drawn = own["image"] as? NSImage { image = Image(nsImage: drawn) } else { image = Image(systemName: own["icon"] as? String ?? "plus") }
    }
}

/// How a function presents itself: its icon, the line under its name, and how full its glass is
struct FunctionLook {
    let icon: String
    let status: String
    let reading: String
    let running: Bool
    let level: Double
    let moving: Bool
    let quick: PluginShortcutAction?

    init(_ plugin: NotcholinoPlugin) {
        let icon = plugin.controlCenterIcon
        self.icon = NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil ? "puzzlepiece.extension" : icon
        quick = PluginShortcutAction.quick(for: plugin)
        reading = plugin.controlCenterLabel ?? ""
        // A reading (a temperature, a charge) is always "active": it is a number to look at, not something that is on
        running = plugin.isActive && reading.isEmpty
        level = PluginPreferences.level(own: plugin.controlCenterLevel, reading: reading, active: plugin.isActive)
        moving = level < 1 && (plugin.controlCenterLevelMoves ?? plugin.isActive)
        status = PluginPreferences.status(reading: reading, text: translated(plugin.statusText), active: plugin.isActive, idle: quick?.idle ?? (plugin.pluginIdentifier == "mirror" ? String(localized: "Look") : nil))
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

/// The song fills the card with the color of its cover. A click opens the player, a drag moves in the song.
private struct MusicCard: View {
    @ObservedObject var music: MusicManager
    let open: () -> Void
    @ObservedObject private var permissions = PermissionsManager.shared
    @AppStorage("npGradient") private var gradient = true
    @AppStorage("npRecord")   private var record = false
    @GestureState private var dragged: Double?
    /// The end of a drag is not a click
    @State private var lastDrag = Date.distantPast

    private var line: String {
        guard music.hasTrack else { return String(localized: "Open Spotify or Music") }
        // While it moves, where it is going
        return dragged.map { String(localized: "\(music.formatTime($0 * music.trackDuration)) of \(music.formatTime(music.trackDuration))") } ?? music.artistName
    }

    var body: some View {
        let look = music.songColor
        GeometryReader { geo in
            Glass(level: dragged ?? music.level, edge: .leading, moving: music.isPlaying, color: look.fill, onColor: look.on,
                  fill: gradient ? music.songGradient : nil, animated: dragged == nil) {
                HStack(spacing: 14) {
                    Color.clear.frame(width: 80, height: 80)
                    if !music.hasTrack, let blocked = permissions.blockedPlayer {
                        VStack(alignment: .leading, spacing: 6) {
                            title(String(localized: "\(blocked.name) needs permission"))
                            AuthorizeButton(title: blocked.state == .denied ? String(localized: "Open Settings") : String(localized: "Authorize")) {
                                permissions.requestAutomation(bundleID: blocked.bundleID)
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            title(music.hasTrack ? music.trackName : String(localized: "Nothing playing"))
                            Text(line).font(Level.font(14)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if music.hasTrack {
                        Button { music.playPause() } label: {
                            Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 48, height: 80)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(music.isPlaying ? String(localized: "Pause") : String(localized: "Play"))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .overlay(alignment: .leading) {
                Group {
                    if record, music.hasTrack {
                        SpinningCover(image: music.albumArt, size: 80, playing: music.isPlaying, style: .record)
                    } else {
                        CoverArt(image: music.hasTrack ? music.albumArt : nil, size: 80, radius: 10)
                    }
                }
                .padding(.leading, 12)
                .allowsHitTesting(false)
            }
            .onTapGesture { if Date().timeIntervalSince(lastDrag) > 0.3 { open() } }
            .dragsSong(music, width: geo.size.width, dragged: $dragged)
        }
        .onChange(of: dragged) { old, new in if old != nil, new == nil { lastDrag = Date() } }
        .help(music.canSeek ? String(localized: "Click to open the player, drag to move in the song") : String(localized: "Open the player"))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: String(localized: "Open the player"), open)
        .accessibilityAction(named: String(localized: "Forward 15 seconds")) { if music.canSeek { music.seek(to: min(music.trackPosition + 15, music.trackDuration)) } }
        .accessibilityAction(named: String(localized: "Back 15 seconds")) { if music.canSeek { music.seek(to: max(music.trackPosition - 15, 0)) } }
    }

    private func title(_ text: String) -> some View { Text(text).font(Level.font(18, .semibold)).lineLimit(1) }
}

// MARK: - What comes next

/// The day fills up to now
private struct NextEventCard: View {
    let open: () -> Void
    @EnvironmentObject private var calendar: CalendarManager
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let now = context.date
            let hour = now.timeIntervalSince(Calendar.current.startOfDay(for: now)) / 3600
            Glass(level: calendar.hasAccess ? DayRibbon(events: []).level(at: hour) : 0, edge: .leading, color: Level.calm, onColor: Level.ink) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(now, format: .dateTime.weekday(.abbreviated).day()).font(Level.font(14))
                    Spacer(minLength: 0)
                    content(now: now)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .onTapGesture(perform: open)
            .help("Open the day")
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: String(localized: "Open the day"), open)
        }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        if !calendar.hasAccess {
            HStack {
                title(String(localized: "Your next event"))
                Spacer(minLength: 8)
                AuthorizeButton(title: permissions.calendar == .denied ? String(localized: "Open Settings") : String(localized: "Allow")) { permissions.requestCalendar() }
            }
        } else {
            let left = calendar.todayEvents.filter { !$0.isAllDay && $0.endDate > now }
            let reminders = calendar.showsReminders && calendar.hasRemindersAccess ? calendar.todayReminders : []
            if let next = left.first {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        title(next.title ?? String(localized: "Event"))
                        line(Self.when(start: next.startDate, end: next.endDate, now: now, clock: calendar.formatTime))
                    }
                    Spacer(minLength: 0)
                    if let meeting = MeetingLink.find(in: next), next.startDate.timeIntervalSince(now) < 10 * 60 {
                        Button("Join") { NSWorkspace.shared.open(meeting.url) }
                            .buttonStyle(LevelButtonStyle(.accent, height: 32))
                            .fixedSize()
                            .help("Join the \(meeting.service) meeting")
                    }
                }
            } else if let first = reminders.first {
                title(first.title ?? String(localized: "Reminder"))
                line((calendar.dueTime(of: first).map { String(localized: "Due at \($0)") } ?? (calendar.isOverdue(first) ? String(localized: "Overdue") : String(localized: "Due today")))
                     + (reminders.count > 1 ? String(localized: ", and \(reminders.count - 1) more") : ""))
            } else {
                title(calendar.todayEvents.first(where: \.isAllDay)?.title ?? String(localized: "No more events"))
                line(String(localized: "The rest of the day is free"))
            }
        }
    }

    private func title(_ text: String) -> some View { Text(text).font(Level.font(18, .semibold)).lineLimit(1) }
    private func line(_ text: String) -> some View { Text(text).font(Level.font(14)).lineLimit(1) }

    /// "11:00, in 18 minutes", or "Now, until 12:00"
    static func when(start: Date, end: Date, now: Date, clock: (Date) -> String) -> String {
        if start <= now { return String(localized: "Now, until \(clock(end))") }
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes < 60 { return minutes == 1 ? String(localized: "\(clock(start)), in 1 minute") : String(localized: "\(clock(start)), in \(minutes) minutes") }
        let hours = Int((Double(minutes) / 60).rounded())
        return hours == 1 ? String(localized: "\(clock(start)), in 1 hour") : String(localized: "\(clock(start)), in \(hours) hours")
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
                BarButton(icon: "gearshape", name: String(localized: "Settings"), selected: false, badge: 0, width: Self.pitch(right.count + 1)) {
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
