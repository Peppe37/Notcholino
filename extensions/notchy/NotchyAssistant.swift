// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import PDFKit
import SwiftUI

/// What Notchy is doing with the last thing it was sent, and what it answered
final class NotchyAssistant: ObservableObject {
    static let shared = NotchyAssistant()

    enum State: Equatable { case idle, thinking(String), reply(String), failed(String) }
    @Published private(set) var state: State = .idle
    /// What was just added by voice (and so can be taken back), for a few minutes
    @Published private(set) var undoLabel: String?
    /// What the answer on screen is about, in your words
    @Published private(set) var asked = ""
    /// True for a few seconds after an answer arrives
    @Published private(set) var fresh = false
    private var freshTask: Task<Void, Never>?

    /// What was said so far, so that "and tomorrow?" makes sense. Kept in memory only, for a quarter of an hour.
    private var thread: [NotchyTurn] = []
    private var lastTurn = Date.distantPast
    var talking: Bool { if case .reply = state { return !thread.isEmpty } else { return false } }

    private func remember(_ asked: String, image: Data? = nil, answer: String) {
        thread.append(NotchyTurn(asked: asked, image: image, answered: answer))
        thread = NotchyTurn.trimmed(thread)
        lastTurn = Date()
    }

    /// The turns to send along with the next question
    private func soFar(fresh: Bool) -> [NotchyTurn] {
        if fresh || Date().timeIntervalSince(lastTurn) > 900 { thread = [] }
        return thread
    }

    /// A picture sent earlier can still be asked about, by the AI chosen for pictures
    private static func task(for turns: [NotchyTurn]) -> NotchyTask {
        turns.contains { $0.image != nil } && NotchySettings.shared.providerID(for: .vision) != nil ? .vision : .text
    }

    private var undoAction: (() async -> Void)?
    private var undoExpiry: Task<Void, Never>?
    private var task: Task<Void, Never>?

    private static let system = """
        You are Notchy, a small, friendly assistant that lives in the Mac's notch. Be concise: a few short sentences, \
        or short bullets for an outline; longer only if they ask for detail. No greeting, no preamble, no sign-off. When the message carries facts you were \
        given (the time, the weather, the agenda), use them and never say you cannot access them. \
        Plain text only, no Markdown headings.
        """

    private static func systemPrompt() -> String {
        let language = NotchySettings.shared.replyLanguage
        return system + (language.isEmpty ? " Answer in the language of the text you are given."
                                          : " Always answer in \(language), whatever the language of the text.")
    }

    /// Text sent from the right-click menu, or from anywhere else
    func send(text: String, name: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let isQuestion = trimmed.count < 400 && trimmed.hasSuffix("?")
        let prompt = isQuestion ? trimmed : "Summarize this in a few short lines. If it is a list or a plan, give the outline.\n\n\(trimmed.prefix(14_000))"
        run(label: name ?? String(trimmed.prefix(80)).replacingOccurrences(of: "\n", with: " "), prompt: prompt, image: nil, tools: isQuestion ? trimmed : nil, fresh: true)
    }

    /// Files sent from the right-click menu in Finder
    func send(files: [URL]) {
        guard let url = files.first else { return }
        let extra = files.count > 1 ? String(localized: " (and \(files.count - 1) more: only the first is read)") : ""
        let name = url.lastPathComponent
        if let image = NSImage(contentsOf: url), let png = Self.png(image) {
            run(label: name + extra, prompt: "Describe what is in this image in one or two short sentences. If it contains text, say what it says.",
                image: png, task: .vision, fresh: true)
            return
        }
        guard let text = Self.readText(url) else {
            finish(.failed(String(localized: "I can't read \(name) yet. Text, code, notes and PDFs work.")))
            return
        }
        run(label: name + extra, prompt: "This is the file \"\(name)\". Summarize it in a few short lines, or give its outline if it is long.\n\n\(text.prefix(14_000))", image: nil, fresh: true)
    }

    /// What is left of today, from the calendars ticked in Notcholino's own Calendar settings (not the ones shown in Calendar.app)
    /// and the reminders it shows. Titles and times only. The app does the reading.
    static func agendaLines() -> [String] { NotchyBridge.shared.agendaLines() }

    /// Voice: turn the recording into text, then answer it
    func transcribeAndAsk(_ file: URL) {
        guard NotchySettings.shared.enabled else { return }
        task?.cancel()
        state = .thinking(String(localized: "Writing down what you said"))
        NotchyPresence.shared.peek(mood: .thinking, seconds: 90)
        task = Task { @MainActor [weak self] in
            defer { try? FileManager.default.removeItem(at: file) }
            do {
                let said = try await NotchyTranscriber.transcribe(file)
                guard !Task.isCancelled else { return }
                guard !said.isEmpty else { self?.finish(.failed(String(localized: "I didn't catch that."))); return }
                self?.ask(said)
            } catch {
                guard !Task.isCancelled else { return }
                self?.finish(.failed(error.localizedDescription))
            }
        }
    }

    /// Something said out loud or typed. The day's agenda is added only when the words are about the day, so most questions cost nothing extra.
    func ask(_ spoken: String) {
        asked = spoken
        if NotchySettings.shared.providerID(for: .text) == nil {
            // Without an AI, what is said is understood as what is written
            if let intent = NotchyUnderstanding.read(spoken).first, !{ if case .ask = intent { true } else { false } }() { perform(intent) }
            else { finish(.failed(String(localized: "Choose an AI in Settings to ask questions. Timers, reminders and sums work without one."))) }
            return
        }
        if NotchySettings.shared.voiceCommands { route(spoken); return }
        let lower = spoken.lowercased()
        let aboutDay = ["calendar", "calendario", "agenda", "today", "oggi", "giornata", "day", "impegn", "meeting", "riunion", "appuntament",
                        "schedule", "free time", "libero", "reminder", "promemoria"].contains { lower.contains($0) }
        var prompt = spoken
        if aboutDay {
            let lines = Self.agendaLines()
            prompt += lines.isEmpty ? "\n\nNothing is left on my calendar today." : "\n\nWhat is left of my day:\n\(lines.joined(separator: "\n"))"
        }
        run(label: spoken, prompt: prompt, image: nil, tools: spoken)
    }

    /// A request that may be a command: one AI call turns it into a JSON object, and plain code adds the event, the reminder
    /// or the note (or shows the answer). The agenda is added to the request only when the words are about the day.
    private func route(_ spoken: String) {
        guard NotchySettings.shared.enabled else { return }
        task?.cancel()
        clearUndo()
        let before = soFar(fresh: false)
        state = .thinking(spoken)
        NotchyPresence.shared.peek(mood: .thinking, seconds: 90)
        task = Task { @MainActor [weak self] in
            do {
                var prompt = "The user said: \"\(spoken)\""
                prompt += "\n\n" + (await NotchyTools.context(for: spoken))
                let language = NotchySettings.shared.replyLanguage
                let system = NotchyCommands.system + (language.isEmpty ? "" : " Write the \"text\" of answers in \(language).")
                let raw = try await NotchyClient.complete(prompt: prompt, system: system, task: Self.task(for: before), json: true,
                                                               history: before.map(\.asCommand))
                guard !Task.isCancelled else { return }
                let command = NotchyCommands.parse(raw)
                if case .answer(let text) = command {
                    if !text.isEmpty { self?.remember(prompt, answer: text) }
                    self?.finish(text.isEmpty ? .failed(String(localized: "It had nothing to say.")) : .reply(text))
                    return
                }
                if case .agenda(let from, let to, let ifEmpty) = command {
                    // Read the calendar and the reminders for the days asked, then have them answered in a few words
                    let lines = await NotchyBridge.shared.agenda(from: from, to: to)
                    guard !Task.isCancelled else { return }
                    if lines.isEmpty {
                        self?.remember(prompt, answer: ifEmpty ?? "Nothing.")
                        self?.finish(.reply(ifEmpty ?? "Nothing.")); return
                    }
                    let withDays = "The user asked: \"\(spoken)\"\n\nTheir calendar and reminders for those days:\n\(lines.prefix(60).joined(separator: "\n"))\n\nAnswer them briefly: say what is there, in order, with the times."
                    let answer = try await NotchyClient.complete(prompt: withDays, system: Self.systemPrompt(), task: .text)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !Task.isCancelled else { return }
                    self?.remember(withDays, answer: answer)
                    self?.finish(.reply(answer))
                    return
                }
                let done = try await NotchyDoer.run(command)
                guard !Task.isCancelled else { return }
                self?.setUndo(done)
                self?.remember(prompt, answer: "Done: " + done.summary)
                self?.finish(.reply("✓ " + done.summary))
            } catch {
                guard !Task.isCancelled else { return }
                self?.finish(.failed(error.localizedDescription))
            }
        }
    }

    private func setUndo(_ done: NotchyDone) {
        undoAction = done.undo
        undoLabel = done.summary
        undoExpiry?.cancel()
        undoExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000_000)
            if !Task.isCancelled { self?.clearUndo() }
        }
    }

    private func clearUndo() {
        undoExpiry?.cancel()
        undoAction = nil
        undoLabel = nil
    }

    // MARK: What was understood without any AI

    /// The last thing it did for you, in a few words, for as long as it can be taken back
    @Published private(set) var did: String?
    private var didTask: Task<Void, Never>?

    /// Does what a line was understood to mean. True if the field can be emptied.
    func perform(_ intent: NotchyIntent) {
        guard NotchySettings.shared.enabled else { return }
        task?.cancel(); clearUndo()
        state = .idle
        switch intent {
        case .timer(let seconds, let label):
            NotchyDay.shared.addTimer(seconds, label: label)
            // It is on the page already
            if !NotchyStage.shared.pageVisible { tell("\(NotchyDay.words(Double(seconds)))\(label.isEmpty ? "" : ", \(label)")") }
            NotchyPresence.shared.peek(mood: .happy, seconds: 2)
        case .reminder(let title, let due, let hasTime): save(.reminder(title: title, due: due, hasTime: hasTime, notes: nil, list: nil))
        case .event(let title, let start, let end): save(.event(title: title, start: start, end: end, allDay: false, location: nil, notes: nil, calendar: nil))
        case .note(let text): save(.note(title: nil, body: text))
        case .result(let value, _):
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string)
            tell(String(localized: "\(value) copied"))
        case .open(let name):
            guard let url = NotchyFinder.find(name) else { asked = name; finish(.failed(String(localized: "There is no app or folder called \(name) on this Mac."))); return }
            NSWorkspace.shared.open(url)
            NotchyStage.shared.close(after: 0)
        case .site(let url):
            NSWorkspace.shared.open(url)
            NotchyStage.shared.close(after: 0)
        case .money(let amount, let from, let to): look(up: String(localized: "\(NotchySums.write(amount)) \(from) in \(to)")) { try await NotchyTools.exchange(amount, from: from, to: to) }
        case .clock(let place): look(up: String(localized: "Time in \(place)")) { try await NotchyTools.clock(in: place) }
        case .weather(let question): look(up: question) { await NotchyTools.weatherReply(for: question) }
        case .ask(let question):
            guard NotchySettings.shared.providerID(for: .text) != nil else { NotchyBridge.shared.host?.openSettings(); return }
            ask(question)
        }
    }

    private func save(_ command: NotchyCommand) {
        task = Task { @MainActor [weak self] in
            do {
                let done = try await NotchyDoer.run(command)
                guard let self, !Task.isCancelled else { return }
                self.setUndo(done)
                self.tell(done.summary)
                NotchyPresence.shared.peek(mood: .happy, seconds: 2)
                NotchyDay.shared.refresh()
            } catch { self?.finish(.failed(error.localizedDescription)) }
        }
    }

    /// Something that has to be looked up, but not by an AI
    private func look(up label: String, _ find: @escaping () async throws -> String) {
        asked = label
        state = .thinking(label)
        thread = []
        task = Task { @MainActor [weak self] in
            do {
                let found = try await find()
                if !Task.isCancelled { self?.finish(.reply(found)) }
            } catch { if !Task.isCancelled { self?.finish(.failed(error.localizedDescription)) } }
        }
    }

    /// Something you did on the page itself, that can be taken back too
    func didByHand(_ text: String, undo: (() async -> Void)?) {
        clearUndo()
        if let undo { undoAction = undo; undoLabel = text }
        tell(text)
    }

    private func tell(_ text: String) {
        did = text
        if !NotchyStage.shared.pageVisible { NotchyBridge.shared.popup(icon: "checkmark", title: String(localized: "Done"), subtitle: text, seconds: 4) }
        didTask?.cancel()
        didTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            if !Task.isCancelled { self?.did = nil }
        }
    }

    #if DEBUG
    /// The demo video's made-up answer: Notchy looks thoughtful for a moment, then answers with the text it was given
    func demoReply(thinking seconds: Double, text: String) {
        task?.cancel()
        state = .thinking("what you said")
        NotchyPresence.shared.peek(mood: .thinking, seconds: seconds + 1)
        NotchyBridge.shared.popup(icon: "ellipsis.bubble", title: String(localized: "Notchy is reading…"), subtitle: "what you said", seconds: seconds, opensPage: true)
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { self?.finish(.reply(text)) }
        }
    }
    #endif

    /// Takes back what was just added
    func undo() {
        guard let action = undoAction else { return }
        clearUndo()
        Task { @MainActor [weak self] in
            await action()
            NotchyDay.shared.refresh()
            // On its page the thing is seen to go
            if self?.did != nil { self?.did = nil } else { self?.finish(.reply(String(localized: "Undone."))) }
        }
    }

    /// "Look at the screen": the text on the screen is read on the Mac; a picture is sent only if there is almost no text
    func lookAtScreen() {
        guard NotchySettings.shared.enabled else { return }
        task?.cancel()
        state = .thinking("your screen")
        NotchyPresence.shared.peek(mood: .thinking, seconds: 90)
        task = Task { @MainActor [weak self] in
            do {
                let look = try await NotchyScreen.capture()
                guard !Task.isCancelled else { return }
                if let png = look.png {
                    self?.run(label: "your screen", prompt: "Tell me in a couple of short sentences what I am looking at, and anything I should notice.", image: png, task: .vision, fresh: true)
                } else {
                    self?.run(label: "your screen", prompt: "This is the text on my screen, read on my Mac:\n\n\(look.text.prefix(10_000))\n\nTell me in a couple of short sentences what I am looking at, and anything I should notice.", image: nil, fresh: true)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.finish(.failed(error.localizedDescription))
            }
        }
    }

    /// "Plan my day": Notchy reads today's events and reminders from the Mac, and only if there is something to plan does it ask
    /// the text provider. Only titles and times are sent: no places, notes or attendees.
    func planDay() {
        guard NotchyBridge.shared.hasCalendarAccess() else {
            finish(.failed(String(localized: "I can't see your calendar yet. Allow Calendar in Settings → General → Permissions.")))
            return
        }
        let now = Date()
        let clock = DateFormatter(); clock.dateFormat = "HH:mm"
        let lines = Self.agendaLines()
        guard !lines.isEmpty else {
            finish(.reply(String(localized: "Nothing left on your calendar today. The rest of the day is yours.")))
            return
        }
        let prompt = """
            It is \(clock.string(from: now)). This is what is left of my day:
            \(lines.joined(separator: "\n"))

            Help me organise it: what comes next, where there is free time, and one useful suggestion. \
            Three or four short lines at most.
            """
        run(label: String(localized: "Your day"), prompt: prompt, image: nil, fresh: true)
    }

    private func run(label: String, prompt: String, image: Data?, task kind: NotchyTask = .text, tools: String? = nil, fresh: Bool = false) {
        guard NotchySettings.shared.enabled else {
            NotchyBridge.shared.popup(icon: "face.smiling", title: String(localized: "Notchy is off"), subtitle: String(localized: "Turn it on in Settings → Notchy"), seconds: 4)
            return
        }
        task?.cancel()
        let before = soFar(fresh: fresh)
        asked = label
        state = .thinking(label)
        NotchyPresence.shared.peek(mood: .thinking, seconds: 90)
        if !NotchyStage.shared.pageVisible {
            NotchyBridge.shared.popup(icon: "ellipsis.bubble", title: String(localized: "Notchy is reading…"), subtitle: label, seconds: 4, opensPage: true)
        }
        task = Task { @MainActor [weak self] in
            do {
                var full = prompt
                // Before answering a question, find out what it needs: the time, and the weather if that is the subject
                if let tools { full += "\n\n" + (await NotchyTools.context(for: tools)) }
                let answer = try await NotchyClient.complete(prompt: full, system: Self.systemPrompt(), task: kind == .text ? Self.task(for: before) : kind,
                                                               image: image, history: before)
                guard !Task.isCancelled else { return }
                let clean = answer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { self?.remember(full, image: image, answer: clean) }
                self?.finish(clean.isEmpty ? .failed(String(localized: "It had nothing to say.")) : .reply(clean))
            } catch {
                guard !Task.isCancelled else { return }
                self?.finish(.failed(error.localizedDescription))
            }
        }
    }

    private func finish(_ result: State) {
        state = result
        // On its own page the answer is already in front of you
        let onPage = NotchyStage.shared.pageVisible
        freshTask?.cancel()
        fresh = true
        freshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { self?.fresh = false }
        }
        switch result {
        case .reply(let text):
            NotchyPresence.shared.peek(mood: .happy, seconds: 8)
            NotchyStage.shared.close(after: NotchyStage.readingTime(text))
            if onPage { return }
            let line = text.replacingOccurrences(of: "\n", with: " ")
            NotchyBridge.shared.popup(icon: "face.smiling", title: "Notchy", subtitle: String(line.prefix(110)) + (line.count > 110 ? "…" : ""), seconds: 12, opensPage: true)
        case .failed(let why):
            NotchyPresence.shared.peek(mood: .sleepy, seconds: 4)
            NotchyStage.shared.close(after: NotchyStage.readingTime(why))
            if onPage { return }
            NotchyBridge.shared.popup(icon: "exclamationmark.bubble", title: String(localized: "Notchy could not"), subtitle: String(why.prefix(110)), tint: .orange, seconds: 8, opensPage: true)
        default: break
        }
    }

    /// Something Notchy noticed by itself (an email from someone on your list): shown like an answer, without asking any AI
    func note(_ text: String, title: String) {
        guard NotchySettings.shared.enabled else { return }
        asked = title
        thread = []
        state = .reply(text)
        NotchyPresence.shared.peek(mood: .curious, seconds: 8)
        NotchyBridge.shared.popup(icon: "envelope.fill", title: title, subtitle: String(text.prefix(110)), seconds: 10, opensPage: true)
    }

    func clear() { task?.cancel(); thread = []; clearUndo(); state = .idle; NotchyPresence.shared.peek(mood: .calm, seconds: 0.1) }

    // MARK: Remind me

    /// Puts the answer in Reminders: its first line is the title, the rest its notes
    func remind(_ text: String, at date: Date) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        let title = String((lines.first ?? "").prefix(120))
        Task { @MainActor [weak self] in
            do {
                let done = try await NotchyDoer.run(.reminder(title: title, due: date, hasTime: true, notes: text == title ? nil : text, list: nil))
                self?.setUndo(done)
                self?.finish(.reply("✓ " + done.summary))
            } catch { self?.finish(.failed(error.localizedDescription)) }
        }
    }

    /// Seven this evening, while that is still to come
    static func evening(_ now: Date = Date()) -> Date? {
        Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: now).flatMap { $0.timeIntervalSince(now) > 900 ? $0 : nil }
    }

    static func morning(_ now: Date = Date()) -> Date {
        let day = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? now.addingTimeInterval(43_200)
    }

    // MARK: Reading files

    private static func readText(_ url: URL) -> String? {
        if url.pathExtension.lowercased() == "pdf" {
            guard let doc = PDFDocument(url: url) else { return nil }
            return (0..<min(doc.pageCount, 30)).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
        }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 3_000_000,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1).flatMap { $0.contains("\0") ? nil : $0 }
    }

    private static func png(_ image: NSImage) -> Data? {
        // Downscale: a huge screenshot costs many tokens and the answer does not need it
        let maxSide: CGFloat = 1280
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = NSSize(width: size.width * scale, height: size.height * scale)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: target))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
