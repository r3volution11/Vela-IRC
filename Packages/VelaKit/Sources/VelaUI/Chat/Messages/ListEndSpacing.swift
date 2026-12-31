// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import SwiftUI

/// The space between the last message and the composer.
///
/// Where others' typing can arrive (`NetworkSession.receivesTyping`, with
/// the typing line on), it's always the typing line's height: the line
/// floats over the bottom of the list (see `TypingIndicatorView`) and comes
/// and goes without the conversation moving. Elsewhere it's a little more
/// than the gap between messages. (Should a typing line show there all the
/// same, the space grows to its height while it does, and a list pinned to
/// the bottom eases up.)
nonisolated enum ListEndSpacing {
    /// Under the last row where no typing line can come.
    static let resting: CGFloat = 10
    /// Above the typing text, about the gap between two lines. The line's
    /// background fades in over it.
    static let typingLineTopPadding: CGFloat = 4
    /// Between the typing text and the composer.
    static let typingLineBottomPadding: CGFloat = 5
    /// The Jump to Present pill's distance above the list's bottom edge, or
    /// above the typing line.
    static let pillInset: CGFloat = 12

    /// Space after the last row. `typingLine` is the typing line's measured
    /// height while it shows or has its room kept, nil otherwise. `noticeRoom` is
    /// what a card in the conversation's corner takes over the newest lines
    /// while it shows (`\.noticeRoom`), 0 otherwise.
    static func height(typingLine: CGFloat?, noticeRoom: CGFloat = 0) -> CGFloat {
        let room = max(resting, noticeRoom.rounded(.up))
        guard let typingLine, typingLine > 0 else { return room }
        return max(room, typingLine.rounded(.up))
    }

    /// How much further the typing line takes than the resting space: how
    /// far the conversation moves up (when pinned) as the line appears, and
    /// how far the line rises from below the list's edge as it does.
    static func typingRise(typingLine: CGFloat) -> CGFloat {
        height(typingLine: typingLine) - resting
    }

    /// The Jump to Present pill's distance from the list's bottom edge:
    /// above the typing line, and above a card in the corner.
    static func pillBottomPadding(typingLine: CGFloat?, noticeRoom: CGFloat = 0) -> CGFloat {
        pillInset + max(0, typingLine ?? 0, noticeRoom)
    }

    /// How the typing line, and the room for it, come and go.
    static let typingAnimation: Animation = .smooth(duration: 0.24)

    /// How long pinning leaves the list to `typingAnimation` before checking
    /// it ended at the bottom.
    static let typingAnimationSettle: TimeInterval = 0.32
}
