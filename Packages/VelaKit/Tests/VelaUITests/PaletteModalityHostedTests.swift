// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
import VelaIntents
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// While the command palette or Search or Commands is open on the Mac,
    /// VoiceOver stays in it: the sidebar, the conversation and the member
    /// list behind it are hidden from accessibility, and come back when it
    /// closes. The keyboard focus is in its field all the same.
    ///
    /// On the Mac, the panels' `isModal` trait does this by itself
    /// (`CommandPaletteView`, `CommandFieldOverlay`): SwiftUI leaves the
    /// window behind out of the accessibility tree, so `MainWindowView`
    /// doesn't hide it as iPhone's `MobileRootView` must (an
    /// `.accessibilityHidden` there also made Apple's audit find the
    /// window's content outside its window). This guards that the trait
    /// keeps doing it. (iPhone's is `PaletteTouchTests`.) Nested in the
    /// serialized `LinkSelectionTests` with the other suites that use
    /// offscreen windows.
    @MainActor
    @Suite("The window behind the palette and search, hosted", .serialized)
    struct PaletteModalityHostedTests {
        /// What VoiceOver can reach in the window: the elements' labels, and
        /// whether the message box is among them.
        private struct Reachable {
            var labels: [String] = []
            var hasMessageBox = false

            /// The sidebar, the member list and the conversation's title
            /// bar, by an element of each (the demo's #vela).
            var behind: [String] { ["Libera.Chat", "Members of #vela", "#vela, 10 members"].filter(labels.contains) }
        }

        private func reachable(in hosted: KeyboardHostedWindow) -> Reachable {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found = Reachable()
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                if object is ComposerNSTextView { found.hasMessageBox = true }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { found.labels.append(label) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return found
        }

        /// What VoiceOver can reach once it's `condition` (or as it is after
        /// two seconds).
        private func reachable(in hosted: KeyboardHostedWindow, until condition: (Reachable) -> Bool) async throws -> Reachable {
            var found = reachable(in: hosted)
            for _ in 0..<40 where !condition(found) {
                try await Task.sleep(for: .milliseconds(50))
                found = reachable(in: hosted)
            }
            return found
        }

        @Test func theWindowBehindThePaletteIsHidden() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            let before = try await reachable(in: hosted) { $0.behind.count == 3 && $0.hasMessageBox }
            #expect(before.behind.count == 3, "\(before.labels)")
            #expect(before.hasMessageBox)

            hosted.uiState.commandPalette = .commands
            try await hosted.settle()
            let open = try await reachable(in: hosted) { $0.labels.contains("Command Palette") && $0.behind.isEmpty }
            #expect(open.labels.contains("Command Palette"), "\(open.labels)")
            #expect(open.behind.isEmpty, "behind the palette: \(open.labels)")
            #expect(!open.hasMessageBox, "the message box, behind the palette")
            // The keyboard is in the palette's field.
            #expect(await RunningDeadline.wait(timeout: .seconds(3)) { hosted.fieldEditorHasFocus },
                    "\(String(describing: hosted.window.firstResponder))")

            hosted.uiState.commandPalette = nil
            try await hosted.settle()
            let closed = try await reachable(in: hosted) { $0.behind.count == 3 && $0.hasMessageBox }
            #expect(closed.behind.count == 3, "back: \(closed.labels)")
            #expect(closed.hasMessageBox, "the message box, back")
            #expect(!closed.labels.contains("Command Palette"))
        }

        /// Search or Commands, searching: the field you type in and its
        /// results are one container VoiceOver stays in.
        @Test func theWindowBehindSearchIsHidden() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())

            CommandField.openSearch(MessageSearchRequest(query: "release"), uiState: hosted.uiState)
            try await hosted.settle()
            let open = try await reachable(in: hosted) { found in
                found.labels.contains("Search or Commands") && found.behind.isEmpty
                    && found.labels.contains { $0.hasPrefix("nadia, reads the release notes") }
            }
            #expect(open.labels.contains("Search or Commands"), "\(open.labels)")
            #expect(open.behind.isEmpty, "behind search: \(open.labels)")
            #expect(!open.hasMessageBox, "the message box, behind search")
            // Its results are within reach.
            #expect(open.labels.contains { $0.hasPrefix("nadia, reads the release notes") }, "\(open.labels)")
            #expect(await RunningDeadline.wait(timeout: .seconds(3)) { hosted.fieldEditorHasFocus },
                    "\(String(describing: hosted.window.firstResponder))")

            CommandField.close(uiState: hosted.uiState)
            try await hosted.settle()
            let closed = try await reachable(in: hosted) { $0.behind.count == 3 && $0.hasMessageBox }
            #expect(closed.behind.count == 3, "back: \(closed.labels)")
            #expect(closed.hasMessageBox, "the message box, back")
        }
    }
}
