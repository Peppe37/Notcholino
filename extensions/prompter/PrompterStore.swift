// SPDX-License-Identifier: GPL-3.0-only
import Combine
import Foundation

/// The script and where the reading is. The place is kept in words, not in points: changing the text size, or adding a line at the
/// end, does not lose it, and the time left is right whatever the text looks like.
final class PrompterStore: ObservableObject {
    static let shared = PrompterStore()

    enum Mode: Equatable { case writing, counting(Int), rolling, paused, ended }
    enum Key { static let speed = "prompterSpeed", size = "prompterTextSize", countdown = "prompterCountdown" }
    static let speeds = 60...300

    @Published private(set) var text = ""
    @Published private(set) var words = 0
    @Published private(set) var mode = Mode.writing
    /// Whole seconds, so what shows it is redrawn once a second and not at every frame
    @Published private(set) var secondsLeft = 0
    @Published private(set) var problem: String?
    @Published var speed: Int {
        didSet {
            let allowed = min(max(speed, Self.speeds.lowerBound), Self.speeds.upperBound)
            if allowed != speed { speed = allowed; return }
            defaults.set(speed, forKey: Key.speed)
            refreshTime()
        }
    }

    /// Words read so far. Changes at every frame, so it is not published: the view that scrolls asks for it.
    private(set) var read = 0.0
    var fraction: Double { words == 0 ? 0 : read / Double(words) }

    /// Keeps the notch open while there is something to read
    var holdOpen: (Bool) -> Void = { _ in }
    var say: (_ title: String, _ subtitle: String) -> Void = { _, _ in }

    private let file: URL
    private let defaults: UserDefaults
    private var countLeft = 0.0
    private var lastTick: TimeInterval?
    private var pendingWrite: DispatchWorkItem?

    init(file: URL? = nil, defaults: UserDefaults = .standard) {
        self.file = file ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notcholino/Prompter/script.txt")
        self.defaults = defaults
        speed = defaults.object(forKey: Key.speed) as? Int ?? 130
        guard let data = try? Data(contentsOf: self.file) else { return }
        if let saved = String(data: data, encoding: .utf8) {
            text = saved
            words = Self.count(saved)
            refreshTime()
        } else {
            // Never write over a script that could not be read
            try? FileManager.default.moveItem(at: self.file, to: self.file.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))"))
            problem = String(localized: "Your script could not be read. The file was kept in \(self.file.deletingLastPathComponent().path).")
        }
    }

    /// Words as a person counts them, also in languages that put no spaces between them
    static func count(_ text: String) -> Int {
        var n = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        return n
    }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

    // MARK: Writing

    func setText(_ new: String) {
        guard new != text else { return }
        text = new
        words = Self.count(new)
        read = min(read, Double(words))
        problem = nil
        refreshTime()
        pendingWrite?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pendingWrite = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func flush() {
        guard pendingWrite != nil else { return }
        pendingWrite?.cancel()
        pendingWrite = nil
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
        } catch {
            problem = String(localized: "Could not save your script: \(error.localizedDescription)")
        }
    }

    // MARK: Reading

    /// The one button (and the keyboard shortcut): start, pause, go on, and from the end start again
    func toggle() {
        switch mode {
        case .writing: start()
        case .counting, .rolling: set(.paused)
        case .paused: set(.rolling)
        case .ended: read = 0; start()
        }
    }

    /// Goes on from where the reading was, after a countdown
    func start(fromTheTop: Bool = false) {
        guard words > 0 else {
            say(String(localized: "There is nothing to read yet"), String(localized: "Open Prompter in the notch and paste your text"))
            return
        }
        if fromTheTop || read >= Double(words) { read = 0 }
        flush()
        holdOpen(true)
        countLeft = Double(defaults.object(forKey: Key.countdown) as? Int ?? 3)
        set(countLeft > 0 ? .counting(Int(countLeft)) : .rolling)
        refreshTime()
    }

    func stop() {
        guard mode != .writing else { return }
        set(.writing)
        holdOpen(false)
    }

    func back() { move(byWords: -Double(speed) / 12) }

    /// By hand, with two fingers or the wheel
    func move(byWords delta: Double) {
        guard mode != .writing else { return }
        read = min(max(read + delta, 0), Double(words))
        if mode == .ended, read < Double(words) { set(.paused) }
        refreshTime()
    }

    /// Called at every frame by whoever is drawing. Works from the clock, so two displays drawing it do not make it twice as fast.
    func tick(_ now: TimeInterval) {
        defer { lastTick = now }
        // A long gap means nobody was drawing (the Mac slept): do not jump ahead for it
        guard let last = lastTick, now > last, now - last < 0.5 else { return }
        let dt = now - last
        switch mode {
        case .counting:
            countLeft -= dt
            let shown = Int(countLeft.rounded(.up))
            if countLeft <= 0 { set(.rolling) } else if mode != .counting(shown) { mode = .counting(shown) }
        case .rolling:
            read += dt * Double(speed) / 60
            if read >= Double(words) { read = Double(words); set(.ended) }
            refreshTime()
        default: break
        }
    }

    private func set(_ new: Mode) { mode = new; lastTick = nil }

    private func refreshTime() {
        let left = Int(((Double(words) - read) * 60 / Double(speed)).rounded(.up))
        if left != secondsLeft { secondsLeft = left }
    }

    // MARK: Is anyone looking

    private var visible = 0

    /// The page left the screen while it was reading (another page was picked, the extension was switched off): stop holding the notch
    func pageAppeared(_ on: Bool) {
        visible += on ? 1 : -1
        guard visible == 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in if self?.visible == 0 { self?.stop() } }
    }
}
