// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics

/// What a finger on the tiles turns out to be, as it goes, and so whether
/// its tile becomes the active one (`TileTouchMonitor`, on iPhone and
/// iPad). Apart from UIKit, so tests on the Mac can check it.
///
/// On a tile's header, its buttons or an empty tile, a touch makes the
/// tile active as it lands, as a click does on the Mac: before the button
/// under the finger acts, so what it opens is the tile's. On something
/// that scrolls (the messages, a message box), it waits. Lifted where it
/// landed, it was a tap, and the tile becomes active then; held still, it
/// becomes active a moment before the message's menu opens. Moved further
/// than ``slop``, it's a scroll, a flick or a drag (on the scroll
/// indicator too), and nothing changes: the tile you're typing in stays
/// the active one, with the keyboard, while you read another. So does a
/// touch that stops a list still gliding from a flick, and one with a
/// second finger (a pinch, a two-finger scroll).
///
/// VoiceOver's gestures (a three-finger scroll, a double tap) never come
/// to the app as touches, so they leave the active tile alone.
nonisolated struct TileTouch: Equatable, Sendable {
    /// How far a finger goes before its touch is a scroll or a drag, not a
    /// tap: about UIKit's own allowance for a tap.
    static let slop: CGFloat = 10
    /// How long a finger holds still before its touch is a touch and hold:
    /// a little less than a message's menu takes to open.
    static let pressDelay: Duration = .milliseconds(350)

    /// What a touch does as it lands.
    enum Landing: Equatable, Sendable {
        /// Its tile becomes active now.
        case activates
        /// It waits to be a tap, a touch and hold, or a scroll.
        case waits
        /// It's a scroll already (it stops a list that's gliding).
        case scrolls
    }

    /// For a touch landing on something that scrolls (`onScrollingView`),
    /// which is moving still (`isGliding`), or not.
    static func landing(onScrollingView: Bool, isGliding: Bool) -> Landing {
        guard onScrollingView else { return .activates }
        return isGliding ? .scrolls : .waits
    }

    /// Where the finger landed.
    let start: CGPoint
    /// It went further than ``slop``, or a second finger came.
    private(set) var isScroll = false

    init(start: CGPoint) {
        self.start = start
    }

    /// The finger is at `point` now.
    mutating func moved(to point: CGPoint) {
        if hypot(point.x - start.x, point.y - start.y) > Self.slop { isScroll = true }
    }

    /// Another finger came down: a pinch or a two-finger scroll.
    mutating func addedFinger() {
        isScroll = true
    }

    /// Lifted, or held for ``pressDelay``: whether its tile becomes active.
    var activates: Bool { !isScroll }
}
