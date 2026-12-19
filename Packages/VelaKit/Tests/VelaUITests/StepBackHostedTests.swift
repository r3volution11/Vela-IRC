// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// The Mac's main window making room for the conversation
    /// (`navigation.whenNoRoom`, `PaneDefaults`): in a window too narrow
    /// for the sidebar, a readable conversation and the member list, the
    /// list starts hidden; shown, the sidebar steps back to its rail, whose
    /// sidebar button brings it forward and hides the list. Keep Both Open,
    /// the Mac's default, leaves the window as it was.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("The sidebar stepping back, hosted", .serialized)
    struct StepBackHostedTests {
        /// The Mac's 200-point sidebar, a 300-point conversation (13-point
        /// text) and a 170-point member list, with their edges, need 672
        /// points.
        private static let narrow = CGSize(width: 660, height: 560)

        private func has(_ hosted: KeyboardHostedWindow, _ label: String) -> Bool {
            hosted.accessibilityFrames()[label] != nil
        }

        /// Waits for the window to show what `condition` says.
        private func shows(_ hosted: KeyboardHostedWindow, _ condition: @escaping () -> Bool) async -> Bool {
            await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return condition()
            }
        }

        @Test func makingRoomTheSidebarStepsBackInANarrowWindow() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: Self.narrow, configure: { app in
                app.settings[.navigationWhenNoRoom] = .makeRoom
            })
            defer { hosted.close() }
            let settings = hosted.app.settings
            #expect(await shows(hosted) { has(hosted, "Sidebar width") && !has(hosted, "Member list width") },
                    "no room, and no choice: the member list starts hidden")
            #expect(!settings.memberListShown, "and the title bar's button says so")

            settings.memberListShown = true
            #expect(await shows(hosted) {
                has(hosted, "Member list width") && has(hosted, "Show Sidebar") && !has(hosted, "Sidebar width")
            }, "shown, the sidebar steps back to its rail")
            let button = try #require(hosted.accessibilityFrames()["Show Sidebar"])
            #expect(button.maxX <= SidebarMetrics.railWidth, "in the strip: \(button)")
            #expect(PaneRoom.shared.sidebarSteppedBack)

            try await hosted.click("Show Sidebar")
            #expect(await shows(hosted) {
                has(hosted, "Sidebar width") && !has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "the sidebar forward, the list hidden")
            #expect(settings.isSet(.memberListVisible) && !settings[.memberListVisible], "a choice, saved")
        }

        /// ⌥⌘1 and F6 move the focus to the sidebar; one that's stepped back
        /// comes forward for it, as its sidebar button brings it.
        @Test func theKeyboardFocusBringsTheSidebarForward() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: Self.narrow, configure: { app in
                app.settings[.navigationWhenNoRoom] = .makeRoom
                app.settings[.memberListVisible] = true
            })
            defer { hosted.close() }
            let settings = hosted.app.settings
            #expect(await shows(hosted) { has(hosted, "Show Sidebar") && !has(hosted, "Sidebar width") },
                    "a saved shown list wins, and the sidebar steps back")

            hosted.uiState.focus(.navigation)
            try await hosted.settle()
            #expect(await shows(hosted) {
                has(hosted, "Sidebar width") && !has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "the sidebar forward, the list hidden")
            #expect(!settings[.memberListVisible])
            #expect(await shows(hosted) { hosted.uiState.focusedArea == .navigation }, "and the focus in it")
        }

        @Test func keepingBothOpenNothingStepsBack() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: Self.narrow)
            defer { hosted.close() }
            #expect(hosted.app.settings[.navigationWhenNoRoom] == .keepBoth, "the Mac's default")
            #expect(await shows(hosted) { has(hosted, "Sidebar width") && has(hosted, "Member list width") },
                    "both lists, and the conversation narrower")
            #expect(!has(hosted, "Show Sidebar"))
        }

        @Test func withRoomNothingChanges() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { app in
                app.settings[.navigationWhenNoRoom] = .makeRoom
            })
            defer { hosted.close() }
            #expect(await shows(hosted) { has(hosted, "Sidebar width") && has(hosted, "Member list width") })
            #expect(!has(hosted, "Show Sidebar"))
        }
    }
}
