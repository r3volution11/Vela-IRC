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
        XCTAssertFalse(app.buttons["##programming, Libera.Chat · 827 people"].exists)
        shot("welcome")

        app.buttons["Programming"].tap()
        // The card is the button: a tap opens Quick Connect, as Join did.
        let card = app.buttons["##programming, Libera.Chat · 827 people"]
        // Under the topics, below the screen on an iPhone since the
        // welcome's "Add it…" line: the cards are made as they scroll in.
        for _ in 0..<3 where !card.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the topic's channels, as cards")
        XCTAssertFalse(app.buttons["Show Popular Channels"].exists)
        XCTAssertFalse(app.buttons["Add Libera.Chat and join ##programming"].exists, "no Join button on the card")
        shot("welcome, a topic")
        if !card.isHittable { app.swipeUp() }
        card.tap()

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
        declineToSaveThePassword(in: app)
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 15), "the channel's message box")
        XCTAssertTrue(quickConnectTitle(in: app).waitForNonExistence(timeout: 5), "Quick Connect closes")
    }

    /// The login's fields are marked for Password AutoFill, so iOS may
    /// offer to save the password it sent ("Save Password?"), in the app
    /// or from the system, depending on the version: Not Now, if it does.
    /// (Vela keeps the password in its own Keychain item either way.)
    private func declineToSaveThePassword(in app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for button in [app.buttons["Not Now"], springboard.buttons["Not Now"]] where button.waitForExistence(timeout: 1) {
            button.tap()
            return
        }
    }

    /// Replaces the nickname with `nick`, as typed.
    private func typeNick(_ nick: String, in app: XCUIApplication) {
        let field = app.textFields["Nickname"]
        if !field.isHittable { app.swipeDown() }
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2) + nick)
    }

    /// Changes the text size in place, as Control Center's Text Size does:
    /// the accessibility audit's Dynamic Type and clipped-text checks set
    /// other sizes while the app runs (and put it back after), and the
    /// iPhone's window is built again for each. Their findings are the
    /// audit tests' business.
    private func changeTheTextSize(in app: XCUIApplication) throws {
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped]) { _ in true }
    }

    /// A new text size while Quick Connect is open: it stays open, with
    /// the nickname as typed and the login open with what's in it.
    func testANewTextSizeKeepsQuickConnectAsItWas() throws {
        let app = launch(["--quick-connect", "##programming"])
        XCTAssertTrue(quickConnectTitle(in: app).waitForExistence(timeout: 20), "Quick Connect")
        typeNick("visitor", in: app)
        let fold = app.buttons["I Have an Account on Libera.Chat"]
        if !fold.isHittable { app.swipeUp() }
        fold.tap()
        let password = app.secureTextFields["Password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5), "the login, open")
        if !password.isHittable { app.swipeUp() }
        password.tap()
        password.typeText("hunter2")
        shot("quick connect, before a new text size")

        try changeTheTextSize(in: app)

        XCTAssertTrue(quickConnectTitle(in: app).waitForExistence(timeout: 5), "Quick Connect is still open")
        shot("quick connect, after a new text size")
        XCTAssertEqual(app.textFields["Nickname"].value as? String, "visitor", "the nickname as typed")
        XCTAssertEqual(app.buttons["I Have an Account on Libera.Chat"].value as? String, "Expanded", "the login, still open")
        XCTAssertEqual(app.textFields["Account"].value as? String, "visitor", "the account, still the nickname")
        XCTAssertEqual((app.secureTextFields["Password"].value as? String)?.count, "hunter2".count, "the password, still there")
    }

    /// The same over Find Channels, itself a sheet: Quick Connect comes
    /// from over it, and both stay.
    func testANewTextSizeKeepsQuickConnectOpenOverFindChannels() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--find-channels"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 20), "Find Channels")
        let search = app.textFields["Search channels and topics"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("swift")
        // On hackint, which the demo hasn't added: the row is the button.
        let row = app.buttons["#swift, hackint · 41 people"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "another network's channel")
        if !row.isHittable { app.swipeUp() }
        row.tap()
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Join #swift on hackint")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Quick Connect, over Find Channels")
        typeNick("visitor", in: app)

        try changeTheTextSize(in: app)

        XCTAssertTrue(title.waitForExistence(timeout: 5), "Quick Connect is still open")
        shot("quick connect over find channels, after a new text size")
        XCTAssertEqual(app.textFields["Nickname"].value as? String, "visitor", "the nickname as typed")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 5), "Find Channels, under it")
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
