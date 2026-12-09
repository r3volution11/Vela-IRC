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
        // Under the topics, below the screen on an iPhone since the
        // welcome's "Add it…" line: the cards are made as they scroll in.
        for _ in 0..<3 where !join.waitForExistence(timeout: 2) { app.swipeUp() }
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

    /// "I Have an Account on Libera.Chat": folded, then open with the
    /// nickname as the account, a password typed, and Connect and Join.
    /// Demo mode keeps no password and connects nowhere.
    func testLoggingInFromQuickConnect() {
        let app = launch(["--quick-connect", "##programming"])
        XCTAssertTrue(quickConnectTitle(in: app).waitForExistence(timeout: 20), "Quick Connect")
        let fold = app.buttons["I Have an Account on Libera.Chat"]
        XCTAssertTrue(fold.exists, "the login, folded")
        XCTAssertEqual(fold.value as? String, "Collapsed")
        XCTAssertFalse(app.secureTextFields["Password"].exists)
        if !fold.isHittable { app.swipeUp() }
        fold.tap()

        let password = app.secureTextFields["Password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5), "open")
        XCTAssertEqual(fold.value as? String, "Expanded")
        XCTAssertEqual(app.textFields["Account"].value as? String, "doug", "the nickname, prefilled")
        XCTAssertTrue(app.staticTexts["Vela keeps your password in your Keychain and sends it only to Libera.Chat, encrypted."].exists)
        shot("quick connect, login open")
        if !password.isHittable { app.swipeUp() }
        password.tap()
        password.typeText("hunter2")
        // A secure field's value is a dot a character (and iOS keeps what's
        // in one out of screenshots).
        XCTAssertEqual((password.value as? String)?.count, "hunter2".count, "the password, typed")

        let connect = app.buttons["Connect and Join"]
        if !connect.isHittable { app.swipeUp() }
        connect.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 15), "the channel's message box")
        XCTAssertTrue(quickConnectTitle(in: app).waitForNonExistence(timeout: 5), "Quick Connect closes")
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
