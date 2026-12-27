// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// Notchy's settings, one topic per tab so nothing is crowded: how it behaves, which AI does what, voice and screen, day and email.
struct NotchySettingsView: View {
    @ObservedObject private var settings = NotchySettings.shared
    @State private var tab: Tab = .general

    enum Tab: String, CaseIterable, Identifiable {
        case general = "General", ai = "AI", voice = "Voice & screen", day = "Day & email"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: return String(localized: "General")
            case .ai:      return "AI"
            case .voice:   return String(localized: "Voice & screen")
            case .day:     return String(localized: "Day & email")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20).padding(.bottom, 6)
            switch tab {
            case .general: GeneralTab()
            case .ai:      AITab()
            case .voice:   VoiceTab()
            case .day:     DayTab()
            }
        }
        .navigationTitle("Notchy")
    }

    private var header: some View {
        HStack(spacing: 16) {
            NotchyBuddy(mood: settings.enabled ? .calm : .sleepy, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text("Notchy").font(.headline)
                Text("Keeps your day, and does what you write.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject private var settings = NotchySettings.shared

    var body: some View {
        Form {
            Section {
                Picker("How lively", selection: $settings.level) {
                    ForEach(NotchyLevel.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: { Text(settings.level.detail) }

            Section {
                Toggle("Show its page in the notch", isOn: $settings.pageVisible)
                Picker("Answer in", selection: $settings.replyLanguage) {
                    Text("The language of the text").tag("")
                    Divider()
                    ForEach(["Italiano", "English", "Español", "Français", "Deutsch", "Português", "Nederlands", "Polski", "Română", "Українська", "Русский", "Türkçe", "العربية", "हिन्दी", "日本語", "한국어", "中文"], id: \.self) { Text($0).tag($0) }
                }
            } footer: { Text("Answers appear in writing under the notch. Point at it to read them in full and go on asking.") }

            Section {
                LabeledContent("A timer", value: String(localized: "pasta 10 min"))
                LabeledContent("A reminder", value: String(localized: "call Anna tomorrow at 9"))
                LabeledContent("An event", value: String(localized: "meeting Friday 3-4pm"))
                LabeledContent("A note", value: String(localized: "note: idea for the logo"))
                LabeledContent("Sums and conversions", value: String(localized: "18% of 240, 5 km in miles, 20 usd in eur"))
                LabeledContent("The rest of the world", value: String(localized: "weather Rome, time in Tokyo"))
                LabeledContent("Apps, folders and sites", value: String(localized: "open Safari, open Downloads, github.com"))
            } header: { Text("What you can write") } footer: {
                Text("In Italian or English, no AI needed. Notchy shows what it understood before you press Return. Give “Write to Notchy” a shortcut in Settings → Extensions to write from any app.")
            }

            Section {
                Text("Drop a file on the right half of the notch.")
                Text("Right-click selected text, or a file in Finder → Services → Send to Notchy.")
                Text("Hold your voice shortcut and speak (Voice & screen).")
            } header: { Text("With an AI") } footer: { Text("Choose one in the AI tab to ask questions, plan your day and look at the screen.") }
        }
        .formStyle(.grouped)
    }
}

// MARK: - AI

private struct AITab: View {
    @ObservedObject private var settings = NotchySettings.shared
    @State private var savedKeys: Set<String> = []

    var body: some View {
        Form {
            ForEach(NotchyTask.allCases) { task in taskSection(task) }

            Section {
                ForEach(NotchyProvider.all.filter(\.needsKey)) { provider in
                    KeyRow(provider: provider, saved: savedKeys.contains(provider.id)) { await refreshKeys() }
                }
            } header: { Text("Keys") } footer: {
                Text("Keys are kept in the macOS Keychain and sent only to their own provider.")
            }
        }
        .formStyle(.grouped)
        .task { await refreshKeys() }
    }

    private func refreshKeys() async {
        var found: Set<String> = []
        for p in NotchyProvider.all where p.needsKey { if await NotchyKeychain.hasKey(p.id) { found.insert(p.id) } }
        savedKeys = found
    }

    @ViewBuilder
    private func taskSection(_ task: NotchyTask) -> some View {
        let options = NotchyProvider.options(for: task)
        let current = settings.providerID(for: task)
        Section {
            Picker(task.title, selection: Binding(
                get: { current ?? "" },
                set: { settings.setProvider($0.isEmpty ? nil : $0, for: task) })) {
                Text("None").tag("")
                ForEach(options) { Text($0.name).tag($0.id) }
            }
            if let id = current, let provider = NotchyProvider.provider(id), provider.kind != .system {
                // The big providers have one fixed address; only servers you run yourself need one
                if provider.id == "ollama" || provider.id == "vllm" {
                    TextField("Address", text: Binding(get: { settings.baseURL(for: provider) },
                                                       set: { settings.setBaseURL($0, for: provider) }))
                        .textFieldStyle(.roundedBorder)
                }
                ModelRow(provider: provider, task: task)
                TestRow(provider: provider, task: task)
            }
        } footer: { Text(task.detail) }
    }
}

// MARK: - Voice & screen

private struct VoiceTab: View {
    @ObservedObject private var settings = NotchySettings.shared
    @ObservedObject private var voice = NotchyVoice.shared

    var body: some View {
        Form {
            Section {
                LabeledContent("Shortcut") {
                    HStack {
                        Text(voice.recording ? String(localized: "Press the shortcut…") : (voice.shortcut?.label ?? "None"))
                            .foregroundStyle(voice.recording ? Color.accentColor : .primary)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.15)))
                        if voice.recording {
                            Button("Cancel") { voice.stopRecordingShortcut() }
                        } else {
                            Button("Record") { voice.startRecordingShortcut() }
                            if voice.shortcut != nil { Button("Remove") { voice.clearShortcut() } }
                        }
                    }
                }
                Toggle("Open the notch while I talk", isOn: $settings.opensWhileTalking)
                if let s = voice.shortcut, s.kind == .modifier {
                    Text("With a single key: hold it and speak, or double-tap to start hands-free and tap once to stop.")
                        .font(.caption).foregroundStyle(.secondary)
                    if s.keyCode == 63 {
                        Text("If the Mac starts dictation or the emoji picker, set “Press 🌐 key to” to “Do Nothing” in System Settings → Keyboard.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Talk to Notchy") } footer: {
                Text(settings.providerID(for: .speech) == nil
                     ? String(localized: "Choose a provider for voice to text in the AI tab first. Notchy answers in writing.")
                     : String(localized: "Click Record, then press a combination (hold to talk) or tap a single key such as Fn. Notchy listens only while you use it, for at most a minute."))
            }

            Section {
                Text("“Look at the screen” reads the text on your Mac and sends only that. When there is little text, it sends a picture to the provider you chose for images. It needs Screen Recording.")
                    .font(.callout).foregroundStyle(.secondary)
            } header: { Text("Screen") }
        }
        .formStyle(.grouped)
        .onDisappear { voice.stopRecordingShortcut() }
    }
}

// MARK: - Day & email

private struct DayTab: View {
    @ObservedObject private var mail = NotchyMail.shared
    @ObservedObject private var settings = NotchySettings.shared
    @State private var draft = ""

    var body: some View {
        Form {
            Section {
                Text("Notchy sees the calendars ticked in Settings → Calendar and the reminders in the notch. It sends their titles and times, never places, notes or people.")
                    .font(.callout).foregroundStyle(.secondary)
                TextField("My city", text: $settings.homeCity, prompt: Text("For the weather when you do not say where"))
            } header: { Text("Your day") } footer: {
                Text("The weather comes from Open-Meteo, which receives only the name of the place.")
            }

            VoiceCommandsSection()

            Section {
                Toggle("Tell me about important emails", isOn: $mail.enabled)
                if mail.enabled {
                    HStack {
                        TextField("Sender", text: $draft, prompt: Text("Add a sender: an address or part of a name"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(add)
                        Button("Add", action: add).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if mail.senders.isEmpty {
                        Text("No senders yet.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(mail.senders, id: \.self) { sender in
                            HStack {
                                Image(systemName: "envelope.fill").foregroundStyle(.secondary)
                                Text(sender)
                                Spacer()
                                Button { mail.remove(sender) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                    .buttonStyle(.plain).help("Remove \(sender)").accessibilityLabel("Remove \(sender)")
                            }
                        }
                    }
                    Toggle("Keep Mail open: reopen it, hidden, when I close it", isOn: $mail.keepMailOpen)
                    HStack {
                        Button("Check now") { mail.test() }
                        if let result = mail.testResult { Text(result).font(.caption).foregroundStyle(.secondary).lineLimit(4) }
                    }
                }
            } header: { Text("Email") } footer: {
                Text("Notchy checks the accounts in Mail every few minutes, except when it is Silent, and compares only the sender with your list. No email is sent anywhere. It works while Mail is open.")
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        mail.add(draft)
        draft = ""
    }
}

private struct KeyRow: View {
    let provider: NotchyProvider
    let saved: Bool
    let changed: () async -> Void
    @State private var key = ""

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(provider.name)
                Text(saved ? String(localized: "Key saved") : String(localized: "No key")).font(.caption).foregroundStyle(saved ? Color.green : Color.secondary)
            }
            Spacer()
            SecureField(provider.keyHint, text: $key)
                .textFieldStyle(.roundedBorder)
                .frame(width: 190)
            Button(saved ? String(localized: "Replace") : String(localized: "Save")) {
                let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { return }
                Task { await NotchyKeychain.save(value, for: provider.id); key = ""; await changed() }
            }
            .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
            if saved {
                Button("Remove", role: .destructive) { Task { await NotchyKeychain.remove(provider.id); await changed() } }
            }
        }
    }
}

/// Model choice: the models that make sense for this task first, a Refresh button that asks the provider what it really has,
/// and a field for anything else (a model of your own, a newer name).
private struct ModelRow: View {
    @ObservedObject private var settings = NotchySettings.shared
    let provider: NotchyProvider
    let task: NotchyTask
    @State private var fetched: [String] = []
    @State private var loading = false
    @State private var note: String?
    @State private var typing = false

    private static let other = "\u{0}other"

    private var options: [String] {
        var all = provider.models(for: task)
        for m in fetched where !all.contains(m) { all.append(m) }
        return all
    }

    var body: some View {
        let current = settings.model(for: provider, task: task)
        let known = options.contains(current)
        HStack {
            if options.isEmpty || typing || (!known && !current.isEmpty) {
                TextField("Model", text: Binding(get: { current }, set: { settings.setModel($0, for: provider, task: task) }))
                    .textFieldStyle(.roundedBorder)
                if !options.isEmpty {
                    Button("List") { typing = false; settings.setModel("", for: provider, task: task) }
                }
            } else {
                Picker("Model", selection: Binding(get: { current }, set: {
                    if $0 == Self.other { typing = true } else { settings.setModel($0, for: provider, task: task) }
                })) {
                    ForEach(options, id: \.self) { Text($0).tag($0) }
                    Divider()
                    Text("Other…").tag(Self.other)
                }
            }
            if provider.listsModels {
                Button {
                    loading = true; note = nil
                    Task {
                        do {
                            fetched = try await NotchyClient.listModels(provider: provider, task: task)
                            note = fetched.isEmpty ? String(localized: "The provider returned no models for this.") : String(localized: "\(fetched.count) models found.")
                        } catch { note = error.localizedDescription }
                        loading = false
                    }
                } label: {
                    Image(systemName: loading ? "hourglass" : "arrow.clockwise")
                }
                .help("Ask \(provider.name) which models it has")
                .disabled(loading)
            }
        }
        if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
    }
}

/// "Test": one tiny request for the task, so the user knows the key, the address and the model work
private struct TestRow: View {
    let provider: NotchyProvider
    let task: NotchyTask
    @State private var result: String?
    @State private var good = false
    @State private var running = false

    var body: some View {
        HStack {
            Button(running ? String(localized: "Testing…") : (task == .text ? String(localized: "Test text") : task == .vision ? String(localized: "Test images") : String(localized: "Test voice"))) {
                running = true; result = nil
                Task {
                    do {
                        switch task {
                        case .text:
                            let a = try await NotchyClient.complete(prompt: "Answer with the single word: ready", system: "Be brief.", task: .text)
                            good = true; result = String(localized: "Works: “\(a.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))”")
                        case .vision:
                            let a = try await NotchyClient.complete(prompt: "What colour is this image? Answer with one word.", system: "Be brief.",
                                                                    task: .vision, image: NotchyClient.testImage())
                            good = a.lowercased().contains("red")
                            result = good ? String(localized: "It can see images: “\(a.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))”")
                                          : String(localized: "Answered, but did not see the image: “\(a.prefix(40))”")
                        case .speech:
                            let list = try await NotchyClient.listModels(provider: provider, task: .speech)
                            let model = NotchySettings.shared.model(for: provider, task: .speech)
                            good = list.isEmpty || list.contains(model)
                            result = good ? String(localized: "Key and model look right. Voice itself is tested when the shortcut arrives.")
                                          : String(localized: "The key works but “\(model)” is not in the provider's list.")
                        }
                    } catch {
                        good = false; result = error.localizedDescription
                    }
                    running = false
                }
            }
            .disabled(running)
            if let result {
                Text(result).font(.caption).foregroundStyle(good ? Color.green : Color.orange).lineLimit(3)
            }
        }
    }
}


/// Adding things by voice: events, reminders, notes
private struct VoiceCommandsSection: View {
    @ObservedObject private var settings = NotchySettings.shared
    @State private var calendars: [String] = []
    @State private var lists: [String] = []

    var body: some View {
        Section {
            Toggle("Add events, reminders and notes by voice", isOn: $settings.voiceCommands)
            if settings.voiceCommands {
                Picker("Events go to", selection: $settings.defaultCalendar) {
                    Text("The Mac's default calendar").tag("")
                    ForEach(calendars, id: \.self) { Text($0).tag($0) }
                }
                Picker("Reminders go to", selection: $settings.defaultReminderList) {
                    Text("The Mac's default list").tag("")
                    ForEach(lists, id: \.self) { Text($0).tag($0) }
                }
            }
        } header: { Text("Add by voice") } footer: {
            Text("For example “remind me to call Anna on Friday” or “add dentist on Tuesday at 3”, in any language. Notchy adds it to Calendar, Reminders or Notes, with Undo.")
        }
        .task {
            // Names of the calendars and lists, if the access is already there (looking never asks)
            let store = EKEventStore()
            if EKEventStore.authorizationStatus(for: .event) == .fullAccess { calendars = store.calendars(for: .event).filter(\.allowsContentModifications).map(\.title).sorted() }
            if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess { lists = store.calendars(for: .reminder).filter(\.allowsContentModifications).map(\.title).sorted() }
        }
    }
}
