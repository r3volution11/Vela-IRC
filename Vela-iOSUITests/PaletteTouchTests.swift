// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The command palette by touch on iPhone: touch and hold the
/// conversation's name for Commands…, each command with what it does, and a
/// setting's choices.
@MainActor
final class PaletteTouchTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Settings from the conversation's name, which every layout has: with
    /// tabs or Focus there's no sidebar, and so no gear.
    func testSettingsFromTheConversationsName() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20))

        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.press(forDuration: 1.2)
        let settings = app.buttons["Settings…"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings… in the name's menu")
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings, open")
    }

    func testCommandsFromTheConversationsName() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20))

        // The title is one element with the member count: "#vela, 42 members".
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.press(forDuration: 1.2)
        let commands = app.buttons["Commands…"]
        XCTAssertTrue(commands.waitForExistence(timeout: 5), "Commands… in the name's menu")
        XCTAssertTrue(app.buttons["Go to Conversation…"].exists)
        commands.tap()

        XCTAssertTrue(app.textFields["Search or Commands"].waitForExistence(timeout: 5), "the palette, without a keyboard")
        shot("palette")

        // A description is searched too: "people" finds the member list.
        app.textFields["Search or Commands"].tap()
        app.textFields["Search or Commands"].typeText("people")
        let members = button(app, containing: "Toggle Member List")
        XCTAssertTrue(members.waitForExistence(timeout: 5))
        XCTAssertTrue(members.label.contains("Shows or hides the people in the channel"), "VoiceOver reads what it does: \(members.label)")
        shot("palette search")
    }

    /// While the palette is open, VoiceOver stays in it: the conversation
    /// behind is hidden, and comes back when the palette closes.
    func testTheConversationIsHiddenBehindThePalette() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--palette", "commands"]
        app.launch()
        XCTAssertTrue(app.textFields["Search or Commands"].waitForExistence(timeout: 20))
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'reads the release notes'")).firstMatch
        XCTAssertFalse(message.exists, "a message behind the palette")

        // A tap outside the palette closes it.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)).tap()
        XCTAssertTrue(app.textFields["Search or Commands"].waitForNonExistence(timeout: 5), "the palette, closed")
        XCTAssertTrue(message.waitForExistence(timeout: 5), "the message, back")
    }

    func testASettingsChoiceListsItsValues() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--palette", "commands"]
        app.launch()
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("clock format")
        let clock = button(app, containing: "Messages: Clock Format")
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        clock.tap()

        let hours24 = button(app, containing: "24-Hour")
        XCTAssertTrue(hours24.waitForExistence(timeout: 5), "the clock's values")
        XCTAssertTrue(button(app, containing: "12-Hour").exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS 'current'")).count, 1, "the one in effect")
        shot("setting choices")
    }
}
