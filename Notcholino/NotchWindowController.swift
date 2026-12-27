// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import EventKit
import SwiftUI
import UniformTypeIdentifiers

/// Receives what is dropped on the notch (see `DropCatcher`)
final class NotchDropView: NSView {
    var notchID = UUID()

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .tiff, .png])
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Not quite transparent: macOS lets a drag pass through a window whose pixels are fully clear (one percent is invisible)
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.01).setFill()
        bounds.fill()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard ShelfManager.shared.isEnabled else { return [] }
        aim(sender)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard ShelfManager.shared.isEnabled else { return [] }
        aim(sender)
        return .copy
    }

    /// The left half keeps the file on the shelf; the right half, if there is an assistant, asks it about the file
    private func isForAssistant(_ sender: NSDraggingInfo) -> Bool {
        ExtensionManager.shared.fileAssistant != nil && convert(sender.draggingLocation, from: nil).x > bounds.midX
    }

    private var aimed: Bool?
    private func aim(_ sender: NSDraggingInfo) {
        let ask = isForAssistant(sender)
        guard aimed != ask else { return }
        aimed = ask
        NotificationCenter.default.post(name: .notchDropTargeted, object: notchID, userInfo: ["on": true, "ask": ask])
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        aimed = nil
        NotificationCenter.default.post(name: .notchDropTargeted, object: notchID, userInfo: ["on": false])
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        aimed = nil
        NotificationCenter.default.post(name: .notchDropTargeted, object: notchID, userInfo: ["on": false])
        guard ShelfManager.shared.isEnabled else { return false }
        let board = sender.draggingPasteboard
        var accepted = false
        let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if isForAssistant(sender), let assistant = ExtensionManager.shared.fileAssistant,
           let asked = files.isEmpty ? Self.picture(on: board).map({ [$0] }) : files {
            NotificationCenter.default.post(name: .notchDropped, object: notchID, userInfo: ["page": assistant.extensionIdentifier])
            // Its page opens first, so the answer is written there and not in a message under the notch
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { ExtensionManager.shared.deliver(files: asked) }
            return true
        }
        let urls = files
        if !urls.isEmpty {
            urls.forEach { ShelfManager.shared.add(fileURL: $0) }
            accepted = true
        } else if let data = board.data(forType: .png) ?? board.data(forType: .tiff) {
            ShelfManager.shared.add(imageData: data)
            accepted = true
        }
        if accepted { NotificationCenter.default.post(name: .notchDropped, object: notchID) }
        return accepted
    }

    /// A picture dragged from a web page has no file: the assistant gets a temporary one, always the same, so they do not pile up
    private static func picture(on board: NSPasteboard) -> URL? {
        guard let data = board.data(forType: .png) ?? board.data(forType: .tiff) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Picture." + (board.data(forType: .png) != nil ? "png" : "tiff"))
        return (try? data.write(to: url)) == nil ? nil : url
    }
}

// MARK: - NSHostingView con scroll wheel e acceptsFirstMouse

final class NotchHostingView: NSHostingView<AnyView> {
    var notchID: UUID = UUID()

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    /// Up and down, where nothing under the pointer scrolls: the calendar moves by it. (Sideways never gets here: see NotchPanel.)
    override func scrollWheel(with event: NSEvent) {
        guard event.momentumPhase.isEmpty else { return }
        NotificationCenter.default.post(name: .notchScrolledVertically, object: notchID, userInfo: [
            "dy": event.scrollingDeltaY, "began": event.phase.contains(.began), "wheel": event.phase.isEmpty
        ])
    }
}

extension Notification.Name {
    static let notchScrollWheel = Notification.Name("notchScrollWheel")
    static let notchScrolledVertically = Notification.Name("notchScrolledVertically")
    static let notchLayoutChanged = Notification.Name("notchLayoutChanged")
    static let notchMouseLeft = Notification.Name("notchMouseLeft")
    static let notchMouseEntered = Notification.Name("notchMouseEntered")
    static let notchDropTargeted = Notification.Name("notchDropTargeted")
    static let notchDropped = Notification.Name("notchDropped")
    static let notchTyping = Notification.Name("notchTyping")
    static let notchOpenPlugin = Notification.Name("notchOpenPlugin")
    static let notchOpenPage = Notification.Name("notchOpenPage")
    static let notchClickedOutside = Notification.Name("notchClickedOutside")
}

// MARK: - Window Controller

/// A borderless panel refuses the keyboard unless told otherwise, and extensions have text to type in
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    var notchID = UUID()
    private var sorter = SwipeSorter()
    private var held: [NSEvent] = []
    private var owner: SidewaysArea.Owner?

    /// Decides who a two-finger gesture is for before any view sees it
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .scrollWheel else { return super.sendEvent(event) }
        let phase: SwipeSorter.Phase = !event.momentumPhase.isEmpty ? .momentum
            : event.phase.isEmpty ? .wheel
            : event.phase.contains(.mayBegin) ? .resting
            : event.phase.contains(.began) ? .began
            : event.phase.contains(.ended) || event.phase.contains(.cancelled) ? .ended : .changed
        if phase == .began { held = [] }
        if phase == .began || phase == .wheel { owner = contentView.flatMap { SidewaysArea.owner(at: event.locationInWindow, in: $0) } }
        let overRow = if case .row = owner { true } else { false }
        switch sorter.sort(phase, dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, sideways: overRow) {
        case .hold: held.append(event)
        case .drop: held = []
        case .content(let first):
            if first { held.forEach { super.sendEvent($0) }; held = [] }
            super.sendEvent(event)
        case .page(let dx, let first):
            held = []
            if case .area(let area) = owner { area.moved?(CGFloat(dx), first, phase == .wheel); return }
            NotificationCenter.default.post(name: .notchScrollWheel, object: notchID, userInfo: [
                "dx": CGFloat(dx), "first": first, "wheel": phase == .wheel, "inverted": event.isDirectionInvertedFromDevice
            ])
        }
    }

    /// Esc while typing in the notch: the keyboard goes back to the app that had it
    override func cancelOperation(_ sender: Any?) { giveKeyboardBack() }

    /// Notcholino is not the active app, so once its panel leaves the screen macOS returns the keyboard to the window that had it
    func giveKeyboardBack() {
        guard isKeyWindow else { return }
        makeFirstResponder(nil)
        orderOut(nil)
        orderFrontRegardless()
    }
}

class NotchWindowController: NSWindowController {

    /// Size of the visible notch (not the window), used to decide where clicks are ours.
    private var notchSize = NSSize(width: 174, height: 32)
    /// True while the notch is open (hover or HUD): then the whole notch keeps it open, not just the opening zone
    private var isOpen = false
    private var monitors: [Any] = []
    let notchID = UUID()

    let targetScreen: NSScreen
    private var hidingWatch: AnyCancellable?
    /// A rule (Settings → Displays and hiding) keeps this notch out of the way. It is still there for what you ask for: the volume and brightness
    /// keys, a keyboard shortcut, an extension that holds it open. It does not open for the pointer, and shows nothing on its own.
    private var isHidden = false
    private var fade: DispatchWorkItem?

    init(screen: NSScreen) {
        self.targetScreen = screen

        let W: CGFloat = 860      // the open notch and its shadow
        let H: CGFloat = 460

        let panel = NotchPanel(
            contentRect: NSRect(
                x: screen.frame.midX - W / 2,
                y: screen.frame.maxY - H,
                width: W, height: H),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)

        panel.backgroundColor    = .clear
        panel.isOpaque           = false
        panel.hasShadow          = false
        panel.level              = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.isMovable          = false
        // Only a click in a text field (an extension's note) takes the keyboard; every other click leaves it where it was
        panel.becomesKeyOnlyIfNeeded = true

        super.init(window: panel)
        panel.notchID = notchID

        var notchWidth: CGFloat = 162      // a typical one, for Macs without a notch
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchWidth = screen.frame.width - left.width - right.width
        }
        let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let displayID = NotchHider.identifier(of: screen)
        let root = AnyView(NotchContentView(notchID: notchID, displayID: displayID, screenNumber: number, topInset: screen.safeAreaInsets.top, hardwareWidth: notchWidth))
        let hosting = NotchHostingView(rootView: root)
        hosting.notchID = notchID
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        // Don't let SwiftUI resize the window to its content (it did: 406x210, and
        // the constraint update loop crashed with NSGenericException)
        hosting.sizingOptions = []

        // Host inside a plain container so the hosting view can never drive the
        // window's size or size limits
        let container = NSView(frame: NSRect(origin: .zero, size: NSSize(width: W, height: H)))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container

        NotificationCenter.default.addObserver(
            forName: .notchLayoutChanged, object: nil, queue: .main
        ) { [weak self] notif in
            guard (notif.object as? UUID) == self?.notchID else { return }
            guard let w = notif.userInfo?["w"] as? CGFloat,
                  let h = notif.userInfo?["h"] as? CGFloat else { return }
            self?.resize(to: NSSize(width: w, height: h), open: notif.userInfo?["open"] as? Bool ?? false)
            self?.applyHiding()
            self?.updateMouseTransparency()
        }

        hidingWatch = NotchHider.shared.$hidden.map { $0.contains(displayID) }.removeDuplicates().sink { [weak self] hidden in
            self?.isHidden = hidden
            self?.applyHiding()
            self?.updateMouseTransparency()
        }

        // While something is being typed the notch stays open, wherever the pointer goes (see updateMouseTransparency)
        for (name, typing) in [(NSWindow.didBecomeKeyNotification, true), (NSWindow.didResignKeyNotification, false)] {
            keyObservers.append(NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) { [weak self] _ in
                guard let self else { return }
                NotificationCenter.default.post(name: .notchTyping, object: self.notchID, userInfo: ["on": typing])
                if !typing { self.updateMouseTransparency() }
            })
        }

        // The window stays at full size (resizing it made the expansion glitch), so
        // instead let clicks fall through to other apps whenever the cursor is
        // outside the visible notch.
        panel.ignoresMouseEvents = true
        // Made now, so the first file does not wait for it
        _ = catcher
        let handler: (NSEvent) -> Void = { [weak self] _ in
            // The mouse moves freely again: any drag to or from the shelf is over
            ShelfManager.shared.draggingOut = false
            self?.endDrag()
            self?.updateMouseTransparency()
        }
        // Dragging a file toward the notch opens the shelf. Events of other apps' drags come to the global monitors.
        let click: (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            if event.type == .leftMouseDown {
                self.pasteboardCountAtMouseDown = NSPasteboard(name: .drag).changeCount
            }
            if self.isOpen, let window = self.window,
               !self.hoverRect(in: window.frame).contains(NSEvent.mouseLocation) {
                (window as? NotchPanel)?.giveKeyboardBack()
                NotificationCenter.default.post(name: .notchClickedOutside, object: self.notchID)
            }
        }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: click) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { e in click(e); return e }) { monitors.append(l) }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in self?.handleDrag() }) { monitors.append(g) }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in
            self?.endDrag()
            self?.updateMouseTransparency()
        }) { monitors.append(g) }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: handler) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { e in handler(e); return e }) { monitors.append(l) }
    }

    func openPlugin(_ id: String) {
        NotificationCenter.default.post(name: .notchOpenPlugin, object: notchID, userInfo: ["id": id])
    }

    /// Open the notch on an extension's page (its keyboard shortcut)
    func openPage(_ id: String) {
        NotificationCenter.default.post(name: .notchOpenPage, object: notchID, userInfo: ["id": id])
    }

    /// Hidden is transparent, not off screen: the view inside has to keep hearing the volume keys and the shortcuts
    private func applyHiding() {
        guard let window else { return }
        fade?.cancel()
        fade = nil
        let alpha: CGFloat = isHidden && !isOpen ? 0 : 1
        guard window.alphaValue != alpha else { return }
        let change = { NSAnimationContext.runAnimationGroup { $0.duration = 0.18; window.animator().alphaValue = alpha } }
        if alpha == 1 { return change() }
        // Let an open notch fold first
        let work = DispatchWorkItem(block: change)
        fade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private var keyObservers: [NSObjectProtocol] = []

    deinit {
        monitors.forEach { NSEvent.removeMonitor($0) }
        keyObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// The open notch just became smaller (a page is narrower than the first one) with the pointer on the part that went away: until
    /// the pointer comes back on the notch, the old size still counts, or clicking an icon could close the notch
    private var heldSize: NSSize?

    private func resize(to size: NSSize, open: Bool) {
        let before = window.map { hoverRect(in: $0.frame) } ?? .zero
        let wasOpen = isOpen, old = heldSize ?? notchSize
        notchSize = size
        isOpen = open
        heldSize = nil
        guard wasOpen, open, let window else { return }
        let mouse = NSEvent.mouseLocation
        if before.contains(mouse), !hoverRect(in: window.frame).contains(mouse) {
            heldSize = NSSize(width: max(old.width, size.width), height: max(old.height, size.height))
        }
    }

    /// Where the pointer counts as being on the notch.
    /// Once the notch is open, anywhere on it keeps it open. To *open* it, the default is a thin strip along the top
    /// edge, a bit narrower than the hardware notch, so that moving to a browser's tab bar or address bar doesn't
    /// trigger it by accident. "Anywhere on the notch" (Settings → General) is the whole closed notch.
    private func hoverRect(in f: NSRect) -> NSRect {
        let size = heldSize ?? notchSize
        let whole = NSRect(x: f.midX - size.width / 2, y: f.maxY - size.height,
                           width: size.width, height: size.height).insetBy(dx: -4, dy: -4)
        if isOpen || UserDefaults.standard.integer(forKey: "hoverArea") == 1 { return whole }

        // Width of the hardware notch (the gap between the two sides of the menu bar), or a typical one
        var hardwareWidth: CGFloat = 162
        if let left = targetScreen.auxiliaryTopLeftArea, let right = targetScreen.auxiliaryTopRightArea {
            hardwareWidth = targetScreen.frame.width - left.width - right.width
        }
        let width = min(max(hardwareWidth * 0.8, 90), notchSize.width)
        let height: CGFloat = 12
        return NSRect(x: f.midX - width / 2, y: f.maxY - height, width: width, height: height)
    }

    private var pasteboardCountAtMouseDown = 0

    /// The notch's own window sits at the screen-saver level, and macOS doesn't offer windows that high as drop targets.
    /// So while a file is being dragged near the notch, a small invisible window one level lower waits right there to take it.
    private lazy var catcher: NSPanel = {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 40),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: 500)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        let view = NotchDropView(frame: NSRect(x: 0, y: 0, width: 260, height: 40))
        view.notchID = notchID
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        return panel
    }()

    /// The button was let go. macOS hands the file over just after that, sometimes later than it tells us of the button: the window
    /// that takes it must still be there, or the file is lost and has to be dropped again.
    private var ending: DispatchWorkItem?
    private func endDrag() {
        guard ending == nil, catcher.isVisible || ShelfManager.shared.dragActive else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.ending = nil
            ShelfManager.shared.dragEnded()
            self?.hideCatcher()
            self?.updateMouseTransparency()
        }
        ending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private func hideCatcher() {
        if catcher.isVisible { catcher.orderOut(nil) }
    }

    /// Where a dragged file counts as being on the notch: a wider strip than for hovering, since you are carrying something
    private func dragRect(in f: NSRect) -> NSRect {
        let width = max(notchSize.width + 120, 260)
        let strip = NSRect(x: f.midX - width / 2, y: f.maxY - 40, width: width, height: 40)
        // Once the notch has opened for the drag, the whole open notch takes the file (the dashed area too), not just the strip
        // it opened from, and a little around it: nobody aims at a drop zone to the point. The open size is assumed from what it
        // normally is, so it does not depend on the notch having reported its size yet.
        if isOpen || ShelfManager.shared.dragActive {
            let w = max(notchSize.width, 400) + 40, h = max(notchSize.height, 250) + 30
            let open = NSRect(x: f.midX - w / 2, y: f.maxY - h, width: w, height: h)
            return strip.union(open)
        }
        return strip
    }

    private func handleDrag() {
        guard let window, ShelfManager.shared.isEnabled, !isHidden || isOpen else { return }
        let board = NSPasteboard(name: .drag)
        // Only a drag that put files or an image on the drag pasteboard (moving a window, selecting text, etc. don't)
        guard board.changeCount != pasteboardCountAtMouseDown,
              board.availableType(from: [.fileURL, .tiff, .png]) != nil else { return }
        // Another drag began, or this one goes on
        ending?.cancel(); ending = nil
        let zone = dragRect(in: window.frame)
        let mouse = NSEvent.mouseLocation
        let inside = zone.contains(mouse)
        ShelfManager.shared.drag(over: notchID, inside)
        // The catcher is in place as soon as a file is on the move, wherever that is: opening the notch takes a moment, and a quick
        // hand would let go before the window was there
        if catcher.frame != zone { catcher.setFrame(zone, display: false) }
        if !catcher.isVisible { catcher.orderFrontRegardless() }
    }

    private func updateMouseTransparency() {
        guard let window else { return }
        // A file is being dragged out of the shelf: keep the notch (and the drag) alive until it lands
        if ShelfManager.shared.draggingOut { return }
        if ShelfManager.shared.dragActive { return }
        let f = window.frame
        let mouse = NSEvent.mouseLocation
        let inside = (!isHidden || isOpen) && hoverRect(in: f).contains(mouse)
        if heldSize != nil, NSRect(x: f.midX - notchSize.width / 2, y: f.maxY - notchSize.height,
                                   width: notchSize.width, height: notchSize.height).contains(mouse) { heldSize = nil }
        // Someone is typing in the notch: it does not fold because the pointer wandered off. A click elsewhere or Esc ends it.
        if !inside && window.isKeyWindow { return }
        guard window.ignoresMouseEvents == inside else { return }
        window.ignoresMouseEvents = !inside
        // A window that ignores events never gets mouseExited, so tell the view
        if inside {
            NotificationCenter.default.post(name: .notchMouseEntered, object: notchID)
        } else {
            NotificationCenter.default.post(name: .notchMouseLeft, object: notchID)
        }
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Notch Shape

struct NotchShape: Shape {
    var cornerRadius: CGFloat
    var flareRadius:  CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(cornerRadius, flareRadius) }
        set { cornerRadius = newValue.first; flareRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let (w, h, r1, r2) = (rect.width, rect.height, flareRadius, cornerRadius)
        p.move(to: .init(x: 0, y: 0))
        p.addArc(center: .init(x: 0,       y: r1),     radius: r1, startAngle: .degrees(-90), endAngle: .degrees(0),   clockwise: false)
        p.addArc(center: .init(x: r1+r2,   y: h-r2),   radius: r2, startAngle: .degrees(180), endAngle: .degrees(90),  clockwise: true)
        p.addArc(center: .init(x: w-r1-r2, y: h-r2),   radius: r2, startAngle: .degrees(90),  endAngle: .degrees(0),   clockwise: true)
        p.addArc(center: .init(x: w,       y: r1),     radius: r1, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - Main Notch Content View

/// The panels the notch can show, in display order.
/// A page of the notch. The app's own are fixed; every extension has one to itself.
enum NotchTab: Hashable {
    /// Everything on one page, and the options of one plugin
    case home, plugin
    case shelf, music, calendar
    case page(String)

    static let builtIn: [NotchTab] = [.home, .plugin, .shelf, .music, .calendar]
    var isExtension: Bool { if case .page = self { return true } else { return false } }
}

struct NotchPluginRequest: Equatable {
    let pluginID: String
    private let invocation = UUID()
}

struct NotchContentView: View {
    /// The colors are read as each part is drawn, so another theme draws the notch again from the start
    @ObservedObject private var themes = LevelThemes.shared
    /// The colors of the day the notch was drawn with: it takes new ones when it is closed, so an open page never starts over
    @State private var hue = ""
    let notchID: UUID
    var displayID = ""
    /// The display this notch is on, so an extension that asks the notch to open (Snap) opens the one the pointer is on
    var screenNumber: UInt32 = 0
    /// Height of the hardware notch on this screen (0 on Macs without one)
    let topInset: CGFloat
    @State private var isHovering   = false
    @State private var closing      = false
    @State private var activeTab: NotchTab = .home
    @State private var savedTab: NotchTab?
    @State private var pluginRequest: NotchPluginRequest?
    /// A shortcut opened the notch on a page: the pointer is elsewhere, so a click outside is what closes it
    @State private var openedByShortcut = false
    /// The extension whose page is still on screen while the notch closes after it opened it (so the page does not change under the animation)
    @State private var lingerForcedID: String?
    /// After an extension closes the notch (Snap, once the window is placed) the pointer is still over it: for a moment it must not
    /// open again on its own just because of that
    @State private var hoverBlockedUntil = Date.distantPast
    /// The keyboard is in the notch (a note is being written): the page must not slide away under it
    @State private var typing = false
    @State private var goingForward = true
    @State private var scrollAcc: CGFloat = 0
    @State private var scrollHandled = false
    @State private var lastScrollSwitch = Date.distantPast
    @State private var collapseTask: Task<Void, Never>?

    @AppStorage("nowPlayingEnabled")    private var nowPlayingEnabled    = true
    @AppStorage("calendarEnabled")      private var calendarEnabled      = true
    @AppStorage("controlCenterEnabled") private var controlCenterEnabled = true
    @AppStorage("shelfEnabled")         private var shelfEnabled = true
    @ObservedObject private var shelf = ShelfManager.shared
    @ObservedObject private var popups = PopupCenter.shared
    @ObservedObject private var hider = NotchHider.shared
    private var isHidden: Bool { hider.hidden.contains(displayID) }
    @State private var dropTargeted = false
    @State private var dropAsks = false
    /// Reverses the direction of the two-finger swipe (and of the mouse wheel)
    @AppStorage("invertScroll")         private var invertScroll = false
    @ObservedObject private var pluginManager = PluginManager.shared
    @ObservedObject private var focusMonitor = FocusMonitor.shared
    private var focusOn: Bool { focusMonitor.isFocused }

    @StateObject private var music   = MusicManager()
    @StateObject private var sysEvt  = SystemEventsManager()
    @ObservedObject private var calMgr = CalendarManager.shared
    @ObservedObject private var extensionManager = ExtensionManager.shared

    @AppStorage("notchWidth")  private var tuningW: Double = 0
    @AppStorage("notchHeight") private var tuningH: Double = 0

    /// Width of the hardware notch of this screen (185 pt on the 14" MacBook Pro), measured from the gap in the menu bar.
    /// The closed pill, and the strip that grows under it, are exactly this wide so they line up with the real notch.
    let hardwareWidth: CGFloat
    // Collapsed pill: as wide and as tall as the real notch
    /// The black of the real notch is a little wider than the gap macOS leaves in the menu bar (the curve of its sides), so
    /// the drawn one is 4 pt wider than the gap: that is what makes the two look like one
    private var baseW: CGFloat { hardwareWidth + 4 }
    private let baseH: CGFloat = 32
    private let flare: CGFloat = 12

    private var enabledTabs: [NotchTab] {
        let own = NotchTab.builtIn.filter {
            switch $0 {
            case .home:          return true
            case .plugin:        return pluginRequest != nil
            // The shelf has a page only while it holds something (or something is being dragged to it)
            case .shelf:         return shelfEnabled && (!shelf.items.isEmpty || shelf.pending > 0 || shelf.dragActive)
            case .music:         return nowPlayingEnabled
            case .calendar:      return calendarEnabled
            case .page:          return false
            }
        }
        var pages = extensionManager.pages.map(\.extensionIdentifier)
        // An extension that opened the notch for itself is shown even if it keeps its page off the list (Snap)
        if let id = forcedID, !pages.contains(id) { pages.append(id) }
        // So is a hidden one its shortcut has opened, until the notch closes
        if case .page(let id) = activeTab, openedByShortcut, !pages.contains(id), extensionManager.isEnabled(id) { pages.append(id) }
        return own + pages.map(NotchTab.page)
    }

    /// The tab actually on screen: the selected one, or the first enabled if it was switched off
    private var shownTab: NotchTab? {
        let tabs = enabledTabs
        if tabs.contains(activeTab) { return activeTab }
        return tabs.first
    }

    /// An extension asked for the notch to be open (Snap, while a window is dragged) on this display
    private var forcedOpen: Bool { extensionManager.forcedOpen.map { $0.screen == screenNumber || screenNumber == 0 } ?? false }

    /// The extension that opened the notch, or that did a moment ago while the notch is still folding
    private var forcedID: String? { forcedOpen ? extensionManager.forcedOpen?.id : lingerForcedID }

    /// Snap opens a small notch. The assistant needs its whole page: there is an answer to read.
    private var forcedSmall: Bool { forcedID != nil && forcedID != extensionManager.assistant?.extensionIdentifier }

    private var hoverExpands: Bool { (isHovering || (shelfEnabled && shelf.dragActive) || forcedOpen) && !enabledTabs.isEmpty }

    /// The row of page icons, as tall as the hardware notch they sit beside
    private var barH: CGFloat { max(topInset + 2, 36) }
    /// Without a hardware notch there is nothing to go around
    private var barMiddle: CGFloat { topInset > 0 ? hardwareWidth : 0 }

    private var isPlayingCompact: Bool {
        nowPlayingEnabled && music.isPlaying && !isHovering && !isSystemHudActive && !isHidden
    }

    private var isSystemHudActive: Bool {
        switch sysEvt.currentMode {
        case .volume, .brightness: return true
        default: return false
        }
    }

    /// Icons that live inside the black, beside the hardware notch: the moon on the left, plugins' icons on the right
    /// Extensions that show a small view beside the closed notch (Notchy peeking out)
    private var wings: [String] { isExpanded || isHidden ? [] : extensionManager.wingVisible.filter { extensionManager.isEnabled($0) && !extensionManager.hiddenIDs.contains($0) } }
    private var leftIconCount: Int { isExpanded || isHidden ? 0 : (focusOn ? 1 : 0) + wings.count }
    private var rightIconCount: Int { isExpanded || isHidden ? 0 : pluginManager.sideIcons.count }
    private let iconSlot: CGFloat = 22

    /// Room the icons need on each side of the hardware notch (the same on both, so the notch stays centered)
    private var iconWing: CGFloat {
        let n = max(leftIconCount, rightIconCount)
        // The icons sit against the hardware notch; the extra at the outer end is the black left around the last one, so it is
        // not hard against the rounded edge of the notch
        return n == 0 ? 0 : CGFloat(n) * iconSlot + 18
    }

    private var pillW: CGFloat {
        let base = baseW + CGFloat(tuningW) + flare * 2
        // Room for the time on the right, and the same on the left so the notch stays centered
        let time: CGFloat = live.map {
            let text = $0.text.isEmpty ? 0 : CGFloat($0.text.count) * 8 + 26
            return max(text, $0.level == nil ? coverSize + 22 : 0) * 2
        } ?? 0
        return base + time + iconWing * 2
    }

    private var pillH: CGFloat { baseH + CGFloat(tuningH) }

    // Expanded size based on mode
    private var expandW: CGFloat {
        guard hoverExpands else { return isSystemHudActive ? 340 : 400 }
        // An extension that opened the notch for a moment (Snap) keeps it small. Every page is as wide as the others.
        if forcedSmall { return min(NotchStyle.notchWidth, max(420, NotchBar.width(left: barLeft.count, right: barRight.count, middle: barMiddle))) }
        return NotchStyle.notchWidth
    }

    private var pageH: CGFloat {
        switch shownTab {
        case .home:
            return HomeNotchView.height(cards: nowPlayingEnabled || calendarEnabled,
                                        tiles: controlCenterEnabled ? pluginManager.buttonPlugins.count : nil)
        case .page where forcedSmall: return 200
        default: return NotchStyle.fullHeight
        }
    }

    private var expandH: CGFloat {
        guard hoverExpands else { return 54 }
        return barH + pageH + (isSystemHudActive ? 46 : 0)
    }

    private var isExpanded: Bool {
        return hoverExpands || isSystemHudActive
    }

    /// Something is running: its time beside the closed notch. A timer has its level along the bottom edge; a song has none,
    /// and its cover turns on the other side.
    private struct Live: Equatable { var text: String; var level: Double?; var color = Level.accent }
    private var live: Live? {
        guard !isExpanded, !isHidden else { return nil }
        // A timer was started on purpose, so it comes before the song
        if let ext = pluginManager.extensionText, let level = ext.level {
            return Live(text: ext.text, level: level, color: Color(hex: ext.colorHex) ?? Level.accent)
        }
        guard isPlayingCompact else { return nil }
        return Live(text: music.trackDuration > 0 ? music.formatTime(music.trackPosition) : "")
    }
    /// How much of the line shows under the black
    private let lineH: CGFloat = 5
    private var coverSize: CGFloat { min(pillH - 10, 24) }
    private var liveH: CGFloat { live?.level == nil ? 0 : lineH }

    /// What grows under the closed notch (a popup, or a plugin's countdown), as part of the notch itself
    private var notchExtension: NotchExtension? {
        guard !isExpanded, !isHidden else { return nil }
        if let popup = popups.current { return .popup(popup) }
        if let ext = pluginManager.extensionText, ext.level == nil { return .text(ext.text, Color(hex: ext.colorHex) ?? .white) }
        return nil
    }

    private var curW: CGFloat {
        if isExpanded { return expandW }
        // The strip is exactly as wide as the notch (as the notch is right now: wider while music plays, say);
        // a long text shrinks and is cut to fit, the notch never widens for it
        return pillW
    }
    private var curH: CGFloat { isExpanded ? expandH : pillH + liveH + (notchExtension?.height ?? 0) }

    var body: some View {
        notchBody
            .id(themes.current.id + hue)
            .onChange(of: themes.current.colors) { takeHue() }
            .onChange(of: isExpanded) { _, open in
                guard !open, themes.current.hours != nil else { return }
                // Once it is closed, and not while it closes
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { takeHue() }
            }
            .onChange(of: activeTab) { _, tab in
                if tab != .plugin { pluginRequest = nil }
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchOpenPlugin)) { note in
                guard (note.object as? UUID) == notchID, let id = note.userInfo?["id"] as? String,
                      !forcedOpen, !shelf.dragActive else { return }
                openOptions(id)
                setHovering(true, fromShortcut: true)
                publishLayout()
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchOpenPage)) { note in
                guard (note.object as? UUID) == notchID, let id = note.userInfo?["id"] as? String,
                      !forcedOpen, !shelf.dragActive, enabledTabs.contains(.page(id)) || extensionManager.isEnabled(id) else { return }
                goingForward = true
                openedByShortcut = true
                activeTab = .page(id)
                setHovering(true, fromShortcut: true)
                publishLayout()
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchClickedOutside)) { note in
                if (note.object as? UUID) == notchID, pluginRequest != nil || openedByShortcut { setHovering(false) }
            }
    }

    private func takeHue() {
        let now = themes.current.hours == nil ? "" : themes.current.colors.accent + themes.current.colors.card
        if !isExpanded, now != hue { hue = now }
    }

    private var notchBody: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // Invisible footprint to maintain size and catch hover
                Color.clear
                    .frame(width: curW, height: curH)
                    .contentShape(NotchShape(cornerRadius: isExpanded ? 28 : 10, flareRadius: flare))

                // Content Layer
                Group {
                    if isExpanded {
                        VStack(spacing: 0) {
                            if hoverExpands || !isSystemHudActive {
                                VStack(spacing: 0) {
                                    NotchBar(left: barLeft, right: barRight, shown: shownTab == .plugin ? .home : shownTab,
                                             middle: barMiddle, height: barH, select: select)
                                        .disabled(pageIsLocked)
                                    if let tab = shownTab {
                                        tabContent(tab)
                                            .id(tab)
                                            // While the notch closes only the whole content fades: a second, sliding
                                            // fade of the tab would show as a ghost
                                            .transition(closing ? .identity : .asymmetric(
                                                insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
                                                removal:   .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)))
                                    }
                                }
                            }

                            if isSystemHudActive {
                                activeContent
                                    .frame(height: isHovering ? 46 : 54, alignment: .bottom)
                                    .padding(.bottom, isHovering ? 0 : 8)
                                    .scaleEffect(isHovering ? 0.7 : 0.85) // Scale down appropriately
                            }
                        }
                        .frame(width: expandW, height: expandH)
                        .overlay { ThemeWeather(effects: themes.current.effects ?? []) }
                        .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.14))))
                    } else if live != nil || notchExtension != nil {
                        VStack(spacing: 0) {
                            if let live {
                                liveContent(live).frame(width: pillW, height: pillH + liveH)
                            } else {
                                Color.clear.frame(height: pillH)
                            }
                            if let ext = notchExtension {
                                NotchExtensionView(content: ext)
                                    .frame(height: ext.height)
                                    .transition(.opacity)
                            }
                        }
                        .frame(width: curW)
                        .transition(.opacity)
                    }
                }
                // Top aligned: the content stays put while the shape closes over it, instead of sliding up
                .frame(width: curW, height: curH, alignment: .top)
                // Perfect clipping to avoid ghosting
                .clipShape(NotchShape(cornerRadius: isExpanded ? 28 : 10, flareRadius: flare))
            }
            // Icons beside the closed notch, inside its black: the notch grows a little wider to hold them (like it does for the
            // album art and the waveform). Placed from the middle, next to the hardware notch.
            .overlay(alignment: .top) {
                let edge = (baseW + CGFloat(tuningW)) / 2 + 4
                ZStack {
                    if focusOn && !isExpanded && !isHidden {
                        SideIcon(symbol: "moon.fill", color: Color(red: 0.62, green: 0.55, blue: 1))
                            .offset(x: -(edge + 4 + iconSlot / 2))
                    }
                    ForEach(Array(wings.enumerated()), id: \.element) { i, id in
                        if let view = extensionManager.wingView(for: id) {
                            ExtensionViewHost { view }
                                .frame(width: 20, height: 20)
                                .offset(x: -(edge + 4 + iconSlot / 2 + CGFloat(i + (focusOn ? 1 : 0)) * iconSlot))
                                .transition(.scale(scale: 0.3).combined(with: .opacity))
                        }
                    }
                    ForEach(Array(pluginManager.sideIcons.enumerated()), id: \.offset) { i, icon in
                        if !isExpanded && !isHidden {
                            SideIcon(symbol: icon.symbol, color: Color(hex: icon.colorHex) ?? .white)
                                .offset(x: edge + 4 + iconSlot / 2 + CGFloat(i) * iconSlot)
                        }
                    }
                }
                .frame(height: pillH)
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.78), value: notchExtension)
            .animation(.spring(response: 0.38, dampingFraction: 0.78), value: iconWing)
            .background(
                // Background and Shadow Layer
                NotchShape(cornerRadius: isExpanded ? 28 : 10, flareRadius: flare)
                    .fill(Color.black)
                    .shadow(color: .black.opacity(isExpanded ? 0.6 : 0), radius: 24, y: 16)
            )
            .animation(.spring(response: 0.38, dampingFraction: 0.74), value: isExpanded)
            .animation(.spring(response: 0.38, dampingFraction: 0.74), value: curH)
            .animation(.spring(response: 0.38, dampingFraction: 0.74), value: curW)
            .animation(.spring(response: 0.3,  dampingFraction: 0.8),  value: sysEvt.currentMode)
            .animation(.spring(response: 0.3,  dampingFraction: 0.8),  value: live == nil)
            .onAppear { publishLayout() }
            .onChange(of: isHovering) { _, hovering in
                if !hovering {
                    pluginRequest = nil; openedByShortcut = false
                    // Folded: the next time it opens on the first page
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        if !isHovering, !forcedOpen, lingerForcedID == nil { activeTab = .home }
                    }
                }
                publishLayout()
            }
            .onChange(of: sysEvt.currentMode) { _ in publishLayout() }
            .onChange(of: music.isPlaying) { playing in extensionManager.musicPlaying = playing; publishLayout() }
            .onChange(of: shownTab) { _ in publishLayout() }
            .onChange(of: notchExtension) { _ in publishLayout() }
            .onChange(of: pillW) { _ in publishLayout() }
            .onChange(of: isHidden) { _ in publishLayout() }
            .onChange(of: expandH) { _ in publishLayout() }
            .onChange(of: expandW) { _ in publishLayout() }
            .onReceive(NotificationCenter.default.publisher(for: .notchTyping)) { notif in
                if (notif.object as? UUID) == notchID { typing = notif.userInfo?["on"] as? Bool ?? false }
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchDropTargeted)) { notif in
                if (notif.object as? UUID) == notchID { dropTargeted = notif.userInfo?["on"] as? Bool ?? false; dropAsks = notif.userInfo?["ask"] as? Bool ?? false }
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchDropped)) { notif in
                guard (notif.object as? UUID) == notchID else { return }
                setHovering(true)            // stay open after the drop, as long as the pointer is on the notch
                if let id = notif.userInfo?["page"] as? String { goingForward = true; openedByShortcut = true; activeTab = .page(id) }
                shelf.dragEnded()
            }
            .onChange(of: forcedOpen) { open in
                // Open on the extension's page, and go back to the page that was showing when it closes
                if open {
                    guard let id = extensionManager.forcedOpen?.id else { return }
                    savedTab = activeTab; goingForward = false; activeTab = .page(id)
                    lingerForcedID = id
                } else {
                    // Closing: the page stays as it is while the notch folds away, then the notch goes back to the page it was on
                    // (never to another extension's page, which would show for a moment)
                    let back = savedTab.flatMap { $0.isExtension ? nil : $0 } ?? .home
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        if !forcedOpen {
                            lingerForcedID = nil
                            if activeTab.isExtension { activeTab = back }
                        }
                    }
                    // Done: close, and stay closed even though the pointer is still on the notch. The extension's page goes first (one
                    // frame before the notch starts to fold), as when the pointer leaves, so it does not show outside the shrinking shape.
                    hoverBlockedUntil = Date().addingTimeInterval(1.0)
                    collapseTask?.cancel()
                    closing = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 20_000_000)
                        withAnimation { isHovering = false }
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        closing = false
                    }
                }
                publishLayout()
            }
            .onChange(of: shelf.dragActive) { dragging in
                // Something is being dragged to the notch: open on the shelf
                if dragging, shelfEnabled { goingForward = false; activeTab = .shelf }
                // The notch opens (or closes) because of the drag: tell the window now, so its drop zone follows the open notch
                publishLayout()
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchMouseEntered)) { notif in
                if (notif.object as? UUID) == notchID { setHovering(true) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .notchMouseLeft)) { notif in
                if (notif.object as? UUID) == notchID { setHovering(false) }
            }
            // Two-finger horizontal swipe on the trackpad. Not click-and-drag: that belongs to what is under the pointer, such as the song's position
            .onReceive(NotificationCenter.default.publisher(for: .notchScrollWheel)) { notif in
                guard (notif.object as? UUID) == notchID, isExpanded, tabsNavigable, !pageIsLocked,
                      let info = notif.userInfo,
                      let dx = info["dx"] as? CGFloat else { return }
                handleSwipe(dx: dx, first: info["first"] as? Bool ?? false, wheel: info["wheel"] as? Bool ?? false,
                            inverted: info["inverted"] as? Bool ?? true)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environmentObject(calMgr)
    }

    // MARK: - Tabs

    @ViewBuilder
    private func tabContent(_ tab: NotchTab) -> some View {
        switch tab {
        case .home:
            HomeNotchView(music: music, showsMusic: nowPlayingEnabled, showsCalendar: calendarEnabled, showsTiles: controlCenterEnabled,
                          openPage: select) { id in withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { openOptions(id) } }
        case .plugin:        PluginOptionsView(request: pluginRequest, closing: closing)
        case .shelf:         ShelfNotchView(dropTargeted: dropTargeted, asks: dropAsks)
        case .music:         NowPlayingNotchView(music: music)
        case .calendar:      CalendarNotchView()
        case .page(let id):  ExtensionNotchView(id: id, closing: closing)
        }
    }

    private func openOptions(_ id: String) {
        pluginRequest = NotchPluginRequest(pluginID: id)
        goingForward = true
        activeTab = .plugin
    }

    /// Every page has its own icon: the app's on the left of the hardware notch, one for each extension on the right
    private var barLeft: [NotchBar.Entry] {
        enabledTabs.compactMap { tab in
            switch tab {
            case .home:     return .init(id: tab, icon: "square.grid.2x2", name: String(localized: "Everything"))
            case .shelf:    return .init(id: tab, icon: "tray.full", name: String(localized: "Shelf"), badge: shelf.items.count)
            case .music:    return .init(id: tab, icon: "music.note", name: String(localized: "Now Playing"))
            case .calendar: return .init(id: tab, icon: "calendar", name: String(localized: "Calendar"))
            case .plugin, .page: return nil
            }
        }
    }

    private var barRight: [NotchBar.Entry] {
        enabledTabs.compactMap { tab in
            guard case .page(let id) = tab else { return nil }
            let ext = extensionManager.loaded.first { $0.extensionIdentifier == id }
            return .init(id: tab, icon: ExtensionManager.symbol(of: ext), name: ext?.extensionName ?? id)
        }
    }

    private func select(_ tab: NotchTab) {
        let tabs = enabledTabs
        guard let from = shownTab.flatMap({ tabs.firstIndex(of: $0) }),
              let to = tabs.firstIndex(of: tab), from != to else { return }
        goingForward = to > from
        // The text field goes away with its page: the keyboard goes back to the app that had it
        if typing { (NSApp.keyWindow as? NotchPanel)?.giveKeyboardBack() }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { activeTab = tab }
    }

    /// Move one panel forward (+1) or back (-1) among the enabled ones
    /// An extension has opened the notch for itself (Snap, while a window is being dragged): swiping or scrolling sideways must not
    /// change the page under it. Only while that page is showing.
    private var pageIsLocked: Bool { forcedOpen || lingerForcedID != nil }

    private func step(_ delta: Int) {
        guard !pageIsLocked else { return }
        let tabs = enabledTabs
        guard tabs.count > 1, let shown = shownTab, let i = tabs.firstIndex(of: shown) else { return }
        let n = max(0, min(tabs.count - 1, i + delta))
        if n != i { select(tabs[n]) }
    }

    private func handleSwipe(dx: CGFloat, first: Bool, wheel: Bool, inverted: Bool) {
        // Direction of the fingers, whatever the "natural scrolling" setting; the app setting can reverse it
        let finger = (inverted ? dx : -dx) * (invertScroll ? -1 : 1)
        if wheel {
            // No gesture to follow, so debounce
            guard dx != 0, Date().timeIntervalSince(lastScrollSwitch) > 0.3 else { return }
            lastScrollSwitch = Date()
            return step(finger < 0 ? 1 : -1)
        }
        if first { scrollAcc = 0; scrollHandled = false }
        scrollAcc += finger
        if !scrollHandled, abs(scrollAcc) > 24 {
            scrollHandled = true
            step(scrollAcc < 0 ? 1 : -1)
        }
    }

    private func setHovering(_ hovering: Bool, fromShortcut: Bool = false) {
        if hovering, !fromShortcut, Date() < hoverBlockedUntil { return }
        collapseTask?.cancel()
        if hovering {
            // Permissions may have been granted in System Settings meanwhile
            PermissionsManager.shared.refresh()
            calMgr.refreshAccess()
            closing = false
            // An extension just said something under the notch: moving to it opens that extension's page, where the whole note is
            if !fromShortcut, let id = popups.current?.opensExtension, extensionManager.pages.contains(where: { $0.extensionIdentifier == id }), !isExpanded {
                goingForward = false
                activeTab = .page(id)
                popups.dismiss()
            }
            withAnimation { isHovering = true }
        } else {
            collapseTask = Task {
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
                // One frame to let the view pick up the closing transition before the notch actually closes
                await MainActor.run { closing = true }
                try? await Task.sleep(nanoseconds: 20_000_000)
                guard !Task.isCancelled else { await MainActor.run { closing = false }; return }
                await MainActor.run { withAnimation { isHovering = false } }
                try? await Task.sleep(nanoseconds: 700_000_000)
                await MainActor.run { closing = false }
            }
        }
    }

    private func publishLayout() {
        NotificationCenter.default.post(
            name: .notchLayoutChanged, object: notchID,
            userInfo: ["w": curW, "h": curH, "open": isExpanded])
    }

    private var isMusicMode: Bool {
        sysEvt.currentMode == .music || sysEvt.currentMode == .calendar
    }

    /// The pages can be changed (the dots show, and swiping or scrolling sideways works). Also while the volume or brightness bar is on
    /// screen, as long as the pointer is on the notch and the pages are showing above it: before, the bar switched all of that off.
    private var tabsNavigable: Bool { isMusicMode || hoverExpands }

    // MARK: - Closed, with something running

    private func liveContent(_ live: Live) -> some View {
        ZStack(alignment: .top) {
            // The line is what the black leaves uncovered at the bottom
            if let level = live.level {
                live.color
                    .mask(LevelShape(level: level, edge: .leading, wave: 0))
                    // It moves by less than a point a second: an animation for each step would keep the Mac busy for nothing
                    .padding(.horizontal, flare)
                UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8, style: .continuous)
                    .fill(.black)
                    .frame(height: pillH)
                    .padding(.horizontal, flare)
            }
            // A song playing meanwhile keeps its cover
            if live.level == nil || isPlayingCompact {
                SpinningCover(image: music.albumArt, size: coverSize, playing: music.isPlaying)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: pillH)
                    .padding(.leading, flare + 10)
            }
            Text(live.text)
                .font(Level.font(14, .semibold))
                .foregroundStyle(Level.ink)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: pillH)
                .padding(.trailing, flare + 12)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Expanded Content
    @ViewBuilder
    private var activeContent: some View {
        switch sysEvt.currentMode {
        case .volume(let v):
            SystemHUDView(
                icon: v == 0 ? "speaker.slash.fill" : (v < 0.4 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"),
                value: CGFloat(v),
                isVolume: true
            )
        case .brightness(let b):
            SystemHUDView(icon: "sun.max.fill", value: CGFloat(b), isVolume: false)

        case .mediaKey, .micMute:
            EmptyView()

        default:
            EmptyView()
        }
    }
}

// MARK: - System HUD (Volume / Brightness)

struct SystemHUDView: View {
    let icon:  String
    let value: CGFloat
    let isVolume: Bool

    @AppStorage("soundTheme")      private var soundTheme = 1
    @AppStorage("soundShowText")   private var soundShowText = true

    @AppStorage("displayTheme")    private var displayTheme = 1
    @AppStorage("displayShowText") private var displayShowText = true

    private var barColor: Color {
        if isVolume {
            if soundTheme == 0 { return Level.ink }
            if value > 0.8 { return .red }
            if value > 0.6 { return Level.accent }
            return Level.ink
        } else {
            if displayTheme == 0 { return Level.ink }
            return Level.accent
        }
    }

    private var textString: String {
        return "\(Int(value * 100))%"
    }

    private var showText: Bool {
        return isVolume ? soundShowText : displayShowText
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(barColor)
                .frame(width: 24)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15)).frame(height: 6)
                    Capsule().fill(barColor)
                        .frame(width: max(6, geo.size.width * value), height: 6)
                }
            }
            .frame(height: 6)

            if showText {
                Text(textString)
                    .font(Level.font(14, .semibold))
                    .foregroundStyle(Level.secondary)
                    .frame(width: 50, alignment: .trailing)
            }
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Media Key HUD

struct MediaKeyHUDView: View {
    let event: NotchMode.MediaKeyKind
    @ObservedObject var music: MusicManager

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: iconName)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text(music.trackName.isEmpty ? "—" : music.trackName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(music.artistName.isEmpty ? "" : music.artistName)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var iconName: String {
        switch event {
        case .play:     return "play.fill"
        case .pause:    return "pause.fill"
        case .next:     return "forward.fill"
        case .previous: return "backward.fill"
        }
    }
}

// MARK: - Mic HUD

struct MicHUDView: View {
    let muted: Bool

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(muted ? .red : .green)
                .frame(width: 32)

            Text(muted ? String(localized: "Microphone Off") : String(localized: "Microphone On"))
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)

            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
}

extension Color {
    /// "#RRGGBB" (or "RRGGBB"); nil when the text isn't a color
    init?(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}


/// A small symbol beside the closed notch
struct SideIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 14, height: 14)
            .transition(.opacity.combined(with: .scale(scale: 0.6)))
    }
}
