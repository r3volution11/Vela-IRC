// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Channel links on iPhone: `https://velairc.app/join/?server=…&channel=…`,
/// opened as Vela starts (`--open-url`, which goes the way every link
/// goes). On a network you haven't added, Quick Connect; for a server Vela
/// doesn't know, Quick Connect says so, with the address; on one you have,
/// the channel. Demo mode never connects.
@MainActor
final class ChannelLinkTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(_ arguments: [String], link: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments + ["--open-url", link]
        app.launch()
        return app
    }

    private func element(beginningWith prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Libera.Chat, not added yet: Quick Connect for #vela there, with
    /// Vela's own address for it, then the channel once you're in.
    func testALinkToANetworkYouHaventAddedOpensQuickConnect() {
        let app = launch(["--no-networks"], link: "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela")
        let title = element(beginningWith: "Join #vela on Libera.Chat", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 20), "Quick Connect for #vela on Libera.Chat")
        XCTAssertTrue(element(containing: "to irc.libera.chat, on port 6697, encrypted with TLS", in: app).exists, "where it connects")
        XCTAssertFalse(app.descendants(matching: .any)["quickConnectUnknownServer"].exists, "Vela knows Libera.Chat")
        XCTAssertTrue(app.textFields["Nickname"].exists)
        shot("quick connect from a link")

        let connect = app.buttons["Connect and Join"]
        if !connect.isHittable { app.swipeUp() }
        connect.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 15), "the channel's message box")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Quick Connect closes")
        XCTAssertTrue(element(beginningWith: "#vela", in: app).waitForExistence(timeout: 5), "#vela is open")
    }

    /// A server Vela doesn't know: its address is the network's name, and
    /// Quick Connect says Vela doesn't know it. Cancel leaves things as
    /// they were.
    func testALinkToAServerVelaDoesntKnowShowsItsAddress() {
        let app = launch(["--no-networks"], link: "https://velairc.app/join/?server=irc.example.org:7000&channel=vela")
        let title = element(beginningWith: "Join #vela on irc.example.org", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 20), "Quick Connect, named by the address")
        let warning = app.descendants(matching: .any)["quickConnectUnknownServer"]
        XCTAssertTrue(warning.exists, "says Vela doesn't know it")
        XCTAssertTrue(warning.label.contains("irc.example.org"), warning.label)
        XCTAssertTrue(element(containing: "to irc.example.org, on port 7000, encrypted with TLS", in: app).exists, "where it connects")
        shot("quick connect, unknown server")

        app.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].exists, "nothing added")
    }

    /// On a network you've added: the channel, as `vela://join` shows it.
    func testALinkToYourNetworkShowsTheChannel() {
        let app = launch(["--no-selection"], link: "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela")
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "#vela's message box")
        XCTAssertTrue(element(beginningWith: "#vela", in: app).waitForExistence(timeout: 5), "#vela is open")
        XCTAssertFalse(element(beginningWith: "Join #vela on", in: app).exists, "no Quick Connect")
    }

    /// A link that comes in while Vela is open, through iOS (as from
    /// Safari's Open in Vela, `vela-dev://` in this build), over Find
    /// Channels: Find Channels makes way, and Quick Connect opens.
    func testALinkWhileVelaIsOpenOverFindChannels() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--find-channels"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 20), "Find Channels")
        app.open(URL(string: "vela-dev://join?server=irc.example.org&channel=%23x")!)
        let title = element(beginningWith: "Join #x on irc.example.org", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Quick Connect for the link")
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForNonExistence(timeout: 5), "Find Channels made way")
        shot("quick connect from a link, over find channels")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 5), "the conversation, as it was")
    }

    /// A link that isn't one: a note says so, and nothing else happens.
    func testALinkVelaCantFollowSaysSo() {
        let app = launch(["--no-networks"], link: "https://velairc.app/join/?server=velairc.app@evil.example&channel=%23vela")
        XCTAssertTrue(app.staticTexts["Vela doesn't know what to do with that link."].waitForExistence(timeout: 20), "the note")
        XCTAssertFalse(element(beginningWith: "Join #vela", in: app).exists)
    }
}
