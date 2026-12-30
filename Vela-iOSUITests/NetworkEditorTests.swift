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
        let direct = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Directly to a Network'")).firstMatch
        XCTAssertTrue(direct.waitForExistence(timeout: 20), "the chooser")
        direct.tap()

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

    /// The full form's Presets menu has its name for VoiceOver, "Network
    /// presets", rather than its words or its icon's ("List"), and opens
    /// its menu (#220).
    func testThePresetsMenuIsNamedForVoiceOver() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--no-networks", "--add-network"]
        app.launch()
        let direct = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Directly to a Network'")).firstMatch
        XCTAssertTrue(direct.waitForExistence(timeout: 20), "the chooser")
        direct.tap()

        let presets = app.buttons["Network presets"]
        XCTAssertTrue(presets.waitForExistence(timeout: 10), "the Presets menu, by its name")
        XCTAssertFalse(app.buttons["Presets"].exists, "not by its words")
        XCTAssertFalse(app.buttons["List"].exists, "nor by its icon")
        presets.tap()
        XCTAssertTrue(app.buttons["Custom"].waitForExistence(timeout: 5), "its menu")
    }

    /// Adding asks first: through a bouncer (recommended) or directly. The
    /// bouncer's short form takes soju's address and login, and adds it.
    func testAddingAsksFirstAndTheBouncerFormAddsABouncer() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--no-networks", "--add-network"]
        app.launch()

        let bouncer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Through a Bouncer'")).firstMatch
        XCTAssertTrue(bouncer.waitForExistence(timeout: 20), "the chooser")
        XCTAssertTrue(app.buttons["What's a bouncer?"].exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "chooser"
        shot.lifetime = .keepAlways
        add(shot)

        // Directly, and back.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Directly to a Network'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Add Network"].waitForExistence(timeout: 5), "the full form")
        app.buttons["Back"].tap()
        XCTAssertTrue(bouncer.waitForExistence(timeout: 5), "back at the chooser")

        // Through a bouncer: the short form.
        bouncer.tap()
        XCTAssertTrue(app.staticTexts["Connect a Bouncer"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Identity"].exists, "only what a bouncer needs")
        let address = app.textFields.matching(NSPredicate(format: "placeholderValue == 'bouncer.example.net'")).firstMatch
        address.tap()
        address.typeText("bouncer.example.net")
        let username = app.textFields.matching(NSPredicate(format: "placeholderValue == 'username'")).firstMatch
        username.tap()
        username.typeText("ada")
        let password = app.secureTextFields.matching(NSPredicate(format: "placeholderValue == 'Password'")).firstMatch
        password.tap()
        password.typeText("hunter2")
        app.buttons["Add Bouncer"].tap()

        XCTAssertTrue(app.staticTexts["Connect a Bouncer"].waitForNonExistence(timeout: 5), "added")
        let added = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'bouncer.example.net'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 10), "the bouncer, named after its address")
    }
}
