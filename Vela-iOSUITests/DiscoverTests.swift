// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Finding channels on iPhone: Discover from the sidebar, a search, and
/// Find Channels. Demo mode answers for erkstats.info offline.
@MainActor
final class DiscoverTests: XCTestCase {
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testDiscoverFromTheSidebarAndSearch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20))

        app.buttons["Show Networks and Channels"].tap()
        let discover = app.buttons["Discover"].firstMatch
        XCTAssertTrue(discover.waitForExistence(timeout: 5), "Discover beside the sidebar's toggle")
        discover.tap()

        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 5), "Discover in place of the conversation")
        XCTAssertTrue(app.staticTexts["#linux"].waitForExistence(timeout: 5), "Largest on IRC")
        shot("discover")

        let field = app.textFields["Rust, retro computing, jazz, Debian, chess…"]
        field.tap()
        field.typeText("python")
        XCTAssertTrue(app.staticTexts["#python"].waitForExistence(timeout: 5), "a search")
        XCTAssertFalse(app.staticTexts["#linux"].exists, "only what matches")
        shot("discover search")
    }

    func testFindChannelsLists() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--find-channels"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["#linux"].waitForExistence(timeout: 5), "the busiest on your networks")
        XCTAssertTrue(app.buttons["Join by Name…"].exists)
        shot("find channels")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForNonExistence(timeout: 5))
    }
}
