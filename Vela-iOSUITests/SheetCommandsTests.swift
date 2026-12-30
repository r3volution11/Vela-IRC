// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: while a sheet is over the
/// conversation, the menu's commands for the conversation wait for it to
/// close. With a Recap open, ⌥⌘2 put the keys in the messages behind it,
/// so Esc didn't close it; ⇧⌘] went on to another conversation out of
/// sight; and ⌘P opened Go to Conversation under it, which took the keys.
/// Runs on an iPad or an iPhone Simulator.
@MainActor
final class SheetCommandsTests: XCTestCase {
    private var app: XCUIApplication!

    private var composer: XCUIElement { app.textViews["composer"] }

    /// The Recap's Share as Markdown, while it's open.
    private var recap: XCUIElement { app.buttons["Share as Markdown"] }

    private func launch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        app.prepareForKeyboardShortcuts()
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }

    /// ⇧⌘R, done writing (while it writes, ⌘. stops it).
    private func openARecap() {
        launch()
        app.typeKey("r", modifierFlags: [.command, .shift])
        XCTAssertTrue(recap.waitForExistence(timeout: 10), "the Recap sheet, from ⇧⌘R")
        XCTAssertTrue(app.buttons["Stop"].waitForNonExistence(timeout: 30), "the Recap, done writing")
    }

    /// Esc closes the Recap. The Simulator's own never reaches the app; iOS
    /// takes ⌘. as Esc.
    private func expectEscToCloseTheRecap(after command: String, file: StaticString = #filePath, line: UInt = #line) {
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(recap.waitForNonExistence(timeout: 10), "Esc closed the Recap, after \(command)", file: file, line: line)
    }

    /// ⌥⌘2 leaves the keys with the Recap, and the message box has them
    /// back once it closes, with no message selected.
    func testFocusMessagesWaitsForTheRecap() {
        openARecap()
        let messages = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Messages'")).firstMatch
        app.typeKey("2", modifierFlags: [.option, .command])
        expectEscToCloseTheRecap(after: "⌥⌘2")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        let selected = (messages.value as? String) ?? ""
        XCTAssertTrue(selected.isEmpty, "no message selected behind the Recap (\(selected))")
    }

    /// ⇧⌘] doesn't go on to another conversation behind the Recap.
    func testNextTabWaitsForTheRecap() {
        openARecap()
        let conversation = composer.label
        app.typeKey("]", modifierFlags: [.command, .shift])
        expectEscToCloseTheRecap(after: "⇧⌘]")
        XCTAssertEqual(composer.label, conversation, "the same conversation, behind the Recap")
    }

    /// ⌘P doesn't open Go to Conversation under the Recap.
    func testGoToConversationWaitsForTheRecap() {
        openARecap()
        app.typeKey("p", modifierFlags: .command)
        expectEscToCloseTheRecap(after: "⌘P")
        XCTAssertFalse(app.textFields["Go to Conversation"].exists, "no Go to Conversation, from under the Recap")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }

    /// Once the Recap has closed, the same keys work again.
    func testTheCommandsWorkOnceTheRecapCloses() {
        openARecap()
        let conversation = composer.label
        expectEscToCloseTheRecap(after: "nothing")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        app.typeKey("]", modifierFlags: [.command, .shift])
        expectation(for: NSPredicate(format: "label != %@", conversation), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
