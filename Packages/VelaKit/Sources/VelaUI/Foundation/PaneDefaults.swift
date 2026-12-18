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
            PaneDefaults.memberListShown(
                chosen: isSet(.memberListVisible) ? self[.memberListVisible] : nil,
                roomForNames: PaneDefaults.makesRoomForNames
            )
        }
        set { self[.memberListVisible] = newValue }
    }

    /// The sidebar's width in a window `windowWidth` points wide (nil until
    /// it's measured), with `beside` points of it beside the width
    /// (`PaneDefaults.sidebarWidth`).
    func sidebarWidth(inWindow windowWidth: Double?, beside: Double = 0) -> Double {
        PaneDefaults.sidebarWidth(
            dragged: isSet(.sidebarWidth) ? self[.sidebarWidth] : nil,
            standard: self[.sidebarWidth],
            memberListWidth: self[.memberListWidth],
            memberListShown: memberListShown,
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
