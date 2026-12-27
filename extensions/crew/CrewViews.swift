// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

struct CrewPage: View {
    @ObservedObject private var store = CrewStore.shared
    @ObservedObject private var themes = LevelThemes.shared

    var body: some View {
        Group {
            if let pending = store.questions.first {
                CrewQuestionView(pending: pending, more: store.questions.count - 1).id(pending.id)
            } else if store.sessions.isEmpty {
                CrewEmpty()
            } else {
                CrewList()
            }
        }
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(themes.current.id)
        .environment(\.colorScheme, .dark)
        .onAppear { store.pageAppeared(true) }
        .onDisappear { store.pageAppeared(false) }
    }
}

struct CrewButton: View {
    let title: String
    var main = false
    let action: () -> Void
    var body: some View { Button(title, action: action).buttonStyle(LevelButtonStyle(main ? .accent : .plain, height: 30)).fixedSize() }
}

// MARK: - Nothing yet

private struct CrewEmpty: View {
    @ObservedObject private var store = CrewStore.shared

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(Level.font(22, .semibold)).foregroundStyle(Level.ink)
            Text(text).font(Level.font(14)).foregroundStyle(Level.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
            if store.connected.isEmpty || store.problem != nil { CrewButton(title: String(localized: "Choose your agents"), main: true) { store.openSettings() } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var title: String {
        store.problem != nil ? String(localized: "Something is not right") : store.connected.isEmpty ? String(localized: "No agents connected") : String(localized: "Nobody is working")
    }
    private var text: String {
        if let problem = store.problem { return problem }
        if store.connected.isEmpty { return String(localized: "Connect Claude Code, Codex, OpenCode and others to see what they are doing, and answer them from here.") }
        let names = CrewAgent.all.filter { store.connected.contains($0.id) }.map(\.name)
        let list = names.formatted(.list(type: .and))
        return names.count == 1
            ? String(localized: "\(list) will show up here as soon as you give it something to do. Sessions that were already open may need to be restarted.")
            : String(localized: "\(list) will show up here as soon as you give them something to do. Sessions that were already open may need to be restarted.")
    }
}

// MARK: - Everybody

private struct CrewList: View {
    @ObservedObject private var store = CrewStore.shared
    @AppStorage(CrewStore.Key.limits) private var showLimits = true

    var body: some View {
        VStack(spacing: 4) {
            ScrollView(.vertical) {
                VStack(spacing: 4) { ForEach(store.ordered) { CrewRow(session: $0) } }
            }
            .scrollIndicators(.never)
            if showLimits, let limits = store.limits { CrewLimitsLine(limits: limits) }
        }
    }
}

/// One agent. When it has a plan, its row fills up as the steps are done.
private struct CrewRow: View {
    let session: CrewSession
    @State private var hovered = false

    var body: some View {
        Button { CrewStore.shared.go(to: session.id) } label: {
            Glass(level: progress, edge: .leading, moving: session.isBusy, wave: 3, length: 40, radius: 12, empty: hovered ? Level.raised : Level.card) {
                HStack(spacing: 12) {
                    Group {
                        // On the liquid the light takes its color from it, and the liquid is what moves
                        if progress > 0 && session.state == .working { Circle().frame(width: 8, height: 8) } else { CrewLight(state: session.state) }
                    }
                    .frame(width: 16, height: 16)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            Text(session.project).font(Level.font(15, .semibold)).layoutPriority(1)
                            if session.project != session.name { Text(session.name).font(Level.font(13)).opacity(0.7) }
                        }
                        .lineLimit(1)
                        Text(session.doing).font(Level.font(13)).lineLimit(1).truncationMode(.tail).opacity(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
                    if !session.helpers.isEmpty {
                        Label("\(session.helpers.count)", systemImage: "person.2.fill").labelStyle(.titleAndIcon).fixedSize()
                            .font(Level.font(13)).opacity(0.8).help("Helpers working for it")
                    }
                    if !session.steps.isEmpty {
                        Text("\(session.stepsDone) of \(session.steps.count)").font(Level.font(13)).opacity(0.8).fixedSize().help("Steps of its plan")
                    }
                    CrewClock(session: session)
                }
                .padding(.horizontal, 14).frame(height: 48)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help([session.title, session.task, session.doing].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
        .contextMenu {
            Button("Go to Its Window") { CrewStore.shared.go(to: session.id) }
            if let folder = session.folder { Button("Show Folder in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) } }
            Button("Remove from the List") { CrewStore.shared.remove(session.id) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.name), \(session.project), \(CrewLight.word(session.state)): \(session.doing)")
        .accessibilityHint("Goes to its window")
    }

    private var progress: Double {
        guard session.isBusy, !session.steps.isEmpty else { return 0 }
        return Double(session.stepsDone) / Double(session.steps.count)
    }
}

/// The time of this turn while it works, and how long it took afterwards
private struct CrewClock: View {
    let session: CrewSession
    var body: some View {
        Group {
            if session.isBusy {
                TimelineView(.periodic(from: session.began, by: 1)) { Text(Self.text($0.date.timeIntervalSince(session.began))) }
            } else if session.state == .idle || (session.ended ?? session.heard).timeIntervalSince(session.began) < 1 {
                Text("")
            } else {
                Text(Self.text((session.ended ?? session.heard).timeIntervalSince(session.began)))
            }
        }
        .font(Level.font(15, .semibold)).fixedSize().frame(minWidth: 40, alignment: .trailing)
    }

    static func text(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return s < 3600 ? String(format: "%d:%02d", s / 60, s % 60) : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

/// How much of the Codex plan is used
private struct CrewLimitsLine: View {
    let limits: CrewLimits
    var body: some View {
        HStack(spacing: 4) {
            ForEach(limits.windows, id: \.name) { w in
                let full = w.used >= 90
                Glass(level: min(w.used, 100) / 100, edge: .leading, moving: false, radius: 9,
                      color: full ? CrewLight.color(.waiting) : Level.accent, onColor: full ? .black : Level.onAccent) {
                    Text("Codex \(w.name): \(Int(w.used.rounded()))% used").font(Level.font(13)).lineLimit(1)
                        .padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading).frame(height: 26)
                }
                .help("Starts again \(w.resets.formatted(.dateTime.weekday(.wide).hour().minute()))")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - A question

private struct CrewQuestionView: View {
    let pending: CrewPending
    let more: Int
    @ObservedObject private var store = CrewStore.shared
    @State private var step = 0
    @State private var picked: Set<String> = []
    @State private var answers: [String: String] = [:]
    /// The question may appear right under a click meant for the list
    @State private var settled = false

    private var session: CrewSession? { store.sessions.first { $0.id == pending.session } }
    private var title: String {
        if case .choices = pending.question.kind { return String(localized: "\(pending.agent) asks") }
        return String(localized: "\(pending.agent) wants to \(pending.question.wants)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                CrewLight(state: .waiting).frame(width: 16, height: 16)
                Text(title).font(Level.font(18, .semibold)).foregroundStyle(Level.ink).layoutPriority(1)
                if let session, session.project != session.name {
                    Text(session.project).font(Level.font(14)).foregroundStyle(Level.secondary)
                }
                Spacer(minLength: 8)
                if more > 0 { Text("\(more) more").font(Level.font(14)).foregroundStyle(Level.secondary).fixedSize().help("Questions waiting after this one") }
            }
            .lineLimit(1)
            switch pending.question.kind {
            case .permission: permission
            case .choices(let list): choices(list)
            }
        }
        .allowsHitTesting(settled)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { settled = true } }
    }

    @ViewBuilder private var permission: some View {
        ScrollView(.vertical) {
            Text(pending.question.body).font(.system(size: 13, design: .monospaced)).foregroundStyle(Level.ink)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(14)
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Level.card))
        if let always = pending.question.always {
            HStack(spacing: 4) {
                Text("Always allow covers").foregroundStyle(Level.secondary).fixedSize()
                Text(always).font(.system(size: 12, design: .monospaced)).foregroundStyle(Level.ink).truncationMode(.middle)
            }
            .font(Level.font(13)).lineLimit(1).help(always)
        }
        HStack(spacing: 8) {
            window
            Spacer(minLength: 0)
            if let always = pending.question.always {
                CrewButton(title: String(localized: "Always allow")) { store.reply(.always, to: pending.id) }.help("Do not ask again for: \(always)")
            }
            CrewButton(title: String(localized: "Deny")) { store.reply(.deny, to: pending.id) }
            CrewButton(title: String(localized: "Allow"), main: true) { store.reply(.allow, to: pending.id) }
        }
    }

    private var window: some View { CrewButton(title: String(localized: "Go there")) { store.go(to: pending.session) }.help("Go to its window") }

    @ViewBuilder private func choices(_ list: [CrewQuestion.Choice]) -> some View {
        let q = list[min(step, list.count - 1)]
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 4) {
                Text(q.question).font(Level.font(15)).foregroundStyle(Level.ink).fixedSize(horizontal: false, vertical: true).padding(.bottom, 2)
                ForEach(q.options, id: \.label) { option in
                    CrewOption(option: option, several: q.several, on: picked.contains(option.label)) {
                        if q.several { if picked.remove(option.label) == nil { picked.insert(option.label) } } else { next(list, q, option.label) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        HStack(spacing: 8) {
            window
            Spacer(minLength: 8)
            if list.count > 1 { Text("\(step + 1) of \(list.count)").font(Level.font(13)).foregroundStyle(Level.secondary) }
            if q.several {
                CrewButton(title: step + 1 < list.count ? String(localized: "Next") : String(localized: "Answer"), main: true) {
                    next(list, q, q.options.map(\.label).filter(picked.contains).joined(separator: ", "))
                }
                .disabled(picked.isEmpty).opacity(picked.isEmpty ? 0.4 : 1)
            }
        }
    }

    private func next(_ list: [CrewQuestion.Choice], _ q: CrewQuestion.Choice, _ answer: String) {
        answers[q.question] = answer
        picked = []
        if step + 1 < list.count { step += 1 } else { store.reply(.choices(answers), to: pending.id) }
    }
}

private struct CrewOption: View {
    let option: CrewQuestion.Choice.Option
    let several: Bool
    let on: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if several { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .medium)).foregroundStyle(on ? Level.accent : Level.secondary) }
                Text(option.label).font(Level.font(14, .semibold)).foregroundStyle(Level.ink).lineLimit(1).layoutPriority(1)
                Text(option.detail).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(hovered ? Level.raised : Level.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(option.detail)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Settings

struct CrewSettings: View {
    @ObservedObject private var store = CrewStore.shared
    @AppStorage(CrewStore.Key.answers) private var answers = true
    @AppStorage(CrewStore.Key.sayDone) private var sayDone = true
    @AppStorage(CrewStore.Key.doneAfter) private var doneAfter = 20
    @AppStorage(CrewStore.Key.quiet) private var quiet = false
    @AppStorage(CrewStore.Key.sound) private var sound = false
    @AppStorage(CrewStore.Key.awake) private var awake = false
    @AppStorage(CrewStore.Key.exactTab) private var exactTab = false
    @AppStorage(CrewStore.Key.limits) private var limits = true

    private var here: [CrewAgent] { CrewAgent.all.filter { store.wiring.isInstalled($0) || store.connected.contains($0.id) } }
    private var missing: [CrewAgent] { CrewAgent.all.filter { a in !here.contains(a) } }

    var body: some View {
        Form {
            Section {
                if let problem = store.problem { Text(problem).foregroundStyle(.red) }
                ForEach(here) { agent in
                    let on = store.connected.contains(agent.id)
                    LabeledContent {
                        Button(on ? String(localized: "Disconnect") : String(localized: "Connect")) { store.setConnected(!on, agent) }
                            .accessibilityLabel((on ? String(localized: "Disconnect") : String(localized: "Connect")) + " " + agent.name)
                    } label: {
                        Text(agent.name)
                        Text(note(agent, on)).foregroundStyle(.secondary)
                    }
                }
                if here.isEmpty { Text("None of the agents Crew knows is on this Mac").foregroundStyle(.secondary) }
            } header: {
                Text("Agents")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Connecting adds a small command to the agent's own settings, and keeps a copy of them as they were. Sessions that are already open may need to be restarted. Disconnect before you remove Crew.")
                    if !missing.isEmpty { Text("Not on this Mac: \(missing.map(\.name).joined(separator: ", ")).") }
                }
                .foregroundStyle(.secondary)
            }
            Section("Questions") {
                Toggle("Answer from the notch", isOn: $answers)
                Text("The agent still asks in its own window too, and the first answer counts. Codex asks in one place at a time: here for a minute, then in its window.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Messages") {
                Toggle("Say when an agent has finished", isOn: $sayDone)
                Picker("Only if it worked for at least", selection: $doneAfter) {
                    Text("Any time").tag(0)
                    Text("20 seconds").tag(20)
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                }
                .disabled(!sayDone)
                Toggle("Stay quiet while I am in the agent's app", isOn: $quiet)
                Toggle("Play a sound with each message", isOn: $sound)
            }
            Section("While they work") {
                Toggle("Keep the Mac awake", isOn: $awake).onChange(of: awake) { store.settingsChanged() }
                Toggle("Show how much of the Codex plan is used", isOn: $limits)
                Toggle("Go to the exact tab in Terminal and iTerm", isOn: $exactTab)
                if exactTab { Text("macOS will ask you to let Notcholino control that app.").font(.callout).foregroundStyle(.secondary) }
            }
            Section {
                LabeledContent("Watch a command") { CrewCopy(text: "\(command) run make test") }
                LabeledContent("Speak from a script") { CrewCopy(text: "\(command) ask \"Which one?\"") }
            } header: {
                Text("Your own scripts and agents")
            } footer: {
                Text("Paste one in a terminal and put your own words in it. There are also start, step, done and fail.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { store.refreshConnected() }
    }

    private var command: String { CrewWiring.shell(store.wiring.say.path) }

    private func note(_ agent: CrewAgent, _ on: Bool) -> String {
        if on, let next = agent.next { return next }
        let can = agent.answers ? String(localized: "Shows its work, and you can answer it from the notch") : String(localized: "Shows its work, and says when it needs you")
        return !on && agent.wiring == .plugin ? "\(can). \(agent.next ?? "")" : can
    }
}

private struct CrewCopy: View {
    let text: String
    @State private var copied = false
    var body: some View {
        HStack(spacing: 8) {
            Text(text).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.head).foregroundStyle(.secondary).help(text)
            Button(copied ? String(localized: "Copied") : String(localized: "Copy")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
        }
    }
}
