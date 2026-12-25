// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// The day fills up as it goes by. Above it, what comes next and the week. The name of the month opens the whole month.
/// Scrolling up and down goes from day to day; on the week, from week to week.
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
        .pageMargins()
        .onReceive(NotificationCenter.default.publisher(for: .notchScrolledVertically)) { note in
            guard let dy = note.userInfo?["dy"] as? CGFloat, dy != 0 else { return }
            if note.userInfo?["wheel"] as? Bool == true {
                guard Date().timeIntervalSince(lastWheel) > 0.12 else { return }
                lastWheel = Date()
                return scroll(dy < 0 ? 1 : -1)
            }
            if note.userInfo?["began"] as? Bool == true { scrolled = 0 }
            scrolled += dy
            let step: CGFloat = showsMonth || onWeek ? 60 : 36
            while abs(scrolled) >= step {
                scroll(scrolled < 0 ? 1 : -1)
                scrolled -= scrolled < 0 ? -step : step
            }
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
        Circle().fill(on ? Level.onInk : Level.accent).frame(width: 4, height: 4).opacity(busy.contains(cal.startOfDay(for: date)) ? 1 : 0)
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
            }
            .font(Level.font(13)).foregroundStyle(Level.secondary).padding(.leading, -4)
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
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(Level.font(12, .regular))
                        Text(date.formatted(.dateTime.day())).font(Level.font(18, .semibold))
                        dot(date, on: shown).padding(.top, 1)
                    }
                    .foregroundStyle(shown ? Level.onInk : (isToday ? Level.accent : Level.secondary))
                    .frame(width: 44, height: 58)
                    .background(shown ? Level.ink : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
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
        return GeometryReader { geo in
            let width = geo.size.width
            let rooms = ribbon.rooms(width: width)
            ZStack {
                Glass(level: level, edge: .leading, moving: today) {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(ribbon.hours, id: \.self) { h in
                            Text("\(h)").font(Level.font(12, .regular)).offset(x: ribbon.level(at: Double(h)) * width + 6, y: 7)
                        }
                        ForEach(ribbon.items, id: \.index) { item in
                            block(item, room: rooms[item.index], title: events[item.index].title ?? "Event", width: width)
                        }
                    }
                }
                // What can be clicked goes over the glass, once
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(ribbon.items, id: \.index) { item in
                        target(item, event: events[item.index], room: rooms[item.index] ?? 0, width: width)
                    }
                }
            }
        }
        .frame(height: 104)
    }

    /// Where an event is clicked: its block and its name
    private func target(_ item: DayRibbon.Item, event: EKEvent, room: Double, width: Double) -> some View {
        let stacked = item.lanes > 1
        let length: Double = (item.end - item.start) * width
        let wide: Double = max(stacked ? length : max(room, length), 12)
        let x: Double = item.start * width + 6
        let y: Double = 32 + Double(item.lane) * 18
        let label: String = "\(event.title ?? "Event"), \(calMgr.formatTime(event.startDate)) to \(calMgr.formatTime(event.endDate))"
        return Button { calMgr.openCalendar(at: event.startDate) } label: { Color.clear.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .frame(width: wide, height: stacked ? 18 : 56)
            .offset(x: x, y: y)
            .help(label)
            .accessibilityLabel(label)
    }

    private func block(_ item: DayRibbon.Item, room: Double?, title: String, width: Double) -> some View {
        let height: CGFloat = item.lanes > 1 ? 12 : 26
        return VStack(alignment: .leading, spacing: 5) {
            RoundedRectangle(cornerRadius: item.lanes > 1 ? 4 : 8, style: .continuous)
                .frame(width: max((item.end - item.start) * width - 5, 6), height: height)
                .padding(.top, CGFloat(item.lane) * 14)
                .frame(height: 26, alignment: .top)
            if let room { Text(title).font(Level.font(13, .semibold)).lineLimit(1).frame(width: room, alignment: .leading) }
        }
        .offset(x: item.start * width + 6, y: 34)
    }
}

/// The weeks that hold a month
enum MonthGrid {
    static func span(of day: Date, calendar cal: Calendar) -> (first: Date, days: Int) {
        guard let month = cal.dateInterval(of: .month, for: day), let first = cal.dateInterval(of: .weekOfYear, for: month.start)?.start,
              let lead = cal.dateComponents([.day], from: first, to: month.end).day else { return (day, 35) }
        return (first, (lead + 6) / 7 * 7)
    }
}
