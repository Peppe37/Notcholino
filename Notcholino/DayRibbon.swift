// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Where the events of a day go on its ribbon. Usually 8 to 22; an earlier or later event stretches it.
struct DayRibbon {
    struct Item: Equatable {
        let index: Int
        /// From 0 to 1 along the ribbon
        let start: Double, end: Double
        /// Two things at once sit one above the other: 0, or 1 for the second
        var lane = 0, lanes = 1
    }

    let first: Double, last: Double
    let items: [Item]

    /// `events` in hours from midnight of the day (less than 0 or more than 24 when they cross it), in order of start
    init(events: [(start: Double, end: Double)]) {
        let cut = events.map { (start: min(max($0.start, 0), 24), end: min(max($0.end, 0), 24)) }
        let first = min(8, cut.map { $0.start.rounded(.down) }.min() ?? 8)
        let last = max(22, cut.map { $0.end.rounded(.up) }.max() ?? 22)
        self.first = first; self.last = last
        var made: [Item] = []
        for (i, e) in cut.enumerated() {
            var item = Item(index: i, start: (e.start - first) / (last - first), end: (max(e.end, e.start) - first) / (last - first))
            if let clash = made.lastIndex(where: { $0.end > item.start + 0.0001 }) {
                item.lane = made[clash].lane == 0 ? 1 : 0
                item.lanes = 2
                made[clash].lanes = 2
            }
            made.append(item)
        }
        items = made
    }

    func level(at hour: Double) -> Double { min(max((hour - first) / (last - first), 0), 1) }

    /// The hours written on it, every two (every three when it is stretched)
    var hours: [Int] {
        let step = last - first > 16 ? 3 : 2
        return (Int(first)..<Int(last)).filter { $0 % step == 0 }
    }

    /// Where the name of an event is written: in its block, or beside it where there is room
    enum Spot: Equatable { case inside(Double), after(Double), before(Double), hidden }

    /// `names` are how wide the names are. An event at the end of the day has its name before it, not cut by the edge.
    func spots(names: [Double], width: Double, minimum: Double = 40) -> [Spot] {
        func near(_ a: Item, _ b: Item) -> Bool { a.index != b.index && (a.lane == b.lane || a.lanes == 1 || b.lanes == 1) }
        // What is already taken beside each event, so two names never meet in the same gap
        var taken: [(lane: Int, lanes: Int, from: Double, to: Double)] = []
        return items.map { item in
            let name = names[item.index], length = (item.end - item.start) * width - Self.gap
            if length >= min(name + 20, 110) { return .inside(length - 20) }
            let from = item.start * width, to = max(item.end * width, from + 12)
            let others = items.filter { near(item, $0) }
            func free(_ t: (lane: Int, lanes: Int, from: Double, to: Double)) -> Bool { t.lane != item.lane && t.lanes > 1 && item.lanes > 1 }
            let next = min(others.filter { $0.start >= item.start && $0.index > item.index }.map { $0.start * width }.min() ?? width, width) - 8
            let last = max(others.filter { $0.index < item.index }.map { $0.end * width }.max() ?? 0,
                           taken.filter { !free($0) }.map(\.to).max() ?? 0) + 8
            let after = next - to - Self.space, before = from - last - Self.space
            let goesAfter = after >= name || (before < name && after >= before)
            let room = min(goesAfter ? after : before, name)
            // Nowhere beside it: in the block all the same, as small as it takes
            guard room >= min(minimum, name) else { return length >= 36 ? .inside(length - 12) : .hidden }
            if goesAfter { taken.append((item.lane, item.lanes, to, to + room + Self.space)) }
            return goesAfter ? .after(room) : .before(room)
        }
    }

    /// Between two events that touch
    static let gap = 3.0
    /// Between an event and its name
    static let space = 6.0
}
