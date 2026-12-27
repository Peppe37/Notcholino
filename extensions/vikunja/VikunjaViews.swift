// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

struct VikunjaSettings: View {
    @ObservedObject var model: VikunjaModel
    @State private var address = ""
    @State private var token = ""
    @State private var useAccess = false
    @State private var clientID = ""
    @State private var clientSecret = ""

    var body: some View {
        Form {
            Section("Vikunja connection") {
                TextField("Instance URL", text: $address, prompt: Text("https://app.vikunja.cloud"))
                    .textContentType(.URL)
                SecureField("API token", text: $token, prompt: Text("Paste a Vikunja API token"))
                Link("Create a token in Vikunja", destination: URL(string: "https://vikunja.io/help/settings/#api-tokens")!)
                Text("Use your hosted or self-hosted HTTPS URL. Allow listing projects and project view tasks. To edit the board, also allow creating tasks and moving tasks between buckets.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Connect through Cloudflare Access", isOn: $useAccess)
                if useAccess {
                    TextField("Access Client ID", text: $clientID)
                    SecureField("Access Client Secret", text: $clientSecret)
                    Link("Configure a Cloudflare service token", destination: URL(string:
                        "https://developers.cloudflare.com/cloudflare-one/access-controls/service-credentials/service-tokens/")!)
                }
                HStack {
                    Button("Test and save") {
                        let access = useAccess ? VikunjaConnection.CloudflareAccess(clientID: clientID, clientSecret: clientSecret) : nil
                        model.connect(address: address, token: token, access: access)
                    }
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || token.isEmpty || (useAccess && (clientID.isEmpty || clientSecret.isEmpty)))
                    if model.connection != nil {
                        Button("Disconnect") { model.disconnect() }
                    }
                    if model.busy { ProgressView().controlSize(.small) }
                }
                .disabled(model.busy)
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red).font(.callout)
                } else if model.locked {
                    HStack {
                        Label("macOS wants your password before it opens the saved connection.", systemImage: "lock")
                            .font(.callout)
                        Button("Unlock") { model.unlock() }.disabled(model.busy)
                    }
                } else if let saved = model.connection {
                    Label("Connected to \(saved.site.absoluteString). Credentials saved in Keychain.", systemImage: "checkmark.shield")
                        .font(.callout).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { showSavedConnection() }
        .onChange(of: model.connection) { _, _ in showSavedConnection() }
        .onChange(of: model.notice) { _, notice in
            if notice == String(localized: "Connection saved.") { showSavedConnection() }
        }
    }

    private func showSavedConnection() {
        let saved = model.connection
        address = saved?.site.absoluteString ?? ""
        useAccess = saved?.access != nil
        clientID = saved?.access?.clientID ?? ""
        clientSecret = ""
        token = ""
    }
}

struct VikunjaPage: View {
    @ObservedObject var model: VikunjaModel
    @ObservedObject private var themes = LevelThemes.shared
    @GestureState private var drag: Drag?
    @State private var frames: [Int: CGRect] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.open == nil { header }
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.circle").font(Level.font(13))
                    .foregroundStyle(.orange).lineLimit(2)
            }
            if model.locked {
                VStack(spacing: 12) {
                    Text("Your boards are locked").font(Level.font(22, .semibold))
                    Text("Notcholino was updated, so macOS wants your password before it opens the saved connection. Choose Always Allow.")
                        .font(Level.font(14)).foregroundStyle(Level.secondary).multilineTextAlignment(.center)
                    Button("Unlock") { model.unlock() }.buttonStyle(LevelButtonStyle(.accent)).disabled(model.busy)
                }
                .frame(maxWidth: 420).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.connection == nil {
                VStack(spacing: 12) {
                    Text(model.busy ? String(localized: "Opening connection…") : String(localized: "Your boards, here")).font(Level.font(22, .semibold))
                    if !model.busy {
                        Text("Add the address of your Vikunja and an API token, and drag your tasks from the notch.")
                            .font(Level.font(14)).foregroundStyle(Level.secondary).multilineTextAlignment(.center)
                        Button("Connect Vikunja") { model.openSettings() }.buttonStyle(LevelButtonStyle(.accent))
                    }
                }
                .frame(maxWidth: 420).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.selected == nil {
                message(model.busy ? String(localized: "Loading boards…") : String(localized: "No Kanban boards found. Add a Kanban view in Vikunja."))
            } else if model.buckets.isEmpty {
                message(model.busy ? String(localized: "Loading board…") : String(localized: "This board has no columns."))
            } else if let open = model.open {
                details(open.task, in: open.bucket)
            } else {
                columns
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(Level.ink)
        .id(themes.current.id)
        .task(id: model.connection?.site) {
            if model.selected == nil && model.notice == nil { model.refresh() }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            // With no board to choose from the page says why, so there is no title
            if let selected = model.selected {
                menu(selected.title) {
                    ForEach(model.boards) { board in Button(board.title) { model.select(board.id) } }
                }
                .accessibilityLabel("Board").accessibilityValue(selected.title).disabled(model.busy)
            }
            Spacer(minLength: 0)
            if model.busy {
                ProgressView().controlSize(.small).accessibilityLabel("Contacting Vikunja")
            } else if let notice = model.notice, model.problem == nil, model.selected != nil {
                Text(notice).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1)
            }
            if model.connection != nil { icon("arrow.clockwise", String(localized: "Refresh")) { model.refresh() }.disabled(model.busy) }
            if let board = model.selected, let site = model.connection?.site {
                icon("arrow.up.right", String(localized: "Open in Vikunja")) { NSWorkspace.shared.open(site.appendingPathComponent("projects/\(board.project)/\(board.id)")) }
                Button("Add task", action: askForTitle).buttonStyle(LevelButtonStyle(.accent, height: 30)).disabled(model.busy)
            }
        }
        .frame(height: model.selected == nil && model.connection == nil ? 0 : 30)
    }

    private func icon(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Level.ink).frame(width: 30, height: 30)
                .background(Level.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }

    private func menu<Items: View>(_ title: String, @ViewBuilder items: () -> Items) -> some View {
        Menu(content: items) {
            HStack(spacing: 8) {
                Text(title).font(Level.font(15, .semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Level.secondary)
            }
            .foregroundStyle(Level.ink).padding(.horizontal, 12).frame(height: 30)
            .background(Level.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }

    private var columns: some View {
        GeometryReader { geo in
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(model.buckets) { bucket in column(bucket) }
                    }
                    .frame(maxHeight: .infinity)
                }
                .scrollIndicators(.never)
                // Holding a card at the edge brings the next columns in
                .onReceive(Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()) { _ in
                    guard let drag else { return }
                    if drag.at.x > geo.size.width - 28, let next = model.buckets.first(where: { (frames[$0.id]?.maxX ?? 0) > geo.size.width + 1 }) {
                        withAnimation(.easeOut(duration: 0.3)) { reader.scrollTo(next.id, anchor: .trailing) }
                    } else if drag.at.x < 28, let next = model.buckets.last(where: { (frames[$0.id]?.minX ?? 0) < -1 }) {
                        withAnimation(.easeOut(duration: 0.3)) { reader.scrollTo(next.id, anchor: .leading) }
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if let drag {
                    face(drag.task)
                        .frame(width: Self.columnWidth - 14)
                        .background(Level.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                        .offset(x: drag.at.x - (Self.columnWidth - 14) / 2, y: drag.at.y - 16)
                        .allowsHitTesting(false)
                }
            }
        }
        .coordinateSpace(name: Self.board)
        .onPreferenceChange(Frames.self) { frames = $0 }
        .id(model.selected?.id)
    }

    private static let board = "board", columnWidth: CGFloat = 176
    private var canMove: Bool { model.selected?.canMove == true && model.buckets.count > 1 }
    /// The column under the card that is being dragged
    private func target(_ drag: Drag) -> VikunjaBucket? {
        model.buckets.first { bucket in frames[bucket.id].map { $0.minX - 4 <= drag.at.x && drag.at.x < $0.maxX + 4 } ?? false }
    }

    private struct Drag { let task: VikunjaTask, at: CGPoint }
    private struct Frames: PreferenceKey {
        static var defaultValue: [Int: CGRect] { [:] }
        static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
    }

    private func column(_ bucket: VikunjaBucket) -> some View {
        let tasks = bucket.tasks ?? []
        let receives = drag.map { target($0)?.id == bucket.id && !tasks.contains { $0.id == drag?.task.id } } ?? false
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(bucket.title).font(Level.font(15, .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Text(tasks.count, format: .number).font(Level.font(13)).foregroundStyle(Level.secondary)
            }
            .padding(.horizontal, 4)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(tasks) { task in card(task) }
                    if tasks.isEmpty { Text("No tasks").font(Level.font(13)).foregroundStyle(Level.secondary).padding(.horizontal, 4) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 8).frame(width: Self.columnWidth)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { if receives { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Level.accent, lineWidth: 2) } }
        .background { GeometryReader { geo in Color.clear.preference(key: Frames.self, value: [bucket.id: geo.frame(in: .named(Self.board))]) } }
    }

    private func card(_ task: VikunjaTask) -> some View {
        face(task)
            .background(Level.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .opacity(drag?.task.id == task.id ? 0.35 : 1)
            .onTapGesture { model.openID = task.id }
            .gesture(
                DragGesture(minimumDistance: 5, coordinateSpace: .named(Self.board))
                    .updating($drag) { value, state, _ in state = Drag(task: task, at: value.location) }
                    .onEnded { value in
                        if let bucket = target(Drag(task: task, at: value.location)) { model.move(task, to: bucket) }
                    },
                including: canMove && !model.busy ? .all : .subviews)
            .contextMenu {
                if canMove { moves(task) }
                if let page = page(task) { Link("Open in Vikunja", destination: page) }
            }
            .help(task.title)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.openID = task.id }
    }

    private func face(_ task: VikunjaTask) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(task.title).strikethrough(task.done).font(Level.font(14)).lineLimit(2).multilineTextAlignment(.leading)
            if let due = task.due, !task.done {
                Text(due, format: .dateTime.day().month(.abbreviated)).font(Level.font(12)).foregroundStyle(due < .now ? .orange : Level.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
    }

    private func page(_ task: VikunjaTask) -> URL? { model.connection?.site.appendingPathComponent("tasks/\(task.id)") }

    private func moves(_ task: VikunjaTask) -> some View {
        ForEach(model.buckets.filter { bucket in bucket.tasks?.contains { $0.id == task.id } != true }) { bucket in
            Button("Move to \(bucket.title)") { model.move(task, to: bucket) }
        }
    }

    // MARK: One task

    private func details(_ task: VikunjaTask, in bucket: VikunjaBucket) -> some View {
        let text = task.text
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { model.openID = nil } label: { Label("Board", systemImage: "chevron.left") }.buttonStyle(LevelButtonStyle(height: 30))
                Spacer(minLength: 0)
                if canMove {
                    menu(bucket.title) { moves(task) }.disabled(model.busy).help("Move to another column")
                } else {
                    Text(bucket.title).font(Level.font(14)).foregroundStyle(Level.secondary)
                }
                if let page = page(task) { Link("Open in Vikunja", destination: page).buttonStyle(LevelButtonStyle(height: 30)) }
            }
            Text(task.title).strikethrough(task.done).font(Level.font(22, .semibold)).lineLimit(2).textSelection(.enabled)
            facts(task)
            ScrollView(.vertical) {
                Text(text.isEmpty ? String(localized: "No description") : text)
                    .font(Level.font(15)).lineSpacing(2)
                    .foregroundStyle(text.isEmpty ? Level.secondary : Level.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onExitCommand { model.openID = nil }
    }

    @ViewBuilder private func facts(_ task: VikunjaTask) -> some View {
        let labels = (task.labels ?? []).map(\.title)
        let done = Int(((task.percentDone ?? 0) * 100).rounded())
        if task.due != nil || task.priorityName != nil || !task.people.isEmpty || !labels.isEmpty || done > 0 {
            HStack(spacing: 14) {
                if let due = task.due {
                    Label { Text(due, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) } icon: { Image(systemName: "calendar") }
                        .foregroundStyle(due < .now && !task.done ? .orange : Level.secondary)
                }
                if let priority = task.priorityName { Label(priority, systemImage: "flag") }
                if done > 0 { Label("\(done)%", systemImage: "circle.lefthalf.filled") }
                if !task.people.isEmpty { Label(task.people.joined(separator: ", "), systemImage: "person") }
                if !labels.isEmpty { Label(labels.joined(separator: ", "), systemImage: "tag") }
            }
            .font(Level.font(14)).foregroundStyle(Level.secondary).lineLimit(1)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(Level.font(15)).foregroundStyle(Level.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func askForTitle() {
        // The notch folds when the pointer leaves it. Keep the editor in its own window.
        let alert = NSAlert()
        alert.messageText = String(localized: "Add a Vikunja task")
        alert.informativeText = String(localized: "Vikunja places the task in the project's default column.")
        alert.addButton(withTitle: String(localized: "Add"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let title = NSTextField(frame: CGRect(x: 0, y: 0, width: 300, height: 24))
        title.placeholderString = String(localized: "Task title")
        title.setAccessibilityLabel("Task title")
        alert.accessoryView = title
        alert.window.initialFirstResponder = title
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { model.add(title.stringValue) }
    }
}
