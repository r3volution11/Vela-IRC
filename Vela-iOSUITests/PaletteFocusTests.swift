// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The command palette by touch, with no keyboard attached as it opens:
/// after a command, the on-screen keyboard its field brought up goes away
/// with it, rather than staying up for the message box. A command that's
/// for typing still brings it up. With a keyboard, the message box gets
/// the keys back, as on the Mac.
@MainActor
final class PaletteFocusTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// The demo, with the palette open (unless `palette` is false).
    private func launch(palette: Bool = true) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + (palette ? ["--palette", "commands"] : [])
        app.launch()
        self.app = app
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var keyboard: XCUIElement { app.keyboards.firstMatch }

    /// Searched for on the on-screen keyboard, then tapped.
    private func run(_ query: String, _ label: String) {
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 30), "the palette")
        XCTAssertFalse(keyboard.exists, "no keyboard as the palette opens")
        field.tap()
        field.typeText(query)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the on-screen keyboard, for the palette's field")
        let command = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 10), label)
        command.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
    }

    func testACommandLeavesTheKeyboardDown() {
        launch()
        run("text bigger", "Text: Bigger")
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "the keyboard, gone with the palette")
        // And it stays down: the message box doesn't take the focus late.
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            XCTAssertFalse(keyboard.exists, "the keyboard, up again for the message box")
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        shot("after a command")
    }

    func testFocusMessageBoxBringsUpTheKeyboard() {
        launch()
        run("focus message box", "Go: Focus Message Box")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the keyboard, for the message box")
        let composer = app.textViews["composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        shot("message box")
    }

    /// ⇧⌘P, a few letters typed, a command: the keys go back to the
    /// message box, and the next letter goes in. (In the Simulator,
    /// GameController never sees the keys XCUITest types as a keyboard:
    /// ⇧⌘P itself says there's one.)
    func testWithAKeyboardTheMessageBoxGetsTheKeysBack() {
        let field = openWithTheKeyboard()
        for key in "bigger" { app.typeKey(String(key), modifierFlags: []) }
        let command = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Text: Bigger'")).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 10), "Text: Bigger")
        command.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
        expectTheKeysInTheMessageBox()
    }

    /// ⇧⌘P, then Esc (⌘. in the Simulator) with no command run: the keys
    /// go back to the message box too.
    func testWithAKeyboardEscGivesTheKeysBack() {
        let field = openWithTheKeyboard()
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
        expectTheKeysInTheMessageBox()
    }

    /// The demo with the keys in the message box, then ⇧⌘P: the field,
    /// once it has the keys.
    private func openWithTheKeyboard() -> XCUIElement {
        launch(palette: false)
        app.prepareForKeyboardShortcuts()
        app.typeKey("p", modifierFlags: [.command, .shift])
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the palette")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
        return field
    }

    /// The message box has the keys, and a letter typed goes in (as "J",
    /// starting a sentence). The Simulator shows its on-screen keyboard
    /// whenever a field takes the keys, whatever was typed, so it isn't
    /// checked here.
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
