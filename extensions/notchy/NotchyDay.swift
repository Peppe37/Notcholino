// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import EventKit
import SwiftUI

/// A countdown you asked Notchy for
struct NotchyTimer: Codable, Identifiable, Equatable {
    var id = UUID()
    var label: String
    var start: Date
    var end: Date
    /// When it stopped, if it is waiting
    var paused: Date?
    var name: String { label.isEmpty ? String(localized: "Timer") : label }
    var length: TimeInterval { max(end.timeIntervalSince(start), 1) }
    func left(_ now: Date) -> TimeInterval { max(end.timeIntervalSince(paused ?? now), 0) }
}

/// Your day as Notchy keeps it: the timers you asked for, what is still to come in the calendar, and what is to do today. Everything
/// stays on the Mac.
final class NotchyDay: ObservableObject {
    static let shared = NotchyDay()

    struct Meeting: Identifiable, Equatable { let id: String, title: String, start: Date, end: Date, link: URL? }
    struct Task: Identifiable, Equatable { let id: String, title: String, due: Date?, hasTime: Bool; var late: Bool }

    @Published private(set) var timers: [NotchyTimer] = []
    @Published private(set) var meetings: [Meeting] = []
    @Published private(set) var tasks: [Task] = []
    /// How many things were ticked today
    @Published private(set) var done = 0
    /// Ticked a moment ago: still on the list, so a slip of the finger can be taken back
    @Published private(set) var ticked: Set<String> = []

    /// How full Notchy is: the part of today's things that are done. A day with nothing to do is a full one.
    var fullness: Double {
        let all = done + tasks.filter { !ticked.contains($0.id) }.count + ticked.count
        return all == 0 ? 1 : Double(done + ticked.count) / Double(all)
    }
    var open: Int { tasks.filter { !ticked.contains($0.id) }.count }

    private let store = EKEventStore()
    private var reminders: [String: EKReminder] = [:]
    private var bell: Timer?
    private var observers: [NSObjectProtocol] = []
    private var leaving: [String: Swift.Task<Void, Never>] = [:]
    private static let key = "notchyTimers"

    func start() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let kept = try? JSONDecoder().decode([NotchyTimer].self, from: data) { timers = kept }
        // What ended while the Mac was off is not news any more
        timers.removeAll { $0.paused == nil && $0.end < Date().addingTimeInterval(-60) }
        guard observers.isEmpty else { return }
        observers.append(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.refresh() })
        observers.append(NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.setBell(); self?.refresh() })
        setBell()
        refresh()
    }

    func stop() {
        bell?.invalidate(); bell = nil
        for o in observers { NotificationCenter.default.removeObserver(o); NSWorkspace.shared.notificationCenter.removeObserver(o) }
        observers = []
        leaving.values.forEach { $0.cancel() }; leaving = [:]; ticked = []
        NotchyPresence.shared.timerChanged()
    }

    // MARK: Timers

    func addTimer(_ seconds: Int, label: String) {
        timers.append(NotchyTimer(label: label, start: Date(), end: Date().addingTimeInterval(Double(seconds))))
        timersChanged()
    }
    func remove(_ timer: NotchyTimer) { timers.removeAll { $0.id == timer.id }; timersChanged() }
    func pause(_ timer: NotchyTimer) {
        guard let i = timers.firstIndex(where: { $0.id == timer.id }) else { return }
        if let paused = timers[i].paused {
            let waited = Date().timeIntervalSince(paused)
            timers[i].start.addTimeInterval(waited); timers[i].end.addTimeInterval(waited); timers[i].paused = nil
        } else { timers[i].paused = Date() }
        timersChanged()
    }
    func add(minutes: Int, to timer: NotchyTimer) {
        guard let i = timers.firstIndex(where: { $0.id == timer.id }) else { return }
        timers[i].end.addTimeInterval(Double(minutes * 60)); timersChanged()
    }

    /// The one that ends first
    var nearest: NotchyTimer? { timers.filter { $0.paused == nil }.min { $0.end < $1.end } }

    private func timersChanged() {
        timers.sort { $0.end < $1.end }
        UserDefaults.standard.set(try? JSONEncoder().encode(timers), forKey: Self.key)
        setBell()
    }

    /// One system timer for the next end: nothing runs in between
    private func setBell() {
        bell?.invalidate(); bell = nil
        NotchyPresence.shared.timerChanged()
        guard let next = nearest else { return }
        let t = Timer(fire: next.end, interval: 0, repeats: false) { [weak self] _ in self?.ring() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        bell = t
    }

    private func ring() {
        let now = Date().addingTimeInterval(0.5)
        for timer in timers where timer.paused == nil && timer.end <= now {
            NSSound(named: "Glass")?.play()
            NotchyBridge.shared.popup(icon: "bell.fill", title: timer.label.isEmpty ? String(localized: "Time is up") : timer.label, subtitle: String(localized: "Your \(Self.words(timer.length)) are over"), seconds: 12, opensPage: true)
            NotchyPresence.shared.peek(mood: .happy, seconds: 12)
            // On its own page the row just goes away: say why
            if NotchyStage.shared.pageVisible { NotchyAssistant.shared.didByHand(String(localized: "\(timer.name): time is up"), undo: nil) }
        }
        timers.removeAll { $0.paused == nil && $0.end <= now }
        timersChanged()
    }

    static func words(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return String(localized: "\(s) seconds") }
        let h = s / 3600, m = (s % 3600) / 60
        if h == 0 { return m == 1 ? String(localized: "60 seconds") : String(localized: "\(m) minutes") }
        return m == 0 ? (h == 1 ? String(localized: "60 minutes") : String(localized: "\(h) hours")) : String(localized: "\(h) h \(m) min")
    }
    static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Calendar and reminders

    /// The access Notcholino already has: looking never asks
    var canReadEvents: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var canReadReminders: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    func refresh() {
        #if DEBUG
        if staged { return }
        #endif
        let cal = Calendar.current, now = Date(), today = cal.startOfDay(for: now)
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: today) else { return }
        if canReadEvents {
            // The calendars ticked in Notcholino's own settings
            let ticked = UserDefaults.standard.stringArray(forKey: "selectedCalendarIDs").map(Set.init)
            let calendars = store.calendars(for: .event).filter { ticked?.contains($0.calendarIdentifier) ?? true }
            let found = calendars.isEmpty ? [] : store.events(matching: store.predicateForEvents(withStart: now, end: tomorrow, calendars: calendars))
            meetings = found.filter { !$0.isAllDay && $0.endDate > now }.sorted { $0.startDate < $1.startDate }
                .map { Meeting(id: "\($0.eventIdentifier ?? $0.title ?? "")-\($0.startDate.timeIntervalSince1970)", title: $0.title ?? String(localized: "Event"), start: $0.startDate, end: $0.endDate, link: Self.link(of: $0)) }
        } else { meetings = [] }
        guard canReadReminders, UserDefaults.standard.object(forKey: "calendarShowReminders") as? Bool ?? true else { tasks = []; reminders = [:]; done = 0; return }
        store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: tomorrow.addingTimeInterval(-1), calendars: nil)) { [weak self] found in
            let list = (found ?? []).map { r -> (EKReminder, Task) in
                let hasTime = r.dueDateComponents?.hour != nil
                let due = r.dueDateComponents.flatMap { cal.date(from: $0) }
                return (r, Task(id: r.calendarItemIdentifier, title: r.title ?? String(localized: "Reminder"), due: due, hasTime: hasTime, late: due.map { hasTime ? $0 < now : $0 < today } ?? false))
            }
            DispatchQueue.main.async {
                guard let self else { return }
                for (r, t) in list { self.reminders[t.id] = r }
                // What was just ticked stays a moment, where it was
                let leaving = self.tasks.filter { self.ticked.contains($0.id) && !list.map(\.1.id).contains($0.id) }
                self.tasks = (list.map(\.1) + leaving).sorted { Self.order($0) < Self.order($1) }
            }
        }
        store.fetchReminders(matching: store.predicateForCompletedReminders(withCompletionDateStarting: today, ending: tomorrow, calendars: nil)) { [weak self] found in
            let ids = Set((found ?? []).map(\.calendarItemIdentifier))
            DispatchQueue.main.async { if let self { self.done = ids.subtracting(self.ticked).count } }
        }
    }

    /// Today's by time, then today's without one, then what is late
    private static func order(_ t: Task) -> (Int, Date, String) { (t.late ? 2 : t.hasTime ? 0 : 1, t.due ?? .distantFuture, t.title) }

    func toggle(_ task: Task) {
        guard let r = reminders[task.id] else { return }
        let done = !ticked.contains(task.id)
        r.isCompleted = done
        do { try store.save(r, commit: true) } catch { r.isCompleted = !done; return }
        leaving[task.id]?.cancel()
        if done {
            ticked.insert(task.id)
            leaving[task.id] = Swift.Task { @MainActor [weak self] in
                try? await Swift.Task.sleep(nanoseconds: 4_000_000_000)
                guard !Swift.Task.isCancelled, let self else { return }
                self.ticked.remove(task.id); self.tasks.removeAll { $0.id == task.id }; self.done += 1
                self.leaving[task.id] = nil
            }
        } else { ticked.remove(task.id); leaving[task.id] = nil }
    }

    /// Not today: the same reminder, a day later
    func postpone(_ task: Task) {
        guard let r = reminders[task.id], let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) else { return }
        let store = store, start = r.startDateComponents, alarms = r.alarms ?? []
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: tomorrow)
        let before = r.dueDateComponents
        if task.hasTime { parts.hour = before?.hour; parts.minute = before?.minute }
        r.dueDateComponents = parts
        if start != nil { r.startDateComponents = parts }
        for alarm in r.alarms ?? [] where alarm.absoluteDate != nil {
            r.removeAlarm(alarm)
            if task.hasTime, let date = Calendar.current.date(from: parts) { r.addAlarm(EKAlarm(absoluteDate: date)) }
        }
        func putBack() {
            r.dueDateComponents = before; r.startDateComponents = start
            r.alarms?.forEach(r.removeAlarm); alarms.forEach(r.addAlarm)
        }
        do {
            try store.save(r, commit: true)
            tasks.removeAll { $0.id == task.id }
            NotchyAssistant.shared.didByHand(String(localized: "\(task.title) moved to tomorrow")) { putBack(); try? store.save(r, commit: true) }
        } catch { putBack() }
    }

    #if DEBUG
    /// A made-up day, for pictures
    private(set) var staged = false
    func demo(timers: [NotchyTimer], meetings: [Meeting], tasks: [Task], done: Int, ticked: Set<String> = []) {
        staged = true
        self.timers = timers; self.meetings = meetings; self.tasks = tasks; self.done = done; self.ticked = ticked
    }
    #endif

    private static func link(of event: EKEvent) -> URL? {
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        let hosts = ["meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "meet.jit.si", "facetime.apple.com"]
        guard let finder = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return finder.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
            .first { url in url.scheme == "https" && hosts.contains { url.host == $0 || url.host?.hasSuffix("." + $0) == true } }
    }
}
