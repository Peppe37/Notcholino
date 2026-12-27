// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

@objc(VikunjaExtension)
final class VikunjaExtension: NSObject, NotcholinoExtension {
    private let model = VikunjaModel()
    var apiVersion: Int { notcholinoExtensionAPIVersion }
    var extensionIdentifier: String { "vikunja" }
    var extensionName: String { "Vikunja" }
    var extensionVersion: String { Bundle(for: VikunjaExtension.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var extensionAuthor: String { "Giuseppe" }
    var extensionDescription: String { String(localized: "Your Vikunja Kanban boards in the notch.") }
    var extensionSymbol: String { "rectangle.split.3x1" }

    func setHost(_ host: NotcholinoHost) { model.openSettings = { [weak host] in host?.openSettings() } }

    func makePageView() -> NSView { LevelHost(rootView: VikunjaPage(model: model)) }

    func makeSettingsView() -> NSView {
        let view = NSHostingView(rootView: VikunjaSettings(model: model))
        view.sizingOptions = []
        return view
    }

    func extensionDidEnable() { model.enable() }
    func extensionWillUnload() { model.disable() }
}

/// Used on the main thread by the extension host and its two views.
final class VikunjaModel: ObservableObject {
    @Published private(set) var connection: VikunjaConnection?
    @Published private(set) var boards: [VikunjaBoard] = []
    @Published private(set) var selected: VikunjaBoard?
    @Published private(set) var buckets: [VikunjaBucket] = []
    @Published private(set) var busy = false
    /// There is a saved connection, and macOS wants the login password before it gives it
    @Published private(set) var locked = false
    @Published private(set) var problem: String?
    @Published private(set) var notice: String?
    var openSettings: () -> Void = {}
    /// The task that fills the page, instead of the board
    @Published var openID: Int?
    private var work: Task<Void, Never>?
    private var enabled = false

    func enable() {
        guard !enabled else { return }
        enabled = true
        load(asking: false)
    }

    /// The answer to a click: macOS may ask for the login password
    func unlock() { load(asking: true) }

    private func load(asking: Bool) {
        run {
            do {
                let saved = try await Task.detached { try VikunjaKeychain.load(asking: asking) }.value
                try Task.checkCancellation()
                self.connection = saved
                self.locked = false
            } catch VikunjaError.locked {
                try Task.checkCancellation()
                self.locked = true
            }
        }
    }

    func disable() {
        enabled = false
        work?.cancel()
        work = nil
        busy = false
        problem = nil
        notice = nil
        clear()
    }

    func connect(address: String, token: String, access: VikunjaConnection.CloudflareAccess?) {
        run {
            let next = try VikunjaConnection.make(address: address, token: token, access: access)
            let client = VikunjaClient(connection: next)
            let boards = try await client.boards()
            let first = if let board = boards.first { try await client.buckets(board) } else { [VikunjaBucket]() }
            try Task.checkCancellation()
            try VikunjaKeychain.save(next)
            self.connection = next
            self.locked = false
            self.boards = boards
            self.selected = boards.first
            self.buckets = first
            self.notice = String(localized: "Connection saved.")
        }
    }

    func disconnect() {
        run {
            try VikunjaKeychain.remove()
            self.clear()
        }
    }

    func refresh() {
        guard let connection else { return }
        run {
            let client = VikunjaClient(connection: connection)
            let boards = try await client.boards()
            let selected = boards.first { $0.id == self.selected?.id } ?? boards.first
            let buckets = if let selected { try await client.buckets(selected) } else { [VikunjaBucket]() }
            try Task.checkCancellation()
            self.boards = boards
            self.selected = selected
            self.buckets = buckets
        }
    }

    func select(_ id: Int) {
        guard let connection, let board = boards.first(where: { $0.id == id }), board != selected else { return }
        run {
            let buckets = try await VikunjaClient(connection: connection).buckets(board)
            try Task.checkCancellation()
            self.selected = board
            self.buckets = buckets
            self.openID = nil
        }
    }

    func move(_ task: VikunjaTask, to bucket: VikunjaBucket) {
        guard selected?.canMove == true, !busy, bucket.tasks?.contains(where: { $0.id == task.id }) != true else { return }
        let before = buckets
        mutate(success: String(localized: "Task moved.")) { client, board in
            // The card stays where it was dropped, and goes back if the server says no
            self.buckets = before.map { column in
                var column = column
                column.tasks?.removeAll { $0.id == task.id }
                if column.id == bucket.id { column.tasks = [task] + (column.tasks ?? []) }
                return column
            }
            do { try await client.move(task, to: bucket, on: board) }
            catch { if !Task.isCancelled { self.buckets = before }; throw error }
        }
    }

    /// The open task and its column, as they are now
    var open: (task: VikunjaTask, bucket: VikunjaBucket)? {
        guard let openID else { return nil }
        for bucket in buckets { if let task = bucket.tasks?.first(where: { $0.id == openID }) { return (task, bucket) } }
        return nil
    }

    func add(_ input: String) {
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        mutate(success: String(localized: "Task added to the project.")) { client, board in
            try await client.add(title, on: board)
        }
    }

    private func mutate(success: String, _ change: @escaping (VikunjaClient, VikunjaBoard) async throws -> Void) {
        guard let connection, let selected else { return }
        run {
            let client = VikunjaClient(connection: connection)
            try await change(client, selected)
            self.notice = success
            do {
                let buckets = try await client.buckets(selected)
                try Task.checkCancellation()
                self.buckets = buckets
            } catch {
                try Task.checkCancellation()
                self.problem = String(localized: "\(success) Refresh to see the updated board.")
            }
        }
    }

    private func clear() {
        connection = nil
        locked = false
        boards = []
        selected = nil
        buckets = []
        openID = nil
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard enabled, !busy else { return }
        busy = true
        problem = nil
        notice = nil
        work = Task { @MainActor in
            do { try await operation() }
            catch { if !Task.isCancelled { self.problem = error.localizedDescription } }
            if !Task.isCancelled {
                self.busy = false
                self.work = nil
            }
        }
    }
}
