// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The panel sliding over the conversation in a compact layout.
enum CompactPanel: Equatable {
    /// Networks and channels, from the leading edge.
    case sidebar
    /// The channel's members, from the trailing edge.
    case members
}

/// What the shared views do differently in a compact layout: on iPhone, or
/// in an iPad window too narrow for the Mac's panes (`MobileRootView`).
/// There the sidebar and the member list slide over the conversation
/// instead of sitting beside it. Nil on the Mac and in iPad's regular
/// layout.
struct CompactShell {
    /// The header starts with a button that shows the sidebar.
    var showsSidebarButton: Bool
    /// The header has a members button (`navigation.panelButtons`).
    var showsMembersButton: Bool
    /// There's a panel of networks and channels to show (the sidebar, or
    /// the rail's channels), button or not: with the tabs there isn't.
    var hasSidebarPanel = false
    var toggleSidebar: @MainActor () -> Void
    /// Shows or hides the members panel. The member list's setting
    /// (`memberList.visible`) is the Mac's and the iPad's: it syncs, and a
    /// panel that covers the conversation shouldn't open by itself.
    var toggleMembers: @MainActor () -> Void
}

extension EnvironmentValues {
    @Entry var compactShell: CompactShell? = nil
}

/// Which panel shows over the conversation in a compact layout, for the
/// keyboard and the menus as much as for touch. Apart from the views, so
/// tests on the Mac can check it.
enum CompactPanels {
    /// `panel` shown, or put away if it's the one showing.
    static func toggled(_ current: CompactPanel?, _ panel: CompactPanel) -> CompactPanel? {
        current == panel ? nil : panel
    }

    /// The part of the window the keyboard goes to in `panel`.
    static func area(of panel: CompactPanel) -> FocusArea {
        switch panel {
        case .sidebar: .navigation
        case .members: .members
        }
    }

    /// The panel to show for a request to move the keyboard to `area`
    /// (⌥⌘1–⌥⌘4, F6): the sidebar's panel for the sidebar, when there is
    /// one (with the tabs, they're in the conversation, so none); the
    /// members' for the member list, in a channel; none for the messages
    /// and the message box, which the panels cover.
    static func panel(focusing area: FocusArea, current: CompactPanel?, hasSidebarPanel: Bool, isChannel: Bool) -> CompactPanel? {
        switch area {
        case .navigation: hasSidebarPanel ? .sidebar : nil
        case .members: isChannel ? .members : current
        case .messages, .messageBox: nil
        }
    }

    /// A panel a finger is moving: which, and whether it's coming in or
    /// going away.
    struct Swipe: Equatable {
        let panel: CompactPanel
        let opening: Bool
    }

    /// What a drag across the conversation moves as it gets going, `dx` and
    /// `dy` from where it started: right brings in the sidebar's panel (or
    /// puts the members away), left the members' (or puts the sidebar
    /// away). Nothing for a mostly vertical drag, which is the messages';
    /// for one on a divider between tiles, which is the tiles'; or for one
    /// that started on something that keeps its drags (`keepsDrag`): a row
    /// of tabs, text, a web video's player. That one is asked last, and only
    /// for a drag that would move a panel: it's the dearest to find out.
    static func swipe(
        dx: CGFloat, dy: CGFloat, current: CompactPanel?,
        hasSidebarPanel: Bool, isChannel: Bool, isDraggingDivider: Bool,
        startsOnDragKeeper: () -> Bool
    ) -> Swipe? {
        guard abs(dx) > abs(dy) * 1.5, !isDraggingDivider else { return nil }
        let swipe: Swipe? = switch (dx > 0, current) {
        case (true, .members?): Swipe(panel: .members, opening: false)
        case (false, .sidebar?): Swipe(panel: .sidebar, opening: false)
        case (true, nil) where hasSidebarPanel: Swipe(panel: .sidebar, opening: true)
        case (false, nil) where isChannel: Swipe(panel: .members, opening: true)
        default: nil
        }
        guard let swipe, !startsOnDragKeeper() else { return nil }
        return swipe
    }

    /// A view a drag across the conversation starts in, or one around it,
    /// as far as the panels care: what UIKit has under the finger, then
    /// each view it's in, out to the window.
    enum DragSurface: Equatable {
        /// A scroll view: its content's width with its margins, its own
        /// width, whether it scrolls at all, and whether it's a row of tabs
        /// (`keepsSidewaysDrags()`).
        case scrollView(contentWidth: CGFloat, width: CGFloat, isScrollEnabled: Bool, isTabRow: Bool)
        /// Text: the message box, a field. `isLive` when a drag there moves
        /// the cursor or the selection: the message box, and a field while
        /// it's being typed in.
        case text(isLive: Bool)
        /// A web view: a YouTube or Vimeo player in a message, whose
        /// controls are web content Vela can't see into.
        case webView
        /// A slider, whose knob a drag moves, such as the timeline of the
        /// system's player for a video file.
        case slider
        /// Anything else.
        case other
    }

    /// Whether a drag that starts in `surface` is its own, never a panel's:
    /// a row of tabs, however many there are, and anything else that
    /// scrolls sideways; text, where it moves the cursor or the selection;
    /// a web player, whose timeline and controls Vela can't tell from the
    /// video, so the whole player; and a slider. A swipe that starts
    /// anywhere else in the conversation moves the panels, a video file's
    /// picture included (its system player's timeline keeps its own drags).
    static func keepsDrag(_ surface: DragSurface) -> Bool {
        switch surface {
        case let .scrollView(contentWidth, width, isScrollEnabled, isTabRow):
            isTabRow || scrollsSideways(contentWidth: contentWidth, insets: 0, width: width, isScrollEnabled: isScrollEnabled)
        case let .text(isLive): isLive
        case .webView, .slider: true
        case .other: false
        }
    }

    /// Whether a scroll view moves sideways under a finger: it's on, and
    /// its content (with its margins) is wider than it is. (A row of tabs
    /// keeps its swipes even when its tabs fit.)
    static func scrollsSideways(contentWidth: CGFloat, insets: CGFloat, width: CGFloat, isScrollEnabled: Bool) -> Bool {
        isScrollEnabled && contentWidth + insets > width + 0.5
    }
}
