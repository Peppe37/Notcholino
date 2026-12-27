// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine

/// Opens the notch on Notchy's page while you talk to it, and folds it again once there was time to read the answer
final class NotchyStage {
    static let shared = NotchyStage()

    /// The page is on the screen, whoever opened it
    var pageVisible: Bool { !pages.isEmpty }
    var pointerInside = false
    private var pages: Set<ObjectIdentifier> = []
    private weak var window: NSWindow?
    private var opened = false
    private var closing: Task<Void, Never>?

    func page(_ view: NSView, onScreen: Bool) {
        if onScreen { pages.insert(ObjectIdentifier(view)); window = view.window; NotchyDay.shared.refresh() } else { pages.remove(ObjectIdentifier(view)); if pages.isEmpty { pointerInside = false } }
    }

    /// The page's field should take the keyboard
    let writing = PassthroughSubject<Void, Never>()
    private var resign: NSObjectProtocol?

    /// The shortcut to write: opens the page with the field ready, and pressed again it closes it
    func write() {
        if opened { shut(); return }
        opened = true
        NotchyBridge.shared.host?.setNotchOpen(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.opened, let window = self.window else { return }
            window.makeKey()
            self.writing.send()
            // A click anywhere else is a way to say "never mind"
            self.resign = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in self?.shut() }
        }
    }

    func shut() {
        closing?.cancel()
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        guard opened else { return }
        opened = false
        NotchyBridge.shared.host?.setNotchOpen(false)
    }

    /// Only for something you just did, and only if the page is not already in front of you
    func open() {
        closing?.cancel()
        guard NotchySettings.shared.opensWhileTalking, !opened, !pageVisible else { return }
        opened = true
        NotchyBridge.shared.host?.setNotchOpen(true)
    }

    func close(after seconds: Double) {
        guard opened else { return }
        closing?.cancel()
        closing = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            // Someone is reading, or writing the next question: wait until the pointer has gone
            while !Task.isCancelled, let self, self.pointerInside || (NSApp.keyWindow is NSPanel && self.pageVisible) {
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
            guard !Task.isCancelled, let self, self.opened else { return }
            self.shut()
        }
    }

    /// Long enough to read it, between six and twenty-five seconds
    static func readingTime(_ text: String) -> Double { min(max(Double(text.count) / 16, 6), 25) }
}
