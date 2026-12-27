// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Tells Notchy when its page is on the screen: it then has no need to show a message under the notch as well
final class NotchyPageHost: NSHostingView<NotchyNotchView> {
    required init(rootView: NotchyNotchView) { super.init(rootView: rootView); sizingOptions = [] }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotchyStage.shared.page(self, onScreen: window != nil)
    }
}

/// Notchy's page in the notch: the square on the left, as full as your day is done. On the right the field you write in, and under it
/// what Notchy understood, an answer, or your day.
struct NotchyNotchView: View {
    @ObservedObject private var settings = NotchySettings.shared
    @ObservedObject private var assistant = NotchyAssistant.shared
    @ObservedObject private var day = NotchyDay.shared
    @ObservedObject private var voice = NotchyVoice.shared
    @ObservedObject private var loudness = NotchyVoice.shared.loudness
    @ObservedObject private var themes = LevelThemes.shared
    @State private var draft: String
    @State private var chosen = 0
    @State private var petted = false
    @State private var gaze = CGPoint.zero
    @State private var copied = false
    @State private var petTask: Task<Void, Never>?
    @FocusState private var typing: Bool

    init(draft: String = "") { _draft = State(initialValue: draft) }

    private var hasAI: Bool { settings.providerID(for: .text) != nil }
    private var meanings: [NotchyIntent] {
        var list = NotchyUnderstanding.read(draft)
        // Without an AI the offer to ask one is there only when nothing else fits
        if !hasAI, list.count > 1 { list.removeAll { if case .ask = $0 { true } else { false } } }
        // In the middle of a conversation what you write goes on with it
        if hasAI, assistant.talking, let ask = list.firstIndex(where: { if case .ask = $0 { true } else { false } }) { list.insert(list.remove(at: ask), at: 0) }
        return Array(list.prefix(3))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 2) {
                // Three yes/no questions every few seconds, only while this page is on screen
                TimelineView(.periodic(from: .now, by: 4)) { _ in
                    NotchyBuddy(mood: mood, size: 152, fill: day.fullness, gaze: gaze, voice: voice.listening ? loudness.level : 0, accessories: NotchyAccessory.current())
                }
                .contentShape(Rectangle())
                .onTapGesture { pet() }
                Text(tally).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1)
            }
            .frame(width: 152)
            VStack(alignment: .leading, spacing: 10) {
                field
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(.leading, 20).padding(.trailing, 24).padding(.top, 4).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                NotchyStage.shared.pointerInside = true
                gaze = CGPoint(x: max(-1, min(1, (p.x - 96) / 260)), y: max(-1, min(1, (p.y - 84) / 110)))
            case .ended:
                NotchyStage.shared.pointerInside = false
                gaze = .zero
            }
        }
        .onReceive(NotchyStage.shared.writing) { typing = true }
        .onChange(of: draft) { chosen = 0 }
        .environment(\.colorScheme, .dark)
    }

    /// What its liquid stands for
    private var tally: String {
        let done = day.done + day.ticked.count, all = done + day.open
        return all == 0 ? String(localized: "Nothing due today") : day.open == 0 ? String(localized: "All done today") : String(localized: "\(done) of \(all) done")
    }

    private var thinking: Bool { if case .thinking = assistant.state { return true } else { return false } }

    private var mood: NotchyMood {
        if voice.listening || !draft.isEmpty { return .curious }
        if petted { return .happy }
        switch assistant.state {
        case .thinking: return .thinking
        case .reply: return assistant.fresh ? .happy : .calm
        case .failed: return .sleepy
        case .idle: return assistant.did != nil ? .happy : .calm
        }
    }

    // MARK: Under the field

    @ViewBuilder private var content: some View {
        if voice.listening {
            headline(String(localized: "I'm listening"), voice.handsFree ? String(localized: "Press the microphone when you are done") : String(localized: "Let go when you are done"))
        } else if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(spacing: 4) { ForEach(Array(meanings.enumerated()), id: \.offset) { i, meaning in row(meaning, on: i == chosen) } }
        } else {
            switch assistant.state {
            case .thinking(let what): headline(String(localized: "One moment…"), what)
            case .reply(let text): answer(text)
            case .failed(let why):
                VStack(alignment: .leading, spacing: 10) {
                    Text(why).font(Level.font(15)).foregroundStyle(Level.ink).lineLimit(4).textSelection(.enabled)
                    Button("Close") { assistant.clear() }.buttonStyle(LevelButtonStyle(height: 30))
                }
                .padding(.top, 6)
            case .idle: today
            }
        }
    }

    private func headline(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Level.font(24, .semibold)).foregroundStyle(Level.ink)
            Text(detail).font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(2)
        }
        .padding(.top, 6)
    }

    // MARK: What it understood

    private func row(_ meaning: NotchyIntent, on: Bool) -> some View {
        let words = Self.words(meaning, hasAI: hasAI)
        return Button { run(meaning) } label: {
            HStack(spacing: 12) {
                Image(systemName: words.symbol).font(.system(size: 14, weight: .semibold)).frame(width: 20)
                Text(words.title).font(Level.font(15, .semibold)).lineLimit(1)
                Text(words.detail).font(Level.font(14)).opacity(0.75).lineLimit(1)
                Spacer(minLength: 0)
                if on { Image(systemName: "return").font(.system(size: 12, weight: .semibold)).opacity(0.7) }
            }
            .foregroundStyle(on ? Level.onAccent : Level.ink)
            .padding(.horizontal, 14).frame(height: 38)
            .background(on ? Level.accent : Level.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(words.detail.isEmpty ? words.title : "\(words.title), \(words.detail)")
    }

    static func words(_ meaning: NotchyIntent, hasAI: Bool) -> (symbol: String, title: String, detail: String) {
        switch meaning {
        case .timer(let s, let label): return ("timer", label.isEmpty ? String(localized: "Timer") : label, String(localized: "rings in \(NotchyDay.words(Double(s)))"))
        case .reminder(let title, let due, let hasTime): return ("checklist", title, due.map { String(localized: "to do \(when($0, hasTime))") } ?? String(localized: "to do, with no date"))
        case .event(let title, let start, let end): return ("calendar", title, String(localized: "in the calendar \(when(start, true)) to \(end.formatted(date: .omitted, time: .shortened))"))
        case .note(let text): return ("note.text", text, String(localized: "in Notes"))
        case .result(let value, _): return ("equal", value, String(localized: "press Return to copy"))
        case .money(let amount, let from, let to): return ("eurosign", String(localized: "\(NotchySums.write(amount)) \(from) in \(to)"), String(localized: "at today's rate"))
        case .clock(let place): return ("clock", String(localized: "Time in \(place)"), "")
        case .weather(let text): return ("cloud.sun", NotchyUnderstanding.capital(text), "")
        case .open(let name): return ("arrow.up.forward.app", String(localized: "Open \(name)"), "")
        case .site(let url): return ("safari", String(localized: "Open \(url.host ?? url.absoluteString)"), "")
        case .ask(let text): return ("sparkle", hasAI ? String(localized: "Ask: \(text)") : String(localized: "Ask an AI"), hasAI ? "" : String(localized: "choose one in Settings first"))
        }
    }

    private static func when(_ date: Date, _ time: Bool) -> String {
        let cal = Calendar.current
        let day = cal.isDateInToday(date) ? String(localized: "today") : cal.isDateInTomorrow(date) ? String(localized: "tomorrow") : date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return time ? String(localized: "\(day) at \(date.formatted(date: .omitted, time: .shortened))") : day
    }

    // MARK: Your day

    private var today: some View {
        VStack(alignment: .leading, spacing: 4) {
            if day.timers.isEmpty && day.meetings.isEmpty && day.tasks.isEmpty { if assistant.did == nil { examples } }
            else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 4) {
                        ForEach(day.timers) { TimerRow(timer: $0) }
                        ForEach(day.meetings) { MeetingRow(meeting: $0) }
                        ForEach(day.tasks) { TaskRow(task: $0, ticked: day.ticked.contains($0.id)) }
                    }
                }
            }
            // Under the list, so that nothing moves under the pointer when it comes and goes
            if let did = assistant.did {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).frame(width: 20)
                    Text(did).font(Level.font(14)).lineLimit(1)
                    Spacer(minLength: 0)
                    if assistant.undoLabel != nil { Button("Undo") { assistant.undo() }.buttonStyle(LevelButtonStyle(height: 28)) }
                }
                .foregroundStyle(Level.ink).padding(.leading, 14).padding(.trailing, 4).frame(height: 36)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: day.tasks).animation(.easeOut(duration: 0.2), value: day.timers).animation(.easeOut(duration: 0.2), value: assistant.did)
    }

    /// Nothing on the list: things to try, that write themselves in the field
    private var examples: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your day is free. Try one of these").font(Level.font(14)).foregroundStyle(Level.secondary).padding(.top, 4)
            HStack(spacing: 8) { ForEach([String(localized: "Pasta 10 min"), String(localized: "Call Anna tomorrow at 9"), String(localized: "18% of 240")], id: \.self, content: example) }
            HStack(spacing: 8) { ForEach([String(localized: "20 usd in eur"), String(localized: "Time in Tokyo"), String(localized: "Open Downloads")], id: \.self, content: example) }
        }
    }
    private func example(_ text: String) -> some View {
        Button(text) { draft = text; typing = true }.buttonStyle(LevelButtonStyle(height: 34))
    }

    // MARK: An answer

    private func answer(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(assistant.asked).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                if assistant.undoLabel != nil { icon("arrow.uturn.backward", String(localized: "Undo")) { assistant.undo() } }
                icon(copied ? "checkmark" : "doc.on.doc", String(localized: "Copy")) {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                }
                Menu {
                    Button("In an hour") { assistant.remind(text, at: Date().addingTimeInterval(3600)) }
                    if let evening = NotchyAssistant.evening() { Button("This evening") { assistant.remind(text, at: evening) } }
                    Button("Tomorrow morning") { assistant.remind(text, at: NotchyAssistant.morning()) }
                } label: { Image(systemName: "bell").frame(width: 30, height: 28) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 30, height: 28).tint(Level.secondary)
                    .help("Remind me").accessibilityLabel("Remind me")
                icon("xmark", String(localized: "Back to your day")) { assistant.clear() }
            }
            ScrollView {
                Text(text).font(Level.font(text.count < 160 ? 17 : 15)).foregroundStyle(Level.ink).lineSpacing(2)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func icon(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View { PlainIcon(symbol: symbol, name: name, action: action) }

    // MARK: The field

    private var field: some View {
        HStack(spacing: 6) {
            TextField("", text: $draft, prompt: Text(assistant.talking ? String(localized: "Go on…") : String(localized: "Write what you need: pasta 10 min, call Anna tomorrow at 9")).foregroundStyle(Level.secondary))
                .textFieldStyle(.plain).font(Level.font(15)).foregroundStyle(Level.ink)
                .focused($typing).onSubmit(send)
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.tab) { move(1) }
                .onKeyPress(.escape) {
                    if draft.isEmpty { typing = false; NotchyStage.shared.shut() } else { draft = "" }
                    return .handled
                }
                .accessibilityLabel("Write to Notchy")
            if draft.isEmpty {
                if hasAI {
                    round("calendar.badge.clock", String(localized: "Plan my day"), on: false) { assistant.planDay() }.disabled(thinking)
                    round("eye", String(localized: "Look at the screen"), on: false) { assistant.lookAtScreen() }.disabled(thinking)
                }
                if settings.providerID(for: .speech) != nil {
                    round(voice.listening ? "stop.fill" : "mic.fill", voice.listening ? String(localized: "Stop listening") : String(localized: "Talk"), on: voice.listening) { voice.toggle() }.disabled(thinking)
                }
            } else {
                round("arrow.up", String(localized: "Do it"), on: true, action: send).disabled(thinking)
            }
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .frame(height: 44)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Level.accent.opacity(typing ? 0.8 : 0), lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture { typing = true }
    }

    private func round(_ symbol: String, _ name: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? Level.onAccent : Level.ink)
                .frame(width: 32, height: 32)
                .background(on ? Level.accent : Level.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        guard !meanings.isEmpty else { return .ignored }
        chosen = (chosen + step + meanings.count) % meanings.count
        return .handled
    }

    private func send() {
        guard !thinking else { return }
        let list = meanings
        guard list.indices.contains(chosen) else { return }
        run(list[chosen])
    }

    private func run(_ meaning: NotchyIntent) {
        draft = ""
        assistant.perform(meaning)
        typing = true
    }

    private func pet() {
        petTask?.cancel()
        petted = true
        petTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled { petted = false }
        }
    }
}

private struct PlainIcon: View {
    let symbol: String, name: String
    var ink = Level.secondary
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(ink)
                .frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

// MARK: - The rows of the day

/// A timer, drained by the time that passes
private struct TimerRow: View {
    let timer: NotchyTimer
    @State private var over = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { now in
            let left = timer.left(now.date)
            Glass(level: left / timer.length, edge: .leading, moving: timer.paused == nil, wave: 2, length: 36, radius: 12) {
                HStack(spacing: 12) {
                    Image(systemName: timer.paused == nil ? "timer" : "pause.fill").font(.system(size: 14, weight: .semibold)).frame(width: 20)
                    Text(timer.name).font(Level.font(15, .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(NotchyDay.clock(left)).font(Level.font(15, .semibold)).padding(.trailing, over ? 96 : 0)
                }
                .padding(.horizontal, 14).frame(height: 36).frame(maxWidth: .infinity)
            }
            .frame(height: 36)
        }
        .overlay(alignment: .trailing) {
            if over {
                HStack(spacing: 2) {
                    PlainIcon(symbol: "plus", name: String(localized: "Five more minutes"), ink: Level.ink) { NotchyDay.shared.add(minutes: 5, to: timer) }
                    PlainIcon(symbol: timer.paused == nil ? "pause.fill" : "play.fill", name: timer.paused == nil ? String(localized: "Pause") : String(localized: "Go on"), ink: Level.ink) { NotchyDay.shared.pause(timer) }
                    PlainIcon(symbol: "xmark", name: String(localized: "Remove the timer"), ink: Level.ink) { NotchyDay.shared.remove(timer) }
                }
                .background(Level.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).padding(.trailing, 4).accessibilityHidden(true)
            }
        }
        .onHover { over = $0 }
        // The buttons are there only under the pointer: the same things, for who does not use one
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Five more minutes")) { NotchyDay.shared.add(minutes: 5, to: timer) }
        .accessibilityAction(named: timer.paused == nil ? Text("Pause") : Text("Go on")) { NotchyDay.shared.pause(timer) }
        .accessibilityAction(named: Text("Remove the timer")) { NotchyDay.shared.remove(timer) }
    }
}

private struct MeetingRow: View {
    let meeting: NotchyDay.Meeting
    var body: some View {
        let now = meeting.start <= Date()
        HStack(spacing: 12) {
            Image(systemName: "calendar").font(.system(size: 14, weight: .semibold)).frame(width: 20)
            Text(meeting.title).font(Level.font(15, .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Text(now ? String(localized: "until \(meeting.end.formatted(date: .omitted, time: .shortened))") : meeting.start.formatted(date: .omitted, time: .shortened))
                .font(Level.font(14)).foregroundStyle(Level.secondary)
            if let link = meeting.link { Button("Join") { NSWorkspace.shared.open(link) }.buttonStyle(LevelButtonStyle(.accent, height: 28)) }
        }
        .foregroundStyle(Level.ink).padding(.leading, 14).padding(.trailing, meeting.link == nil ? 14 : 4).frame(height: 36)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct TaskRow: View {
    let task: NotchyDay.Task
    let ticked: Bool
    @State private var over = false

    var body: some View {
        HStack(spacing: 12) {
            Button { NotchyDay.shared.toggle(task) } label: {
                HStack(spacing: 12) {
                    Image(systemName: ticked ? "checkmark.circle.fill" : "circle").font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ticked ? Level.accent : Level.secondary).frame(width: 20)
                    Text(task.title).font(Level.font(15, .semibold)).lineLimit(1).strikethrough(ticked)
                        .foregroundStyle(ticked ? Level.secondary : Level.ink)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.title).accessibilityValue(ticked ? String(localized: "done") : String(localized: "to do"))
            .accessibilityAction(named: Text("Move it to tomorrow")) { if !ticked { NotchyDay.shared.postpone(task) } }
            if over && !ticked { Button("Tomorrow") { NotchyDay.shared.postpone(task) }.buttonStyle(LevelButtonStyle(height: 28)).help("Move it to tomorrow") }
            else { Text(due).font(Level.font(14)).foregroundStyle(Level.secondary) }
        }
        .padding(.leading, 14).padding(.trailing, over && !ticked ? 4 : 14).frame(height: 36)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { over = $0 }
    }

    private var due: String {
        if ticked { return String(localized: "done") }
        guard let date = task.due else { return "" }
        if task.late { return Calendar.current.isDateInToday(date) ? String(localized: "since \(date.formatted(date: .omitted, time: .shortened))") : String(localized: "since \(date.formatted(.dateTime.day().month(.abbreviated)))") }
        return task.hasTime ? date.formatted(date: .omitted, time: .shortened) : ""
    }
}
