// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The temperatures of the last hour, averages and highest together. One point every half minute: 120 in all, so it stays small.
struct HotterLog {
    struct Point: Equatable { var time: Double; var average: Double; var highest: Double; var readings = 1.0 }
    static let step = 30.0, span = 3600.0
    private(set) var points: [Point] = []

    init() {}
    /// What was saved, without what is too old by now
    init(saved: [[Double]], now: Date) {
        let now = now.timeIntervalSince1970
        points = saved.compactMap { $0.count == 3 && $0[0] <= now && now - $0[0] < Self.span ? Point(time: $0[0], average: $0[1], highest: $0[2]) : nil }
    }
    var saved: [[Double]] { points.map { [$0.time, $0.average, $0.highest] } }

    /// Readings of the same half minute make one point: the average of their averages, and the highest of their highest
    mutating func add(average: Double, highest: Double, at date: Date) {
        let time = date.timeIntervalSince1970
        if var last = points.last, time - last.time < Self.step, time >= last.time, points.count > 3 {
            last.average = (last.average * last.readings + average) / (last.readings + 1)
            last.highest = max(last.highest, highest)
            last.readings += 1
            points[points.count - 1] = last
        } else {
            points.append(Point(time: time, average: average, highest: highest))
        }
        points.removeAll { time - $0.time >= Self.span }
    }

    func line(highest: Bool) -> [Double] { points.map { highest ? $0.highest : $0.average } }
    var minutes: Double { guard let first = points.first, let last = points.last else { return 0 }; return (last.time - first.time) / 60 }
}
