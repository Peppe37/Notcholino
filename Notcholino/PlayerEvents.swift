// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// What Notcholino says to Spotify and Music: single Apple Events, sent to the process that is open.
/// Never through AppleScript or JavaScript: those start the app again when it quits halfway through a question, and a player announces
/// a change just as it quits, so it kept coming back. An event sent to a process number can only fail once that process is gone.
struct PlayerEvents {
    enum Player: String { case spotify = "Spotify", music = "Music" }
    struct Gone: Error {}

    struct Song: Equatable {
        var player: Player
        var name = "", artist = ""
        /// In seconds
        var duration = 0.0, position = 0.0
        var artURL = "", uri = ""
        var shuffle = false, repeating = false, loved = false, playing = false
    }

    let player: Player
    private let pid: pid_t

    /// Nil when it is not open, or is closing
    init?(_ player: Player) {
        let id = player == .spotify ? "com.spotify.client" : "com.apple.Music"
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { !$0.isTerminated }) else { return nil }
        self.player = player; pid = app.processIdentifier
    }

    // MARK: Reading. These wait for an answer: not for the main thread

    func song() -> Song? {
        do {
            let state = try get("pPlS")?.enumCodeValue
            guard state == Self.code("kPSP") || state == Self.code("kPSp") else { return nil }
            var s = Song(player: player)
            s.playing = state == Self.code("kPSP")
            s.name = try get("pnam", of: "pTrk")?.stringValue ?? ""
            s.artist = try get("pArt", of: "pTrk")?.stringValue ?? ""
            s.duration = try get("pDur", of: "pTrk")?.doubleValue ?? 0
            s.position = try get("pPos")?.doubleValue ?? 0
            if player == .spotify {
                s.duration /= 1000
                s.artURL = try get("aUrl", of: "pTrk")?.stringValue ?? ""
                s.uri = try get("ID  ", of: "pTrk")?.stringValue ?? ""
                s.shuffle = try get("pShu")?.booleanValue ?? false
                s.repeating = try get("pRep")?.booleanValue ?? false
            } else {
                s.shuffle = try get("pShE")?.booleanValue ?? false
                s.repeating = try get("pRpt").map { $0.enumCodeValue != Self.code("kRpO") } ?? false
                s.loved = try get("pLov", of: "pTrk")?.booleanValue ?? false
            }
            return s
        } catch { return nil }
    }

    /// The cover of the song in Music
    func cover() -> Data? {
        let first = Self.specifier(want: "cArt", form: "indx", key: NSAppleEventDescriptor(int32: 1), in: Self.property("pTrk"))
        for kind in ["pRaw", "pPCT"] {
            if let data = (try? send("core", "getd", ["----": Self.property(kind, in: first)]))??.data, data.count > 100 { return data }
        }
        return nil
    }

    // MARK: Telling

    func playPause() { tell("PlPs") }
    func next() { tell("Next") }
    func previous() { tell("Prev") }
    func seek(to seconds: Double) { set("pPos", NSAppleEventDescriptor(double: seconds)) }

    func toggleShuffle() {
        let key = player == .spotify ? "pShu" : "pShE"
        if let on = (try? get(key))??.booleanValue { set(key, NSAppleEventDescriptor(boolean: !on)) }
    }

    func toggleRepeat() {
        if player == .spotify {
            if let on = (try? get("pRep"))??.booleanValue { set("pRep", NSAppleEventDescriptor(boolean: !on)) }
        } else if let now = (try? get("pRpt"))??.enumCodeValue {
            set("pRpt", NSAppleEventDescriptor(enumCode: Self.code(now == Self.code("kRpO") ? "kAll" : "kRpO")))
        }
    }

    func toggleLove() {
        guard player == .music, let on = (try? get("pLov", of: "pTrk"))??.booleanValue else { return }
        set("pLov", NSAppleEventDescriptor(boolean: !on), of: "pTrk")
    }

    // MARK: Events

    private func tell(_ what: String) { _ = try? send(player == .spotify ? "spfy" : "hook", what, [:]) }

    private func set(_ key: String, _ value: NSAppleEventDescriptor, of owner: String? = nil) {
        _ = try? send("core", "setd", ["----": Self.property(key, in: owner.map { Self.property($0) }), "data": value])
    }

    private func get(_ key: String, of owner: String? = nil) throws -> NSAppleEventDescriptor? {
        try send("core", "getd", ["----": Self.property(key, in: owner.map { Self.property($0) })])
    }

    /// Nil when it has no such thing to say; throws when it no longer answers, so nothing else is asked
    @discardableResult
    private func send(_ suite: String, _ event: String, _ parameters: [String: NSAppleEventDescriptor]) throws -> NSAppleEventDescriptor? {
        let e = NSAppleEventDescriptor(eventClass: Self.code(suite), eventID: Self.code(event), targetDescriptor: NSAppleEventDescriptor(processIdentifier: pid),
                                       returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        for (k, v) in parameters { e.setParam(v, forKeyword: Self.code(k)) }
        let reply: NSAppleEventDescriptor
        do { reply = try e.sendEvent(options: [.waitForReply, .neverInteract], timeout: 3) } catch { throw Gone() }
        if let problem = reply.paramDescriptor(forKeyword: Self.code("errn"))?.int32Value, problem != 0 { return nil }
        return reply.paramDescriptor(forKeyword: Self.code("----"))
    }

    private static func property(_ key: String, in owner: NSAppleEventDescriptor? = nil) -> NSAppleEventDescriptor {
        specifier(want: "prop", form: "prop", key: NSAppleEventDescriptor(typeCode: code(key)), in: owner)
    }

    private static func specifier(want: String, form: String, key: NSAppleEventDescriptor, in owner: NSAppleEventDescriptor?) -> NSAppleEventDescriptor {
        let r = NSAppleEventDescriptor.record()
        r.setDescriptor(NSAppleEventDescriptor(typeCode: code(want)), forKeyword: code("want"))
        r.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: code("form"))
        r.setDescriptor(key, forKeyword: code("seld"))
        r.setDescriptor(owner ?? .null(), forKeyword: code("from"))
        return r.coerce(toDescriptorType: code("obj ")) ?? r
    }

    private static func code(_ s: String) -> FourCharCode { s.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
