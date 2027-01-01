// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The buttons at the end of the message box on iPhone and iPad: easy to
/// tell apart by touch, and the emoji button can be hidden (#297).
@MainActor
final class MessageBoxButtonTests: XCTestCase {
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--select", "#vela"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Send message"].firstMatch.waitForExistence(timeout: 30))
        return app
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func search(in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Search'")).firstMatch
    }

    func testTheButtonsAreWellApart() {
        let app = launch()
        let smiley = app.buttons["Emoji and GIFs"].firstMatch, send = app.buttons["Send message"].firstMatch
        XCTAssertGreaterThanOrEqual(send.frame.midX - smiley.frame.midX, 35.5)
        XCTAssertEqual(send.frame.midY, smiley.frame.midY, accuracy: 1)
        // Well left of the arrow, and above it: still the arrow, which
        // does nothing with nothing typed, and not the smiley.
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -15, dy: -10)).tap()
        XCTAssertFalse(search(in: app).waitForExistence(timeout: 3), "the picker stays closed")
        // Just as far out on the smiley's side: the smiley.
        smiley.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -14, dy: -14)).tap()
        XCTAssertTrue(search(in: app).waitForExistence(timeout: 20), "the picker opens")
    }

    func testWithTheEmojiButtonHiddenALongPressOpensThePicker() {
        let app = launch(["--set", "input.showEmojiButton=false"])
        XCTAssertFalse(app.buttons["Emoji and GIFs"].exists)
        shot("hidden")
        let field = app.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Emoji & GIFs…")).firstMatch
        field.press(forDuration: 1.2)
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the long press's menu has it")
        shot("menu")
        item.tap()
        XCTAssertTrue(search(in: app).waitForExistence(timeout: 20), "the picker opens")
        shot("picker")
    }
}
