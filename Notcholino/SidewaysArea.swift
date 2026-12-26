// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Behind a page that moves sideways by itself, like the calendar: two fingers sideways over it come here instead of turning the page.
/// Rows in a horizontal scroll view need nothing: the panel finds them.
struct SidewaysArea: NSViewRepresentable {
    /// How far, whether the gesture starts now, and whether it is a wheel, which has no gesture
    let moved: (_ dx: CGFloat, _ first: Bool, _ wheel: Bool) -> Void

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) { view.moved = moved }

    final class Area: NSView {
        var moved: ((CGFloat, Bool, Bool) -> Void)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    enum Owner { case row, area(Area) }

    /// What goes sideways under a point of the window: a row longer than what shows of it, or one of these areas
    static func owner(at point: NSPoint, in view: NSView) -> Owner? {
        guard !view.isHidden else { return nil }
        for child in view.subviews.reversed() { if let found = owner(at: point, in: child) { return found } }
        guard view.visibleRect.contains(view.convert(point, from: nil)) else { return nil }
        if let area = view as? Area { return .area(area) }
        if let scroll = view as? NSScrollView, let long = scroll.documentView, long.frame.width > scroll.contentView.bounds.width + 1 { return .row }
        return nil
    }
}
