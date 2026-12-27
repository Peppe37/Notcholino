// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

enum JotterPaper: String, Codable, CaseIterable, Identifiable {
    case yellow, pink, blue, green
    var id: String { rawValue }
    var name: String {
        switch self {
        case .yellow: return String(localized: "Yellow paper")
        case .pink:   return String(localized: "Pink paper")
        case .blue:   return String(localized: "Blue paper")
        case .green:  return String(localized: "Green paper")
        }
    }

    var fill: Color { Color(nsColor: Self.rgb(fillHex)) }
    var ink: NSColor { Self.rgb(inkHex) }

    private var fillHex: Int {
        switch self {
        case .yellow: return 0xF6E07A
        case .pink:   return 0xF3B8C6
        case .blue:   return 0xAAD2EC
        case .green:  return 0xBEDDA6
        }
    }
    private var inkHex: Int {
        switch self {
        case .yellow: return 0x3A3108
        case .pink:   return 0x40202B
        case .blue:   return 0x142F3F
        case .green:  return 0x22361B
        }
    }
    private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct JotterNote: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var paper: JotterPaper
    var changed = Date()
    /// The copy in Apple Notes, and the text it was made from: when they differ there is something new to save
    var appleNoteID: String?
    var savedText: String?

    var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isInAppleNotes: Bool { appleNoteID != nil && savedText == text }
}

/// The notes, in one small file on this Mac. They go to Apple Notes only one at a time, when asked.
final class JotterStore: ObservableObject {
    static let shared = JotterStore()

    @Published private(set) var notes: [JotterNote] = []
    @Published var openID: UUID?
    /// The last note thrown away, for a few seconds, to take it back
    @Published private(set) var deleted: (note: JotterNote, index: Int)?
    @Published private(set) var savingID: UUID?
    @Published var problem: String?

    enum Key { static let paper = "jotterPaper", removes = "jotterRemoveAfterSaving", folder = "jotterOwnFolder" }

    private let file: URL
    private var pendingWrite: DispatchWorkItem?

    init(file: URL? = nil) {
        self.file = file ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notcholino/Jotter/notes.json")
        guard let data = try? Data(contentsOf: self.file) else { return }
        do {
            notes = try JSONDecoder().decode([JotterNote].self, from: data)
        } catch {
            // Never write an empty list over notes that could not be read
            try? FileManager.default.moveItem(at: self.file, to: self.file.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))"))
            problem = String(localized: "Your notes could not be read. The file was kept in \(self.file.deletingLastPathComponent().path).")
        }
    }

    var open: JotterNote? { notes.first { $0.id == openID } }

    func create() {
        sweepBlank()
        let paper = JotterPaper(rawValue: UserDefaults.standard.string(forKey: Key.paper) ?? "") ?? .yellow
        let note = JotterNote(paper: paper)
        notes.insert(note, at: 0)
        openID = note.id
        problem = nil
    }

    func close() {
        openID = nil
        problem = nil
        sweepBlank()
        flush()
    }

    func setText(_ text: String, of id: UUID) {
        change(id) { if $0.text != text { $0.text = text; $0.changed = Date() } }
    }

    func setPaper(_ paper: JotterPaper, of id: UUID) { change(id) { $0.paper = paper } }

    func delete(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        let note = notes.remove(at: i)
        if openID == id { openID = nil }
        if !note.isBlank {
            deleted = (note, i)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                if self?.deleted?.note.id == note.id { self?.deleted = nil }
            }
        }
        flush()
    }

    func undoDelete() {
        guard let d = deleted else { return }
        notes.insert(d.note, at: min(d.index, notes.count))
        deleted = nil
        flush()
    }

    private func change(_ id: UUID, _ edit: (inout JotterNote) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        var note = notes[i]
        edit(&note)
        guard note != notes[i] else { return }
        notes[i] = note
        pendingWrite?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pendingWrite = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// A note nobody wrote anything on is not a note
    private func sweepBlank() { notes.removeAll { $0.isBlank && $0.id != openID } }

    func flush() {
        pendingWrite?.cancel()
        pendingWrite = nil
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(notes.filter { !$0.isBlank }).write(to: file, options: .atomic)
        } catch {
            problem = String(localized: "Could not save your notes: \(error.localizedDescription)")
        }
    }

    // MARK: Apple Notes

    /// Makes a new note in Apple Notes. It never changes one that is already there: what you wrote in Notes since is safe.
    func saveToAppleNotes(_ id: UUID) {
        guard savingID == nil, let note = notes.first(where: { $0.id == id }), !note.isBlank else { return }
        savingID = id
        problem = nil
        let text = note.text
        let folder = UserDefaults.standard.bool(forKey: Key.folder) ? "Notcholino" : nil
        AppleNotes.create(text, folder: folder) { [weak self] result in
            guard let self else { return }
            self.savingID = nil
            switch result {
            case .success(let appleID):
                self.change(id) { $0.appleNoteID = appleID; $0.savedText = text }
                // Only if nothing was typed meanwhile
                if UserDefaults.standard.bool(forKey: Key.removes), self.notes.first(where: { $0.id == id })?.text == text { self.delete(id) }
                self.flush()
            case .failure(let error):
                self.problem = error.localizedDescription
            }
        }
    }

    func showInAppleNotes(_ note: JotterNote) {
        guard let id = note.appleNoteID else { return }
        AppleNotes.show(id) { [weak self] error in self?.problem = error?.localizedDescription }
    }
}
