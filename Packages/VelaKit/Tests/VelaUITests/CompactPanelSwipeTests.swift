// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Testing
@testable import VelaUI

/// The swipes that move the panels over the conversation on iPhone (and a
/// narrow iPad window), as far as the Mac can check them: which panel a
/// drag moves as it gets going, and that one started on something that
/// scrolls sideways, such as a row of tabs, moves none. What's under the
/// finger, and the swipes themselves, are checked by the iOS UI tests
/// (CompactPanelTests).
@MainActor
@Suite("Compact panel swipes")
struct CompactPanelSwipeTests {
    private func swipe(
        dx: CGFloat, dy: CGFloat = 0, current: CompactPanel? = nil,
        hasSidebarPanel: Bool = true, isChannel: Bool = true, isDraggingDivider: Bool = false,
        onScroller: Bool = false
    ) -> CompactPanels.Swipe? {
        CompactPanels.swipe(
            dx: dx, dy: dy, current: current,
            hasSidebarPanel: hasSidebarPanel, isChannel: isChannel, isDraggingDivider: isDraggingDivider,
            startsOnSidewaysScroller: { onScroller }
        )
    }

    @Test func leftAndRightMoveThePanels() {
        #expect(swipe(dx: -20) == .init(panel: .members, opening: true), "left brings in the members")
        #expect(swipe(dx: 20) == .init(panel: .sidebar, opening: true), "right brings in the sidebar")
        #expect(swipe(dx: 20, current: .members) == .init(panel: .members, opening: false), "right puts the members away")
        #expect(swipe(dx: -20, current: .sidebar) == .init(panel: .sidebar, opening: false), "left puts the sidebar away")
        // Toward a panel that's already out, or one there isn't: nothing.
        #expect(swipe(dx: -20, current: .members) == nil)
        #expect(swipe(dx: 20, current: .sidebar) == nil)
        #expect(swipe(dx: 20, hasSidebarPanel: false) == nil, "with tabs, no sidebar's panel")
        #expect(swipe(dx: -20, isChannel: false) == nil, "a conversation or a console has no members")
    }

    @Test func otherDragsLeaveThePanelsAlone() {
        #expect(swipe(dx: -10, dy: 20) == nil, "mostly vertical: the messages'")
        #expect(swipe(dx: -15, dy: 10) == nil, "not across enough")
        #expect(swipe(dx: -16, dy: 10) == .init(panel: .members, opening: true), "across enough")
        #expect(swipe(dx: -20, isDraggingDivider: true) == nil, "a divider between tiles: the tiles'")
    }

    /// The tab row, issue #76: a swipe along a row of tabs too long for the
    /// screen scrolled it and dragged the members in too.
    @Test func aDragOnSomethingThatScrollsSidewaysIsThats() {
        #expect(swipe(dx: -20, onScroller: true) == nil, "the tab row scrolls; the members stay")
        #expect(swipe(dx: 20, onScroller: true) == nil, "nor the sidebar")
        #expect(swipe(dx: 20, current: .members, onScroller: true) == nil)
        #expect(swipe(dx: -20, current: .sidebar, onScroller: true) == nil)
    }

    /// Finding what's under the finger is asked only of a drag that would
    /// move a panel, not of every scroll through the messages.
    @Test func whatsUnderTheFingerIsAskedOnlyWhenItMatters() {
        var asked = 0
        func swipe(dx: CGFloat, dy: CGFloat, current: CompactPanel? = nil, isChannel: Bool = true) -> CompactPanels.Swipe? {
            CompactPanels.swipe(
                dx: dx, dy: dy, current: current, hasSidebarPanel: true, isChannel: isChannel, isDraggingDivider: false,
                startsOnSidewaysScroller: { asked += 1; return false }
            )
        }
        _ = swipe(dx: 2, dy: -30)
        _ = swipe(dx: -20, dy: 0, current: .members)
        _ = swipe(dx: -20, dy: 0, isChannel: false)
        #expect(asked == 0)
        #expect(swipe(dx: -20, dy: 0) == .init(panel: .members, opening: true))
        #expect(asked == 1)
    }

    @Test func whatScrollsSideways() {
        // A row of tabs too long for an iPhone's width.
        #expect(CompactPanels.scrollsSideways(contentWidth: 900, insets: 0, width: 393, isScrollEnabled: true))
        // One that fits (its tabs shrink first; a row of tabs keeps its swipes
        // anyway, `SidewaysDragKeepers`), and the messages, as wide as they show.
        #expect(!CompactPanels.scrollsSideways(contentWidth: 393, insets: 0, width: 393, isScrollEnabled: true))
        #expect(!CompactPanels.scrollsSideways(contentWidth: 393.2, insets: 0, width: 393, isScrollEnabled: true), "rounding")
        #expect(!CompactPanels.scrollsSideways(contentWidth: 200, insets: 0, width: 393, isScrollEnabled: true))
        // Margins count with the content.
        #expect(CompactPanels.scrollsSideways(contentWidth: 380, insets: 32, width: 393, isScrollEnabled: true))
        // Turned off, it doesn't scroll at all.
        #expect(!CompactPanels.scrollsSideways(contentWidth: 900, insets: 0, width: 393, isScrollEnabled: false))
    }
}
