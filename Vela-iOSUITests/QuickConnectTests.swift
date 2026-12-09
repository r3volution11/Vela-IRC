// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Find Your People on iPhone: a first launch's welcome screen, a topic, a
/// channel, Quick Connect, and the channel open. Demo mode never connects:
/// Connect and Join adds the demo's network for the channel.
@MainActor
final class QuickConnectTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Quick Connect's heading: its title, then the channel's topic.
    private func quickConnectTitle(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Join ##programming on Libera.Chat")).firstMatch
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--no-networks"] + arguments
        app.launch()
        return app
    }

    func testAChannelFromTheWelcomeScreen() {
        let app = launch([])
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].waitForExistence(timeout: 20), "the welcome screen")
        XCTAssertTrue(app.textFields["Rust, retro computing, jazz, Debian, chess…"].exists, "the search leads")
        XCTAssertTrue(app.buttons["Show Popular Channels"].exists, "nothing loads until asked")
        XCTAssertFalse(app.staticTexts["##programming"].exists)
        shot("welcome")

        app.buttons["Programming"].tap()
        let join = app.buttons["Add Libera.Chat and join ##programming"]
        XCTAssertTrue(join.waitForExistence(timeout: 5), "the topic's channels, as cards")
        XCTAssertFalse(app.buttons["Show Popular Channels"].exists)
        shot("welcome, a topic")
        if !join.isHittable { app.swipeUp() }
        join.tap()

        XCTAssertTrue(quickConnectTitle(in: app).waitForExistence(timeout: 5), "Quick Connect")
        XCTAssertTrue(app.textFields["Nickname"].exists)
        XCTAssertTrue(app.buttons["Use a Bouncer Instead…"].exists)
        shot("quick connect")
        app.buttons["Connect and Join"].tap()

        // The channel opens, in place of the welcome screen.
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 15), "the channel's message box")
        XCTAssertTrue(quickConnectTitle(in: app).waitForNonExistence(timeout: 5), "Quick Connect closes")
        XCTAssertFalse(app.staticTexts["Welcome to Vela"].exists)
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "##programming")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "##programming is open")
        shot("joined")
    }

    func testANicknameThatWontDo() {
        let app = launch(["--quick-connect", "##programming"])
        XCTAssertTrue(quickConnectTitle(in: app).waitForExistence(timeout: 20), "Quick Connect")
        let connect = app.buttons["Connect and Join"]
        let field = app.textFields["Nickname"]
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2) + "9lives")
        XCTAssertTrue(app.staticTexts["Nicknames can't start with a digit or - # & : $"].waitForExistence(timeout: 5), "said at once")
        XCTAssertFalse(connect.isEnabled)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "visitor")
        XCTAssertTrue(connect.isEnabled)

        // Cancel leaves the welcome screen as it was.
        app.buttons["Cancel"].tap()
        XCTAssertTrue(quickConnectTitle(in: app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].exists)
    }
}
