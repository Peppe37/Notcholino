// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The liquid of a song: the color of its cover, made light enough to write on in a dark shade of itself
struct SongColor: Equatable {
    var fill = Level.ink
    var on = Level.onInk

    init(_ cover: Color) {
        guard let c = NSColor(cover).usingColorSpace(.sRGB) else { return }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // A cover with no color to speak of gets paper, not a muddy tint
        guard s > 0.12, b > 0.06 else { return }
        // The average of a cover is always duller than what the eye remembers of it
        s = min(max(s * 1.25, 0.35), 0.62)
        b = max(b, 0.9)
        var made = NSColor(hue: h, saturation: s, brightness: b, alpha: 1)
        // Dark text must read on it: 6 to 1 is comfortable at the smallest size used
        while Self.light(made) < 0.29, s > 0.1 {
            s -= 0.05; b = min(b + 0.02, 1)
            made = NSColor(hue: h, saturation: s, brightness: b, alpha: 1)
        }
        fill = Color(nsColor: made)
        on = Color(hue: Double(h), saturation: 0.75, brightness: 0.13)
    }

    /// Relative luminance (WCAG)
    static func light(_ color: NSColor) -> CGFloat {
        guard let c = color.usingColorSpace(.sRGB) else { return 0 }
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }
}

extension MusicManager {
    /// A track is known (playing or paused)
    var hasTrack: Bool { activePlayer != "None" && !trackName.isEmpty }
    /// How far along the song is. A live stream has no end, so it is simply full.
    var level: Double {
        guard hasTrack else { return 0 }
        return trackDuration > 0 ? min(max(trackPosition / trackDuration, 0), 1) : 1
    }
    var songColor: SongColor { SongColor(primaryColor) }
    /// The liquid in the colors of the cover, along the whole song: the further it goes, the more of them show.
    /// Nothing for a cover in black and white.
    var songGradient: AnyShapeStyle? {
        guard let first = coverHues.first else { return nil }
        func pale(_ hue: Double) -> Color { Color(hue: hue, saturation: 0.18, brightness: 1) }
        var colors: [Color] = []
        for (i, c) in coverHues.enumerated() {
            if i > 0 {
                let apart = abs(c.hue - coverHues[i - 1].hue)
                // Colors facing each other mix into grey: they meet in a light one instead
                if min(apart, 1 - apart) > 0.25 { colors.append(pale(coverHues[i - 1].hue)) }
            }
            colors.append(SongColor(Color(hue: c.hue, saturation: c.saturation, brightness: c.brightness)).fill)
        }
        // One color alone goes to a paler shade of itself
        if colors.count == 1 { colors.append(pale(first.hue)) }
        return AnyShapeStyle(LinearGradient(gradient: Gradient(colors: colors), startPoint: .leading, endPoint: .trailing))
    }
    var canSeek: Bool { hasTrack && trackDuration > 0 }
}

extension View {
    /// Drag anywhere to move in the song. Absolute, like the surface itself: the song goes where the pointer is.
    func dragsSong(_ music: MusicManager, width: CGFloat, dragged: GestureState<Double?>) -> some View {
        func share(_ value: DragGesture.Value) -> Double { min(max(value.location.x / max(width, 1), 0), 1) }
        return simultaneousGesture(
            DragGesture(minimumDistance: 4)
                .updating(dragged) { value, state, _ in state = share(value) }
                .onEnded { if music.canSeek { music.seek(to: share($0) * music.trackDuration) } },
            including: music.canSeek ? .all : .subviews)
    }
}

/// The cover of what is playing, or a note where there is none
struct CoverArt: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        ZStack {
            Level.raised
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.28)).foregroundStyle(Level.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// The song fills the notch. Drag anywhere to move in it.
struct NowPlayingNotchView: View {
    @ObservedObject var music: MusicManager

    @AppStorage("npLeftAccessory")  private var leftAccessory  = "shuffle"
    @AppStorage("npRightAccessory") private var rightAccessory = "repeat"
    @ObservedObject private var spotify = SpotifyAuth.shared
    @ObservedObject private var permissions = PermissionsManager.shared
    @AppStorage("npGradient") private var gradient = true
    @AppStorage("npRecord")   private var record = false
    /// Where the pointer is, from 0 to 1, while it drags
    @GestureState private var dragged: Double?

    private var canSeek: Bool { music.canSeek }
    private var position: Double { dragged.map { $0 * music.trackDuration } ?? music.trackPosition }

    var body: some View {
        let look = music.songColor
        GeometryReader { geo in
            Group {
                if record { deck } else { filled(geo.size, look) }
            }
            .dragsSong(music, width: geo.size.width, dragged: $dragged)
            .overlay(alignment: .topTrailing) { styleButton(look) }
        }
        .frame(height: NotchStyle.pageHeight)
        .pageMargins()
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: String(localized: "Forward 15 seconds")) { if canSeek { music.seek(to: min(music.trackPosition + 15, music.trackDuration)) } }
        .accessibilityAction(named: String(localized: "Back 15 seconds")) { if canSeek { music.seek(to: max(music.trackPosition - 15, 0)) } }
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: 0) {
            words.padding(.trailing, 36)
            Spacer(minLength: 0)
            if music.hasTrack { bottom }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func filled(_ size: CGSize, _ look: SongColor) -> some View {
        Glass(level: dragged ?? music.level, edge: .leading, moving: music.isPlaying, wave: 6, length: 110, color: look.fill, onColor: look.on,
              fill: gradient ? music.songGradient : nil, animated: dragged == nil) {
            HStack(spacing: 24) {
                Color.clear.frame(width: 168, height: 168)
                column
            }
            .padding(20)
            .frame(width: size.width, height: size.height)
        }
        .overlay(alignment: .leading) { cover.padding(.leading, 20) }
    }

    /// The record on its turntable: the arm tells how far the song is
    private var deck: some View {
        HStack(spacing: 16) {
            Button(action: openPlayer) {
                TurntableDeck(image: music.hasTrack ? music.albumArt : nil, playing: music.isPlaying, level: music.hasTrack ? dragged ?? music.level : nil)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .disabled(!music.hasTrack)
            .help("Open the player")
            .accessibilityLabel("Open the player")
            column.padding(.vertical, 20).padding(.trailing, 20)
        }
        .foregroundStyle(Level.ink)
        .frame(height: NotchStyle.pageHeight)
        .background(Level.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// From the song that fills the page to the turntable, and back
    private func styleButton(_ look: SongColor) -> some View {
        Button { record.toggle() } label: {
            Image(systemName: record ? "square.lefthalf.filled" : "opticaldisc").font(.system(size: 15, weight: .medium))
                .foregroundStyle(Level.ink).frame(width: 32, height: 32)
                .background(record ? Level.raised : .black, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .padding(14)
        .help(record ? String(localized: "Fill the page with the song") : String(localized: "Turntable"))
        .accessibilityLabel(record ? String(localized: "Fill the page with the song") : String(localized: "Turntable"))
    }

    @ViewBuilder private var words: some View {
        if !music.hasTrack, let blocked = permissions.blockedPlayer {
            // A player is open but Notcholino isn't allowed to read it yet
            title(String(localized: "\(blocked.name) needs permission"))
            AuthorizeButton(title: blocked.state == .denied ? String(localized: "Open Settings") : String(localized: "Authorize")) { permissions.requestAutomation(bundleID: blocked.bundleID) }
                .padding(.top, 8)
        } else {
            title(music.hasTrack ? music.trackName : String(localized: "Nothing playing"))
            Text(music.hasTrack ? music.artistName : String(localized: "Open Spotify or Music")).font(Level.font(17)).lineLimit(1)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(Level.font(34, .semibold)).kerning(-0.6).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var bottom: some View {
        ZStack {
            HStack {
                Text(music.trackDuration > 0 ? music.formatTime(position) : String(localized: "Live"))
                Spacer()
                if music.trackDuration > 0 { Text(music.formatTime(music.trackDuration)) }
            }
            .font(Level.font(17))
            HStack(spacing: 4) {
                accessory(leftAccessory)
                control("backward.end.fill", String(localized: "Previous"), 18) { music.previousTrack() }
                Button { music.playPause() } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(Level.ink)
                        .frame(width: 48, height: 48)
                        .background(.black, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(music.isPlaying ? String(localized: "Pause") : String(localized: "Play"))
                control("forward.end.fill", String(localized: "Next"), 18) { music.nextTrack() }
                accessory(rightAccessory)
            }
        }
        .frame(height: 48)
        .padding(.bottom, -8)
    }

    private var cover: some View {
        Button(action: openPlayer) {
            CoverArt(image: music.hasTrack ? music.albumArt : nil, size: 168, radius: 12)
        }
        .buttonStyle(PressStyle())
        .disabled(!music.hasTrack)
        .help("Open the player")
        .accessibilityLabel("Open the player")
    }

    private func control(_ icon: String, _ name: String, _ size: CGFloat, on: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold)).opacity(on ? 1 : 0.55)
                .frame(width: 40, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(name)
        .accessibilityLabel(name)
    }

    @ViewBuilder private func accessory(_ type: String) -> some View {
        // Shuffle, repeat and like only exist for Spotify and Music
        if music.isGenericSource && type != "devices" {
            EmptyView()
        } else {
            switch type {
            case "shuffle":
                control("shuffle", music.isShuffleEnabled ? String(localized: "Shuffle is on") : String(localized: "Shuffle"), 14, on: music.isShuffleEnabled) {
                    music.toggleShuffle(); music.isShuffleEnabled.toggle()
                }
            case "repeat":
                control("repeat", music.isRepeatEnabled ? String(localized: "Repeat is on") : String(localized: "Repeat"), 14, on: music.isRepeatEnabled) {
                    music.toggleRepeat(); music.isRepeatEnabled.toggle()
                }
            case "like":
                // Likes on Spotify go through the Web API: connect first
                if music.activePlayer == "Spotify" && !spotify.isConnected {
                    control("heart", String(localized: "Connect Spotify to like songs"), 14, on: false) { if !spotify.clientID.isEmpty { spotify.connect() } }
                } else {
                    control(music.isLiked ? "heart.fill" : "heart", music.isLiked ? String(localized: "Liked") : String(localized: "Like"), 14, on: music.isLiked) {
                        music.toggleLike(); music.isLiked.toggle()
                    }
                }
            case "devices":
                control("airplayaudio", String(localized: "Devices"), 14, on: false) { music.toggleAirPlay() }
            default: EmptyView()
            }
        }
    }

    private func openPlayer() {
        guard !music.activeBundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: music.activeBundleID) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }
}
