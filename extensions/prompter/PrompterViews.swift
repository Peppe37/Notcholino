// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

struct PrompterPage: View {
    @ObservedObject private var store = PrompterStore.shared

    var body: some View {
        Group {
            if store.mode == .writing {
                PrompterWriter().padding(.top, 4).padding(.bottom, 16)
            } else {
                PrompterReader()
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Writing

private struct PrompterWriter: View {
    @ObservedObject private var store = PrompterStore.shared

    var body: some View {
        VStack(spacing: 8) {
            PrompterTextView(text: store.text) { store.setText($0) }
                .overlay(alignment: .topLeading) {
                    if store.text.isEmpty {
                        Text("Paste or write what you want to say").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5))
                            .padding(.leading, 5).padding(.top, 2).allowsHitTesting(false)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.08)))
            if let problem = store.problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                if store.text.isEmpty {
                    PrompterButton(title: "Paste") { if let s = NSPasteboard.general.string(forType: .string) { store.setText(s) } }
                } else {
                    PrompterSpeed()
                    Text(PrompterStore.clock(store.secondsLeft)).font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6)).help("Time left at this speed")
                }
                Spacer(minLength: 4)
                if store.read > 0 { PrompterButton(title: "Restart") { begin(fromTheTop: true) } }
                PrompterButton(title: store.read > 0 ? "Continue" : "Start", main: true) { begin(fromTheTop: false) }
                    .disabled(store.words == 0).opacity(store.words == 0 ? 0.4 : 1)
            }
        }
    }

    private func begin(fromTheTop: Bool) {
        // Done writing: the keyboard goes back to the app you are presenting from
        NSApp.windows.first { $0.isKeyWindow && $0 is NSPanel }?.cancelOperation(nil)
        store.start(fromTheTop: fromTheTop)
    }
}

private struct PrompterButton: View {
    let title: String
    var main = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(main ? .black : .white)
                .padding(.horizontal, 12).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(main ? 1 : 0.14)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct PrompterIcon: View {
    let symbol: String, name: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

/// Slower, how many words a minute, faster
private struct PrompterSpeed: View {
    @ObservedObject private var store = PrompterStore.shared
    var body: some View {
        HStack(spacing: 0) {
            PrompterIcon(symbol: "minus", name: "Slower") { store.speed -= 10 }
            Text("\(store.speed) words/min").font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.white)
                .frame(minWidth: 86)
            PrompterIcon(symbol: "plus", name: "Faster") { store.speed += 10 }
        }
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.14)))
    }
}

/// A plain text view of AppKit's: it can ask the notch for the keyboard, and it knows the editing shortcuts even though Notcholino is
/// not the active app (so its menu bar is not there to provide them).
private struct PrompterTextView: NSViewRepresentable {
    let text: String
    let changed: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = PrompterNSTextView(frame: .zero)
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = .systemFont(ofSize: 13)
        view.textColor = .white
        view.insertionPointColor = .white
        view.textContainerInset = NSSize(width: 0, height: 2)
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.string = text
        view.setAccessibilityLabel("Script")
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PrompterTextView
        init(_ parent: PrompterTextView) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { parent.changed(view.string) }
        }
    }
}

final class PrompterNSTextView: NSTextView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { true }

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

// MARK: - Reading

private struct PrompterReader: View {
    @ObservedObject private var store = PrompterStore.shared
    @AppStorage(PrompterStore.Key.size) private var size = 22.0
    @State private var pointerInside = false

    private var showsControls: Bool { pointerInside || store.mode == .paused || store.mode == .ended }

    var body: some View {
        ZStack(alignment: .bottom) {
            PrompterRoll(text: store.text, size: size) { pointerInside = $0 }
                .opacity(isCounting ? 0.25 : 1)
            if case .counting(let n) = store.mode {
                Text("\(n)").font(.system(size: 56, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
            if showsControls { controls.padding(.bottom, 12) }
        }
    }

    private var isCounting: Bool { if case .counting = store.mode { return true } else { return false } }
    private var moves: Bool { isCounting || store.mode == .rolling }

    private var controls: some View {
        HStack(spacing: 4) {
            PrompterIcon(symbol: moves ? "pause.fill" : store.mode == .ended ? "arrow.counterclockwise" : "play.fill",
                         name: moves ? "Pause" : store.mode == .ended ? "Start again" : "Go on") { store.toggle() }
            PrompterIcon(symbol: "gobackward.5", name: "Back 5 seconds") { store.back() }
            Spacer(minLength: 4)
            Text(PrompterStore.clock(store.secondsLeft)).font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.7)).accessibilityLabel("Time left")
            Spacer(minLength: 4)
            PrompterSpeed()
            PrompterIcon(symbol: "xmark", name: "Close") { store.stop() }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.13)))
    }
}

private struct PrompterRoll: NSViewRepresentable {
    let text: String
    let size: Double
    let hover: (Bool) -> Void

    func makeNSView(context: Context) -> PrompterRollView { PrompterRollView() }
    func updateNSView(_ view: PrompterRollView, context: Context) {
        view.hover = hover
        view.show(text, size: size)
    }
}

/// The text rolling up toward the camera. The line to read is the top one; what was read goes away behind the notch.
///
/// It is drawn in tiles, and only the ones on screen exist. One view as tall as the whole text would not do: macOS draws only the
/// part of it that it believes visible, and moving a view 60 times a second lays the notch out again every time (a quarter of a core).
final class PrompterRollView: NSView {
    var hover: (Bool) -> Void = { _ in }
    private let storage = NSTextStorage()
    private let layouter = NSLayoutManager()
    private let container = NSTextContainer()
    private let roll = CALayer()
    private let fade = CAGradientLayer()
    private var tiles: [Int: CALayer] = [:]
    private let tileHeight: CGFloat = 400
    private var textHeight: CGFloat = 0
    private var shown: (text: String, size: Double)?
    private var link: CADisplayLink?
    private let store = PrompterStore.shared

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        layer?.mask = fade
        layer?.addSublayer(roll)
        container.lineFragmentPadding = 0
        layouter.addTextContainer(container)
        storage.addLayoutManager(layouter)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }
    override func mouseUp(with event: NSEvent) { store.toggle() }

    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX), textHeight > 0 else { return super.scrollWheel(with: event) }
        let points = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 12)
        store.move(byWords: -points / textHeight * Double(store.words))
        place()
    }

    func show(_ text: String, size: Double) {
        guard shown == nil || shown! != (text, size) else { return }
        shown = (text, size)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = size * 0.18
        storage.setAttributedString(NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: style]))
        setAccessibilityValue(text)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        container.size = NSSize(width: bounds.width, height: .greatestFiniteMagnitude)
        layouter.ensureLayout(for: container)
        textHeight = layouter.usedRect(for: container).height
        still {
            tiles.values.forEach { $0.removeFromSuperlayer() }
            tiles = [:]
            fade.frame = bounds
            let h = max(bounds.height, 1)
            fade.locations = [0, NSNumber(value: 6 / h), NSNumber(value: 1 - 34 / h), 1]
        }
        place()
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private func place() {
        guard bounds.height > 0, textHeight > 0 else { return }
        let scale = window?.backingScaleFactor ?? 2
        let y = ((6 - store.fraction * textHeight) * scale).rounded() / scale
        let first = max(0, Int(-y / tileHeight)), last = max(first, Int((bounds.height - y) / tileHeight))
        still {
            for (i, tile) in tiles where i < first || i > last { tile.removeFromSuperlayer(); tiles[i] = nil }
            for i in first...last where tiles[i] == nil { tiles[i] = tile(i, scale: scale) }
            roll.position = CGPoint(x: 0, y: y)
        }
    }

    private func tile(_ i: Int, scale: CGFloat) -> CALayer {
        let area = NSRect(x: 0, y: CGFloat(i) * tileHeight, width: bounds.width, height: tileHeight)
        let image = NSImage(size: area.size, flipped: true) { [layouter, container] _ in
            // A line across two tiles is drawn in both, each cutting its half
            let glyphs = layouter.glyphRange(forBoundingRect: area, in: container)
            layouter.drawGlyphs(forGlyphRange: glyphs, at: NSPoint(x: 0, y: -area.minY))
            return true
        }
        let layer = CALayer()
        layer.contentsScale = scale
        layer.contents = image.layerContents(forContentsScale: scale)
        layer.frame = area
        roll.addSublayer(layer)
        return layer
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, link == nil {
            let new = displayLink(target: self, selector: #selector(frame(_:)))
            new.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            new.add(to: .main, forMode: .common)
            link = new
            store.pageAppeared(true)
        } else if window == nil, link != nil {
            link?.invalidate()
            link = nil
            store.pageAppeared(false)
        }
    }

    @objc private func frame(_ link: CADisplayLink) {
        store.tick(link.timestamp)
        place()
    }
}

// MARK: - Settings

struct PrompterSettings: View {
    @ObservedObject private var store = PrompterStore.shared
    @AppStorage(PrompterStore.Key.size) private var size = 22.0
    @AppStorage(PrompterStore.Key.countdown) private var countdown = 3

    var body: some View {
        Form {
            Section("Reading") {
                Stepper("Speed: \(store.speed) words a minute", value: $store.speed, in: PrompterStore.speeds, step: 10)
                LabeledContent("Text size") {
                    Slider(value: $size, in: 16...34, step: 2).frame(width: 180)
                    Text("\(Int(size))").monospacedDigit().frame(width: 24, alignment: .trailing)
                }
                Picker("Countdown before it starts", selection: $countdown) {
                    Text("None").tag(0)
                    Text("3 seconds").tag(3)
                    Text("5 seconds").tag(5)
                }
            }
            Section {} footer: {
                Text("Most people speak at 120 to 150 words a minute. Click the text to pause, scroll to move it by hand. If you share your whole screen, people can see the prompter: share a window instead.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
