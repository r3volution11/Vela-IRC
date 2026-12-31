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
    /// the pointer and the keyboard: Vela's Press clicks the menu, and the
    /// tests record the click instead.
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
            try await withVelasPress { clicks in
                let hosted = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { hosted.close() }
                #expect(MenuPress.element("no-such-menu", in: hosted.window) == nil)
                #expect(MenuPress.openMenu("no-such-menu", in: hosted.window) == false)
                #expect(MenuPress.openMenu("sidebar-add-menu", in: nil) == false, "no window, no menu")
                #expect(clicks.all.isEmpty)
                #expect(clicks.shown.isEmpty)
            }
        }

        // MARK: Vela's Press, in the window pressed

        /// The clicks Vela's Press made, and the menus it showed, recorded
        /// rather than made and shown.
        @MainActor
        private final class Clicks {
            var all: [(point: NSPoint, window: NSWindow)] = []
            var shown: [AnyObject] = []

            /// Whether menu `index` shown was `element`'s. Outside `#expect`,
            /// as `click(_:on:in:)` is: `===` on `AnyObject` inside it
            /// crashes Xcode 27.1's compiler.
            func shown(_ index: Int, is element: AnyObject) -> Bool {
                shown.indices.contains(index) && shown[index] === element
            }

            /// Whether click `index` was in `window`, on `element`.
            func click(_ index: Int, on element: AnyObject, in window: NSWindow) -> Bool {
                guard all.indices.contains(index), all[index].window === window,
                      let frame = element.accessibilityFrame?() else { return false }
                return frame.contains(window.convertPoint(toScreen: all[index].point))
            }
        }

        /// Vela's Press, as macOS 26 has it (on 27 too, for the test), with
        /// the clicks it makes and the menus it shows recorded in `clicks`.
        private func withVelasPress(_ body: (_ clicks: Clicks) async throws -> Void) async throws {
            let addsPress = MenuPress.addsPress
            let click = MenuPress.clicks
            let showsMenu = MenuPress.showsMenu
            let clicks = Clicks()
            MenuPress.addsPress = true
            MenuPress.clicks = { clicks.all.append(($0, $1)) }
            MenuPress.showsMenu = { clicks.shown.append($0); return true }
            defer {
                MenuPress.addsPress = addsPress
                MenuPress.clicks = click
                MenuPress.showsMenu = showsMenu
            }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            try await body(clicks)
        }

        /// Two windows with an Add menu each, B behind A: pressing B's clicks
        /// B's, not the front window's.
        @Test func pressOpensTheMenuInTheWindowPressed() async throws {
            try await withVelasPress { clicks in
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
                try await waitUntil { !clicks.all.isEmpty }
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: inB, in: b.window), "on B's menu")

                #expect(inA.accessibilityPerformPress?() == true)
                try await waitUntil { clicks.all.count == 2 }
                #expect(clicks.click(1, on: inA, in: a.window), "and on A's, pressed in A")
            }
        }

        /// A menu in a row, as a message's or a setting's is, with an
        /// identifier unique in the app (`pressOpensMenu(uniqueIdentifier:)`).
        private struct RowMenu: View {
            let identifier: String
            var body: some View {
                Menu {
                    Button("Copy Text") {}
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 26)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("More actions")
                .pressOpensMenu(uniqueIdentifier: identifier)
            }
        }

        /// A row's menu, found by its identifier in whichever window has it:
        /// pressing the back window's clicks that one.
        @Test func aRowsPressOpensItsOwnMenu() async throws {
            try await withVelasPress { clicks in
                let b = try await host(RowMenu(identifier: "row-b").padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { b.close() }
                let a = try await host(RowMenu(identifier: "row-a").padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { a.close() }
                let inA = try #require(MenuPress.element("row-a", in: a.window))
                let inB = try #require(MenuPress.element("row-b", in: b.window))
                let actions = try #require(menu("row-b", in: b.window)).actions
                #expect(actions.contains(NSAccessibility.Action.press.rawValue), "Press, actions: \(actions)")

                #expect(inB.accessibilityPerformPress?() == true)
                try await waitUntil { !clicks.all.isEmpty }
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: inB, in: b.window), "on B's menu")
                #expect(!clicks.click(0, on: inA, in: a.window))
            }
        }

        /// An identifier that isn't unique after all (two windows have it)
        /// opens neither menu.
        @Test func aRowsPressWithTwinsOpensNothing() async throws {
            try await withVelasPress { clicks in
                let a = try await host(RowMenu(identifier: "row-twin").padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { a.close() }
                let b = try await host(RowMenu(identifier: "row-twin").padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { b.close() }
                let c = try await host(RowMenu(identifier: "row-single").padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { c.close() }
                let inA = try #require(MenuPress.element("row-twin", in: a.window))
                let inC = try #require(MenuPress.element("row-single", in: c.window))

                // The twin's press, then the single one's: by the time that
                // menu's clicked, the twin's press has been answered, with
                // nothing.
                _ = inA.accessibilityPerformPress?()
                #expect(inC.accessibilityPerformPress?() == true)
                try await waitUntil { !clicks.all.isEmpty }
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: inC, in: c.window), "only the single one's")
                #expect(clicks.shown.isEmpty)
            }
        }

        /// A menu whose window has gone opens nothing, though another window
        /// has the same menu.
        @Test func pressNeverOpensAnotherWindowsMenu() async throws {
            try await withVelasPress { clicks in
                let a = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { a.close() }
                let b = try await host(SidebarAddMenu().padding(), size: CGSize(width: 120, height: 80), inFront: true)
                defer { b.close() }
                let inA = try #require(MenuPress.element("sidebar-add-menu", in: a.window))
                let inB = try #require(MenuPress.element("sidebar-add-menu", in: b.window))
                b.window.orderOut(nil)

                // B's press, then A's: by the time A's menu's clicked, B's
                // press has been answered, with nothing.
                _ = inB.accessibilityPerformPress?()
                #expect(inA.accessibilityPerformPress?() == true)
                try await waitUntil { !clicks.all.isEmpty }
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: inA, in: a.window), "only A's, pressed in A")
                #expect(clicks.shown.isEmpty)
            }
        }

        // MARK: Where the click goes

        /// A row's menu in a view with a context menu of its own, as a
        /// message's is: the Press clicks the menu, whose Show Menu on macOS
        /// 26 would show the view's context menu instead (#212).
        @Test func pressClicksAMenuInAViewWithAContextMenu() async throws {
            try await withVelasPress { clicks in
                let view = HStack { RowMenu(identifier: "row-in-context") }
                    .padding()
                    .contextMenu { Button("Reply") {} }
                let hosted = try await host(view, size: CGSize(width: 120, height: 80), inFront: true)
                defer { hosted.close() }
                let element = try #require(MenuPress.element("row-in-context", in: hosted.window))

                #expect(element.accessibilityPerformPress?() == true)
                try await waitUntil { !clicks.all.isEmpty }
                #expect(clicks.click(0, on: element, in: hosted.window), "on the menu")
            }
        }

        /// A menu out of its window's sight, or under another control,
        /// isn't clicked, where the click would land on something else: its
        /// own Show Menu shows it.
        @Test func aMenuOutOfSightIsShownNotClicked() async throws {
            try await withVelasPress { clicks in
                let outside = try await host(
                    RowMenu(identifier: "row-outside").offset(x: 400), size: CGSize(width: 120, height: 80), inFront: true
                )
                defer { outside.close() }
                let covered = try await host(
                    ZStack {
                        RowMenu(identifier: "row-covered")
                        Button("Cover") {}.buttonStyle(.plain).frame(width: 60, height: 60).background(.background)
                    },
                    size: CGSize(width: 120, height: 80), inFront: true
                )
                defer { covered.close() }
                // In the window, but scrolled out of its list's sight.
                let scrolled = try await host(
                    VStack(spacing: 0) {
                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear.frame(height: 120)
                                RowMenu(identifier: "row-scrolled")
                            }
                        }
                        .frame(height: 60)
                        Spacer()
                    },
                    size: CGSize(width: 120, height: 300), inFront: true
                )
                defer { scrolled.close() }
                let out = try #require(MenuPress.element("row-outside", in: outside.window))
                let under = try #require(MenuPress.element("row-covered", in: covered.window))
                let away = try #require(MenuPress.element("row-scrolled", in: scrolled.window))

                #expect(MenuPress.openMenu(uniqueIdentifier: "row-outside"), "out of the window")
                #expect(MenuPress.openMenu(uniqueIdentifier: "row-covered"), "under the Cover button")
                #expect(MenuPress.openMenu(uniqueIdentifier: "row-scrolled"), "scrolled away")
                #expect(clicks.all.isEmpty)
                #expect(clicks.shown.count == 3)
                #expect(clicks.shown(0, is: out))
                #expect(clicks.shown(1, is: under))
                #expect(clicks.shown(2, is: away))
            }
        }
    }
}
