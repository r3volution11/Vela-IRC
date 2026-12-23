// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// What's typed in Settings stays as typed (#106): the on-screen keyboard
/// started "r3v" with a capital, so a highlight word was saved as "R3v".
///
/// Typed by tapping the on-screen keyboard's keys, as a person would:
/// `typeText` types exactly what it's given, so it never shows the bug.
/// "r3v" is the maintainer's probe: an empty field starts the keyboard
/// shifted unless the field says not to capitalize.
@MainActor
final class SettingsTypingTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Settings → Notifications: a highlight word is added as typed, and
    /// its apostrophe stays straight: a curly one never matches what IRC
    /// sends.
    func testHighlightWordKeepsWhatsTyped() {
        let app = launch(["--settings-pane", "notifications"])
        let field = app.textFields["New highlight word"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), "the highlight word field")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        dismissKeyboardTips(app)

        tapKeys("r3v", in: app)
        XCTAssertEqual(field.value as? String, "r3v", "typed without a capital")
        app.buttons["Add highlight word"].tap()

        let added = app.buttons.matching(NSPredicate(format: "label == %@", "r3v")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5), "the word listed as typed")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", "R3v")).firstMatch.exists, "not capitalized")

        field.tap()
        tapKeys("it's", in: app)
        XCTAssertEqual(field.value as? String, "it's", "a straight apostrophe")
    }

    /// The network editor: a username is saved as typed, and reads so when
    /// the network is opened again. The perform box keeps its quotes
    /// straight, as commands need.
    func testNetworkEditorKeepsWhatsTyped() {
        let app = launch(["--settings-pane", "networks"])
        openEditor("Libera.Chat", in: app)

        let username = app.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 5), "the Username field")
        username.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        dismissKeyboardTips(app)
        // The demo's networks keep no username of their own.
        XCTAssertEqual(username.value as? String ?? "", username.placeholderValue ?? "", "an empty field")

        tapKeys("r3v", in: app)
        XCTAssertEqual(username.value as? String, "r3v", "typed without a capital")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Edit “Libera.Chat”"].waitForNonExistence(timeout: 5), "saved")

        openEditor("Libera.Chat", in: app)
        XCTAssertTrue(username.waitForExistence(timeout: 5))
        XCTAssertEqual(username.value as? String, "r3v", "saved as typed")

        let perform = app.textViews["Perform commands"]
        XCTAssertTrue(perform.waitForExistence(timeout: 5), "the perform box")
        perform.tap()
        tapKeys("it's", in: app)
        XCTAssertEqual(perform.value as? String, "it's", "a straight apostrophe")
    }

    /// A field for a sentence still starts with a capital, as the
    /// keyboard has it: Settings → Networks → Kick reason.
    func testKickReasonStillStartsWithACapital() {
        let app = launch(["--settings-pane", "networks"])
        let reason = app.textFields["Kick reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 20), "the Kick reason field")
        reason.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        dismissKeyboardTips(app)

        tapKeys("bye", in: app)
        XCTAssertEqual(reason.value as? String, "Bye")
    }

    // MARK: Helpers

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        return app
    }

    /// Settings → Networks, the network's editor: a double tap on its row.
    private func openEditor(_ name: String, in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "the \(name) row")
        row.doubleTap()
        XCTAssertTrue(app.staticTexts["Edit “\(name)”"].waitForExistence(timeout: 5), "the network editor")
    }

    /// The keyboard's first-use cards ("slide to type" and the like).
    private func dismissKeyboardTips(_ app: XCUIApplication) {
        for label in ["Continue", "OK", "Not Now"] {
            let button = app.buttons[label]
            if button.exists, button.isHittable { button.tap() }
        }
    }

    private func key(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.keyboards.firstMatch.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tapKeys(_ string: String, in app: XCUIApplication) {
        for character in string {
            tapKey(character, in: app)
        }
    }

    /// Taps the key for `character`, switching between the letters and the
    /// numbers (and punctuation) as needed. A shifted keyboard shows its letters as capitals,
    /// and tapping one types it so: that's the bug this looks for.
    private func tapKey(_ character: Character, in app: XCUIApplication) {
        let ids = [String(character), String(character).uppercased()]
        if ids.contains(where: { tryTap($0, in: app) }) { return }
        for _ in 0..<3 {
            key("more", in: app).tap()  // letters ↔ numbers
            if ids.contains(where: { tryTap($0, in: app) }) { return }
        }
        XCTFail("no key for \(String(character).debugDescription)")
    }

    private func tryTap(_ identifier: String, in app: XCUIApplication) -> Bool {
        let element = key(identifier, in: app)
        guard element.exists, element.isHittable else { return false }
        element.tap()
        return true
    }
}
