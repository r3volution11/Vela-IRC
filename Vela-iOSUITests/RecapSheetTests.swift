// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Recap on iPhone: a sheet over the conversation (the Mac opens a window),
/// from the channel's menu, with Share and Done.
@MainActor
final class RecapSheetTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testRecapOpensAsASheetAndCloses() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // The open channel's Recap, as its log: no Apple Intelligence needed.
        app.launchArguments = ["--demo", "--recap"]
        app.launch()

        let title = app.staticTexts["Recap of #vela"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the Recap sheet")
        XCTAssertTrue(app.buttons["Share as Markdown"].exists, "Share instead of the Mac's Save")
        let done = app.buttons["Done"]
        XCTAssertTrue(done.isHittable, "Done fits on an iPhone's screen")
        shot("recap sheet")

        done.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "closed")
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 5), "back to the conversation")
    }

    func testRecapFromTheChannelMenu() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20))

        // The channel's menu, from the sidebar.
        app.buttons["Show Networks and Channels"].tap()
        let channel = app.buttons["#vela"].firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 5))
        channel.press(forDuration: 1.0)
        let recap = app.buttons["Recap…"].firstMatch
        XCTAssertTrue(recap.waitForExistence(timeout: 5), "Recap… in the channel's menu")
        recap.tap()

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10), "the Recap sheet")
        app.buttons["Done"].tap()
    }
}
