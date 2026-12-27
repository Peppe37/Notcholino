// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation

/// Tomato is a Pomodoro timer: a stretch of work, a break, and again, until you stop it. You choose how many minutes each
/// lasts. The notch grows a small strip with the countdown and a sound plays when each stretch ends.
@objc(TomatoPlugin)
final class TomatoPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "tomato" }
    var pluginName: String { "Tomato" }
    var pluginVersion: String {
        Bundle(for: TomatoPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "A Pomodoro timer that alternates work and breaks until you stop it.") }

    // MARK: Settings and state

    private enum Key {
        static let work = "plugin.tomato.workMinutes"
        static let rest = "plugin.tomato.breakMinutes"
        static let sound = "plugin.tomato.sound"
    }
    static let workRange = 1...180
    static let breakRange = 1...60

    private var workMinutes: Int {
        let v = UserDefaults.standard.integer(forKey: Key.work)
        return Self.workRange.contains(v) ? v : 25
    }
    private var breakMinutes: Int {
        let v = UserDefaults.standard.integer(forKey: Key.rest)
        return Self.breakRange.contains(v) ? v : 5
    }
    private var soundOn: Bool { UserDefaults.standard.object(forKey: Key.sound) as? Bool ?? true }

    private enum Phase { case work, rest }
    private var phase = Phase.work
    private var endDate: Date?
    private var timer: Timer?
    /// On pause: what was left when it stopped
    private var pausedLeft: TimeInterval?
    /// How long this stretch is, even if the minutes are changed while it runs
    private var length: TimeInterval = 0
    /// Four rounds of work make a set, then it starts again
    static let rounds = 4
    private(set) var round = 1
    /// When each round of this set ended
    private(set) var doneAt: [Date] = []

    var isWorking: Bool { phase == .work }
    var isPaused: Bool { pausedLeft != nil }
    var left: TimeInterval { pausedLeft ?? max(0, endDate?.timeIntervalSinceNow ?? 0) }
    var minutesOfWork: Int { workMinutes }
    var minutesOfBreak: Int { breakMinutes }

    // MARK: Control Center

    var isActive: Bool { endDate != nil || isPaused }
    var controlCenterIcon: String { "stopwatch" }
    var controlCenterTintColor: String { isActive ? "#FF453A" : "" }

    /// The glass fills as the stretch goes by (Notcholino 1.6.0 and later)
    var controlCenterLevel: Double { isActive && length > 0 ? min(max(1 - left / length, 0), 1) : 0 }
    var controlCenterLevelMoves: Bool { isActive && !isPaused }
    func makePageView() -> NSView { LevelHost(rootView: TomatoPage(plugin: self)) }

    /// The countdown beside the closed notch, with its level along the edge: yellow for work, grey for the break
    var notchExtensionText: String { isActive ? Self.clock(left) : "" }
    var notchExtensionColor: String { phase == .rest ? "#8A8982" : "#FFCF3F" }

    var statusText: String {
        guard isActive else { return "" }
        let time = Self.clock(left)
        return isPaused ? String(localized: "\(time) paused") : phase == .work ? String(localized: "\(time) left") : String(localized: "\(time) break")
    }

    func menuItems() -> [[String: Any]] {
        var items: [[String: Any]] = [
            ["stepper": String(localized: "Work"), "id": "work", "value": workMinutes, "unit": "min", "min": Self.workRange.lowerBound, "max": Self.workRange.upperBound],
            ["stepper": String(localized: "Break"), "id": "break", "value": breakMinutes, "unit": "min", "min": Self.breakRange.lowerBound, "max": Self.breakRange.upperBound],
            isActive ? ["id": "stop", "title": String(localized: "Stop"), "destructive": true] : ["id": "start", "title": String(localized: "Start")],
            ["id": "pause", "title": isPaused ? String(localized: "Resume") : String(localized: "Pause")],
            ["id": "skip", "title": String(localized: "Skip")],
            ["id": "sound", "title": String(localized: "Sound"), "checked": soundOn]
        ]
        if !isActive { items.removeAll { ["pause", "skip"].contains($0["id"] as? String) } }
        if isActive { items.insert(["header": String(localized: "A new stretch starts by itself after each one")], at: 0) }
        return items
    }

    func performMenuAction(_ id: String) {
        let d = UserDefaults.standard
        if id.hasPrefix("work="), let v = Int(id.dropFirst(5)) { d.set(min(max(v, Self.workRange.lowerBound), Self.workRange.upperBound), forKey: Key.work); return }
        if id.hasPrefix("break="), let v = Int(id.dropFirst(6)) { d.set(min(max(v, Self.breakRange.lowerBound), Self.breakRange.upperBound), forKey: Key.rest); return }
        switch id {
        case "start": start()
        case "stop": stop()
        case "pause": pause()
        case "skip": if isActive { next() }
        case "sound": d.set(!soundOn, forKey: Key.sound)
        default: break
        }
    }

    func pluginWillUnload() { stop() }

    // MARK: Running

    private func start() {
        guard !isActive else { return }
        round = 1
        doneAt = []
        begin(.work)
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Starts a stretch of work or of break
    private func begin(_ next: Phase) {
        phase = next
        length = TimeInterval((next == .work ? workMinutes : breakMinutes) * 60)
        // Skipped while on pause: the next one waits too
        if isPaused { pausedLeft = length } else { endDate = Date().addingTimeInterval(length) }
    }

    /// Work, break, work... and after the break of the fourth round a new set
    private func next() {
        if phase == .work {
            doneAt.append(Date())
            begin(.rest)
        } else {
            if round >= Self.rounds { round = 1; doneAt = [] } else { round += 1 }
            begin(.work)
        }
    }

    private func pause() {
        if let left = pausedLeft {
            pausedLeft = nil
            endDate = Date().addingTimeInterval(left)
        } else if let end = endDate {
            pausedLeft = max(1, end.timeIntervalSinceNow)
            endDate = nil
        }
    }

    private func tick() {
        guard let end = endDate, end.timeIntervalSinceNow <= 0 else { return }
        if soundOn { Self.ring() }
        next()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        endDate = nil
        pausedLeft = nil
        doneAt = []
        round = 1
        phase = .work
    }

    /// "24:31", or "1:05:00" for an hour or more
    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Three rings of a system sound
    private static func ring() {
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 1.1) {
                (NSSound(named: "Hero") ?? NSSound(named: "Glass"))?.play()
            }
        }
    }
}
