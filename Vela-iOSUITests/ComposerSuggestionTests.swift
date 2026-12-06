// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tab completion with no Tab key: a bar over the message box offers
/// nicks, channels and commands as they're typed, and a tap completes.
@MainActor
final class ComposerSuggestionTests: XCTestCase {
    private var app: XCUIApplication!
    private var composer: XCUIElement { app.textViews["composer"] }

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
    }

    private func suggestion(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "Suggestions").firstMatch
            .buttons[title]
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testANickCompletesToAddressThem() {
        composer.typeText("wr")
        let wren = app.buttons["wren"]
        XCTAssertTrue(wren.waitForExistence(timeout: 3), "wren offered")
        shot("nick")
        wren.tap()
        XCTAssertEqual(composer.value as? String, "wren: ")
        XCTAssertFalse(wren.waitForExistence(timeout: 1) && wren.isHittable, "the bar goes once the word is done")
    }

    func testChannelsAndCommands() {
        composer.typeText("/jo")
        let join = app.buttons["/join"]
        XCTAssertTrue(join.waitForExistence(timeout: 3), "/join offered")
        join.tap()
        composer.typeText("#sw")
        let swift = app.buttons["#swift"]
        XCTAssertTrue(swift.waitForExistence(timeout: 3), "#swift offered")
        swift.tap()
        XCTAssertEqual(composer.value as? String, "/join #swift ")
    }

    func testNothingForAShortWord() {
        composer.typeText("a")
        XCTAssertFalse(app.otherElements["Suggestions"].waitForExistence(timeout: 1))
    }
}
