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

/// Notchy's page in the notch: the buddy on the left; on the right your day or the conversation, and the field to write in
struct NotchyNotchView: View {
    @ObservedObject private var settings = NotchySettings.shared
    @ObservedObject private var assistant = NotchyAssistant.shared
    @ObservedObject private var voice = NotchyVoice.shared
    @ObservedObject private var loudness = NotchyVoice.shared.loudness
    @ObservedObject private var themes = LevelThemes.shared
    @State private var draft = ""
    @State private var petted = false
    @State private var gaze = CGPoint.zero
    @State private var copied = false
    @State private var petTask: Task<Void, Never>?
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 24) {
            // Three yes/no questions every few seconds, only while this page is on screen
            TimelineView(.periodic(from: .now, by: 4)) { _ in
                NotchyBuddy(mood: mood, size: 164, gaze: gaze, voice: voice.listening ? loudness.level : 0, accessories: NotchyAccessory.current())
            }
            .contentShape(Rectangle())
            .onTapGesture { pet() }
            VStack(alignment: .leading, spacing: 12) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if settings.providerID(for: .text) != nil { field }
            }
        }
        .padding(.leading, 20).padding(.trailing, 24).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                NotchyStage.shared.pointerInside = true
                gaze = CGPoint(x: max(-1, min(1, (p.x - 102) / 260)), y: max(-1, min(1, (p.y - 74) / 110)))
            case .ended:
                NotchyStage.shared.pointerInside = false
                gaze = .zero
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private var thinking: Bool { if case .thinking = assistant.state { return true } else { return false } }

    private var mood: NotchyMood {
        if voice.listening { return .curious }
        if petted { return .happy }
        switch assistant.state {
        case .thinking: return .thinking
        case .reply: return assistant.fresh ? .happy : .calm
        case .failed: return .sleepy
        case .idle: return .calm
        }
    }

    // MARK: What it says

    @ViewBuilder private var content: some View {
        if voice.listening {
            headline("I'm listening", voice.handsFree ? "Press the microphone when you are done" : "Let go when you are done")
        } else {
            switch assistant.state {
            case .thinking(let what): headline("One moment…", what)
            case .reply(let text): answer(text)
            case .failed(let why):
                VStack(alignment: .leading, spacing: 10) {
                    Text(why).font(Level.font(15)).foregroundStyle(Level.ink).lineLimit(4).textSelection(.enabled)
                    Button("Close") { assistant.clear() }.buttonStyle(LevelButtonStyle(height: 30))
                }
                .padding(.top, 8)
            case .idle: rest
            }
        }
    }

    private func headline(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Level.font(24, .semibold)).foregroundStyle(Level.ink)
            Text(detail).font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(2)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var rest: some View {
        if settings.providerID(for: .text) == nil {
            VStack(alignment: .leading, spacing: 14) {
                headline("Choose who answers", "An AI you have a key for, or one that runs on this Mac.")
                Button("Open settings") { NotchyBridge.shared.host?.openSettings() }.buttonStyle(LevelButtonStyle(.accent))
            }
        } else {
            // Read on the Mac, no AI involved
            let next = NotchyBridge.shared.nextEventLine(), left = NotchyBridge.shared.agendaLines().count
            VStack(alignment: .leading, spacing: 14) {
                headline(next ?? "Nothing else today", next == nil ? "Ask me something, or drop a file on the notch." : left > 1 ? "\(left - 1) more today" : "Then you are free")
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Button { assistant.planDay() } label: { Label("Plan my day", systemImage: "calendar.badge.clock") }
                    Button { assistant.lookAtScreen() } label: { Label("Look at the screen", systemImage: "eye") }
                }
                .buttonStyle(LevelButtonStyle(height: 34))
            }
        }
    }

    private func answer(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(assistant.asked).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                if assistant.undoLabel != nil { icon("arrow.uturn.backward", "Undo") { assistant.undo() } }
                icon(copied ? "checkmark" : "doc.on.doc", "Copy") {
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
                icon("square.and.pencil", "Start a new topic") { assistant.clear() }
            }
            ScrollView {
                Text(text).font(Level.font(text.count < 160 ? 17 : 15)).foregroundStyle(Level.ink).lineSpacing(2)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func icon(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(Level.secondary)
                .frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }

    // MARK: The field

    private var field: some View {
        HStack(spacing: 8) {
            TextField("", text: $draft, prompt: Text(assistant.talking ? "Go on…" : "Ask, or drop a file on the notch").foregroundStyle(Level.secondary))
                .textFieldStyle(.plain).font(Level.font(15)).foregroundStyle(Level.ink)
                .focused($typing).onSubmit(send)
                .accessibilityLabel("Ask Notchy")
            if draft.trimmingCharacters(in: .whitespaces).isEmpty, settings.providerID(for: .speech) != nil {
                round(voice.listening ? "stop.fill" : "mic.fill", voice.listening ? "Stop listening" : "Talk", on: voice.listening) { voice.toggle() }
                    .disabled(thinking)
            } else {
                round("arrow.up", "Send", on: !draft.isEmpty, action: send).disabled(thinking || draft.isEmpty)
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

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !thinking else { return }
        draft = ""
        assistant.ask(text)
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
