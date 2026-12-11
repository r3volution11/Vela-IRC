// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Undo on iPhone and iPad: the Undo notice after closing a conversation
/// (or leaving, removing or hiding a channel), which goes by itself after
/// a few seconds, and ⌘Z from a keyboard, which undoes it with the message
/// box taking the keys, once the message box has no typing of its own to
/// undo. Runs on an iPhone or an iPad Simulator.
///
/// The system's gestures reach the same undo manager: a shake (Device →
/// Shake in the Simulator, or `xcrun simctl spawn <device> notifyutil -p
/// com.apple.UIKit.SimulatorShake`) offers "Undo Close Conversation".
/// XCUITest can't shake, so that's checked by hand.
@MainActor
final class UndoTouchTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(keyboard: Bool = false) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
        if keyboard { app.prepareForKeyboardShortcuts() }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// marisol's conversation in the sidebar.
    private var marisol: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", "Conversation with marisol")).firstMatch
    }

    /// The Undo notice, for `message`: one element, a button.
    private func notice(_ message: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS 'Undo'", message)).firstMatch
    }

    /// Shows the sidebar where it's a panel (iPhone).
    private func showSidebar() {
        let button = app.buttons["Show Networks and Channels"]
        if button.exists, !marisol.exists { button.tap() }
    }

    /// Puts the sidebar's panel away, if it's one.
    private func hideSidebar() {
        let dim = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).firstMatch
        if dim.exists { dim.tap() }
    }

    private func closeMarisol() {
        showSidebar()
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "marisol's conversation")
        marisol.press(forDuration: 1.0)
        let close = app.buttons["Close Conversation"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "Close Conversation in its menu")
        close.tap()
        XCTAssertTrue(marisol.waitForNonExistence(timeout: 5), "closed")
    }

    func testTheUndoNoticePutsItBack() {
        launch()
        closeMarisol()
        hideSidebar()
        let undo = notice("Closed the conversation with marisol")
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "the Undo notice")
        XCTAssertTrue(undo.isHittable, "on screen, where a finger can reach it")
        shot("undo notice")

        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5), "gone once used")
        showSidebar()
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "marisol's conversation is back")
    }

    func testTheNoticeGoesByItselfAndCommandZStillUndoes() {
        launch(keyboard: true)
        closeMarisol()
        hideSidebar()
        let undo = notice("Closed the conversation with marisol")
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "the Undo notice")
        XCTAssertTrue(undo.waitForNonExistence(timeout: 12), "gone after a few seconds")

        // The message box has the keys, with no typing of its own to undo:
        // ⌘Z goes on to the window's undo.
        app.textViews["composer"].tap()
        app.typeKey("z", modifierFlags: .command)
        showSidebar()
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "⌘Z brought marisol's conversation back")
    }

    func testTypingIsUndoneFirst() {
        launch(keyboard: true)
        closeMarisol()
        hideSidebar()
        let composer = app.textViews["composer"]
        composer.tap()
        composer.typeText("hello")
        app.typeKey("z", modifierFlags: .command)
        // The typing went; the conversation is still closed.
        let deadline = Date().addingTimeInterval(3)
        while (composer.value as? String)?.contains("hello") == true, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertFalse((composer.value as? String)?.contains("hello") == true, "⌘Z undid the typing first")
        showSidebar()
        XCTAssertFalse(marisol.exists, "and left the conversation closed")
    }
}
