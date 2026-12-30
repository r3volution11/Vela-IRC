// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

private struct WaitedTooLong: Error {}

/// Waits for `condition`, counting only time this test could run
/// (`RunningDeadline`).
@MainActor
private func waitUntil(timeout: Duration = .seconds(10), _ condition: () -> Bool) async throws {
    guard await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20), until: condition) else {
        throw WaitedTooLong()
    }
}

extension LinkSelectionTests {
    /// The sidebar's Add menu and Settings → Advanced's More menu offer the
    /// Press action, as well as Show Menu, so that whatever presses rather
    /// than shows a menu can open them: on macOS 26 a Press of Vela's
    /// (`pressOpensMenu(identifier:)`), on 27 SwiftUI's own (#204). Hosted
    /// in offscreen windows; nothing here opens a menu, which would track
    /// the pointer and the keyboard.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Menus that Press opens, hosted", .serialized)
    struct MenuPressHostedTests {
        private final class Hosted {
            let window: NSWindow
            init(window: NSWindow) { self.window = window }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private func host(_ view: some View, size: CGSize, inFront: Bool = false) async throws -> Hosted {
            let app = AppModel.demo()
            await app.ready()
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let content = view
                .velaEnvironment(
                    app: app,
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: UIState(),
                    services: SceneServices(intelligence: .demo(), updates: AppUpdates(updater: DemoUpdater())),
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            // Offscreen, without making Vela active.
            if inFront { window.orderFrontRegardless() }
            try await Task.sleep(for: .milliseconds(150))
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
            return Hosted(window: window)
        }

        /// The menu's element, found as its Press finds it, and the actions
        /// it offers, read with VoiceOver's view of SwiftUI on.
        private func menu(_ identifier: String, in window: NSWindow) -> (element: AnyObject, actions: [String])? {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            guard let element = MenuPress.element(identifier, in: window), let object = element as? NSObject else {
                return nil
            }
            // The actions AppKit lists for an assistive app: those whose
            // perform method the element has and allows. (On macOS 26,
            // without Vela's Press, that was Show Menu alone.)
            let allows = NSSelectorFromString("isAccessibilitySelectorAllowed:")
            typealias Allows = @convention(c) (AnyObject, Selector, Selector) -> Bool
            let actions: [(NSAccessibility.Action, String)] = [
                (.press, "accessibilityPerformPress"),
                (.showMenu, "accessibilityPerformShowMenu"),
            ]
            let names = actions.compactMap { action, name -> String? in
                let selector = NSSelectorFromString(name)
                guard object.responds(to: selector) else { return nil }
                if object.responds(to: allows) {
                    let allowed = unsafeBitCast(object.method(for: allows), to: Allows.self)
                    guard allowed(object, allows, selector) else { return nil }
                }
                return action.rawValue
            }
            return (element, names)
        }

        private func expectPressOpensMenu(_ identifier: String, labeled label: String, in window: NSWindow) throws {
            let found = try #require(menu(identifier, in: window), "the menu, by its identifier")
            #expect((found.element.accessibilityRole?() ?? nil) == .menuButton)
            // Its name, which macOS 26 gives as the label and 27 as the
            // title (SwiftUI's can be attributed, whatever the signature says).
            let names = ["accessibilityLabel", "accessibilityTitle"].compactMap { name -> String? in
                let selector = NSSelectorFromString(name)
                guard let object = found.element as? NSObject, object.responds(to: selector) else { return nil }
                let value = object.perform(selector)?.takeUnretainedValue()
                return value as? String ?? (value as? NSAttributedString)?.string
            }
            #expect(names.contains(label), "VoiceOver reads the name it always has: \(names)")
            #expect(found.actions.contains(NSAccessibility.Action.press.rawValue), "Press, actions: \(found.actions)")
            #expect(found.actions.contains(NSAccessibility.Action.showMenu.rawValue), "Show Menu, actions: \(found.actions)")
        }

        @Test func theSidebarsAddMenuOffersPress() async throws {
            let hosted = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80))
            defer { hosted.close() }
            try expectPressOpensMenu("sidebar-add-menu", labeled: "Add", in: hosted.window)
        }

        @Test func advancedSettingsMoreMenuOffersPress() async throws {
            let hosted = try await host(SettingsEditorView(), size: CGSize(width: 760, height: 520))
            defer { hosted.close() }
            try expectPressOpensMenu("settings-more-menu", labeled: "More", in: hosted.window)
        }

        @Test func aMenuThatIsntThereOpensNothing() async throws {
            try await withVelasPress { shown in
                let hosted = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { hosted.close() }
                #expect(MenuPress.element("no-such-menu", in: hosted.window) == nil)
                #expect(MenuPress.showMenu("no-such-menu", in: hosted.window) == false)
                #expect(MenuPress.showMenu("sidebar-add-menu", in: nil) == false, "no window, no menu")
                #expect(shown.elements.isEmpty)
            }
        }

        // MARK: Vela's Press, in the window pressed

        /// The menus Vela's Press showed, recorded rather than opened.
        @MainActor
        private final class ShownMenus {
            var elements: [AnyObject] = []

            /// Whether menu `index` shown was `element`'s. Outside `#expect`:
            /// `===` on `AnyObject` inside it crashes Xcode 27.1's compiler.
            func shown(_ index: Int, is element: AnyObject) -> Bool {
                elements.indices.contains(index) && elements[index] === element
            }
        }

        /// Vela's Press, as macOS 26 has it (on 27 too, for the test), with
        /// the menus it shows recorded in `shown`.
        private func withVelasPress(_ body: (_ shown: ShownMenus) async throws -> Void) async throws {
            let addsPress = MenuPress.addsPress
            let showsMenu = MenuPress.showsMenu
            let shown = ShownMenus()
            MenuPress.addsPress = true
            MenuPress.showsMenu = { shown.elements.append($0); return true }
            defer {
                MenuPress.addsPress = addsPress
                MenuPress.showsMenu = showsMenu
            }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            try await body(shown)
        }

        /// Two windows with an Add menu each, B behind A: pressing B's shows
        /// B's, not the front window's.
        @Test func pressShowsTheMenuInTheWindowPressed() async throws {
            try await withVelasPress { shown in
                let b = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { b.close() }
                let a = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { a.close() }
                #expect(NSApp.orderedWindows.firstIndex(of: a.window)! < NSApp.orderedWindows.firstIndex(of: b.window)!, "A in front")
                let inA = try #require(MenuPress.element("sidebar-add-menu", in: a.window))
                let inB = try #require(MenuPress.element("sidebar-add-menu", in: b.window))
                let twoMenus = inA !== inB
                #expect(twoMenus)

                #expect(inB.accessibilityPerformPress?() == true)
                try await waitUntil { !shown.elements.isEmpty }
                #expect(shown.elements.count == 1)
                #expect(shown.shown(0, is: inB), "B's menu")

                #expect(inA.accessibilityPerformPress?() == true)
                try await waitUntil { shown.elements.count == 2 }
                #expect(shown.shown(1, is: inA), "and A's, pressed in A")
            }
        }

        /// A menu whose window has gone shows nothing, though another window
        /// has the same menu.
        @Test func pressNeverShowsAnotherWindowsMenu() async throws {
            try await withVelasPress { shown in
                let a = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { a.close() }
                let b = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { b.close() }
                let inA = try #require(MenuPress.element("sidebar-add-menu", in: a.window))
                let inB = try #require(MenuPress.element("sidebar-add-menu", in: b.window))
                b.window.orderOut(nil)

                // B's press, then A's: by the time A's menu shows, B's press
                // has been answered, with nothing.
                _ = inB.accessibilityPerformPress?()
                #expect(inA.accessibilityPerformPress?() == true)
                try await waitUntil { !shown.elements.isEmpty }
                #expect(shown.elements.count == 1)
                #expect(shown.shown(0, is: inA), "only A's, pressed in A")
            }
        }
    }
}
