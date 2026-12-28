// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// A new message style reaching the rows near the reader's place first.
///
/// SwiftUI's lazy stack keeps alive the rows it has built, far off screen
/// too: those scrolled past, and the first screen of a conversation's
/// history, laid out as it opens at the newest line. A new style (another
/// layout, a density) ran every one of them again and laid it out anew, so
/// a layout switch stalled the window for each (#54): 39 rows to show 12
/// just after a conversation opened, 181 after ten pages up. (A new text
/// size runs them all again anyway, for their text: `textGeneration`.)
///
/// The rows near those in view take the new style at once. Those further
/// off keep the one they were laid out in, out of sight, and take the new
/// one before the reader gets to them: a few screens ahead as the list
/// scrolls (`thaw(shown:items:)`), and around a row it's about to jump to
/// (`thaw(around:in:shown:)`). Rows built afresh get the new style.
struct StyleHold {
    /// The style the rows far off keep: one for them all, which they
    /// compare by identity (`DisplayItemRow`).
    final class Held {
        let style: ChatStyle
        init(_ style: ChatStyle) { self.style = style }
    }

    private(set) var held: Held?
    /// The rows that keep `held`: every row far from those in view, built
    /// or not, as the list can't tell which SwiftUI keeps.
    private(set) var far: Set<DisplayItemID> = []
    /// The style the list last laid out.
    private var listStyle: ChatStyle?

    /// Rows either side of those in view that take a new style at once:
    /// three screens' worth, and at least 60. Half of it is how near the
    /// reader comes before the rest take it.
    static func margin(shown: Int) -> Int { max(60, shown * 3) }

    /// The style the row keeps, while it's far from the rows in view.
    func style(for id: DisplayItemID) -> Held? {
        guard let held, far.contains(id) else { return nil }
        return held
    }

    /// The list lays out `style`. A new one is held back from the rows far
    /// from those in view (`shown`): nil when the list doesn't know them,
    /// or lays out every row, and then every row takes it.
    mutating func list(_ style: ChatStyle, items: DisplayItems, shown: @autoclosure () -> Range<Int>?) {
        guard let previous = listStyle else {
            listStyle = style
            return
        }
        guard previous != style else { return }
        listStyle = style
        // Rows held already keep the style they have.
        let kept = held?.style ?? previous
        guard kept != style, let shown = shown(), !shown.isEmpty else {
            release()
            return
        }
        let near = Self.range(around: shown, margin: Self.margin(shown: shown.count), in: items)
        var far = Set<DisplayItemID>()
        far.reserveCapacity(max(0, items.count - near.count))
        for index in items.indices where !near.contains(index) {
            far.insert(items[index].id)
        }
        guard !far.isEmpty else {
            release()
            return
        }
        if held?.style != kept { held = Held(kept) }
        self.far = far
    }

    /// The rows in view are now `shown`. Once rows that kept the old style
    /// come within half the margin, they and the rest of the margin take
    /// the new one: once every screen or two of scrolling, not every row.
    /// Whether any did, so the list runs again to pass it on.
    mutating func thaw(shown: Range<Int>, items: DisplayItems) -> Bool {
        guard held != nil, !shown.isEmpty else { return false }
        let margin = Self.margin(shown: shown.count)
        let inner = Self.range(around: shown, margin: margin / 2, in: items)
        guard inner.contains(where: { far.contains(items[$0].id) }) else { return false }
        take(Self.range(around: shown, margin: margin, in: items), in: items)
        return true
    }

    /// Before a jump to the row at `index`: the rows around it take the new
    /// style, so it lands among rows laid out in it. Whether any did.
    mutating func thaw(around index: Int, in items: DisplayItems, shown: Int) -> Bool {
        guard held != nil, items.indices.contains(index) else { return false }
        let around = Self.range(around: index ..< index + 1, margin: Self.margin(shown: shown), in: items)
        guard around.contains(where: { far.contains(items[$0].id) }) else { return false }
        take(around, in: items)
        return true
    }

    /// Every row takes the list's style. Whether any had kept another.
    @discardableResult
    mutating func release() -> Bool {
        defer {
            held = nil
            far = []
        }
        return held != nil
    }

    private mutating func take(_ range: Range<Int>, in items: DisplayItems) {
        for index in range {
            far.remove(items[index].id)
        }
        if far.isEmpty { release() }
    }

    private static func range(around shown: Range<Int>, margin: Int, in items: DisplayItems) -> Range<Int> {
        let lower = max(items.startIndex, shown.lowerBound - margin)
        let upper = min(items.endIndex, shown.upperBound + margin)
        return lower < upper ? lower ..< upper : lower ..< lower
    }
}
