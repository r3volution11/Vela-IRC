// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
import VelaTestKit
@testable import VelaUI

/// Bringing Vela to the front (a global shortcut, ⌘Tab) puts the focus in
/// the message box, unless it's in another text field or a list you're going
/// through with the keyboard.
@MainActor
@Suite("Focus when Vela comes to the front")
struct ActivationFocusTests {
    @Test func nothingFocusedOrAClickedThingGivesWay() {
        #expect(ActivationFocus.movesToMessageBox(from: nil))
        #expect(ActivationFocus.movesToMessageBox(from: NSWindow()))
        #expect(ActivationFocus.movesToMessageBox(from: NSButton()))
        #expect(ActivationFocus.movesToMessageBox(from: NSView()))
        // Selected message text.
        let selectable = NSTextView()
        selectable.isEditable = false
        selectable.isSelectable = true
        #expect(ActivationFocus.movesToMessageBox(from: selectable))
    }

    @Test func textFieldsAndKeyboardListsKeepIt() {
        #expect(!ActivationFocus.movesToMessageBox(from: ComposerNSTextView()))
        // A text field's editor (the command palette, search).
        let editor = NSTextView()
        editor.isEditable = true
        #expect(!ActivationFocus.movesToMessageBox(from: editor))
        #expect(!ActivationFocus.movesToMessageBox(from: KeyboardFocusView()))
        #expect(!ActivationFocus.movesToMessageBox(from: MessageKeyView()))
        #expect(!ActivationFocus.movesToMessageBox(from: ActivityKeyView()))
    }
}

extension LinkSelectionTests {
    /// In the main window. Nested in the serialized `LinkSelectionTests` with
    /// the other suites that use offscreen windows.
    @MainActor
    @Suite("Focus when Vela comes to the front, hosted", .serialized)
    struct ActivationFocusHostedTests {
        @Test func theMessageBoxTakesTheFocusBack() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            // Left on nothing in particular (e.g. after a click on a message).
            hosted.window.makeFirstResponder(nil)
            #expect(!hosted.messageBoxHasFocus)

            ActivationFocus.settle(hosted.window, uiState: hosted.uiState)
            #expect(await RunningDeadline.wait(timeout: .seconds(3)) { hosted.messageBoxHasFocus })
        }

        @Test func theSidebarKeepsTheKeyboardFocus() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            hosted.uiState.focus(.navigation)
            try await hosted.settle()
            #expect(hosted.focusedArea != nil)

            ActivationFocus.settle(hosted.window, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(hosted.focusedArea != nil, "\(String(describing: hosted.window.firstResponder))")
            #expect(hosted.uiState.focusedArea == .navigation)
        }
    }
}
