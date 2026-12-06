// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// About Vela and What's New on iPhone: a page at the end of Settings, and
/// a sheet from it.
@MainActor
final class AboutTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testAboutIsInSettingsAndOpensWhatsNew() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20))
        // Settings, from the sidebar's gear.
        app.buttons["Show Networks and Channels"].tap()
        let gear = app.buttons["Settings"].firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        gear.tap()

        // At the end of the list, made as it scrolls into view.
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Settings")
        let about = app.buttons["About Vela"]
        for _ in 0..<8 where !(about.exists && about.isHittable) { app.swipeUp() }
        XCTAssertTrue(about.isHittable, "About Vela in Settings")
        about.tap()
        XCTAssertTrue(app.staticTexts["Vela"].waitForExistence(timeout: 5), "the About page")
        XCTAssertFalse(app.buttons["Check for Updates"].exists, "the App Store updates Vela")
        shot("about")

        app.buttons["What's New"].tap()
        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5), "What's New")
        shot("whats new")
        continueButton.tap()
        XCTAssertTrue(continueButton.waitForNonExistence(timeout: 5), "closed")
    }
}
