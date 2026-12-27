// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import AVFoundation

/// Nudge tells you when you bite your nails, touch your face, play with your hair or slouch: a popup under the notch and a soft
/// sound. It looks through the camera with the Mac's own Vision, and no picture is ever kept or sent.
@objc(NudgePlugin)
final class NudgePlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "nudge" }
    var pluginName: String { "Nudge" }
    var pluginVersion: String {
        Bundle(for: NudgePlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "Tells you when you bite your nails, touch your face or hair, or slouch.") }
    var pluginUsage: String {
        String(localized: "Choose Relearn after you move your chair or the screen.")
    }

    // MARK: Settings

    private enum Key {
        static let on = "nudgeOn", resume = "nudgeResume", off = "nudgeNotWatching", popup = "nudgePopup", sound = "nudgeSound"
        static let soundName = "nudgeSoundName", hands = "nudgeHandSeconds", posture = "nudgePostureSeconds"
        static let good = "nudgeGoodPosture", sensitivity = "nudgeSensitivity"
        static let pause = "nudgePauseSeconds", camera = "nudgeCamera", day = "nudgeDay", icon = "nudgeIcon", counts = "nudgeCounts"
    }
    private static let sounds = ["Pop", "Tink", "Glass", "Ping"]
    private let defaults = UserDefaults.standard

    private func flag(_ key: String, default value: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? value }
    private func number(_ key: String, _ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(defaults.object(forKey: key) as? Int ?? value, range.lowerBound), range.upperBound)
    }
    private var watching: Set<Habit> {
        let off = defaults.stringArray(forKey: Key.off) ?? []
        return Set(Habit.allCases.filter { !off.contains($0.rawValue) })
    }
    private var popupOn: Bool { flag(Key.popup, default: true) }
    private var soundOn: Bool { flag(Key.sound, default: true) }
    private var iconOn: Bool { flag(Key.icon, default: false) }
    private var resumes: Bool { flag(Key.resume, default: true) }
    private var soundName: String { defaults.string(forKey: Key.soundName) ?? Self.sounds[0] }
    private var cameraID: String? { defaults.string(forKey: Key.camera) }
    private var handSeconds: Int { number(Key.hands, 2, 1...10) }
    private var postureSeconds: Int { number(Key.posture, 10, 5...120) }
    private var pauseSeconds: Int { number(Key.pause, 30, 5...600) }
    private var sensitivity: NudgeDetector.Sensitivity { .init(rawValue: number(Key.sensitivity, 1, 0...2)) ?? .normal }

    /// The posture learnt with this camera: a restart must not learn again from however you happen to sit
    private var goodKey: String { cameraID ?? "automatic" }
    private var goodPosture: GoodPosture? {
        guard let v = (defaults.dictionary(forKey: Key.good)?[goodKey]) as? [Double], v.count == 3, v[1] > 0 else { return nil }
        return GoodPosture(y: v[0], height: v[1], roll: v[2])
    }
    private func remember(_ p: GoodPosture?) {
        var all = defaults.dictionary(forKey: Key.good) ?? [:]
        all[goodKey] = p.map { [Double($0.y), Double($0.height), $0.roll] }
        defaults.set(all, forKey: Key.good)
    }

    // MARK: State (main thread)

    private var popup: (([String: Any]) -> Void)?
    private let camera = NudgeCamera()
    private var running = false
    /// Running, but the screen is asleep or locked: the camera is off until you are back
    private var away = false
    private var problem: String?
    private var ongoing: Set<Habit> = []
    private var learning = false
    /// How you sit now and how you want to sit, for the page
    private var sitting: (now: GoodPosture, good: GoodPosture)?
    private var player: NSSound?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    /// Only touched on the camera's queue
    private var detector = NudgeDetector()

    override init() {
        super.init()
        camera.wantsHands = { [weak self] t in self?.detector.hasFace(at: t) ?? false }
        camera.onSighting = { [weak self] sighting, t in
            guard let self else { return }
            let wasLearning = self.detector.isLearningPosture
            let result = self.detector.see(sighting, at: t)
            let ongoing = self.detector.ongoing, good = self.detector.good
            let now = sighting.face == nil ? nil : self.detector.now
            let learning = self.detector.isLearningPosture && self.detector.watching.contains(.posture)
            DispatchQueue.main.async {
                guard self.running else { return }
                self.ongoing = ongoing
                self.learning = learning
                self.sitting = now.flatMap { now in good.map { (now, $0) } }
                if wasLearning, let good {
                    self.remember(good)
                    self.show(String(localized: "Posture learnt"), "checkmark.circle.fill", "#5BD97A")
                }
                if let habit = result.began { self.count(habit) }
                if let habit = result.say { self.tell(habit) }
            }
        }
        camera.onFailure = { [weak self] reason in
            guard let self, self.running else { return }
            self.camera.stop()
            self.problem = reason
            self.ongoing = []
            self.sitting = nil
        }
        // It keeps watching until you stop it, across restarts too (this can be switched off). Never asks for the camera on its own.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.resumes, self.defaults.bool(forKey: Key.on),
                  AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
            self.start()
        }
    }

    // MARK: Control Center

    var controlCenterIcon: String { "hand.raised.fill" }
    var isActive: Bool { running }
    var controlCenterTintColor: String { running ? (problem == nil ? "#30B0C7" : "#FF9F0A") : "" }
    var statusText: String {
        guard running else { return problem ?? "" }
        if let problem { return problem }
        if away { return String(localized: "Paused") }
        if learning { return String(localized: "Sit up straight") }
        if ongoing.contains(.posture) { return String(localized: "Slouching") }
        return ongoing.isEmpty ? String(localized: "Watching") : String(localized: "Hand up")
    }

    /// Only if you ask for it: an icon beside the notch while Nudge watches, orange while your hand is where it should not be
    var notchSideIcon: String { iconOn && running && !away && problem == nil ? "hand.raised.fill" : "" }
    var notchSideIconColor: String { ongoing.isEmpty ? "#FFFFFF" : "#FF9F0A" }

    // MARK: Its page (Notcholino 1.6.0 and later)

    func makePageView() -> NSView { LevelHost(rootView: NudgePage(plugin: self)) }

    struct Look {
        var running = false
        var title = "", line = ""
        /// Where your head is against the good posture: how much lower (in heads), how much bigger, how tilted (degrees). Nil: nobody seen
        var drop: Double?, size = 1.0, tilt = 0.0
        var knowsPosture = false
        var counts: [(name: String, count: Int)] = []
    }

    var look: Look {
        var l = Look()
        l.running = running
        l.knowsPosture = running && !learning && watching.contains(.posture)
        let counts = todayCounts, names: [Habit: String] = [.nails: "nails", .face: "face", .hair: "hair", .posture: "slouches"]
        l.counts = Habit.allCases.filter { watching.contains($0) }.map { (names[$0] ?? "", counts[$0.rawValue] ?? 0) }
        if running, let sitting {
            l.drop = Double((sitting.good.y - sitting.now.y) / sitting.good.height)
            l.size = Double(sitting.now.height / sitting.good.height)
            l.tilt = (sitting.now.roll - sitting.good.roll) * 180 / .pi
        }
        if let problem { l.title = problem; l.line = String(localized: "Nudge needs the camera to see you") }
        else if !running { l.title = String(localized: "Nudge is off"); l.line = String(localized: "Sit the way you want to sit, then start") }
        else if away { l.title = String(localized: "On a break"); l.line = String(localized: "It starts again when the screen does") }
        else if learning { l.title = String(localized: "Sit up straight"); l.line = String(localized: "Learning how you want to sit") }
        else if ongoing.contains(.nails) { l.title = String(localized: "Fingers at your mouth"); l.line = String(localized: "Put them down for a moment") }
        else if ongoing.contains(.face) { l.title = String(localized: "Hand on your face"); l.line = String(localized: "Put it down for a moment") }
        else if ongoing.contains(.hair) { l.title = String(localized: "Hand in your hair"); l.line = String(localized: "Put it down for a moment") }
        else if ongoing.contains(.posture) { l.title = String(localized: "You are sinking a little"); l.line = String(localized: "The dotted line is how you want to sit") }
        else if l.drop == nil && l.knowsPosture { l.title = String(localized: "Nobody here"); l.line = String(localized: "It looks again when you are back") }
        else { l.title = String(localized: "You are doing fine"); l.line = l.knowsPosture ? String(localized: "The dotted line is how you want to sit") : String(localized: "Watching your hands") }
        return l
    }

    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { popup = handler }

    private static func title(_ habit: Habit) -> String {
        switch habit {
        case .nails: return String(localized: "Nails")
        case .face: return String(localized: "Face")
        case .hair: return String(localized: "Hair")
        case .posture: return String(localized: "Posture")
        }
    }

    private var habitItems: [[String: Any]] {
        let watching = watching
        return Habit.allCases.map { ["id": "watch:" + $0.rawValue, "title": Self.title($0), "checked": watching.contains($0)] }
    }

    func menuItems() -> [[String: Any]] {
        var items: [[String: Any]] = [
            running ? ["id": "toggle", "title": String(localized: "Stop"), "destructive": true] : ["id": "toggle", "title": String(localized: "Start")],
            ["id": "popup", "title": String(localized: "Popup"), "checked": popupOn],
            ["id": "sound", "title": String(localized: "Sound"), "checked": soundOn]
        ]
        if running && watching.contains(.posture) { items.append(["id": "learn", "title": String(localized: "Relearn")]) }
        items.append(["header": String(localized: "Tell me about")])
        items += habitItems
        let counts = todayCounts
        if !counts.isEmpty {
            items.append(["header": String(localized: "Today")])
            items += Habit.allCases.compactMap { h in
                counts[h.rawValue].map { ["info": Self.title(h), "value": $0 == 1 ? String(localized: "1 time") : "\($0) times"] }
            }
        }
        return items
    }

    func shortcutActions() -> [[String: String]] { [["id": "toggle", "title": String(localized: "Start or stop")]] }

    func settingsItems() -> [[String: Any]] {
        var items: [[String: Any]] = [["header": String(localized: "Tell me about")]]
        items += habitItems
        items += [
            ["header": String(localized: "How")],
            ["id": "icon", "title": String(localized: "Icon beside the notch while it watches"), "checked": iconOn],
            ["id": "popup", "title": String(localized: "Popup under the notch"), "checked": popupOn],
            ["id": "sound", "title": String(localized: "Sound"), "checked": soundOn]
        ]
        if soundOn { items += Self.sounds.map { ["id": "sound:" + $0, "title": String(localized: "Sound: ") + $0, "checked": $0 == soundName] } }
        items += [
            ["header": String(localized: "When")],
            ["stepper": String(localized: "Hand there for"), "id": "hands", "value": handSeconds, "unit": "s", "min": 1, "max": 10],
            ["stepper": String(localized: "Bad posture for"), "id": "posture", "value": postureSeconds, "unit": "s", "min": 5, "max": 120, "step": 5],
            ["stepper": String(localized: "Wait before telling again"), "id": "pause", "value": pauseSeconds, "unit": "s", "min": 5, "max": 600, "step": 5],
            ["id": "resume", "title": String(localized: "Keep watching after Notcholino restarts"), "checked": resumes],
            ["header": String(localized: "Posture")],
            ["id": "sensitivity:2", "title": String(localized: "Tell me about small slouches too"), "checked": sensitivity == .high],
            ["id": "sensitivity:1", "title": String(localized: "Normal"), "checked": sensitivity == .normal],
            ["id": "sensitivity:0", "title": String(localized: "Only when I really sink"), "checked": sensitivity == .low],
            ["header": String(localized: "Camera")],
            ["id": "camera:", "title": String(localized: "Automatic (the Mac's own)"), "checked": cameraID == nil]
        ]
        items += NudgeCamera.cameras().map { ["id": "camera:" + $0.uniqueID, "title": $0.localizedName, "checked": $0.uniqueID == cameraID] }
        return items
    }

    func performMenuAction(_ id: String) {
        func value(_ name: String) -> Int? { id.hasPrefix(name + "=") ? Int(id.dropFirst(name.count + 1)) : nil }
        if let v = value("hands") { defaults.set(v, forKey: Key.hands) }
        else if let v = value("posture") { defaults.set(v, forKey: Key.posture) }
        else if let v = value("pause") { defaults.set(v, forKey: Key.pause) }
        else if id.hasPrefix("watch:") {
            var off = Set(defaults.stringArray(forKey: Key.off) ?? [])
            let habit = String(id.dropFirst("watch:".count))
            if off.remove(habit) == nil { off.insert(habit) }
            defaults.set(off.sorted(), forKey: Key.off)
        } else if id.hasPrefix("sound:") {
            defaults.set(String(id.dropFirst("sound:".count)), forKey: Key.soundName)
            playSound()
        } else if id.hasPrefix("sensitivity:") {
            defaults.set(Int(id.dropFirst("sensitivity:".count)) ?? 1, forKey: Key.sensitivity)
        } else if id.hasPrefix("camera:") {
            let chosen = String(id.dropFirst("camera:".count))
            if chosen.isEmpty { defaults.removeObject(forKey: Key.camera) } else { defaults.set(chosen, forKey: Key.camera) }
            if running {
                problem = nil
                camera.stop()
                usePosture()
                if !away { camera.start(cameraID: cameraID) }
            }
        } else {
            switch id {
            case "toggle": running ? stop() : askThenStart()
            case "learn": learnPosture()
            case "popup": defaults.set(!popupOn, forKey: Key.popup)
            case "icon": defaults.set(!iconOn, forKey: Key.icon)
            case "sound": defaults.set(!soundOn, forKey: Key.sound); if soundOn { playSound() }
            case "resume": defaults.set(!resumes, forKey: Key.resume)
            default: break
            }
        }
        applySettings()
    }

    func pluginWillUnload() { halt() }

    // MARK: Running

    private func askThenStart() {
        // Without the reason declared by the app macOS would end the whole app, not just refuse
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            problem = String(localized: "Needs Notcholino 1.2.0"); return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async { if ok { self?.start() } else { self?.problem = String(localized: "Camera not allowed") } }
            }
        default:
            problem = String(localized: "Camera not allowed")
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") { NSWorkspace.shared.open(url) }
        }
    }

    private func start() {
        guard !running else { return }
        running = true
        away = false
        problem = nil
        defaults.set(true, forKey: Key.on)
        applySettings()
        usePosture()
        camera.start(cameraID: cameraID)

        let workspace = NSWorkspace.shared.notificationCenter, distributed = DistributedNotificationCenter.default()
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.setAway(true) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.setAway(false) }
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.setAway(true) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.setAway(false) }
    }

    /// The user stopped it: it stays stopped after a restart
    private func stop() {
        defaults.set(false, forKey: Key.on)
        halt()
    }

    private func halt() {
        running = false
        problem = nil
        ongoing = []
        sitting = nil
        camera.stop()
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ then: @escaping (NudgePlugin) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let self { then(self) }
        }))
    }

    /// Nobody to look at: the camera goes off, and back on when the screen does
    private func setAway(_ gone: Bool) {
        guard running, away != gone else { return }
        away = gone
        ongoing = []
        sitting = nil
        if gone { camera.stop() } else { problem = nil; camera.start(cameraID: cameraID) }
    }

    /// Learns again from the next few seconds
    private func learnPosture() {
        remember(nil)
        usePosture()
    }

    /// The posture it knows, or a few seconds to learn it
    private func usePosture() {
        let good = goodPosture
        learning = watching.contains(.posture) && good == nil
        if learning { show(String(localized: "Sit up straight, learning your posture"), "figure.seated.side", "#FFFFFF") }
        camera.queue.async { [weak self] in self?.detector.good = good }
    }

    private func applySettings() {
        let (watching, hands, posture, pause, sensitivity) = (watching, Double(handSeconds), Double(postureSeconds), Double(pauseSeconds), sensitivity)
        camera.queue.async { [weak self] in
            self?.detector.watching = watching
            self?.detector.handSeconds = hands
            self?.detector.postureSeconds = posture
            self?.detector.pauseSeconds = pause
            self?.detector.sensitivity = sensitivity
        }
    }

    // MARK: Telling

    private func show(_ title: String, _ icon: String, _ color: String) {
        if popupOn { popup?(["title": title, "icon": icon, "color": color, "seconds": 3.0]) }
    }

    private func tell(_ habit: Habit) {
        if popupOn {
            let text: (String, String)
            switch habit {
            case .nails: text = (String(localized: "Fingers at your mouth"), "mouth.fill")
            case .face: text = (String(localized: "Hand on your face"), "face.dashed.fill")
            case .hair: text = (String(localized: "Hand in your hair"), "hand.raised.fill")
            case .posture: text = (String(localized: "Sit up straight"), "figure.seated.side")
            }
            popup?(["title": text.0, "icon": text.1, "color": "#FF9F0A", "seconds": 3.0])
        }
        if soundOn { playSound() }
    }

    private func playSound() {
        player?.stop()
        player = NSSound(named: soundName)
        player?.volume = 0.5
        player?.play()
    }

    // MARK: Today's numbers

    private static func today() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    private var todayCounts: [String: Int] {
        defaults.string(forKey: Key.day) == Self.today() ? defaults.dictionary(forKey: Key.counts) as? [String: Int] ?? [:] : [:]
    }
    private func count(_ habit: Habit) {
        var counts = todayCounts
        counts[habit.rawValue, default: 0] += 1
        defaults.set(Self.today(), forKey: Key.day)
        defaults.set(counts, forKey: Key.counts)
    }
}
