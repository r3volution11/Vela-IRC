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
/// **Vela's pick for a window's size** (Vela 2.7, `WindowSizes`). In the
/// Sidebar layout, a Medium window (40 to 70 em, by the window's own width)
/// has the sidebar at its rail whenever the member list shows
/// (`PanePick.railByMembers`), room or not, as does a Narrow Mac window;
/// a Narrow iPhone or iPad window has the sidebar and the member list as
/// panels over the conversation (`MobileRootView`). The person's own
/// `navigation.whenNoRoom`, once they've set it, wins over the rail, and a
/// window layout they chose for the size wins over both (`pick(at:…)`).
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
    /// collapsed rail), `rail` points wide stepped back, and a member list
    /// `memberList` points wide.
    ///
    /// `pick`, Vela's for the window's size: with `railByMembers`, the
    /// sidebar steps back whenever the list shows, room or not, and the
    /// list's room is the rail's. Anything else leaves the panes to
    /// `makesRoom`, as before.
    static func panes(
        window: Double?, sidebar: Double, sidebarCanStepBack: Bool, rail: Double = 0, memberList: Double,
        fontSize: Double, chosen: Bool?, makesRoom: Bool, isChannel: Bool, pick: PanePick = .own
    ) -> WidePanes {
        let byRail = pick == .railByMembers && sidebarCanStepBack
        let room = window.map {
            hasRoom(window: $0, sidebar: byRail ? rail : sidebar, memberList: memberList, readable: readableWidth(fontSize: fontSize))
        } ?? true
        let shown = memberListShown(chosen: chosen, makesRoom: makesRoom, hasRoom: room)
        let showsMembers = shown && isChannel
        return WidePanes(
            hasRoom: room,
            memberListShown: shown,
            showsMembers: showsMembers,
            sidebarStepsBack: byRail ? showsMembers : makesRoom && sidebarCanStepBack && showsMembers && !room
        )
    }

    // MARK: Vela's pick for the window's size

    /// What Vela does with the panes in a window committed at `size` (nil
    /// while the window sizes are off, or before it's measured) and laid
    /// out as `navigation` (as it shows, a size's own layout included),
    /// where the person `chose` a window layout for some sizes
    /// (`navigation.layoutBySize.*`) and set `navigation.whenNoRoom` or
    /// not (`whenNoRoomSet`): `WindowSizeRules.panes`, except that a
    /// `whenNoRoom` they set themselves wins over the rail, as Keep Both
    /// Lists Open on the rail's menu sets it. Panels only where there are
    /// panels (`hasPanels`: iPhone and iPad; the Mac has the rail at Narrow
    /// too).
    static func pick(
        at size: WindowSize?, navigation: NavigationStyle, chosen: SizeChoices<PresetChoice>, whenNoRoomSet: Bool, hasPanels: Bool
    ) -> PanePick {
        guard let size else { return .own }
        let pick = WindowSizeRules.panes(ownWindowLayout: navigation, at: size, chosen: chosen, hasPanels: hasPanels)
        if pick == .railByMembers, whenNoRoomSet { return .own }
        return pick
    }

    /// Whether this device has the compact layout's panels to put the
    /// sidebar and the member list in: iPhone and iPad, not the Mac.
    static var hasPanels: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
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
    /// text `fontSize` points tall, in a channel or not, with Vela's `pick`
    /// for the window's size (`PaneDefaults`).
    func widePanes(navigation: NavigationStyle, fontSize: Double, window: Double?, isChannel: Bool, pick: PanePick = .own) -> WidePanes {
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
            rail: sidebar.rail + (sidebar.rail > 0 ? inset : 0),
            // With its divider.
            memberList: self[.memberListWidth] + 1 + inset,
            fontSize: fontSize,
            chosen: isSet(.memberListVisible) ? self[.memberListVisible] : nil,
            makesRoom: makesRoomForConversation,
            isChannel: isChannel,
            pick: pick
        )
    }

    /// Vela's pick for the panes of a window committed at `size`
    /// (`WindowSizes.window`), laid out as `navigation`, with the person's
    /// own window layouts for each size (`ChatStyle.bySize`).
    func panePick(at size: WindowSize?, navigation: NavigationStyle, chosen: SizeChoices<PresetChoice>) -> PanePick {
        PaneDefaults.pick(
            at: size, navigation: navigation, chosen: chosen,
            whenNoRoomSet: isSet(.navigationWhenNoRoom), hasPanels: PaneDefaults.hasPanels
        )
    }

    /// How wide the sidebar (or its rail) and the member list are, beside
    /// the conversation, in the wide layout of a window `window` points
    /// wide committed at `size`, with Vela's pick for that size: for
    /// `WindowSizes.paneRoom(_:)`, so a commit that changes the panes gives
    /// the tiles the room they'll have.
    func paneRoom(
        navigation: NavigationStyle, fontSize: Double, window: Double, isChannel: Bool,
        at size: WindowSize?, chosen: SizeChoices<PresetChoice>
    ) -> Double {
        let pick = panePick(at: size, navigation: navigation, chosen: chosen)
        let wide = widePanes(
            navigation: navigation, fontSize: fontSize,
            window: makesRoomForConversation || pick == .railByMembers ? window : nil, isChannel: isChannel, pick: pick
        )
        let sidebar = sidebarRoom(navigation: navigation)
        return (wide.sidebarStepsBack ? sidebar.rail : sidebar.width) + (wide.showsMembers ? self[.memberListWidth] + 1 : 0)
    }

    /// The sidebar's width beside the member list, as someone dragged it or
    /// its default, with its edge (0 without a sidebar); what's left in
    /// view when it steps back (its rail, or Rail and Channels' rail of
    /// networks); and whether it can step back: the tree, or Rail and
    /// Channels' channels. A collapsed sidebar is already a rail.
    private func sidebarRoom(navigation: NavigationStyle) -> (width: Double, rail: Double, canStepBack: Bool) {
        guard navigation == .sidebar else { return (0, 0, false) }
        #if os(iOS)
        if self[.sidebarWideStyle] == .railAndChannels {
            let channels = min(RailAndChannelsMetrics.widthRange.upperBound, max(RailAndChannelsMetrics.widthRange.lowerBound, self[.sidebarWidth]))
            let rail = Double(NetworkRail.width(for: .beside))
            return (rail + channels + 1, rail, true)
        }
        #endif
        let rail = Double(SidebarMetrics.railWidth)
        if self[.sidebarCollapsed] { return (rail, rail, false) }
        return (Double(SidebarMetrics.clampedWidth(self[.sidebarWidth])) + 1, rail, true)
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

/// What the panes' room depends on, for `WindowSizes.paneRoom(_:)`: told
/// again when any of it changes.
struct PaneRoomInputs: Equatable {
    var window: Double
    var navigation: NavigationStyle
    var fontSize: Double
    var chosen: SizeChoices<PresetChoice>
    var isChannel: Bool
    /// iPhone and iPad: the conversation is the screen (the panels), with
    /// `rail` points of networks at its edge.
    var isCompact = false
    var compactRail: Double = 0

    init(window: Double, style: ChatStyle, isChannel: Bool, isCompact: Bool = false, compactRail: Double = 0) {
        self.window = window
        navigation = style.navigationStyle
        fontSize = style.fontSize
        chosen = style.bySize.windowLayout
        self.isChannel = isChannel
        self.isCompact = isCompact
        self.compactRail = compactRail
    }
}

extension View {
    /// Tells the window's sizes how wide its panes are at each size
    /// (`WindowSizes.paneRoom(_:)`), as `inputs` change. Nothing while the
    /// window sizes are off.
    @ViewBuilder
    func tellsPaneRoom(_ inputs: PaneRoomInputs, settings: SettingsStore, sizes: WindowSizes) -> some View {
        if sizes.isActive {
            onChange(of: inputs, initial: true) { _, inputs in
                sizes.paneRoom { size in
                    settings.paneRoom(inputs, at: size)
                }
            }
        } else {
            self
        }
    }
}

extension SettingsStore {
    /// `paneRoom(navigation:…)` for `inputs`: on iPhone and iPad, where a
    /// size's panels make the conversation the screen, only the compact
    /// layout's rail beside it.
    func paneRoom(_ inputs: PaneRoomInputs, at size: WindowSize?) -> Double {
        let pick = panePick(at: size, navigation: inputs.navigation, chosen: inputs.chosen)
        if inputs.isCompact || pick == .panels { return inputs.compactRail }
        return paneRoom(
            navigation: inputs.navigation, fontSize: inputs.fontSize, window: inputs.window,
            isChannel: inputs.isChannel, at: size, chosen: inputs.chosen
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
