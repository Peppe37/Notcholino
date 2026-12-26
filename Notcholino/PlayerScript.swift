// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// What Notcholino says to Spotify and Music, in JavaScript for `osascript`.
/// It speaks to the process that is open, by its number, never to the app by name: AppleScript's `tell application "Spotify"` starts
/// the app when it is not open, and a player announces a change just as it quits, so asking it by name brought it back every time.
enum PlayerScript {
    static let bundleIDs = ["Spotify": "com.spotify.client", "Music": "com.apple.Music"]

    static func process(of player: String) -> pid_t? {
        guard let id = bundleIDs[player] else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first { !$0.isTerminated }?.processIdentifier
    }

    /// One line with the song of each player, separated by `|||`. Whatever is playing wins, then what is paused.
    static func reading(spotify: pid_t?, music: pid_t?) -> String {
        """
        function get(read, otherwise) { try { const v = read(); return v === null || v === undefined ? otherwise : v } catch (e) { return otherwise } }
        function song(pid, read) {
            if (!pid) return ""
            try {
                const app = Application(pid), state = app.playerState()
                return state === "playing" || state === "paused" ? read(app, app.currentTrack, state).join("|||") : ""
            } catch (e) { return "" }
        }
        const s = song(\(spotify ?? 0), (app, t, state) => ["Spotify", t.name(), t.artist(), get(() => t.duration() / 1000, 0), app.playerPosition(),
            get(() => t.artworkUrl(), ""), get(() => app.shuffling(), false), get(() => app.repeating(), false), "unknown", get(() => t.id(), ""), state])
        const m = song(\(music ?? 0), (app, t, state) => ["Music", t.name(), t.artist(), get(() => t.duration(), 0), app.playerPosition(),
            "", get(() => app.shuffleEnabled(), false), get(() => app.songRepeat(), "off"), get(() => t.favorited(), get(() => t.loved(), false)), "", state])
        ;[s, m].find(x => x.endsWith("playing")) || s || m || "None|||"
        """
    }

    /// `body` says what to do with `app`
    static func command(_ body: String, to pid: pid_t) -> String {
        "const app = Application(\(pid)); \(body); \"\""
    }
}
