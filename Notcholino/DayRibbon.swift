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

    /// The room for each name, up to the next thing that starts; too little and it is not written (nil)
    func rooms(width: Double, minimum: Double = 34) -> [Double?] {
        items.map { item in
            let next = items.first { $0.index > item.index && $0.start >= item.start }?.start ?? 1
            let room = (next - item.start) * width - 6
            return room >= minimum ? room : nil
        }
    }
}
