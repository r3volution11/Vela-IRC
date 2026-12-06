// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Messages on iPhone: the long-press menu (reactions, Reply, Select Text,
/// links) and the keyboard following the conversation.
@MainActor
final class MessageTouchTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    /// wren's mention of you in the demo channel.
    private var message: XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'"))
            .firstMatch
    }

    private func openMenu() {
        XCTAssertTrue(message.waitForExistence(timeout: 10), "the message")
        message.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5), "the message's menu")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testLongPressOffersReactionsAndSelectText() {
        openMenu()
        shot("menu")
        XCTAssertTrue(app.buttons["More Reactions"].exists, "the whole picker, after your most used")
        // The palette names each by its emoji.
        let reactions = app.buttons.allElementsBoundByIndex.filter { button in
            button.label.unicodeScalars.first?.properties.isEmojiPresentation == true
        }
        XCTAssertGreaterThanOrEqual(reactions.count, 3, "your most used reactions")
        XCTAssertTrue(app.buttons["Copy Text"].exists)
        XCTAssertTrue(app.buttons["Select Text"].exists)
    }

    func testMoreReactionsOpensThePickerBesideTheMessage() {
        openMenu()
        app.buttons["More Reactions"].tap()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] 'Search emoji'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the reaction picker")
        shot("picker")
        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.exists, "a popover, not a sheet")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(popover.frame.height, window.height * 0.7, "the conversation still showing")
        XCTAssertTrue(window.contains(popover.frame), "all of it on screen")
        // Picking one reacts and closes it.
        let thumbsUp = popover.buttons["👍"].firstMatch
        if thumbsUp.exists {
            thumbsUp.tap()
            XCTAssertTrue(popover.waitForNonExistence(timeout: 5), "closed after a pick")
        }
    }

    func testSelectTextShowsTheMessageToSelectFrom() {
        openMenu()
        app.buttons["Select Text"].tap()
        let text = app.textViews["selectable message"]
        XCTAssertTrue(text.waitForExistence(timeout: 5), "the message's text")
        XCTAssertTrue((text.value as? String ?? "").contains("can you review the sidebar rail PR"))
        shot("select text")
        // Part of it selects: a double tap picks a word, with the
        // system's menu for it.
        text.doubleTap()
        XCTAssertTrue(app.menuItems["Copy"].waitForExistence(timeout: 5) || app.buttons["Copy"].waitForExistence(timeout: 1), "Copy for the selection")
        shot("selected")
        app.buttons["Done"].tap()
        XCTAssertTrue(text.waitForNonExistence(timeout: 5))
    }

    func testReplyBringsUpTheKeyboard() {
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        openMenu()
        app.buttons["Reply"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keyboard, to write the reply")
    }

    func testDraggingTheConversationDownPutsTheKeyboardAway() {
        app.textViews["composer"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "the on-screen keyboard")
        shot("keyboard")
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "the keyboard went with the drag")
        shot("after drag")
    }
}
