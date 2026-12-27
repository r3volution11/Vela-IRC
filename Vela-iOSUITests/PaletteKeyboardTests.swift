// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The palette from the keyboard on iPhone and iPad: ⌘P (Go to
/// Conversation) and ⌃⌘T (Select Theme) open it with the keys in its
/// field, so typing filters the list, and closing it gives them back to
/// the message box, as on the Mac. (In the Simulator, GameController never
/// sees the keys XCUITest presses as a keyboard: the shortcut itself says
/// there's one.) Opened by touch, the on-screen keyboard stays down.
@MainActor
final class PaletteKeyboardTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ settings: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + settings.flatMap { ["--set", $0] }
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func type(_ text: String) {
        for character in text { app.typeKey(String(character), modifierFlags: []) }
    }

    /// ⌘P, a few letters: the field has them and the list finds #swift.
    /// Esc (⌘. in the Simulator) closes it, and the message box has the
    /// keys again.
    func testCommandPTakesTheKeys() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("p", modifierFlags: .command)
        let field = app.textFields["Go to Conversation"]
        expectTheKeys(in: field)
        type("swif")
        expectation(for: NSPredicate(format: "value ==[c] 'swif'"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
        let swift = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift'")).firstMatch
        XCTAssertTrue(swift.waitForExistence(timeout: 10), "#swift, found")
        shot("go to conversation")
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
        expectTheKeysInTheMessageBox()
    }

    /// ⌃⌘T, a few letters, and the theme already in use: the palette
    /// closes, and the message box has the keys again.
    func testSelectThemeTakesTheKeysAndGivesThemBack() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("t", modifierFlags: [.control, .command])
        let field = app.textFields["Select Theme"]
        expectTheKeys(in: field)
        type("night")
        let theme = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Vela Night'")).firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 10), "Vela Night, found")
        theme.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
        expectTheKeysInTheMessageBox()
    }

    /// Go to Conversation by touch, from the conversation's name in the
    /// Focus layout: the field doesn't take the keys, so the on-screen
    /// keyboard doesn't come up over the list.
    func testByTouchTheKeyboardStaysDown() {
        launch(["navigation.style=focus"])
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the conversation's name")
        title.tap()
        XCTAssertTrue(app.textFields["Go to Conversation"].waitForExistence(timeout: 10), "Go to Conversation")
        let keyboard = app.keyboards.firstMatch
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            XCTAssertFalse(keyboard.exists, "the on-screen keyboard, up for the palette's field")
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
    }

    private func expectTheKeys(in field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the palette")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
    }

    /// The message box has the keys, and a letter typed goes in (as "J",
    /// starting a sentence).
    private func expectTheKeysInTheMessageBox() {
        let composer = app.textViews["composer"]
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        let before = (composer.value as? String) ?? ""
        app.typeKey("j", modifierFlags: [])
        expectation(for: NSPredicate(format: "value ==[c] %@", before + "j"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
