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
    /// audit calls its action missing (#204). VoiceOver's VO-Space falls
    /// back to Show Menu when there's no Press. On macOS 27, SwiftUI's own
    /// Press opens it, and the menu is left as it is.
    ///
    /// On 26 the menu gets a Press of Vela's, which finds the menu's element
    /// by `identifier` (its accessibility identifier on the Mac, unique in
    /// its window) in the window the menu is in, and nowhere else, and
    /// clicks it there, as a person would (`MenuPress.openMenu`). Nothing it
    /// draws changes, nor what VoiceOver reads. iPhone and iPad are left as
    /// they were.
    @ViewBuilder
    func pressOpensMenu(identifier: String) -> some View {
        #if os(macOS)
        modifier(PressOpensMenu(identifier: identifier))
        #else
        self
        #endif
    }

    /// `pressOpensMenu(identifier:)` for a menu in each row of a list (a
    /// message's, a setting's), with no view behind it to find its window,
    /// which every row would pay for. `identifier` is unique in the app (it
    /// names the message's line or the setting's key), and the Press opens
    /// the menu of the one element in any window that has it: nothing when
    /// none has it, or more than one. Only on macOS 26 is it worked out and
    /// set; on 27 the menu is left as it is.
    @ViewBuilder
    func pressOpensMenu(uniqueIdentifier: @autoclosure () -> String) -> some View {
        #if os(macOS)
        if MenuPress.addsPress {
            let identifier = uniqueIdentifier()
            accessibilityIdentifier(identifier)
                .accessibilityAction {
                    Task { @MainActor in MenuPress.openMenu(uniqueIdentifier: identifier) }
                }
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Makes a menu's label one accessibility element on the Mac, so the
    /// menu is one menu button, named by its `.accessibilityLabel`. For the
    /// label of a `Menu` drawn with `.buttonStyle(.plain)` or a button style
    /// of Vela's own that's made of more than one piece: words and a
    /// chevron, a glyph and words.
    ///
    /// SwiftUI makes each element in such a label a menu button of its own,
    /// each with the menu's name and actions: on macOS 26 and 27 "Where:
    /// #vela ⌄" was three to an app that reads the window's elements, and
    /// VoiceOver put its cursor around the 8-by-5-point chevron alone
    /// (#215). Nothing it draws changes. iPhone and iPad are left as they
    /// were.
    @ViewBuilder
    func menuLabelIsOneElement() -> some View {
        #if os(macOS)
        accessibilityElement(children: .ignore)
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
                    Task { @MainActor in MenuPress.openMenu(identifier, in: host.window) }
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

/// Opens a menu from its element's accessibility identifier, with a click
/// where it is (`pressOpensMenu(identifier:)`).
///
/// A click, rather than the element's Show Menu: on macOS 26 that shows
/// the context menu of a view the menu sits in, when it has one (a
/// message's, a tile header's), rather than the menu's own (#212). Show
/// Menu is left for a menu out of sight, where a click would miss it.
enum MenuPress {
    /// Whether menus get Vela's Press: before macOS 27, whose SwiftUI gives
    /// them a Press of its own. Tests turn it on to try Vela's on 27, before
    /// hosting the menu.
    static var addsPress: Bool = {
        if #available(macOS 27, *) { false } else { true }
    }()

    /// What showing an element's menu does: AppKit's Show Menu. Tests
    /// record it instead.
    static var showsMenu: (AnyObject) -> Bool = { $0.accessibilityPerformShowMenu?() ?? false }

    /// What a click at `point` in `window` (in the window's coordinates)
    /// does: a press and a release of the mouse's button there, after the
    /// events already waiting, which the menu answers as it does a person's
    /// click. Tests record it instead, as an open menu would take the
    /// pointer.
    static var clicks: (_ point: NSPoint, _ window: NSWindow) -> Void = { point, window in
        let time = ProcessInfo.processInfo.systemUptime
        for (type, pressure) in [(NSEvent.EventType.leftMouseDown, Float(1)), (.leftMouseUp, 0)] {
            guard let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: time,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: pressure
            ) else { return }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// Opens the menu of the element with `identifier` in `window`, the
    /// window the pressed menu is in. False, opening nothing, when that
    /// window is gone or no longer shows it: never another window's menu.
    @discardableResult
    static func openMenu(_ identifier: String, in window: NSWindow?) -> Bool {
        guard let window, window.isVisible, let element = element(identifier, in: window) else { return false }
        return click(element, identifier, in: window)
    }

    /// Opens the menu of the element with `identifier`, unique in the app
    /// (`pressOpensMenu(uniqueIdentifier:)`), in whichever window has it.
    /// False, opening nothing, when no window has it or more than one does.
    @discardableResult
    static func openMenu(uniqueIdentifier identifier: String) -> Bool {
        let found = NSApp.windows.filter(\.isVisible).compactMap { window in
            element(identifier, in: window).map { (window, $0) }
        }
        guard found.count == 1, let (window, element) = found.first else { return false }
        return click(element, identifier, in: window)
    }

    /// Clicks the middle of `element`, the menu with `identifier`, where it
    /// shows in `window`. Out of sight, scrolled away or under something
    /// else, where the click would land on something else, it shows the
    /// element's menu instead.
    private static func click(_ element: AnyObject, _ identifier: String, in window: NSWindow) -> Bool {
        guard let middle = middle(of: element, identifier, in: window) else { return showsMenu(element) }
        clicks(window.convertPoint(fromScreen: middle), window)
        return true
    }

    /// The middle of `element`, the menu with `identifier`, on the screen,
    /// if it shows there in `window`: nil when it's out of the window, out
    /// of sight in a list or a row that scrolls, or under something else.
    private static func middle(of element: AnyObject, _ identifier: String, in window: NSWindow) -> NSPoint? {
        guard let frame = element.accessibilityFrame?(), !frame.isEmpty else { return nil }
        let middle = NSPoint(x: frame.midX, y: frame.midY)
        guard window.frame.contains(middle) else { return nil }
        // What it's in, up to the window, in sight in whatever scrolls.
        var ancestors: [AnyObject] = []
        var parent = element.accessibilityParent?() as AnyObject?
        while let next = parent, next !== window, ancestors.count < 100 {
            if (next.accessibilityRole?() ?? nil) == .scrollArea,
               let shown = next.accessibilityFrame?(), !shown.contains(middle) {
                return nil
            }
            ancestors.append(next)
            parent = next.accessibilityParent?() as AnyObject?
        }
        // What's there: the menu or a part of its label, or something the
        // menu is in that doesn't tell its parts apart there (as SwiftUI's
        // window doesn't, outside a list). Anything else is over it.
        var hit = window.accessibilityHitTest(middle) as AnyObject?
        if let found = hit, found === window || ancestors.contains(where: { $0 === found }) { return middle }
        for _ in 0..<8 {
            guard let found = hit, found !== window else { return nil }
            if (found.accessibilityIdentifier?() ?? nil) == identifier { return middle }
            hit = found.accessibilityParent?() as AnyObject?
        }
        return nil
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
