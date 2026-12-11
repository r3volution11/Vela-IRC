// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Finding channels on iPhone: Discover from the sidebar, a search, and
/// Find Channels. Demo mode answers for erkstats.info offline.
@MainActor
final class DiscoverTests: XCTestCase {
    /// A channel's card or row: one button, named for the channel first.
    private func channel(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testDiscoverFromTheSidebarAndSearch() throws {
        // It opens the sidebar with "Show Networks and Channels", which
        // only the iPhone has (the iPad's sidebar is already there).
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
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
        XCTAssertTrue(channel("#linux", in: app).waitForExistence(timeout: 5), "Largest on IRC")
        shot("discover")

        let field = app.textFields["Rust, retro computing, jazz, Debian, chess…"]
        field.tap()
        field.typeText("python")
        XCTAssertTrue(channel("#python", in: app).waitForExistence(timeout: 5), "a search")
        XCTAssertFalse(channel("#linux", in: app).exists, "only what matches")
        shot("discover search")
    }

    /// A channel's card is its button, with no Join on it: a tap joins it
    /// (#linux, on Libera.Chat, which the demo has) and opens it in place
    /// of Discover.
    func testTappingAChannelJoinsIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--discover"]
        app.launch()
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 20))
        // The first: Largest on IRC (Busiest on Your Networks has it too).
        let card = app.buttons["#linux, Libera.Chat · 2,374 people"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "one button, named for the channel, its network and people")
        XCTAssertFalse(app.buttons["Join"].exists, "no Join buttons")
        XCTAssertFalse(app.buttons["Join #linux"].exists)
        for _ in 0..<3 where !card.isHittable { app.swipeUp() }
        card.tap()

        XCTAssertTrue(app.staticTexts["What are you into?"].waitForNonExistence(timeout: 5), "Discover gives way to the channel")
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 5))
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "#linux")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "#linux is open")
        shot("joined from discover")
    }

    func testFindChannelsLists() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--find-channels"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 20))
        XCTAssertTrue(channel("#linux", in: app).waitForExistence(timeout: 5), "the busiest on your networks")
        XCTAssertTrue(app.buttons["Join by Name…"].exists)
        shot("find channels")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForNonExistence(timeout: 5))
    }
}
