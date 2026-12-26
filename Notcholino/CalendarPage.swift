// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// The day fills up as it goes by. Above it, what comes next and the week. The name of the month opens the whole month.
/// Scrolling, in any direction, goes from day to day; on the week, from week to week. The pointer on an event or a day shows more of it.
struct CalendarNotchView: View {
    @EnvironmentObject var calMgr: CalendarManager
    @ObservedObject private var permissions = PermissionsManager.shared
    /// Another day, looked at for a moment (nil is today)
    @State private var picked: Date?
    @State private var showsMonth = false
    @State private var busy: Set<Date> = []
    @State private var onWeek = false
    @State private var scrolled: CGFloat = 0
    @State private var lastWheel = Date.distantPast
    @State private var peek: Peek?

    private var cal: Calendar { .current }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let now = context.date
            let day = picked ?? now
            let today = cal.isDate(day, inSameDayAs: now)
            let events = today ? calMgr.todayEvents : calMgr.events(on: day)
            let span = showsMonth ? MonthGrid.span(of: day, calendar: cal) : (first: cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day, days: 7)
            Group {
                if showsMonth {
                    HStack(alignment: .top, spacing: 24) {
                        agenda(events, now: now, day: day, today: today).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        VStack(spacing: 4) {
                            mover(day: day, today: today)
                            month(now: now, day: day, span: span)
                        }
                        .frame(width: 336)
                    }
                } else {
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 16) {
                            header(events: events, now: now, day: day, today: today)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            VStack(spacing: 4) {
                                mover(day: day, today: today)
                                week(now: now, day: day, start: span.first)
                            }
                            .frame(width: 308)
                            .onHover { onWeek = $0 }
                        }
                        .frame(height: 104)
                        ribbon(events.filter { !$0.isAllDay }, now: now, day: day, today: today)
                    }
                }
            }
            .task(id: [span.first, calMgr.hasAccess ? .distantFuture : .distantPast, cal.startOfDay(for: now)]) { busy = calMgr.busyDays(from: span.first, days: span.days) }
            .onReceive(calMgr.$todayEvents.dropFirst()) { _ in busy = calMgr.busyDays(from: span.first, days: span.days) }
        }
        .frame(height: NotchStyle.pageHeight)
        .overlay { closerLook }
        .background { SidewaysArea { dx, first, wheel in moved(dx, first: first, wheel: wheel) } }
        .pageMargins()
        .onReceive(NotificationCenter.default.publisher(for: .notchScrolledVertically)) { note in
            guard let dy = note.userInfo?["dy"] as? CGFloat else { return }
            moved(dy, first: note.userInfo?["began"] as? Bool ?? false, wheel: note.userInfo?["wheel"] as? Bool ?? false)
        }
        .onChange(of: picked) { _, _ in if peek?.top == false { peek = nil } }
        .onChange(of: showsMonth) { _, _ in peek = nil }
    }

    /// Two fingers, or a wheel, up and down or sideways
    private func moved(_ by: CGFloat, first: Bool, wheel: Bool) {
        if first { scrolled = 0 }
        guard by != 0 else { return }
        if wheel {
            guard Date().timeIntervalSince(lastWheel) > 0.12 else { return }
            lastWheel = Date()
            return scroll(by < 0 ? 1 : -1)
        }
        scrolled += by
        let step: CGFloat = showsMonth || onWeek ? 60 : 36
        while abs(scrolled) >= step {
            scroll(scrolled < 0 ? 1 : -1)
            scrolled -= scrolled < 0 ? -step : step
        }
    }

    // MARK: Moving

    private func go(_ unit: Calendar.Component, _ by: Int) {
        guard let date = cal.date(byAdding: unit, value: by, to: picked ?? Date()) else { return }
        pick(date)
    }
    private func pick(_ date: Date) { picked = cal.isDateInToday(date) ? nil : date }
    private func scroll(_ by: Int) { go(showsMonth ? .month : (onWeek ? .weekOfYear : .day), by) }

    /// The month, with the arrows that go through weeks (or months, when it is open) and the way back to today
    private func mover(day: Date, today: Bool) -> some View {
        HStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.18)) { showsMonth.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(day.formatted(.dateTime.month(.wide).year())).font(Level.font(14, .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(showsMonth ? 180 : 0))
                }
                .foregroundStyle(Level.ink).padding(.leading, 12).padding(.trailing, 8).frame(height: 30).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .help(showsMonth ? "Back to the week" : "Show the month")
            Spacer(minLength: 0)
            if !today {
                Button("Today") { picked = nil }.buttonStyle(LevelButtonStyle(.plain, height: 26)).fixedSize().padding(.trailing, 4)
            }
            arrow("chevron.left", showsMonth ? "Previous month" : "Previous week") { go(showsMonth ? .month : .weekOfYear, -1) }
            arrow("chevron.right", showsMonth ? "Next month" : "Next week") { go(showsMonth ? .month : .weekOfYear, 1) }
        }
        .frame(height: 30)
    }

    private func arrow(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(Level.ink).frame(width: 34, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).help(name).accessibilityLabel(name)
    }

    // MARK: The month

    private func month(now: Date, day: Date, span: (first: Date, days: Int)) -> some View {
        let rows = span.days / 7
        let height: CGFloat = (NotchStyle.pageHeight - 34 - 18) / CGFloat(rows)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text((cal.date(byAdding: .day, value: i, to: span.first) ?? now).formatted(.dateTime.weekday(.abbreviated)))
                        .font(Level.font(12, .regular)).foregroundStyle(Level.secondary).frame(width: 48, height: 18)
                }
            }
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        let date = cal.date(byAdding: .day, value: row * 7 + i, to: span.first) ?? now
                        let shown = cal.isDate(date, inSameDayAs: day), isToday = cal.isDate(date, inSameDayAs: now)
                        Button { pick(date) } label: {
                            VStack(spacing: 1) {
                                Text(date.formatted(.dateTime.day())).font(Level.font(14, .semibold))
                                dot(date, on: shown)
                            }
                            .foregroundStyle(shown ? Level.onInk : (isToday ? Level.accent : Level.ink))
                            .frame(width: 44, height: height - 1)
                            .background(shown ? Level.ink : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .opacity(shown || cal.isDate(date, equalTo: day, toGranularity: .month) ? 1 : 0.45)
                            .frame(width: 48, height: height)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .accessibilityAddTraits(shown ? .isSelected : [])
                    }
                }
            }
        }
    }

    /// Something is on that day
    private func dot(_ date: Date, on: Bool) -> some View {
        Circle().fill(on ? Level.onInk : Level.accent).frame(width: 5, height: 5).opacity(busy.contains(cal.startOfDay(for: date)) ? 1 : 0)
    }

    /// Everything on the chosen day, beside the month
    private func agenda(_ events: [EKEvent], now: Date, day: Date, today: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title(today ? "Today" : day.formatted(.dateTime.weekday(.wide).day())).frame(height: 34)
            if !calMgr.hasAccess {
                AuthorizeButton(title: permissions.calendar == .denied ? "Open Settings" : "Allow the calendar") { permissions.requestCalendar() }
            } else if events.isEmpty {
                Text("Nothing planned").font(Level.font(16)).foregroundStyle(Level.secondary)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                            Button { calMgr.openCalendar(at: event.startDate) } label: {
                                HStack(spacing: 12) {
                                    Text(event.isAllDay ? "All day" : calMgr.formatTime(event.startDate))
                                        .foregroundStyle(Level.secondary).frame(width: 64, alignment: .leading)
                                    Text(event.title ?? "Event").foregroundStyle(event.endDate < now ? Level.secondary : Level.ink)
                                    Spacer(minLength: 0)
                                }
                                .font(Level.font(14)).lineLimit(1).frame(height: 32).contentShape(Rectangle())
                            }
                            .buttonStyle(PressStyle())
                            .help("Open in Calendar")
                        }
                    }
                }
            }
        }
    }

    // MARK: What comes next

    @ViewBuilder private func header(events: [EKEvent], now: Date, day: Date, today: Bool) -> some View {
        if !calMgr.hasAccess {
            VStack(alignment: .leading, spacing: 8) {
                title("Your day goes here")
                AuthorizeButton(title: permissions.calendar == .denied ? "Open Settings" : "Allow the calendar") { permissions.requestCalendar() }
            }
        } else {
            let timed = events.filter { !$0.isAllDay }
            let next = today ? timed.first { $0.endDate > now } : timed.first
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    if let next {
                        title(next.title ?? "Event")
                        Text(Self.about(next, now: now, today: today, clock: calMgr.formatTime))
                            .font(Level.font(16)).foregroundStyle(Level.accent).lineLimit(1)
                    } else {
                        title(today ? (timed.isEmpty ? "Nothing planned today" : "Done for today") : "Nothing planned")
                        Text(today ? (timed.isEmpty ? "The day is yours" : "The rest of the day is free") : day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(Level.font(16)).foregroundStyle(Level.secondary).lineLimit(1)
                    }
                    third(events: events, today: today)
                }
                if let next, let meeting = MeetingLink.find(in: next) {
                    Button("Join") { NSWorkspace.shared.open(meeting.url) }
                        .buttonStyle(LevelButtonStyle(.accent))
                        .fixedSize()
                        .help("Join the \(meeting.service) meeting")
                }
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(Level.font(26, .semibold)).kerning(-0.3).foregroundStyle(Level.ink).lineLimit(1).minimumScaleFactor(0.7)
    }

    /// Reminders and all-day events, when there are any
    @ViewBuilder private func third(events: [EKEvent], today: Bool) -> some View {
        let reminders = today && calMgr.showsReminders && calMgr.hasRemindersAccess ? calMgr.todayReminders : []
        if let first = reminders.first {
            HStack(spacing: 6) {
                Button { withAnimation { calMgr.complete(first) } } label: {
                    Image(systemName: "circle").font(.system(size: 14, weight: .medium)).frame(width: 22, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Mark as done")
                .accessibilityLabel("Mark \(first.title ?? "reminder") as done")
                Text((first.title ?? "Reminder") + (reminders.count > 1 ? " and \(reminders.count - 1) more" : (calMgr.isOverdue(first) ? ", overdue" : "")))
                    .lineLimit(1)
                    .onHover { inside in
                        hover(inside, Peek(id: "reminders", title: reminders.count == 1 ? "To do" : "\(reminders.count) things to do",
                                           lines: reminders.prefix(3).map { .init(icon: "circle", text: $0.title ?? "Reminder") }
                                               + (reminders.count > 3 ? [.init(icon: "", text: "and \(reminders.count - 3) more")] : []), at: 0, top: true))
                    }
            }
            .font(Level.font(14)).foregroundStyle(Level.secondary).padding(.leading, -4)
        } else if today, calMgr.showsReminders, !calMgr.hasRemindersAccess {
            Button(permissions.reminders == .denied ? "Reminders are off, open Settings" : "Show my reminders too") { permissions.requestReminders() }
                .buttonStyle(.plain).font(Level.font(13)).foregroundStyle(Level.secondary).frame(height: 24)
        } else if let all = events.first(where: \.isAllDay) {
            Text("\(all.title ?? "Event"), all day").font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(1).frame(height: 24)
        }
    }

    /// "In 18 minutes, with Anna and Leo"
    static func about(_ event: EKEvent, now: Date, today: Bool, clock: (Date) -> String) -> String {
        var text: String
        if !today {
            text = "At \(clock(event.startDate))"
        } else if event.startDate <= now {
            text = "Now, until \(clock(event.endDate))"
        } else {
            let minutes = Int((event.startDate.timeIntervalSince(now) / 60).rounded(.up))
            text = minutes < 60 ? "In \(minutes) minute\(minutes == 1 ? "" : "s")" : "At \(clock(event.startDate))"
        }
        let people = (event.attendees ?? []).filter { !$0.isCurrentUser && $0.participantType == .person }.compactMap { $0.name?.split(separator: " ").first.map(String.init) }
        switch people.count {
        case 0:
            if let place = event.location, !place.isEmpty, !place.contains("://") { text += ", \(place)" }
        case 1: text += ", with \(people[0])"
        case 2: text += ", with \(people[0]) and \(people[1])"
        default: text += ", with \(people[0]) and \(people.count - 1) others"
        }
        return text
    }

    // MARK: The week

    private func week(now: Date, day: Date, start: Date) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let date = cal.date(byAdding: .day, value: i, to: start) ?? now
                let shown = cal.isDate(date, inSameDayAs: day), isToday = cal.isDate(date, inSameDayAs: now)
                Button { pick(date) } label: {
                    VStack(spacing: 0) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(Level.font(13)).foregroundStyle(shown ? Level.onInk : (isToday ? Level.ink : Level.secondary))
                        Text(date.formatted(.dateTime.day())).font(Level.font(18, .semibold))
                        dot(date, on: shown).padding(.top, 1)
                    }
                    .foregroundStyle(shown ? Level.onInk : Level.ink)
                    .frame(width: 44, height: 58)
                    .background(shown ? Level.ink : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                // The day on show is already all there, under the week
                .onHover { inside in if !inside || (!shown && busy.contains(cal.startOfDay(for: date))) { hover(inside, dayPeek(date, at: NotchStyle.pageWidth - 308 + Double(i) * 44 + 22)) } }
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityAddTraits(shown ? .isSelected : [])
            }
        }
        .fixedSize()
    }

    // MARK: The day

    private func ribbon(_ events: [EKEvent], now: Date, day: Date, today: Bool) -> some View {
        let midnight = cal.startOfDay(for: day)
        func hour(_ date: Date) -> Double { date.timeIntervalSince(midnight) / 3600 }
        let ribbon = DayRibbon(events: events.map { (hour($0.startDate), hour($0.endDate)) })
        let level = today ? ribbon.level(at: hour(now)) : (day < now ? 1 : 0)
        let names = events.map { Double(((($0.title ?? "Event") as NSString).size(withAttributes: [.font: Level.nsFont(14, .semibold)]).width).rounded(.up)) + 2 }
        return GeometryReader { geo in
            let width = geo.size.width
            let spots = ribbon.spots(names: names, width: width)
            // The part of the day that went by is only a shade: the events are what stands out
            Glass(level: level, edge: .leading, moving: today, color: Level.calm, onColor: Level.ink) {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(ribbon.hours, id: \.self) { h in
                        Text("\(h)").font(Level.font(13)).opacity(0.75).offset(x: ribbon.level(at: Double(h)) * width + 10, y: 8)
                    }
                }
            }
            .overlay {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(ribbon.items, id: \.index) { item in
                        block(item, spot: spots[item.index], event: events[item.index], over: today && events[item.index].endDate <= now,
                              running: today && events[item.index].startDate <= now && events[item.index].endDate > now, width: width)
                    }
                }
            }
        }
        .frame(height: Self.ribbonHeight)
    }

    private static let ribbonHeight: CGFloat = 104, blockTop: CGFloat = 32, blockHeight: CGFloat = 60

    private func block(_ item: DayRibbon.Item, spot: DayRibbon.Spot, event: EKEvent, over: Bool, running: Bool, width: Double) -> some View {
        let height = item.lanes > 1 ? (Self.blockHeight - 4) / 2 : Self.blockHeight
        let length = max((item.end - item.start) * width - DayRibbon.gap, 9)
        let x = item.start * width, y = Self.blockTop + CGFloat(item.lane) * (height + 4)
        let name = event.title ?? "Event", times = "\(calMgr.formatTime(event.startDate)) to \(calMgr.formatTime(event.endDate))"
        func words(_ room: Double, _ side: HorizontalAlignment) -> some View {
            VStack(alignment: side, spacing: 1) {
                Text(name).font(Level.font(14, .semibold))
                if item.lanes == 1 { Text(calMgr.formatTime(event.startDate)).font(Level.font(13)).opacity(0.8) }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: room, height: height, alignment: side == .leading ? .leading : .trailing)
        }
        return Button { calMgr.openCalendar(at: event.startDate) } label: {
            HStack(spacing: DayRibbon.space) {
                if case .before(let room) = spot { words(room, .trailing).foregroundStyle(Level.ink) }
                RoundedRectangle(cornerRadius: item.lanes > 1 ? 8 : 12, style: .continuous)
                    .fill(running ? Level.accent : Level.ink)
                    .frame(width: length, height: height)
                    .overlay(alignment: .leading) {
                        if case .inside(let room) = spot { words(room, .leading).foregroundStyle(running ? Level.onAccent : Level.onInk).padding(.leading, min(10, (length - room) / 2)) }
                    }
                if case .after(let room) = spot { words(room, .leading).foregroundStyle(Level.ink) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .opacity(over ? 0.7 : 1)
        .onHover { inside in
            hover(inside, Peek(id: "event \(item.index) \(event.startDate.timeIntervalSince1970)", title: name, lines: details(event), at: x + length / 2, top: false))
        }
        .offset(x: { if case .before(let room) = spot { x - room - DayRibbon.space } else { x } }(), y: y)
        .accessibilityLabel("\(name), \(times)")
        .accessibilityHint("Opens Calendar")
    }

    // MARK: A closer look, under the pointer

    /// What a name cut short, a dot or a block does not say
    struct Peek: Equatable {
        struct Line: Equatable { let icon: String; let text: String }
        let id: String, title: String, lines: [Line]
        /// The middle of what it is about, and whether it hangs from the top of the ribbon or stands on its events
        let at: Double, top: Bool
        static let width = 280.0
    }

    private func hover(_ inside: Bool, _ next: @autoclosure () -> Peek) {
        let next = next()
        if inside { peek = next } else if peek?.id == next.id { peek = nil }
    }

    private func details(_ event: EKEvent) -> [Peek.Line] {
        var lines = [Peek.Line(icon: "clock", text: event.isAllDay ? "All day" : "\(calMgr.formatTime(event.startDate)) to \(calMgr.formatTime(event.endDate))")]
        if let place = event.location, !place.isEmpty, !place.contains("://") { lines.append(.init(icon: "mappin", text: place.replacingOccurrences(of: "\n", with: ", "))) }
        if let meeting = MeetingLink.find(in: event) { lines.append(.init(icon: "video", text: meeting.service)) }
        let people = (event.attendees ?? []).filter { !$0.isCurrentUser && $0.participantType == .person }.compactMap(\.name)
        if !people.isEmpty { lines.append(.init(icon: "person.2", text: people.prefix(3).joined(separator: ", ") + (people.count > 3 ? " and \(people.count - 3) more" : ""))) }
        if let calendar = event.calendar?.title, lines.count < 4 { lines.append(.init(icon: "calendar", text: calendar)) }
        return lines
    }

    private func dayPeek(_ date: Date, at x: Double) -> Peek {
        let events = calMgr.events(on: date)
        var lines = events.prefix(3).map { Peek.Line(icon: "", text: ($0.isAllDay ? "All day" : calMgr.formatTime($0.startDate)) + "  " + ($0.title ?? "Event")) }
        if events.count > 3 { lines.append(.init(icon: "", text: "and \(events.count - 3) more")) }
        return Peek(id: "day \(date.timeIntervalSince1970)", title: date.formatted(.dateTime.weekday(.wide).day().month(.wide)), lines: lines, at: x, top: true)
    }

    private func card(_ peek: Peek) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(peek.title).font(Level.font(15, .semibold)).lineLimit(2)
            ForEach(Array(peek.lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 8) {
                    if !line.icon.isEmpty { Image(systemName: line.icon).font(.system(size: 11, weight: .semibold)).frame(width: 14) }
                    Text(line.text).font(Level.font(13)).lineLimit(1)
                }
                .opacity(0.8)
            }
        }
        .foregroundStyle(Level.onInk)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(width: Peek.width, alignment: .leading)
        .background(Level.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 14, y: 4)
    }

    /// Over the page and never in the way: it takes no clicks
    @ViewBuilder private var closerLook: some View {
        GeometryReader { geo in
            if let peek {
                let x = min(max(peek.at - Peek.width / 2, 0), geo.size.width - Peek.width)
                card(peek)
                    .frame(width: geo.size.width, height: peek.top ? geo.size.height - Self.weekBottom : Self.weekBottom + Self.blockTop - 6,
                           alignment: peek.top ? .topLeading : .bottomLeading)
                    .offset(x: x, y: peek.top ? Self.weekBottom + 2 : 0)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: peek)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    private static let weekBottom: CGFloat = 104
}

/// The weeks that hold a month
enum MonthGrid {
    static func span(of day: Date, calendar cal: Calendar) -> (first: Date, days: Int) {
        guard let month = cal.dateInterval(of: .month, for: day), let first = cal.dateInterval(of: .weekOfYear, for: month.start)?.start,
              let lead = cal.dateComponents([.day], from: first, to: month.end).day else { return (day, 35) }
        return (first, (lead + 6) / 7 * 7)
    }
}
