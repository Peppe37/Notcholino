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
            if notice == "Connection saved." { showSavedConnection() }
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
    @GestureState private var drag: Drag?
    @State private var frames: [Int: CGRect] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            header
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.circle").font(.caption)
                    .foregroundStyle(.yellow).lineLimit(2)
            }
            if model.locked {
                VStack(spacing: 8) {
                    Text("Notcholino was updated, so macOS wants your password before it opens the saved connection. Choose Always Allow.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Unlock") { model.unlock() }.disabled(model.busy)
                }
                .frame(maxWidth: 380).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.connection == nil {
                message(model.busy ? "Opening connection…" : "Connect in Settings → Your notch → Vikunja.")
            } else if model.selected == nil {
                message(model.busy ? "Loading boards…" : "No Kanban boards found. Add a Kanban view in Vikunja.")
            } else if model.buckets.isEmpty {
                message(model.busy ? "Loading board…" : "This board has no columns.")
            } else if let open = model.open {
                details(open.task, in: open.bucket)
            } else {
                columns
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .task(id: model.connection?.site) {
            if model.selected == nil && model.notice == nil { model.refresh() }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Label("Vikunja", systemImage: "rectangle.split.3x1").font(.subheadline.weight(.semibold))
            if !model.boards.isEmpty {
                Picker("Kanban board", selection: Binding(get: { model.selected?.id ?? 0 }, set: model.select)) {
                    ForEach(model.boards) { board in Text(board.title).tag(board.id) }
                }
                .labelsHidden().controlSize(.small).frame(maxWidth: 235)
                .disabled(model.busy)
            }
            Spacer(minLength: 0)
            if model.busy {
                ProgressView().controlSize(.small).accessibilityLabel("Contacting Vikunja")
            } else if let notice = model.notice, model.problem == nil, model.selected != nil {
                Text(notice).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            if model.connection != nil {
                Button { model.refresh() } label: {
                    Image(systemName: "arrow.clockwise").accessibilityLabel("Refresh board")
                }
                .help("Refresh board").disabled(model.busy)
            }
            if let board = model.selected, let site = model.connection?.site {
                Button(action: askForTitle) {
                    Image(systemName: "plus").accessibilityLabel("Add task")
                }
                .help("Add task").disabled(model.busy)
                Link(destination: site.appendingPathComponent("projects/\(board.project)/\(board.id)")) {
                    Image(systemName: "arrow.up.right.square").accessibilityLabel("Open board in Vikunja")
                }
                .help("Open board in Vikunja")
            }
        }
        .buttonStyle(.borderless)
        .frame(height: 22)
    }

    private var columns: some View {
        GeometryReader { geo in
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 7) {
                        ForEach(model.buckets) { bucket in column(bucket) }
                    }
                    .frame(maxHeight: .infinity)
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.visible)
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
                        .background(Color(white: 0.28), in: RoundedRectangle(cornerRadius: 6))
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

    private static let board = "board", columnWidth: CGFloat = 150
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
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(bucket.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Text(tasks.count, format: .number).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
            }
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(tasks) { task in card(task) }
                    if tasks.isEmpty { Text("No tasks").font(.system(size: 11)).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
        }
        .padding(7).frame(width: Self.columnWidth)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(.white.opacity(receives ? 0.2 : 0.09), in: RoundedRectangle(cornerRadius: 9))
        .background { GeometryReader { geo in Color.clear.preference(key: Frames.self, value: [bucket.id: geo.frame(in: .named(Self.board))]) } }
    }

    private func card(_ task: VikunjaTask) -> some View {
        face(task)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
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
            Text(task.title).strikethrough(task.done).font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
            if let due = task.due, !task.done {
                Text(due, format: .dateTime.day().month(.abbreviated)).font(.system(size: 11)).foregroundStyle(due < .now ? .orange : .secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7).padding(.vertical, 5)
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
                Button { model.openID = nil } label: { Label("Board", systemImage: "chevron.left").contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if canMove {
                    Menu(bucket.title) { moves(task) }.fixedSize().disabled(model.busy).help("Move to another column")
                } else {
                    Text(bucket.title).foregroundStyle(.secondary)
                }
                if let page = page(task) { Link("Open in Vikunja", destination: page).buttonStyle(.bordered) }
            }
            .font(.system(size: 12, weight: .medium)).controlSize(.small)
            Text(task.title).strikethrough(task.done).font(.system(size: 17, weight: .semibold)).lineLimit(2).textSelection(.enabled)
            facts(task)
            ScrollView(.vertical) {
                Text(text.isEmpty ? "No description" : text)
                    .font(.system(size: 13)).lineSpacing(2)
                    .foregroundStyle(text.isEmpty ? .secondary : .primary)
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
                        .foregroundStyle(due < .now && !task.done ? .orange : .secondary)
                }
                if let priority = task.priorityName { Label(priority, systemImage: "flag") }
                if done > 0 { Label("\(done)%", systemImage: "circle.lefthalf.filled") }
                if !task.people.isEmpty { Label(task.people.joined(separator: ", "), systemImage: "person") }
                if !labels.isEmpty { Label(labels.joined(separator: ", "), systemImage: "tag") }
            }
            .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func askForTitle() {
        // The notch folds when the pointer leaves it. Keep the editor in its own window.
        let alert = NSAlert()
        alert.messageText = "Add a Vikunja task"
        alert.informativeText = "Vikunja places the task in the project's default column."
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        let title = NSTextField(frame: CGRect(x: 0, y: 0, width: 300, height: 24))
        title.placeholderString = "Task title"
        title.setAccessibilityLabel("Task title")
        alert.accessoryView = title
        alert.window.initialFirstResponder = title
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { model.add(title.stringValue) }
    }
}
