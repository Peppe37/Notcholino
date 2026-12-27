// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine

struct CrewSession: Identifiable, Equatable {
    enum State: Equatable { case idle, working, waiting, done, failed }

    let id: String
    let agent: String
    var name: String
    var folder: String?
    var title: String?
    /// What the user asked for
    var task = ""
    var doing = ""
    var state = State.idle
    /// When this turn began, and when it ended
    var began: Date
    var ended: Date?
    var heard: Date
    var helpers: Set<String> = []
    var steps: [CrewStep] = []
    var place = CrewPlace()

    var project: String { folder.map { ($0 as NSString).lastPathComponent } ?? name }
    var stepsDone: Int { steps.filter(\.done).count }
    var isBusy: Bool { state == .working || state == .waiting }
}

/// A question somebody is waiting for
struct CrewPending: Identifiable, Equatable {
    var id: UUID { question.id }
    let session: String
    let agent: String
    let question: CrewQuestion
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// Who is working, who waits, and what they asked. Nothing is written to disk: it is about now.
final class CrewStore: ObservableObject {
    static let shared = CrewStore()

    enum Key {
        static let sayDone = "crewSayDone", doneAfter = "crewDoneAfter", quiet = "crewQuietInFront", sound = "crewSound"
        static let awake = "crewAwake", answers = "crewAnswers", exactTab = "crewExactTab", limits = "crewLimits"
    }
    /// A finished session leaves the page after this long
    static let keep: TimeInterval = 30 * 60

    @Published private(set) var sessions: [CrewSession] = []
    @Published private(set) var questions: [CrewPending] = []
    @Published private(set) var limits: CrewLimits?
    @Published private(set) var problem: String?
    @Published private(set) var connected: Set<String> = []

    var say: (_ info: [String: Any]) -> Void = { _ in }
    var showWing: (Bool) -> Void = { _ in }
    var holdOpen: (Bool) -> Void = { _ in }
    var openSettings: () -> Void = {}
    var playSound: (String) -> Void = { NSSound(named: $0)?.play() }
    var isInFront: (CrewPlace) -> Bool = { $0.isInFront }
    var now: () -> Date = Date.init

    let wiring: CrewWiring
    private let defaults: UserDefaults
    private var server: CrewServer?
    private var answer: [UUID: (CrewReader.Answer?) -> Void] = [:]
    private var exits: [String: DispatchSourceProcess] = [:]
    private var records: [String: DispatchSourceFileSystemObject] = [:]
    private var lookAgain: Set<String> = []
    private var expiry: DispatchWorkItem?
    private var activity: NSObjectProtocol?
    private var held = false
    private var watcher: NSObjectProtocol?

    init(wiring: CrewWiring = CrewWiring(), defaults: UserDefaults = .standard) {
        self.wiring = wiring
        self.defaults = defaults
        defaults.register(defaults: [Key.sayDone: true, Key.doneAfter: 20, Key.answers: true, Key.limits: true])
    }

    // MARK: On and off

    func start() {
        guard server == nil else { return }
        do {
            try wiring.prepare()
            let new = CrewServer(path: wiring.socket.path) { [weak self] in self?.receive($0) }
            try new.start()
            server = new
            problem = nil
        } catch {
            problem = String(localized: "Crew cannot listen to your agents: \(error.localizedDescription)")
        }
        refreshConnected()
        // The user went to the agent's window. Codex shows its question there only once the notch stops waiting for an answer.
        watcher = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.letGoOfThoseInFront()
        }
    }

    func stop() {
        for q in questions { answer[q.id]?(nil) }
        questions = []
        answer = [:]
        server?.stop()
        server = nil
        if let watcher { NSWorkspace.shared.notificationCenter.removeObserver(watcher) }
        watcher = nil
        for id in sessions.map(\.id) { forget(id) }
        sessions = []
        changed()
    }

    func refreshConnected() { connected = Set(CrewAgent.all.filter(wiring.isConnected).map(\.id)) }

    func setConnected(_ on: Bool, _ agent: CrewAgent) {
        do {
            if on { try wiring.connect(agent) } else { try wiring.disconnect(agent) }
            problem = nil
        } catch {
            problem = (error as? CrewWiring.Problem)?.errorDescription ?? String(localized: "~/\(agent.file) could not be changed: \(error.localizedDescription)")
        }
        refreshConnected()
    }

    // MARK: What arrives

    private func receive(_ call: CrewServer.Call) {
        let agent = call.headers["x-agent"] ?? ""
        let place = { CrewPlace.find(from: pid_t(call.headers["x-pid"] ?? "") ?? 0, app: call.headers["x-app"]) }
        if call.path == "/say" {
            // The pid must be read before answering: the script is gone right after
            if let report = CrewReader.script(CrewReader.form(call.body)) { take(report, place: place()) }
            call.reply(Data())
            return
        }
        guard call.path == "/hook", let report = CrewReader.read(call.body, from: agent) else { call.reply(Data()); return }
        let known = sessions.first { $0.id == Self.id(report) }?.place
        let where_ = known?.pid != nil ? known! : place()
        guard case .asks(let question) = report.signal else {
            call.reply(Data())
            take(report, place: where_)
            return
        }
        // Codex shows its question only after this command ends, so do not make somebody who is looking at it wait
        if !defaults.bool(forKey: Key.answers) || (agent == "codex" && isInFront(where_)) {
            call.reply(Data())
            var asks = report
            asks.signal = .attention(String(localized: "Wants to \(question.wants)"))
            take(asks, place: where_)
            return
        }
        let body = call.body
        take(report, place: where_) { call.reply(CrewReader.reply($0, to: body, from: agent)) }
        call.whenGone { [weak self] in self?.withdraw(question.id) }
        if agent == "codex" {
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(CrewWiring.patience(agent))) { [weak self] in self?.letGo(question.id) }
        }
    }

    static func id(_ r: CrewReport) -> String { "\(r.agent):\(r.session)" }

    /// `reply` is there only for questions
    func take(_ r: CrewReport, place: CrewPlace = CrewPlace(), reply: ((CrewReader.Answer?) -> Void)? = nil) {
        let id = Self.id(r), time = now()
        if r.signal == .ended {
            withdraw(all: id)
            // What a script said last is worth reading; an agent that was closed is not
            if r.agent != "script" { forget(id); sessions.removeAll { $0.id == id } }
            return changed()
        }
        var s = sessions.first { $0.id == id } ?? CrewSession(id: id, agent: r.agent, name: r.name, began: time, heard: time)
        let isNew = !sessions.contains { $0.id == id }
        s.name = r.name
        s.heard = time
        // The agent may move to other folders while it works: the project is where it began
        if s.folder == nil { s.folder = r.folder }
        if place.pid != nil || s.place.app == nil { s.place = place }

        func begin() { s.state = .working; s.began = time; s.ended = nil; s.steps = []; s.helpers = []; s.doing = String(localized: "Thinking") }
        func end(_ state: CrewSession.State) { s.state = state; s.ended = time; s.helpers = [] }
        /// Something moved: whatever it was waiting for is settled, unless the notch still has its question
        func goesOn() {
            guard !questions.contains(where: { $0.session == id }) else { return }
            if s.state != .working { if s.state != .waiting { s.began = time; s.ended = nil }; s.state = .working }
        }

        switch r.signal {
        case .started: if !isNew, s.isBusy { break }; s.state = .idle; s.doing = String(localized: "Ready")
        case .prompt(let text): begin(); s.task = CrewReader.line(text)
        case .busy:
            // A helper that goes on after the agent has finished does not start it again
            if r.helper == nil || s.isBusy { goesOn() }
        case .tool(let what):
            if r.helper == nil { goesOn(); s.doing = what } else if s.isBusy { goesOn() }
        case .steps(let list): goesOn(); s.steps = list
        case .step(let step):
            goesOn()
            if let i = s.steps.firstIndex(where: { $0.id == step.id }) { s.steps[i] = step } else { s.steps.append(step) }
        case .title(let title): s.title = title
        case .helperStarted(let h): s.helpers.insert(h)
        case .helperStopped(let h): s.helpers.remove(h)
        case .background: s.doing = String(localized: "Waiting for its helpers")
        case .asks(let question):
            s.state = .waiting
            s.doing = String(localized: "Wants to \(question.wants)")
        case .attention(let what):
            // The same request twice: once as a question here, and once as a reminder of it
            if s.state == .waiting { break }
            s.state = .waiting
            s.doing = what
        case .finished(let words): end(.done); s.doing = words.map { CrewReader.line($0) } ?? String(localized: "Finished")
        case .failed(let words): end(.failed); s.doing = words.map { CrewReader.line($0) } ?? String(localized: "Stopped with an error")
        case .interrupted: end(.idle); s.doing = String(localized: "Stopped by you")
        case .ended: break
        }

        let before = sessions.first { $0.id == id }?.state
        if case .finished = r.signal { withdraw(all: id) }
        if case .interrupted = r.signal { withdraw(all: id) }
        if let i = sessions.firstIndex(where: { $0.id == id }) { if sessions[i] != s { sessions[i] = s } } else { sessions.append(s) }
        if case .asks(let question) = r.signal, let reply {
            answer[question.id] = reply
            questions.append(CrewPending(session: id, agent: r.name, question: question))
        }
        watchExit(of: s)
        watchRecord(of: s, r.transcript)
        announce(s, r.signal, before: before)
        changed()
    }

    private func announce(_ s: CrewSession, _ signal: CrewSignal, before: CrewSession.State?) {
        if defaults.bool(forKey: Key.quiet), isInFront(s.place) { return }
        func tell(_ title: String, _ text: String, _ icon: String, _ color: String, _ seconds: Double, _ sound: String) {
            say(["title": title, "subtitle": text, "icon": icon, "color": color, "seconds": seconds, "opensPage": true])
            if defaults.bool(forKey: Key.sound) { playSound(sound) }
        }
        let place = s.project == s.name ? "" : "\(s.project): "
        switch signal {
        case .asks(let q):
            let first: String
            if case .choices(let c) = q.kind { first = c[0].question } else { first = CrewReader.line(q.body) }
            tell(String(localized: "\(s.name) wants to \(q.wants)"), place + first, "hand.raised.fill", CrewColor.waitingHex, 8, "Ping")
        case .attention where before != .waiting:
            tell(String(localized: "\(s.name) needs you"), place + s.doing, "hand.raised.fill", CrewColor.waitingHex, 8, "Ping")
        case .finished, .failed:
            guard defaults.bool(forKey: Key.sayDone), before == .working || before == .waiting, let ended = s.ended,
                  ended.timeIntervalSince(s.began) >= Double(defaults.integer(forKey: Key.doneAfter)) else { return }
            if s.state == .failed { tell(String(localized: "\(s.name) stopped"), place + s.doing, "exclamationmark.triangle.fill", CrewColor.failedHex, 6, "Basso") }
            else { tell(String(localized: "\(s.name) has finished"), place + s.doing, "checkmark.circle.fill", CrewColor.doneHex, 5, "Glass") }
        default: break
        }
    }

    // MARK: Answers

    func reply(_ a: CrewReader.Answer, to id: UUID) {
        guard let q = questions.first(where: { $0.id == id }) else { return }
        answer.removeValue(forKey: id)?(a)
        questions.removeAll { $0.id == id }
        settle(q.session, a == .deny ? String(localized: "You said no") : String(localized: "Going on"))
        if questions.isEmpty { letNotchGo() }
        changed()
    }

    /// Stop waiting for an answer here: the agent asks in its own window
    func letGo(_ id: UUID) {
        guard let q = questions.first(where: { $0.id == id }) else { return }
        answer.removeValue(forKey: id)?(nil)
        questions.removeAll { $0.id == id }
        if let i = sessions.firstIndex(where: { $0.id == q.session }) { sessions[i].doing = String(localized: "Asks in its own window") }
        if questions.isEmpty { letNotchGo() }
        changed()
    }

    private func letGoOfThoseInFront() {
        for q in questions {
            if let s = sessions.first(where: { $0.id == q.session }), s.agent == "codex", isInFront(s.place) { letGo(q.id) }
        }
    }

    /// Answered in the agent's own window, or the agent is gone
    private func withdraw(_ id: UUID) {
        guard let q = questions.first(where: { $0.id == id }) else { return }
        answer[id] = nil
        questions.removeAll { $0.id == id }
        settle(q.session, String(localized: "Going on"))
        if questions.isEmpty { letNotchGo() }
        changed()
    }

    private func withdraw(all session: String) {
        for q in questions where q.session == session { answer.removeValue(forKey: q.id)?(nil) }
        questions.removeAll { $0.session == session }
        if questions.isEmpty { letNotchGo() }
    }

    private func settle(_ session: String, _ words: String) {
        guard !questions.contains(where: { $0.session == session }), let i = sessions.firstIndex(where: { $0.id == session }),
              sessions[i].state == .waiting else { return }
        sessions[i].state = .working
        sessions[i].doing = words
    }

    // MARK: Going there

    func go(to id: String) {
        guard let s = sessions.first(where: { $0.id == id }) else { return }
        for q in questions where q.session == id && s.agent == "codex" { letGo(q.id) }
        s.place.show(exactTab: defaults.bool(forKey: Key.exactTab)) { [weak self] why in
            self?.say(["title": String(localized: "Could not open \(s.name)"), "subtitle": why, "icon": "macwindow", "seconds": 4.0])
        }
    }

    func remove(_ id: String) {
        withdraw(all: id)
        forget(id)
        sessions.removeAll { $0.id == id }
        changed()
    }

    /// The keyboard shortcuts. "Allow" works only on a question that is on screen: the first press shows it, the second allows it.
    func shortcut(_ id: String) {
        switch id {
        case "show": held ? letNotchGo() : hold()
        case "go":
            if let s = ordered.first(where: { $0.state == .waiting }) ?? ordered.first { go(to: s.id) }
        case "allow", "deny":
            guard let q = questions.first, q.question.kind == .permission, pageIsVisible else { if !questions.isEmpty { hold() }; return }
            reply(id == "allow" ? .allow : .deny, to: q.id)
        default: break
        }
    }

    private func hold() {
        held = true
        holdOpen(true)
        // Nobody should be left with a notch that stays open
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.letNotchGo() }
    }
    private func letNotchGo() { if held { held = false; holdOpen(false) } }

    private var visible = 0
    var pageIsVisible: Bool { visible > 0 }
    func pageAppeared(_ on: Bool) {
        visible = max(0, visible + (on ? 1 : -1))
        if on { refreshLimits(); prune() }
        // Seen: the finished ones need no more light beside the notch
        if on { seen = now() }
        changed()
    }
    private var seen = Date.distantPast

    // MARK: The whole crew

    /// Those who wait first, then who works, then the rest, the latest first
    var ordered: [CrewSession] {
        func rank(_ s: CrewSession) -> Int { s.state == .waiting ? 0 : s.state == .working ? 1 : 2 }
        return sessions.sorted { (rank($0), $1.began) < (rank($1), $0.began) }
    }

    /// How long the green light of one that finished stays
    static let green: TimeInterval = 8

    /// One light each, for the closed notch: who is busy, who has just finished, and who stopped with an error since the page was last
    /// looked at
    var lights: [CrewSession.State] {
        ordered.filter { s in
            let ended = s.ended ?? .distantPast
            return s.isBusy || (s.state == .failed && ended > seen) || (s.state == .done && ended > seen && now().timeIntervalSince(ended) < Self.green)
        }.map(\.state)
    }

    private func changed() {
        showWing(!lights.isEmpty)
        // An agent that said nothing for half an hour is probably stuck, and the Mac may sleep
        let busy = sessions.contains { $0.state == .working && now().timeIntervalSince($0.heard) < Self.keep }
        let wanted = busy && defaults.bool(forKey: Key.awake)
        if wanted, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled, .automaticTerminationDisabled], reason: String(localized: "An AI agent is working"))
        } else if !wanted, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
        planExpiry()
    }
    func settingsChanged() { changed() }
    var keepsAwake: Bool { activity != nil }

    /// Finished ones go after a while; so does one that never said it ended
    func prune() {
        let time = now()
        let old = sessions.filter { s in
            s.isBusy ? time.timeIntervalSince(s.heard) >= 6 * 3600 : time.timeIntervalSince(s.ended ?? s.heard) >= Self.keep
        }
        for s in old { withdraw(all: s.id); forget(s.id) }
        if !old.isEmpty { sessions.removeAll { s in old.contains { $0.id == s.id } } }
    }

    private func planExpiry() {
        expiry?.cancel()
        expiry = nil
        guard !sessions.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in self?.objectWillChange.send(); self?.prune(); self?.changed() }
        expiry = work
        // When the next green light goes out, or else once, half an hour after the last thing that happened
        let greens = sessions.filter { $0.state == .done && ($0.ended ?? .distantPast) > seen }.map { Self.green - now().timeIntervalSince($0.ended ?? .distantPast) }.filter { $0 > 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + (greens.min().map { $0 + 0.1 } ?? Self.keep + 5), execute: work)
    }

    // MARK: Watching

    /// The system says when the agent's program ends, so a closed window never leaves a ghost
    private func watchExit(of s: CrewSession) {
        guard exits[s.id] == nil, let pid = s.place.pid, s.agent != "script" else { return }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in self?.remove(s.id) }
        source.resume()
        exits[s.id] = source
        if kill(pid, 0) != 0, errno == ESRCH { DispatchQueue.main.async { [weak self] in self?.remove(s.id) } }
    }

    private var recordFile: [String: String] = [:]

    private func watchRecord(of s: CrewSession, _ path: String?) {
        if let path { recordFile[s.id] = path }
        if s.agent == "codex", !s.isBusy { refreshLimits() }
        guard s.agent == "claude" else { return }
        if !s.isBusy { records.removeValue(forKey: s.id)?.cancel(); return }
        guard records[s.id] == nil, let path = recordFile[s.id] else { return }
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend], queue: .main)
        source.setEventHandler { [weak self] in self?.recordChanged(s.id) }
        source.setCancelHandler { close(fd) }
        source.resume()
        records[s.id] = source
    }

    private func recordChanged(_ id: String) {
        guard lookAgain.insert(id).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self else { return }
            lookAgain.remove(id)
            guard let s = sessions.first(where: { $0.id == id }), s.isBusy, let path = recordFile[id] else { return }
            Self.tail(of: path, 32 << 10) { data in
                guard CrewLimits.wasInterrupted(data), let still = self.sessions.first(where: { $0.id == id }), still.isBusy, still.began == s.began else { return }
                self.take(CrewReport(agent: s.agent, name: s.name, session: String(id.dropFirst(s.agent.count + 1)), signal: .interrupted), place: s.place)
            }
        }
    }

    private func refreshLimits() {
        guard defaults.bool(forKey: Key.limits), let s = sessions.filter({ $0.agent == "codex" }).max(by: { $0.heard < $1.heard }),
              let path = recordFile[s.id] else { return }
        Self.tail(of: path, 256 << 10) { [weak self] in if let new = CrewLimits.read($0), new != self?.limits { self?.limits = new } }
    }

    private static func tail(of path: String, _ size: UInt64, _ done: @escaping (Data) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            guard let file = FileHandle(forReadingAtPath: path) else { return }
            defer { try? file.close() }
            let end = (try? file.seekToEnd()) ?? 0
            try? file.seek(toOffset: end > size ? end - size : 0)
            guard let data = try? file.readToEnd() else { return }
            DispatchQueue.main.async { done(data) }
        }
    }

    private func forget(_ id: String) {
        exits.removeValue(forKey: id)?.cancel()
        records.removeValue(forKey: id)?.cancel()
        recordFile[id] = nil
    }
}

/// The three colors that mean something. Working is white, like everything else in the notch.
enum CrewColor {
    static let waitingHex = "#FFB340", doneHex = "#5BD97A", failedHex = "#FF6B5E"
}
