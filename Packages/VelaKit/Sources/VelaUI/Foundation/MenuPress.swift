// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
#if os(macOS)
import AppKit
#endif

extension View {
    /// Lets the accessibility Press action open this menu on macOS 26, as it
    /// does on 27. For a `Menu` drawn with `.buttonStyle(.plain)` or a
    /// button style of Vela's own, after its `.accessibilityLabel`.
    ///
    /// On macOS 26, SwiftUI gives such a menu Show Menu as its only action.
    /// Press reports success there and opens nothing, so whatever presses
    /// rather than shows a menu can't open it, and Apple's accessibility
    /// audit calls its action missing (#204). VoiceOver's VO-Space shows the
    /// menu when there's no Press. On macOS 27, SwiftUI's own Press opens
    /// it, and the menu is left as it is.
    ///
    /// On 26 the menu gets a Press of Vela's, which finds the menu's element
    /// by `identifier` (its accessibility identifier on the Mac, unique in
    /// its window) and shows its menu, as Show Menu does. Nothing it draws
    /// changes, nor what VoiceOver reads. iPhone and iPad are left as they
    /// were.
    @ViewBuilder
    func pressOpensMenu(identifier: String) -> some View {
        #if os(macOS)
        modifier(PressOpensMenu(identifier: identifier))
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct PressOpensMenu: ViewModifier {
    let identifier: String

    func body(content: Content) -> some View {
        if #available(macOS 27, iOS 27, *) {
            content.accessibilityIdentifier(identifier)
        } else {
            content
                .accessibilityIdentifier(identifier)
                .accessibilityAction {
                    // Once the press is answered: an open menu tracks the
                    // pointer in a loop of its own until it closes.
                    Task { @MainActor in MenuPress.showMenu(identifier) }
                }
        }
    }
}

/// Opens a menu as the accessibility Show Menu action does, from its
/// element's accessibility identifier (`pressOpensMenu(identifier:)`).
enum MenuPress {
    /// Shows the menu of the element with `identifier`: in the key window,
    /// where a press comes from, or else the first other window that has
    /// one. False when no window has it.
    @discardableResult
    static func showMenu(_ identifier: String) -> Bool {
        var windows = NSApp.orderedWindows
        if let key = NSApp.keyWindow {
            windows.removeAll { $0 === key }
            windows.insert(key, at: 0)
        }
        for window in windows where window.isVisible {
            if let element = element(identifier, in: window) {
                return element.accessibilityPerformShowMenu?() ?? false
            }
        }
        return false
    }

    /// The element with `identifier` in `root`'s accessibility tree. SwiftUI's
    /// elements answer NSAccessibility's methods without declaring its
    /// protocol in Swift, so they're asked as `AnyObject`. Only read when
    /// something presses, so an assistive app has the tree built already.
    static func element(_ identifier: String, in root: AnyObject, depth: Int = 0) -> AnyObject? {
        if (root.accessibilityIdentifier?() ?? nil) == identifier { return root }
        guard depth < 100 else { return nil }
        for child in (root.accessibilityChildren?() ?? nil) ?? [] {
            if let found = element(identifier, in: child as AnyObject, depth: depth + 1) { return found }
        }
        return nil
    }
}
#endif
