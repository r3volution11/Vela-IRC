// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore
#if os(iOS)
import UIKit
#endif

/// The member list's and the sidebar's defaults in the wide layouts (the
/// Mac's window, an iPad's with room), for someone who hasn't chosen.
///
/// At the accessibility text sizes on iPad, the usual widths left names a
/// few letters long ("#sw…", "LIBE…"). There the member list starts hidden,
/// and the sidebar takes its room: as wide as the two of them, up to 40% of
/// the window and 360 points. What someone chose always wins: a member list
/// they showed or hid (`memberList.visible`, set as they toggle it) and a
/// sidebar they dragged (`sidebar.width`). At other text sizes, and on the
/// Mac and iPhone, the defaults are the settings' own.
///
/// Whether the member list shows is `SettingsStore.memberListShown`, never
/// `memberList.visible` itself, so the layout, the title bar's button, the
/// menus, the palette and Settings agree.
enum PaneDefaults {
    /// The most of the window the sidebar takes for the member list's room.
    static let sidebarShare = 0.4

    /// Where the defaults make room for names: iPad, at the accessibility
    /// text sizes. Never on the Mac or iPhone.
    @MainActor static var makesRoomForNames: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad && SystemTextSize.shared.isAccessibilitySize
        #else
        false
        #endif
    }

    /// Whether the member list shows: as someone `chosen` (nil if they
    /// haven't), or else shown, unless the defaults make room for names.
    static func memberListShown(chosen: Bool?, roomForNames: Bool) -> Bool {
        chosen ?? !roomForNames
    }

    // MARK: Stepping back (prototype)

    /// Prototype, for Doug C. Hardester to pick a look: `--stepback a|b|c`
    /// in a Debug build on iPad. Without it, the rule above applies.
    ///
    /// With it, the conversation keeps a readable width (`readableWidth`).
    /// Where the sidebar, a readable conversation and the member list
    /// don't all fit, the member list starts hidden, unless someone chose
    /// to show it; shown, the sidebar steps back to a strip, one tap from
    /// coming forward, which puts the member list away (a choice saved
    /// like the title bar's button's).
    @MainActor static let stepBackLook: StepBackLook? = {
        #if DEBUG && os(iOS)
        guard UIDevice.current.userInterfaceIdiom == .pad else { return nil }
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--stepback"), index + 1 < arguments.count else { return nil }
        return StepBackLook(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }()

    /// The narrowest the conversation gets beside the panels, in points, for
    /// text `fontSize` points tall: the smallest tile's width on the `tiles`
    /// branch (`TileFit.minimum`, 300 points at the Mac's 13-point text,
    /// growing with it), so tiles and panels share one measure.
    static func readableWidth(fontSize: Double) -> Double {
        (300 * max(1, fontSize / 13)).rounded()
    }

    /// Whether a sidebar `sidebar` points wide (0 for none), a readable
    /// conversation and a member list `memberList` points wide fit in
    /// `window` points.
    static func hasRoom(window: Double, sidebar: Double, memberList: Double, readable: Double) -> Bool {
        sidebar + readable + memberList <= window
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
}

extension SettingsStore {
    /// Whether the member list shows in the wide layouts (`PaneDefaults`):
    /// `memberList.visible` once someone has set it, or the default, which
    /// on iPad at the accessibility text sizes is hidden. Setting it, as
    /// the title bar's button, the menus and Settings do, records the
    /// choice, which then wins at every text size.
    var memberListShown: Bool {
        get {
            #if os(iOS)
            if PaneDefaults.stepBackLook != nil {
                return memberListShown(hasRoom: PaneRoom.shared.membersHaveRoom)
            }
            #endif
            return PaneDefaults.memberListShown(
                chosen: isSet(.memberListVisible) ? self[.memberListVisible] : nil,
                roomForNames: PaneDefaults.makesRoomForNames
            )
        }
        set { self[.memberListVisible] = newValue }
    }

    /// With the step-back prototype: as chosen, or else shown where there's
    /// room for it (`PaneDefaults.hasRoom`).
    func memberListShown(hasRoom: Bool) -> Bool {
        isSet(.memberListVisible) ? self[.memberListVisible] : hasRoom
    }

    /// The sidebar's width in a window `windowWidth` points wide (nil until
    /// it's measured), with `beside` points of it beside the width
    /// (`PaneDefaults.sidebarWidth`).
    func sidebarWidth(inWindow windowWidth: Double?, beside: Double = 0, memberListShown shown: Bool? = nil) -> Double {
        PaneDefaults.sidebarWidth(
            dragged: isSet(.sidebarWidth) ? self[.sidebarWidth] : nil,
            standard: self[.sidebarWidth],
            memberListWidth: self[.memberListWidth],
            memberListShown: shown ?? memberListShown,
            roomForNames: PaneDefaults.makesRoomForNames,
            windowWidth: windowWidth,
            beside: beside
        )
    }
}

extension EnvironmentValues {
    /// The width of the window's wide layout, sidebar to member list, as
    /// it was last measured (`RegularMobileLayout`); nil elsewhere, and on
    /// the Mac, whose sidebar keeps its own width.
    @Entry var wideLayoutWidth: Double?
    /// Whether the wide layout shows the member list, as it decided while
    /// laying out (for the sidebar's width, without waiting a pass).
    @Entry var wideMemberListShown: Bool?
    /// The sidebar stepped back to a strip (the prototype), or nil.
    @Entry var sidebarStepBack: SidebarStepBack?
}

/// The prototype's three looks for a sidebar that steps back.
enum StepBackLook: String {
    /// A: the conversation slides over the sidebar, with a shadow; a strip of
    /// the sidebar's own rows stays visible behind it, one button.
    case tucked = "a"
    /// B: the sidebar turns into the icon rail beside the conversation.
    case rail = "b"
    /// C: A's layers and shadow, with the rail's icons and badges in the strip.
    case tuckedRail = "c"

    /// How much of the sidebar stays in view.
    var stripWidth: CGFloat {
        switch self {
        case .tucked: 72
        case .rail, .tuckedRail: SidebarMetrics.railWidth
        }
    }

    /// The conversation lies over the sidebar, with a shadow.
    var isLayered: Bool { self != .rail }
}

/// A sidebar stepped back: its look, and what brings it forward (putting
/// the member list away, as someone's choice).
struct SidebarStepBack {
    let look: StepBackLook
    let bringForward: @MainActor () -> Void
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

/// Whether the window has room for the member list beside the sidebar and a
/// readable conversation (the step-back prototype), for what decides outside
/// the layout: the title bar's button, the menus, the palette, Settings.
/// One window on iPad (Info.plist), so one value. `RegularMobileLayout`
/// keeps it current; the layout itself decides from its own geometry.
@MainActor
@Observable
final class PaneRoom {
    static let shared = PaneRoom()
    var membersHaveRoom = true
    private init() {}
}
#endif
