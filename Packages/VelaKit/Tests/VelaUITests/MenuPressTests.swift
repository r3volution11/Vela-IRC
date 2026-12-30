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

        private func host(_ view: some View, size: CGSize) async throws -> Hosted {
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
            let hosted = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80))
            defer { hosted.close() }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            #expect(MenuPress.element("no-such-menu", in: hosted.window) == nil)
            #expect(MenuPress.showMenu("no-such-menu") == false)
        }
    }
}
