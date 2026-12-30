// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

/// Whether a menu item is one of the menu's main actions: the most used, and
/// the ones to be sure of before choosing, such as Remove Channel. All the
/// items between two dividers share a rank: a menu indents the words beside
/// an icon, so one without would stand out of line.
nonisolated enum MenuItemRank {
    case main, other
}

extension MenuIcons {
    /// Whether an item of `rank` shows its icon (`appearance.menuIcons`).
    func shows(_ rank: MenuItemRank) -> Bool {
        switch self {
        case .main: rank == .main
        case .all: true
        case .none: false
        }
    }
}

extension View {
    /// Shows or hides the icons of the menu items in this view, by
    /// `appearance.menuIcons`. The one closest to an item counts, so a menu
    /// says `.other` for the whole and `.main` on its main actions.
    ///
    /// It asks for the icons it wants rather than leaving them to the
    /// system: macOS 27 hides a menu's icons unless an app does.
    func menuIcons(_ rank: MenuItemRank) -> some View {
        modifier(MenuIconsModifier(rank: rank))
    }
}

extension View {
    /// The icon of a red menu item in the red of its words. On iPhone and
    /// iPad, Vela's accent color would tint it. The menu is the system's,
    /// not drawn from the theme, and so is its red.
    @ViewBuilder
    func destructiveMenuIcon(_ isDestructive: Bool = true) -> some View {
        #if os(iOS)
        if isDestructive { tint(.red) } else { self }
        #else
        self
        #endif
    }
}

extension View {
    /// On the Mac, a menu's icons in the color of its words, as in other
    /// apps' menus, rather than Vela's accent color.
    /// A prototype's switch (`-VelaMenuTint accent`), for the review
    /// pictures; it goes once a color is picked.
    @ViewBuilder
    fileprivate func menuIconColor() -> some View {
        #if os(macOS)
        if UserDefaults.standard.string(forKey: "VelaMenuTint") == "accent" { self } else { tint(.primary) }
        #else
        self
        #endif
    }
}

private struct MenuIconsModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    let rank: MenuItemRank

    func body(content: Content) -> some View {
        if app.settings[.appearanceMenuIcons].shows(rank) {
            content.labelStyle(.titleAndIcon).menuIconColor()
        } else {
            content.labelStyle(.titleOnly)
        }
    }
}

/// The most used items of a menu: on iPhone and iPad a row of buttons at
/// the top, near the finger; on the Mac, the first items in the list.
struct MenuTopRow<Items: View>: View {
    /// The items after it carry on its group on the Mac, with no divider.
    var continuesOnMac = false
    @ViewBuilder let items: Items

    var body: some View {
        Group {
            #if os(iOS)
            ControlGroup { items }.controlGroupStyle(.menu)
            #else
            items
            #endif
        }
        .menuIcons(.main)
        if !(continuesOnMac && Platform.isMac) { Divider() }
    }
}
