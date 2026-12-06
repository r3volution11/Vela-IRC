// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The network editor on iPhone.
@MainActor
final class NetworkEditorTests: XCTestCase {
    /// The port takes the number pad, and keeps only digits.
    func testPortUsesTheNumberPadAndKeepsDigits() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--no-networks", "--add-network"]
        app.launch()

        let port = app.textFields.matching(NSPredicate(format: "placeholderValue == '6697'")).firstMatch
        XCTAssertTrue(port.waitForExistence(timeout: 20), "the Port field")
        port.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "the on-screen keyboard")
        XCTAssertTrue(keyboard.keys["5"].exists, "a number pad")
        XCTAssertFalse(keyboard.keys["q"].exists, "not the letters")

        // Typed text skips the keyboard, so letters reach the field's filter.
        port.typeText(XCUIKeyboardKey.delete.rawValue + String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        port.typeText("66a9 7x9")
        XCTAssertEqual(port.value as? String, "66979")

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "Done above the number pad")
        app.buttons["Done"].tap()
        XCTAssertFalse(keyboard.waitForExistence(timeout: 2) && keyboard.isHittable, "Done puts the keyboard away")
    }
}
