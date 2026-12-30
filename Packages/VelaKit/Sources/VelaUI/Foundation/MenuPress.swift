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
    /// its window) in the window the menu is in, and nowhere else, and
    /// shows its menu, as Show Menu does. Nothing it draws changes, nor what
    /// VoiceOver reads. iPhone and iPad are left as they were.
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
    /// The window the menu is in, for its Press to look in.
    @State private var host = MenuHost()

    func body(content: Content) -> some View {
        if MenuPress.addsPress {
            let host = host
            content
                .accessibilityIdentifier(identifier)
                .accessibilityAction {
                    // Once the press is answered: an open menu tracks the
                    // pointer in a loop of its own until it closes.
                    Task { @MainActor in MenuPress.showMenu(identifier, in: host.window) }
                }
                .background(MenuHostProbe(host: host))
        } else {
            content.accessibilityIdentifier(identifier)
        }
    }
}

/// The window a menu with Vela's Press is in (`pressOpensMenu(identifier:)`).
final class MenuHost {
    weak var window: NSWindow?
}

/// Keeps `host` told which window the menu is in. It draws nothing, takes
/// no clicks and isn't an accessibility element.
private struct MenuHostProbe: NSViewRepresentable {
    let host: MenuHost

    final class ProbeView: NSView {
        var host: MenuHost?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            host?.window = window
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.setAccessibilityElement(false)
        view.host = host
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        view.host = host
        host.window = view.window
    }
}

/// Opens a menu as the accessibility Show Menu action does, from its
/// element's accessibility identifier (`pressOpensMenu(identifier:)`).
enum MenuPress {
    /// Whether menus get Vela's Press: before macOS 27, whose SwiftUI gives
    /// them a Press of its own. Tests turn it on to try Vela's on 27, before
    /// hosting the menu.
    static var addsPress: Bool = {
        if #available(macOS 27, *) { false } else { true }
    }()

    /// What showing an element's menu does: AppKit's Show Menu. Tests
    /// record it instead, as an open menu would take the pointer.
    static var showsMenu: (AnyObject) -> Bool = { $0.accessibilityPerformShowMenu?() ?? false }

    /// Shows the menu of the element with `identifier` in `window`, the
    /// window the pressed menu is in. False, opening nothing, when that
    /// window is gone or no longer has it: never another window's menu.
    @discardableResult
    static func showMenu(_ identifier: String, in window: NSWindow?) -> Bool {
        guard let window, window.isVisible, let element = element(identifier, in: window) else { return false }
        return showsMenu(element)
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
