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

        /// With the window sizes off, as with `--window-sizes off` (on, a
        /// 660-point window is Medium, whose rail by the member list
        /// `aMediumWindowHasTheRailByTheMemberList` checks, and Keep Both
        /// Lists Open set wins over it, `keepBothListsOpenWinsOverTheRail`).
        @Test func keepingBothOpenNothingStepsBack() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: Self.narrow, windowSizes: WindowSizes(isActive: false))
            defer { hosted.close() }
            #expect(hosted.app.settings[.navigationWhenNoRoom] == .keepBoth, "the Mac's default")
            #expect(await shows(hosted) { has(hosted, "Sidebar width") && has(hosted, "Member list width") },
                    "both lists, and the conversation narrower")
            #expect(!has(hosted, "Show Sidebar"))
        }

        // MARK: Vela's pick for the window's size (2.7)

        /// A 740-point window with the window sizes on is Medium (57 em):
        /// the sidebar is at its rail beside the member list, though the
        /// Mac keeps both by default; Show Sidebar brings it back and hides
        /// the list, as ever; showing the list again steps it back. Those
        /// slide, as the person's own changes do. Made 1180 points wide
        /// (Wide), the whole sidebar is back with the list, at once.
        @Test func aMediumWindowHasTheRailByTheMemberList() async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 740, height: 560), reduceMotion: false, resizable: true, windowSizes: WindowSizes(isActive: true)
            )
            defer { hosted.close() }
            let settings = hosted.app.settings
            let sizes = hosted.uiState.windowSizes
            #expect(await shows(hosted) { sizes.window?.width == .medium })
            #expect(await shows(hosted) {
                has(hosted, "Member list width") && has(hosted, "Show Sidebar") && !has(hosted, "Sidebar width")
            }, "the rail by the member list")
            #expect(settings[.navigationWhenNoRoom] == .keepBoth && !settings.isSet(.navigationWhenNoRoom), "the Mac's default")
            #expect(PaneRoom.shared.sidebarSteppedBack)
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == false, "the first commit lays it out at once")

            try await hosted.click("Show Sidebar")
            #expect(await shows(hosted) {
                has(hosted, "Sidebar width") && !has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "the sidebar forward, the list hidden")
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == true, "the person's own change slides")
            settings.memberListShown = true
            #expect(await shows(hosted) { has(hosted, "Show Sidebar") && has(hosted, "Member list width") })
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == true)

            // Wide: the whole sidebar, at once.
            let commits = sizes.commitID
            hosted.window.setFrame(CGRect(origin: hosted.window.frame.origin, size: CGSize(width: 1180, height: 560)), display: true)
            #expect(await shows(hosted) {
                sizes.commitID > commits && has(hosted, "Sidebar width") && has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "the sidebar and the list")
            #expect(sizes.window?.width == .wide)
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == false, "a size's commit never slides")
            #expect(!PaneRoom.shared.sidebarSteppedBack)
        }

        /// Fit layouts to the window turned off in a 740-point window: the
        /// whole sidebar is back beside the member list at once, as 2.6
        /// lays it out (no slide: the person's switch is a size's commit,
        /// not a pane they moved), and When There's No Room for Both Lists
        /// shows its default as chosen; on again, the rail is back at once.
        @Test func turningTheSwitchOffBringsTheWholeSidebarBack() async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 740, height: 560), reduceMotion: false, windowSizes: WindowSizes(isActive: true)
            )
            defer { hosted.close() }
            let settings = hosted.app.settings
            let sizes = hosted.uiState.windowSizes
            #expect(await shows(hosted) { has(hosted, "Show Sidebar") && has(hosted, "Member list width") }, "the rail by the member list")
            #expect(NoRoomChoice.choice(in: settings) == nil, "Vela decides")

            let clock = ContinuousClock()
            let start = clock.now
            settings[.navigationFitToWindowSize] = false
            #expect(await shows(hosted) {
                has(hosted, "Sidebar width") && has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "both lists, as in 2.6")
            let off = clock.now - start
            #expect(sizes.window == nil)
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == false, "at once")
            #expect(!PaneRoom.shared.sidebarSteppedBack)
            #expect(NoRoomChoice.choice(in: settings) == settings[.navigationWhenNoRoom], "its default, as chosen")
            #expect(SettingCommands.current(of: SettingKey.navigationWhenNoRoom.descriptor, in: settings) != nil, "the palette ticks it")

            let restart = clock.now
            settings[.navigationFitToWindowSize] = true
            #expect(await shows(hosted) { has(hosted, "Show Sidebar") && has(hosted, "Member list width") && !has(hosted, "Sidebar width") },
                    "the rail again")
            let on = clock.now - restart
            #expect(sizes.window?.width == .medium)
            #expect(hosted.uiState.stepBackMotion.lastStepAnimated == false, "at once")
            print("StepBackHostedTests: Fit layouts to the window off showed the whole sidebar within \(off.formatted(.units(allowed: [.milliseconds]))), on again the rail within \(on.formatted(.units(allowed: [.milliseconds]))) (indicative only)")
        }

        /// Keep Both Lists Open on the rail's menu sets `navigation.whenNoRoom`,
        /// which then wins over Vela's pick: both lists, the conversation
        /// narrower.
        @Test func keepBothListsOpenWinsOverTheRail() async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 740, height: 560), reduceMotion: true, windowSizes: WindowSizes(isActive: true)
            )
            defer { hosted.close() }
            #expect(await shows(hosted) { has(hosted, "Show Sidebar") && has(hosted, "Member list width") })
            SidebarStepBack.keepBoth(hosted.app.settings)
            #expect(await shows(hosted) {
                has(hosted, "Sidebar width") && has(hosted, "Member list width") && !has(hosted, "Show Sidebar")
            }, "both lists")
        }

        /// Off, a 740-point window keeps both lists, as 2.6 does.
        @Test func offAMediumWindowKeepsBoth() async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 740, height: 560), reduceMotion: true, windowSizes: WindowSizes(isActive: false)
            )
            defer { hosted.close() }
            #expect(await shows(hosted) { has(hosted, "Sidebar width") && has(hosted, "Member list width") })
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
