// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// A square of paper with its bottom corner turned up
struct PaperShape: Shape {
    var fold: CGFloat
    func path(in r: CGRect) -> Path {
        let c: CGFloat = 10
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - fold))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

private struct Paper: View {
    let paper: JotterPaper
    var fold: CGFloat = 18
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            PaperShape(fold: fold).fill(paper.fill)
            // The back of the turned corner
            Path { p in
                p.move(to: CGPoint(x: 0, y: fold)); p.addLine(to: CGPoint(x: fold, y: 0)); p.addLine(to: .zero); p.closeSubpath()
            }
            .fill(paper.fill).overlay(
                Path { p in
                    p.move(to: CGPoint(x: 0, y: fold)); p.addLine(to: CGPoint(x: fold, y: 0)); p.addLine(to: .zero); p.closeSubpath()
                }.fill(.black.opacity(0.22)))
            .frame(width: fold, height: fold)
        }
    }
}

struct JotterPage: View {
    @ObservedObject private var store = JotterStore.shared
    @ObservedObject private var themes = LevelThemes.shared

    var body: some View {
        Group {
            if let note = store.open { JotterEditor(note: note).id(note.id) } else { board }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .id(themes.current.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
    }

    private var board: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { store.create() } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 20, weight: .semibold))
                            Text(store.notes.isEmpty ? String(localized: "Write your first note") : String(localized: "New")).font(Level.font(14, .semibold))
                        }
                        .foregroundStyle(Level.ink)
                        .frame(width: store.notes.isEmpty ? 240 : 80)
                        .frame(maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Level.card))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("New note")
                    ForEach(store.notes) { note in card(note) }
                }
                .frame(maxHeight: .infinity)
            }
            if let deleted = store.deleted {
                HStack(spacing: 8) {
                    Text("Deleted “\(Self.firstLine(deleted.note.text))”").lineLimit(1).font(Level.font(14)).foregroundStyle(Level.secondary)
                    Button("Undo") { store.undoDelete() }.buttonStyle(LevelButtonStyle(height: 28))
                }
            } else if let problem = store.problem {
                Text(problem).font(Level.font(13)).foregroundStyle(.orange).lineLimit(2)
            }
        }
    }

    static func firstLine(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { !$0.isNewline }.prefix(28))
    }

    private func card(_ note: JotterNote) -> some View {
        Button { store.openID = note.id } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.text.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(Level.font(15))
                    .lineSpacing(1)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Text(note.isInAppleNotes ? String(localized: "In Apple Notes") : note.changed.formatted(.relative(presentation: .named)))
                    .font(Level.font(12)).opacity(0.75).lineLimit(1)
                    .padding(.trailing, 14)
            }
            .foregroundStyle(Color(nsColor: note.paper.ink))
            .padding(14)
            .frame(width: 168)
            .frame(maxHeight: .infinity)
            .background(Paper(paper: note.paper))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Save to Apple Notes") { store.saveToAppleNotes(note.id) }.disabled(note.isInAppleNotes)
            Button("Delete", role: .destructive) { store.delete(note.id) }
        }
    }
}

/// One note, filling the page: the paper, the text and what you can do with it
private struct JotterEditor: View {
    let note: JotterNote
    @ObservedObject private var store = JotterStore.shared

    var body: some View {
        let ink = Color(nsColor: note.paper.ink)
        VStack(spacing: 4) {
            JotterTextView(text: note.text, ink: note.paper.ink, focus: note.isBlank) { store.setText($0, of: note.id) }
            if let problem = store.problem {
                Text(problem).font(Level.font(13)).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 4) {
                tool("chevron.left", String(localized: "All notes")) { store.close() }
                ForEach(JotterPaper.allCases) { paper in
                    Button { store.setPaper(paper, of: note.id) } label: {
                        Circle().fill(paper.fill)
                            .overlay(Circle().strokeBorder(ink.opacity(paper == note.paper ? 0.9 : 0.35), lineWidth: paper == note.paper ? 2 : 1))
                            .frame(width: 16, height: 16)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(paper.name).accessibilityLabel(paper.name)
                }
                Spacer(minLength: 4)
                tool("trash", String(localized: "Delete")) { store.delete(note.id) }
                saveButton(ink)
            }
            .padding(.trailing, 12)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(Paper(paper: note.paper))
    }

    private func tool(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }

    @ViewBuilder
    private func saveButton(_ ink: Color) -> some View {
        let saving = store.savingID == note.id
        Button {
            if note.isInAppleNotes { store.showInAppleNotes(note) } else { store.saveToAppleNotes(note.id) }
        } label: {
            Text(saving ? String(localized: "Saving") : note.isInAppleNotes ? String(localized: "Show in Notes") : note.appleNoteID == nil ? String(localized: "Save to Notes") : String(localized: "Save a new copy"))
                .font(Level.font(13, .semibold))
                .foregroundStyle(note.paper.fill)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ink))
        }
        .buttonStyle(.plain)
        .disabled(saving || note.isBlank)
        .opacity(note.isBlank ? 0.4 : 1)
    }
}

/// The text of a note. A plain text view of AppKit's: it can ask the notch for the keyboard, and it knows the editing shortcuts even
/// though Notcholino is not the active app (so its menu bar is not there to provide them).
private struct JotterTextView: NSViewRepresentable {
    let text: String
    let ink: NSColor
    let focus: Bool
    let changed: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = JotterNSTextView(frame: .zero)
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = Level.nsFont(16)
        view.textContainerInset = NSSize(width: 0, height: 2)
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.string = text
        view.wantsFocus = focus
        view.setAccessibilityLabel("Note")
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = view
        paint(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? JotterNSTextView else { return }
        if view.string != text { view.string = text }
        paint(view)
    }

    private func paint(_ view: NSTextView) {
        view.textColor = ink
        view.insertionPointColor = ink
        view.selectedTextAttributes = [.backgroundColor: ink.withAlphaComponent(0.2), .foregroundColor: ink]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: JotterTextView
        init(_ parent: JotterTextView) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { parent.changed(view.string) }
        }
    }
}

final class JotterNSTextView: NSTextView {
    var wantsFocus = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard wantsFocus, window != nil else { return }
        wantsFocus = false
        // A new note was asked for with a click, so taking the keyboard is what was wanted
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            window.makeKey()
            window.makeFirstResponder(self)
        }
    }

    /// Esc: done writing. The notch's panel gives the keyboard back.
    override func cancelOperation(_ sender: Any?) { window?.cancelOperation(sender) }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        switch (flags, event.charactersIgnoringModifiers?.lowercased()) {
        case (.command, "c"): copy(nil)
        case (.command, "x"): cut(nil)
        case (.command, "v"): pasteAsPlainText(nil)
        case (.command, "a"): selectAll(nil)
        case (.command, "z"): undoManager?.undo()
        case ([.command, .shift], "z"): undoManager?.redo()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}

struct JotterSettings: View {
    @AppStorage(JotterStore.Key.paper) private var paper = JotterPaper.yellow.rawValue
    @AppStorage(JotterStore.Key.removes) private var removes = false
    @AppStorage(JotterStore.Key.folder) private var ownFolder = false

    var body: some View {
        Form {
            Section("Notes") {
                Picker("Paper of a new note", selection: $paper) {
                    ForEach(JotterPaper.allCases) { Text($0.name).tag($0.rawValue) }
                }
            }
            Section {
                Toggle("Put them in a folder called Notcholino", isOn: $ownFolder)
                Toggle("Remove the note from the notch once it is saved", isOn: $removes)
            } header: {
                Text("Saving to Apple Notes")
            } footer: {
                Text("A note stays on this Mac until you choose Save to Notes. Saving always makes a new note: what is already in Apple Notes is never changed.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
