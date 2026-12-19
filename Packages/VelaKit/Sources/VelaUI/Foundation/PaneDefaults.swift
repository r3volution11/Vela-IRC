// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore
#if os(iOS)
import UIKit
#endif

/// How the wide layouts (the Mac's window, an iPad's with room) share the
/// window between the sidebar, the conversation and the member list.
///
/// **Making room for the conversation** (`navigation.whenNoRoom`'s
/// `makeRoom`, the default on iPad; the Mac's default is `keepBoth`). The
/// conversation keeps a readable width (`readableWidth`). Where the
/// sidebar, a readable conversation and the member list don't all fit:
/// - the member list starts hidden, unless someone chose to show it
///   (`memberList.visible`, saved as they show or hide it);
/// - shown, the sidebar steps back: the conversation slides over it, and
///   the rail stays in view, one tap from bringing the sidebar back, which
///   hides the list again (saved like any other choice). The sidebar never
///   hides on its own. Tabs and Focus have no sidebar to step back, and a
///   collapsed sidebar is already a rail: there the list only starts
///   hidden.
///
/// With `keepBoth`, both lists stay and the conversation gets narrower, as
/// before. iPhone's member list is a panel, so neither applies there.
///
/// **Room for names** (iPad, at the accessibility text sizes, making room):
/// with the member list hidden, the sidebar takes its room, as wide as the
/// two of them, up to 40% of the window and 360 points, so names show
/// whole. A sidebar someone dragged (`sidebar.width`) keeps its width.
///
/// Whether the member list shows is `SettingsStore.memberListShown`, never
/// `memberList.visible` itself, so the layout, the title bar's button, the
/// menus, the palette and Settings agree.
enum PaneDefaults {
    /// The most of the window the sidebar takes for the member list's room.
    static let sidebarShare = 0.4

    // MARK: A readable conversation

    /// The narrowest the conversation gets beside the sidebar and the
    /// member list, in points, for text `fontSize` points tall
    /// (`ChatStyle.fontSize`, which on iPhone and iPad follows the text
    /// size): 300 points at the Mac's 13-point text, growing with it.
    ///
    /// The smallest tile's width on the `tiles` branch, on purpose:
    /// `TileFit.minimum(textScale: fontSize / 13).width`, from
    /// `TileFit.baseMinimum` (300 × 220 points). When tiles merge, make one
    /// call the other, so a tile and the conversation beside the panels are
    /// readable by the same measure.
    static func readableWidth(fontSize: Double) -> Double {
        (300 * max(1, fontSize / 13)).rounded()
    }

    /// Whether a sidebar `sidebar` points wide (0 for none), a readable
    /// conversation and a member list `memberList` points wide fit in
    /// `window` points.
    static func hasRoom(window: Double, sidebar: Double, memberList: Double, readable: Double) -> Bool {
        sidebar + readable + memberList <= window
    }

    // MARK: Who wins

    /// Whether the member list shows: as someone `chosen` (nil if they
    /// haven't); or else, making room, only where it has room; or else
    /// shown, as ever.
    static func memberListShown(chosen: Bool?, makesRoom: Bool, hasRoom: Bool) -> Bool {
        chosen ?? (!makesRoom || hasRoom)
    }

    /// The wide layout's panes in a window `window` points wide (nil until
    /// it's measured, which counts as room), with a sidebar `sidebar`
    /// points wide as it is beside the member list (0 for none) that
    /// `sidebarCanStepBack` (the tree, or Rail and Channels' channels; not a
    /// collapsed rail), and a member list `memberList` points wide.
    static func panes(
        window: Double?, sidebar: Double, sidebarCanStepBack: Bool, memberList: Double,
        fontSize: Double, chosen: Bool?, makesRoom: Bool, isChannel: Bool
    ) -> WidePanes {
        let room = window.map {
            hasRoom(window: $0, sidebar: sidebar, memberList: memberList, readable: readableWidth(fontSize: fontSize))
        } ?? true
        let shown = memberListShown(chosen: chosen, makesRoom: makesRoom, hasRoom: room)
        let showsMembers = shown && isChannel
        return WidePanes(
            hasRoom: room,
            memberListShown: shown,
            showsMembers: showsMembers,
            sidebarStepsBack: makesRoom && sidebarCanStepBack && showsMembers && !room
        )
    }

    // MARK: Room for names

    /// Where the sidebar takes a hidden member list's room for names: iPad,
    /// at the accessibility text sizes. Never on the Mac or iPhone.
    @MainActor static var makesRoomForNames: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad && SystemTextSize.shared.isAccessibilitySize
        #else
        false
        #endif
    }

    /// The sidebar's width: as someone `dragged` it, or else `standard`
    /// (`sidebar.width`'s default), widened by the member list's width
    /// where the defaults make room for names and the list is hidden. It
    /// takes at most `sidebarShare` of a window `windowWidth` points wide,
    /// less what's `beside` it (the rail, beside a network's channels), and
    /// 360 points. A window not yet measured keeps `standard`.
    static func sidebarWidth(
        dragged: Double?, standard: Double, memberListWidth: Double, memberListShown: Bool,
        roomForNames: Bool, windowWidth: Double?, beside: Double = 0
    ) -> Double {
        if let dragged { return dragged }
        guard roomForNames, !memberListShown, let windowWidth else { return standard }
        let widest = min(standard + memberListWidth, windowWidth * sidebarShare - beside, SidebarMetrics.widthRange.upperBound)
        return max(standard, widest.rounded())
    }

    // MARK: Where it applies

    /// Where `navigation.whenNoRoom` decides anything: the Mac and iPad.
    /// iPhone's member list is a panel (and its biggest models, held
    /// sideways, keep both lists as they did).
    @MainActor static var decidesByWidth: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        true
        #endif
    }
}

/// What a wide layout shows, as it decided from the window's width
/// (`PaneDefaults.panes`).
struct WidePanes: Equatable {
    /// The member list fits beside the sidebar and a readable conversation.
    var hasRoom = true
    /// The member list shows, in a channel.
    var memberListShown = true
    /// It shows in this conversation: a channel's.
    var showsMembers = true
    /// The sidebar has stepped back under the conversation to a strip, to
    /// make room for the member list.
    var sidebarStepsBack = false
}

extension SettingsStore {
    /// Whether the conversation gets the room where the panes don't all fit
    /// (`navigation.whenNoRoom` is `makeRoom`), on a device where that's
    /// decided: the Mac or an iPad.
    var makesRoomForConversation: Bool {
        PaneDefaults.decidesByWidth && self[.navigationWhenNoRoom] == .makeRoom
    }

    /// Whether the member list shows in the wide layouts (`PaneDefaults`):
    /// `memberList.visible` once someone has set it, or else as the window
    /// has room (`PaneRoom`), making room for the conversation; or shown.
    /// Setting it, as the title bar's button, the menus and Settings do,
    /// records the choice, which then wins at every width.
    var memberListShown: Bool {
        get { memberListShown(hasRoom: PaneRoom.shared.membersHaveRoom) }
        set { self[.memberListVisible] = newValue }
    }

    /// Whether the member list shows in a window that `hasRoom` for it.
    func memberListShown(hasRoom: Bool) -> Bool {
        PaneDefaults.memberListShown(
            chosen: isSet(.memberListVisible) ? self[.memberListVisible] : nil,
            makesRoom: makesRoomForConversation,
            hasRoom: hasRoom
        )
    }

    /// The wide layout's panes for `navigation` (as the window shows it, a
    /// fallback for tabs included) in a window `window` points wide, with
    /// text `fontSize` points tall, in a channel or not (`PaneDefaults`).
    func widePanes(navigation: NavigationStyle, fontSize: Double, window: Double?, isChannel: Bool) -> WidePanes {
        let sidebar = sidebarRoom(navigation: navigation)
        #if os(iOS)
        // Floating panes sit a little in from the screen's edges.
        let inset = self[.navigationPanes] == .floating ? Double(WidePaneMetrics.floatingInset) : 0
        #else
        let inset = 0.0
        #endif
        return PaneDefaults.panes(
            window: window,
            sidebar: sidebar.width + (sidebar.width > 0 ? inset : 0),
            sidebarCanStepBack: sidebar.canStepBack,
            // With its divider.
            memberList: self[.memberListWidth] + 1 + inset,
            fontSize: fontSize,
            chosen: isSet(.memberListVisible) ? self[.memberListVisible] : nil,
            makesRoom: makesRoomForConversation,
            isChannel: isChannel
        )
    }

    /// The sidebar's width beside the member list, as someone dragged it or
    /// its default, with its edge (0 without a sidebar), and whether it can
    /// step back: the tree, or Rail and Channels' channels. A collapsed
    /// sidebar is already a rail.
    private func sidebarRoom(navigation: NavigationStyle) -> (width: Double, canStepBack: Bool) {
        guard navigation == .sidebar else { return (0, false) }
        #if os(iOS)
        if self[.sidebarWideStyle] == .railAndChannels {
            let channels = min(RailAndChannelsMetrics.widthRange.upperBound, max(RailAndChannelsMetrics.widthRange.lowerBound, self[.sidebarWidth]))
            return (Double(NetworkRail.width(for: .beside)) + channels + 1, true)
        }
        #endif
        if self[.sidebarCollapsed] { return (Double(SidebarMetrics.railWidth), false) }
        return (Double(SidebarMetrics.clampedWidth(self[.sidebarWidth])) + 1, true)
    }

    /// The sidebar's width in a window `windowWidth` points wide (nil until
    /// it's measured), with `beside` points of it beside the width, and the
    /// member list shown or not as the layout decided (`PaneDefaults`).
    func sidebarWidth(inWindow windowWidth: Double?, beside: Double = 0, memberListShown shown: Bool? = nil) -> Double {
        PaneDefaults.sidebarWidth(
            dragged: isSet(.sidebarWidth) ? self[.sidebarWidth] : nil,
            standard: self[.sidebarWidth],
            memberListWidth: self[.memberListWidth],
            memberListShown: shown ?? memberListShown,
            roomForNames: PaneDefaults.makesRoomForNames && makesRoomForConversation,
            windowWidth: windowWidth,
            beside: beside
        )
    }
}

extension EnvironmentValues {
    /// The width of the window's wide layout, sidebar to member list, as
    /// it was last measured (`RegularMobileLayout`), where the sidebar
    /// takes a hidden member list's room for names; nil elsewhere, and on
    /// the Mac, whose sidebar keeps its own width.
    @Entry var wideLayoutWidth: Double?
    /// Whether the wide layout shows the member list, as it decided while
    /// laying out (for the sidebar's width, without waiting a pass).
    @Entry var wideMemberListShown: Bool?
}

/// Whether the window has room for the member list beside the sidebar and
/// a readable conversation, and whether the sidebar has stepped back, for
/// what decides outside the layout: the title bar's button, the menus, the
/// palette, Settings, the Mac's window buttons. One main window on the Mac
/// and on iPad (Info.plist), so one value. The wide layouts keep it
/// current; each decides from its own geometry as it lays out.
@MainActor
@Observable
final class PaneRoom {
    static let shared = PaneRoom()
    /// The member list fits beside the sidebar and a readable conversation.
    var membersHaveRoom = true
    /// The sidebar has stepped back for the member list.
    var sidebarSteppedBack = false
    private init() {}
}

#if os(iOS)
/// Whether the text size is one of the accessibility sizes, for what reads
/// it outside a view (the menus, the palette's commands, `PaneDefaults`).
/// Observable, so what read it is drawn again when it changes:
/// `MobileRootView` keeps it current. Views read `@LargeText`.
@MainActor
@Observable
final class SystemTextSize {
    static let shared = SystemTextSize()

    /// Larger Accessibility Sizes, in Settings → Accessibility → Display &
    /// Text Size: as the app launched, then as `MobileRootView` sees it.
    var isAccessibilitySize = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory

    private init() {}
}
#endif
