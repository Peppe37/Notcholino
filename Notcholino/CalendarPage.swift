// SPDX-License-Identifier: GPL-3.0-only
import EventKit
import SwiftUI

/// The day fills up as it goes by. Above it, what comes next and the week.
struct CalendarNotchView: View {
    @EnvironmentObject var calMgr: CalendarManager
    @ObservedObject private var permissions = PermissionsManager.shared
    /// Another day of the week, looked at for a moment (nil is today)
    @State private var picked: Date?

    private var cal: Calendar { .current }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let now = context.date
            let day = picked ?? now
            let today = cal.isDate(day, inSameDayAs: now)
            let events = today ? calMgr.todayEvents : calMgr.events(on: day)
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    header(events: events, now: now, day: day, today: today)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    week(now: now, day: day)
                }
                .frame(height: 104)
                ribbon(events.filter { !$0.isAllDay }, now: now, day: day, today: today)
            }
        }
        .frame(height: NotchStyle.pageHeight)
        .pageMargins()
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

    private func week(now: Date, day: Date) -> some View {
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let date = cal.date(byAdding: .day, value: i, to: start) ?? now
                let shown = cal.isDate(date, inSameDayAs: day), isToday = cal.isDate(date, inSameDayAs: now)
                Button { picked = isToday ? nil : date } label: {
                    VStack(spacing: 0) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(Level.font(12, .regular))
                        Text(date.formatted(.dateTime.day())).font(Level.font(18, .semibold))
                    }
                    .foregroundStyle(shown ? Level.onInk : (isToday ? Level.accent : Level.secondary))
                    .frame(width: 44, height: 56)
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
