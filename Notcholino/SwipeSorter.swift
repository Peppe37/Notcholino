// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Two fingers sideways turn the page, even over something that scrolls up and down (an answer of Notchy, a long list), which would
/// keep the gesture for itself. Over something that goes sideways (`sideways`) they move that instead. Up and down belongs to what is under the pointer. The first points decide, for the whole gesture.
struct SwipeSorter {
    enum Phase { case resting, began, changed, ended, momentum, wheel }
    enum Verdict: Equatable {
        /// Too early to tell: keep the event aside
        case hold
        case page(dx: Double, first: Bool)
        /// For what is under the pointer, after the events kept aside
        case content(first: Bool)
        case drop
    }
    private enum Course { case unknown, page, content }
    private var course = Course.unknown
    private var x = 0.0, y = 0.0

    mutating func sort(_ phase: Phase, dx: Double, dy: Double, sideways: Bool = false) -> Verdict {
        switch phase {
        case .wheel: return abs(dx) > abs(dy) && !sideways ? .page(dx: dx, first: false) : .content(first: false)
        case .momentum: return course == .content ? .content(first: false) : .drop
        case .resting: return .drop
        case .began: course = .unknown; x = 0; y = 0
        case .changed, .ended: break
        }
        switch course {
        case .page: return .page(dx: dx, first: false)
        case .content: return .content(first: false)
        case .unknown:
            x += dx; y += dy
            guard abs(x) + abs(y) >= 2 else { return phase == .ended ? .drop : .hold }
            course = abs(x) > abs(y) && !sideways ? .page : .content
            return course == .page ? .page(dx: x, first: true) : .content(first: true)
        }
    }
}
