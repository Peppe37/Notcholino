// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import AppKit
import SwiftUI
import Combine

final class MusicManager: NSObject, ObservableObject {

    @Published var trackName:    String   = ""
    @Published var artistName:   String   = ""
    @Published var albumArt:     NSImage? = nil
    @Published var isPlaying:    Bool     = false { didSet { updateTickTimer() } }
    @Published var activePlayer: String   = "None"
    @Published var trackDuration: Double  = 0
    @Published var trackPosition: Double  = 0
    @Published var isShuffleEnabled: Bool = false
    @Published var isRepeatEnabled:  Bool = false
    @Published var isLiked:          Bool = false
    /// True when what is shown comes from the system "Now Playing" (a browser tab, another player...) rather
    /// than from Spotify or Music: those have no shuffle, repeat or like, and are controlled through the system
    @Published var isGenericSource:  Bool = false
    /// Bundle id of the app playing, so a click on the song can bring it to the front
    @Published var activeBundleID:   String = ""
    private var spotifyTrackURI = ""

    private struct ScriptInfo {
        var player, name, artist: String
        var duration, position: Double
        var artURL: String
        var shuffle, repeating: Bool
        var loved, uri: String
        var playing: Bool
    }
    /// The two sources: what Spotify and Music say of themselves, and what the system reports for everything
    private var scriptInfo: ScriptInfo?
    private var systemInfo: SystemNowPlaying?
    private var systemCancellable: AnyCancellable?
    private var identity = ""
    private var lastArtworkKey = 0
    private var hold = SeekHold()

    private var pollTimer: Timer?
    private var tickTimer: Timer?
    private var isFetching    = false
    private var lastTrackName = ""

    /// Bundle ids of the players we can read
    private static let playerBundleIDs = ["com.spotify.client", "com.apple.Music"]
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    override init() {
        super.init()
        fetchNowPlaying()

        systemCancellable = SystemNowPlayingMonitor.shared.$current
            .receive(on: DispatchQueue.main)
            .sink { [weak self] info in
                self?.systemInfo = info
                self?.recompute()
            }

        // Refresh when a player says something changed, instead of polling to find out
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            let token = distributed.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                self?.fetchNowPlaying()
            }
            observers.append((distributed, token))
        }
        // ...and when a player is opened or quit
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let token = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let id = app?.bundleIdentifier, Self.playerBundleIDs.contains(id) else { return }
                self?.fetchNowPlaying()
            }
            observers.append((workspace, token))
        }
    }

    deinit {
        pollTimer?.invalidate()
        tickTimer?.invalidate()
        observers.forEach { $0.center.removeObserver($0.token) }
    }

    /// One question at a time, never on the main thread
    private static let playerQueue = DispatchQueue(label: "com.giuseppe.Notcholino.player", qos: .userInitiated)

    /// True when Spotify or Music is open: with neither, there is nothing to ask
    private var isAnyPlayerRunning: Bool {
        Self.playerBundleIDs.contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    }

    /// Next safety poll (position drift, missed notifications): only while a player is open
    private func schedulePoll() {
        DispatchQueue.main.async {
            self.pollTimer?.invalidate()
            self.pollTimer = nil
            guard self.isAnyPlayerRunning else { return }
            let interval: TimeInterval = self.isPlaying ? 3 : 8
            self.pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                self?.fetchNowPlaying()
            }
        }
    }

    /// The 1 s position tick only runs while something is playing
    private func updateTickTimer() {
        if isPlaying, tickTimer == nil {
            tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.trackPosition = min(self.trackPosition + 1.0, self.trackDuration)
            }
        } else if !isPlaying {
            tickTimer?.invalidate()
            tickTimer = nil
        }
    }

    // MARK: - Fetch track info

    func fetchNowPlaying() {
        guard !isFetching else { return }

        guard isAnyPlayerRunning else {
            DispatchQueue.main.async {
                self.scriptInfo = nil
                self.recompute()
            }
            schedulePoll()
            return
        }
        isFetching = true

        // Default player preference: 0 auto, 1 Music, 2 Spotify
        let preferred = UserDefaults.standard.integer(forKey: "npPlayer")
        let ask: [PlayerEvents.Player] = preferred == 1 ? [.music] : preferred == 2 ? [.spotify] : [.spotify, .music]

        Self.playerQueue.async { [weak self] in
            // Whatever is playing wins, then what is paused
            let songs = ask.compactMap { PlayerEvents($0)?.song() }
            let song = songs.first(where: \.playing) ?? songs.first
            guard let self else { return }
            self.isFetching = false
            self.schedulePoll()
            let info = song.map {
                ScriptInfo(player: $0.player.rawValue, name: $0.name, artist: $0.artist, duration: $0.duration, position: $0.position, artURL: $0.artURL,
                           shuffle: $0.shuffle, repeating: $0.repeating, loved: $0.player == .spotify ? "unknown" : $0.loved ? "true" : "false", uri: $0.uri, playing: $0.playing)
            }
            DispatchQueue.main.async {
                self.scriptInfo = info
                self.recompute()
            }
        }
    }

    // MARK: - Choosing and showing the source

    /// Spotify and Music are asked directly, which gives more (shuffle, repeat, likes). Anything else
    /// comes from the system. When both report something, the system's pick wins unless it is Spotify or Music.
    private func shouldUseSystem() -> Bool {
        guard SystemNowPlayingMonitor.shared.isEnabled, let sys = systemInfo else { return false }
        if Self.playerBundleIDs.contains(sys.appBundleID) { return scriptInfo == nil }
        return sys.playing || scriptInfo == nil
    }

    private func recompute() {
        if shouldUseSystem(), let sys = systemInfo {
            applySystem(sys)
        } else if let info = scriptInfo {
            applyScript(info)
        } else {
            isGenericSource = false
            activeBundleID = ""
            isPlaying = false
            trackName = ""
            artistName = ""
            activePlayer = "None"
            identity = ""
        }
    }

    private func applySystem(_ sys: SystemNowPlaying) {
        isGenericSource = true
        activePlayer = sys.appName
        activeBundleID = sys.appBundleID
        artistName = sys.artist
        isPlaying = sys.playing
        trackDuration = sys.duration
        isShuffleEnabled = false
        isRepeatEnabled = false
        isLiked = false

        let key = "\(sys.bundleID)|\(sys.title)|\(sys.artist)"
        if identity != key {
            identity = key
            trackName = sys.title
            hold.clear()
            trackPosition = sys.position
            spotifyTrackURI = ""
            lastArtworkKey = 0
            albumArt = nil
            primaryColor = .white
            coverHues = []
        } else {
            follow(sys.position, playing: sys.playing)
        }
        // Artwork often arrives a moment after the title
        if let art = sys.artwork, sys.artworkKey != lastArtworkKey {
            lastArtworkKey = sys.artworkKey
            albumArt = art
            updateColors(for: art)
        }
    }

    private func applyScript(_ info: ScriptInfo) {
        isGenericSource = false
        activeBundleID = info.player == "Spotify" ? PermissionsManager.spotifyID : PermissionsManager.musicID
        activePlayer = info.player
        artistName = info.artist
        isPlaying = info.playing
        trackDuration = info.duration
        isShuffleEnabled = info.shuffle
        isRepeatEnabled = info.repeating

        // Only reset position and local states if the track changed
        let key = "\(info.player)|\(info.name)|\(info.artist)"
        if identity != key {
            identity = key
            hold.clear()
            trackPosition = info.position
            trackName = info.name

            // If unknown (Spotify), default to false until the Web API answers.
            isLiked = (info.loved == "true")
            spotifyTrackURI = info.uri
            refreshSpotifyLike(uri: info.uri)

            fetchArtwork(player: info.player, urlString: info.artURL)
        } else {
            // Track is the same. If status is unknown, preserve our local toggled state.
            if info.loved != "unknown" { isLiked = (info.loved == "true") }
            follow(info.position, playing: info.playing)
        }
    }

    /// What a player says the position is. The song moves on by itself every second, so only a real difference is shown.
    private func follow(_ position: Double, playing: Bool) {
        guard hold.accepts(position, playing: playing) else { return }
        if abs(trackPosition - position) > 1.5 || !playing { trackPosition = position }
    }

    @Published var primaryColor: Color = .white
    @Published var coverHues: [CoverPalette.Hue] = []

    // MARK: - Album Artwork

    private func fetchArtwork(player: String, urlString: String) {
        if player == "Spotify", let url = URL(string: urlString), !urlString.isEmpty {
            // Spotify provides a CDN URL — download it
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { 
                    self?.albumArt = img 
                    self?.updateColors(for: img)
                }
            }.resume()
        } else if player == "Music" {
            Self.playerQueue.async { [weak self] in
                guard let data = PlayerEvents(.music)?.cover(), let img = NSImage(data: data) else { return }
                DispatchQueue.main.async {
                    self?.albumArt = img
                    self?.updateColors(for: img)
                }
            }
        } else {
            DispatchQueue.main.async { 
                self.albumArt = nil 
                self.primaryColor = .white
                self.coverHues = []
            }
        }
    }

    private func updateColors(for image: NSImage) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let ciImage = CIImage(cgImage: cgImage)
        
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        
        let leftRect = CIVector(x: 0, y: 0, z: width/2, w: height)
        
        func averageColor(rect: CIVector) -> Color {
            guard let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ciImage, kCIInputExtentKey: rect]),
                  let outputImage = filter.outputImage else { return .white }
            
            var bitmap = [UInt8](repeating: 0, count: 4)
            let context = CIContext(options: [.workingColorSpace: kCFNull!])
            context.render(outputImage, toBitmap: &bitmap, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
            
            // CoreImage provides premultiplied ARGB or RGBA. Using RGBA8:
            return Color(red: Double(bitmap[0]) / 255.0, green: Double(bitmap[1]) / 255.0, blue: Double(bitmap[2]) / 255.0)
        }
        
        self.primaryColor = averageColor(rect: leftRect)
        self.coverHues = CoverPalette.hues(of: cgImage)
    }

    // MARK: - Controls

    /// Tells the player shown in the notch what to do; with nothing known yet, whichever is open
    private func control(then done: @escaping () -> Void = {}, _ tell: @escaping (PlayerEvents) -> Void) {
        let players: [PlayerEvents.Player] = PlayerEvents.Player(rawValue: activePlayer).map { [$0] } ?? [.spotify, .music]
        Self.playerQueue.async {
            guard let player = players.lazy.compactMap({ PlayerEvents($0) }).first else { return }
            tell(player)
            done()
        }
    }

    private func refreshSoon(forgetTrack: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.isFetching = false
            if forgetTrack { self?.lastTrackName = "" }
            self?.fetchNowPlaying()
        }
    }

    func playPause() {
        if isGenericSource { SystemNowPlayingMonitor.shared.send(.togglePlayPause); return }
        control(then: { [weak self] in self?.refreshSoon() }) { $0.playPause() }
    }

    func nextTrack() {
        if isGenericSource { SystemNowPlayingMonitor.shared.send(.next); return }
        control(then: { [weak self] in self?.refreshSoon(forgetTrack: true) }) { $0.next() }
    }

    func previousTrack() {
        if isGenericSource { SystemNowPlayingMonitor.shared.send(.previous); return }
        control(then: { [weak self] in self?.refreshSoon(forgetTrack: true) }) { $0.previous() }
    }

    func seek(to position: Double) {
        let pos = max(0, position)
        hold.start(at: pos)
        trackPosition = pos
        // The system reaches the player at once, and it is the one that says what it plays; an event takes its time
        if let sys = systemInfo, SystemNowPlayingMonitor.shared.isEnabled, isGenericSource || sys.appBundleID == activeBundleID {
            // Some web pages never report the new position
            systemInfo?.elapsed = pos
            systemInfo?.timestamp = Date()
            SystemNowPlayingMonitor.shared.seek(to: pos)
            return
        }
        control { $0.seek(to: pos) }
    }

    func toggleShuffle() {
        guard !isGenericSource else { return }
        control { $0.toggleShuffle() }
    }

    func toggleRepeat() {
        guard !isGenericSource else { return }
        control { $0.toggleRepeat() }
    }

    private func refreshSpotifyLike(uri: String) {
        guard !uri.isEmpty, SpotifyAuth.shared.isConnected else { return }
        Task {
            guard let saved = await SpotifyAuth.shared.isSaved(trackURI: uri) else { return }
            await MainActor.run {
                if self.spotifyTrackURI == uri { self.isLiked = saved }
            }
        }
    }

    func toggleLike() {
        guard !isGenericSource else { return }
        if activePlayer == "Spotify" {
            let uri = spotifyTrackURI
            let target = !isLiked   // the view flips isLiked right after this call
            guard !uri.isEmpty, SpotifyAuth.shared.isConnected else { return }
            Task {
                let auth = SpotifyAuth.shared
                _ = await auth.setSaved(target, trackURI: uri)
                // Trust the server, not the optimistic toggle: verify, retry once on legacy endpoints
                try? await Task.sleep(nanoseconds: 400_000_000)
                var actual = await auth.isSaved(trackURI: uri, interactive: true)
                if actual != target {
                    print("Spotify like mismatch (wanted \(target), got \(String(describing: actual))), retrying on legacy endpoint")
                    _ = await auth.setSaved(target, trackURI: uri, legacy: true)
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    actual = await auth.isSaved(trackURI: uri, interactive: true)
                }
                guard let actual else { return }
                await MainActor.run { if self.spotifyTrackURI == uri { self.isLiked = actual } }
            }
            return
        }
        control { $0.toggleLove() }
    }

    func toggleAirPlay() {
        // Open Sound Settings in macOS Control Center/Settings
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") { NSWorkspace.shared.open(url) }
    }


    // MARK: - Helpers

    func formatTime(_ s: Double) -> String {
        guard s.isFinite && s >= 0 else { return "0:00" }
        let t = Int(s)
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}
