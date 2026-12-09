// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaStore
@testable import VelaUI

extension LinkSelectionTests {
    /// Where the sidebar's buttons are, in the hosted main window: the
    /// toggle at the top, open or collapsed, with Discover beside it in the
    /// tree and under it on the rail; + at the bottom. The Mac has Settings
    /// in its app menu, so no gear.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Sidebar buttons, hosted", .serialized)
    struct SidebarButtonsHostedTests {
        private struct Element {
            let object: AnyObject
            /// In the window, whose y runs up from the bottom.
            let frame: CGRect
        }

        /// The elements in the sidebar (or the rail), `width` wide, that
        /// `matches` picks.
        private func elements(in hosted: KeyboardHostedWindow, width: CGFloat, where matches: (AnyObject) -> Bool) -> [Element] {
            let enhancedInterface = NSSelectorFromString("accessibilitySetEnhancedUserInterfaceAttribute:")
            NSApp.perform(enhancedInterface, with: NSNumber(value: true))
            defer { NSApp.perform(enhancedInterface, with: NSNumber(value: false)) }
            var found: [Element] = []
            func visit(_ object: AnyObject) {
                if matches(object) {
                    let frame = hosted.window.convertFromScreen(object.accessibilityFrame?() ?? .zero)
                    if frame.maxX <= width + 0.5 { found.append(Element(object: object, frame: frame)) }
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
            }
            visit(hosted.window)
            return found
        }

        /// What VoiceOver calls `label`, in the sidebar.
        private func elements(_ label: String, in hosted: KeyboardHostedWindow, width: CGFloat) -> [Element] {
            elements(in: hosted, width: width) { ($0.accessibilityLabel?() ?? nil) == label }
        }

        private func frame(_ label: String, in hosted: KeyboardHostedWindow, width: CGFloat) throws -> CGRect {
            let found = elements(label, in: hosted, width: width)
            try #require(found.count == 1, "\(found.count) elements called \(label)")
            return found[0].frame
        }

        /// The + menu, a menu button (its name, "Add", is its title).
        private func addMenu(in hosted: KeyboardHostedWindow, width: CGFloat) throws -> CGRect {
            let found = elements(in: hosted, width: width) { $0.accessibilityRole?() == .menuButton }
            try #require(found.count == 1, "\(found.count) menu buttons")
            return found[0].frame
        }

        @Test func theRailHasItsToggleAndDiscoverAtTheTopAndAddAtTheBottom() async throws {
            let hosted = try await KeyboardHostedWindow.show { app in
                app.settings[.sidebarCollapsed] = true
            }
            defer { hosted.close() }
            let top = hosted.window.frame.height
            let width = SidebarMetrics.railWidth
            let expand = try frame("Expand Sidebar", in: hosted, width: width)
            let discover = try frame("Discover", in: hosted, width: width)
            let add = try addMenu(in: hosted, width: width)
            // The first network's glyph and the last network's last tile.
            let libera = try #require(elements("Libera.Chat", in: hosted, width: width).first?.frame)
            let ergo = try #require(elements("#ergo", in: hosted, width: width).first?.frame)

            #expect(top - expand.maxY >= SidebarMetrics.railTopHeight - 1, "under the stacked traffic lights: \(expand)")
            #expect(expand.minY >= discover.maxY - 0.5, "the toggle, then Discover: \(expand), \(discover)")
            #expect(discover.minY > libera.maxY, "then the networks: \(discover), \(libera)")
            #expect(add.maxY < ergo.minY, "+ after them all: \(add), \(ergo)")
            #expect(add.minY < 40, "at the bottom: \(add)")
            #expect(elements("Settings", in: hosted, width: width).isEmpty, "Settings is in the Vela menu on a Mac")
            #expect(elements("Collapse Sidebar", in: hosted, width: hosted.window.frame.width).isEmpty)
        }

        @Test func theTreeHasDiscoverBesideItsToggle() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            let top = hosted.window.frame.height
            let width = SidebarMetrics.clampedWidth(hosted.app.settings[.sidebarWidth])
            let toggle = try frame("Collapse Sidebar", in: hosted, width: width)
            // One Discover: no row for it among the networks.
            let discover = try frame("Discover", in: hosted, width: width)
            let add = try addMenu(in: hosted, width: width)
            let libera = try #require(elements("Libera.Chat", in: hosted, width: width).first?.frame)

            #expect(abs(toggle.midY - discover.midY) < 1, "side by side: \(toggle), \(discover)")
            #expect(discover.minX >= toggle.maxX - 0.5, "the toggle, then Discover: \(toggle), \(discover)")
            #expect(toggle.minY >= top - SidebarMetrics.titleStripHeight, "in the title strip: \(toggle)")
            #expect(toggle.minX >= SidebarMetrics.trafficLightsWidth, "clear of the traffic lights: \(toggle)")
            #expect(libera.maxY < toggle.minY, "above the networks: \(libera)")
            #expect(add.minY < 40, "+ at the bottom: \(add)")
            #expect(elements("Settings", in: hosted, width: width).isEmpty, "Settings is in the Vela menu on a Mac")
            #expect(elements("Expand Sidebar", in: hosted, width: hosted.window.frame.width).isEmpty)
        }

        /// The narrowest sidebar has no room for the buttons beside the
        /// traffic lights: they go under them.
        @Test func aNarrowTreeKeepsItsButtonsClearOfTheTrafficLights() async throws {
            let width = SidebarMetrics.widthRange.lowerBound
            let hosted = try await KeyboardHostedWindow.show { app in
                app.settings[.sidebarWidth] = width
            }
            defer { hosted.close() }
            let top = hosted.window.frame.height
            let toggle = try frame("Collapse Sidebar", in: hosted, width: width)
            let discover = try frame("Discover", in: hosted, width: width)
            for button in [toggle, discover] {
                let besideThem = button.minX >= SidebarMetrics.trafficLightsWidth
                let underThem = button.maxY <= top - SidebarMetrics.titleStripHeight
                #expect(besideThem || underThem, "over the traffic lights: \(button)")
            }
            #expect(abs(toggle.midY - discover.midY) < 1, "still side by side: \(toggle), \(discover)")
            let libera = try #require(elements("Libera.Chat", in: hosted, width: width).first?.frame)
            #expect(libera.maxY < discover.minY, "the networks after them")
        }

        @Test(arguments: [false, true])
        func discoverIsSelectedWhileItShows(onTheRail: Bool) async throws {
            let hosted = try await KeyboardHostedWindow.show { app in
                app.settings[.sidebarCollapsed] = onTheRail
            }
            defer { hosted.close() }
            let width = onTheRail ? SidebarMetrics.railWidth : SidebarMetrics.clampedWidth(hosted.app.settings[.sidebarWidth])
            func isSelected() throws -> Bool {
                let found = elements("Discover", in: hosted, width: width)
                try #require(found.count == 1, "\(found.count) elements called Discover")
                return found[0].object.isAccessibilitySelected?() ?? false
            }
            #expect(try !isSelected())
            DiscoverActions.show(app: hosted.app, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(try isSelected())
            let swift = try #require(hosted.app.sessions.first?.buffer(named: "#swift"))
            hosted.app.select(swift)
            try await hosted.settle()
            #expect(try !isSelected(), "a conversation took its place")
        }
    }
}
