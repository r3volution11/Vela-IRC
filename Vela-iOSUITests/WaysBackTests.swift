// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Ways back from Discover, and to Recap, that are on the screen:
///
/// - With tabs, the tab strip stays with Discover, and a tap on a tab goes
///   to that conversation. In Focus, which has no tabs, Discover's header
///   starts with a Back button to the conversation it was opened from. In
///   Vela 2.0 Discover took the tabs' place too, and nothing led back.
/// - Recap… is under the topic, which a tap on the conversation's name
///   opens, for that conversation, and in Activity's footer, for every
///   network. In 2.0 only touch-and-hold menus and the palette had it.
@MainActor
final class WaysBackTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(_ arguments: [String], waitsForComposer: Bool = true) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        self.app = app
        if waitsForComposer {
            XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
        }
    }

    /// A tab or button whose name starts with `prefix`, on the screen.
    private func button(beginningWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    func testTheTabsStayWithDiscover() {
        launch(["--layout", "tabsOnTop", "--discover"], waitsForComposer: false)
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 30), "Discover")
        let tab = button(beginningWith: "#swift")
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "the #swift tab, with Discover")
        XCTAssertTrue(tab.isHittable, "the #swift tab, on the screen")
        tab.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 10), "back in a conversation")
        XCTAssertFalse(app.staticTexts["What are you into?"].exists, "Discover put away")
    }

    func testFocusGoesBackFromDiscover() {
        launch(["--layout", "focus", "--discover"], waitsForComposer: false)
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 30), "Discover")
        let back = app.buttons["Back to #vela"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Back to #vela, in Discover's header")
        XCTAssertTrue(back.isHittable)
        back.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 10), "back in #vela")
    }

    func testFocusGoesBackFromDiscoverAtTheLargestTextSize() {
        launch(["--layout", "focus", "--discover", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], waitsForComposer: false)
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 30), "Discover")
        let back = app.buttons["Back to #vela"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Back to #vela, the chevron alone")
        XCTAssertTrue(back.isHittable)
        XCTAssertGreaterThanOrEqual(back.frame.height, 44, "a full-size touch")
    }

    func testRecapIsUnderTheTopic() {
        launch([])
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the title, a button to the topic")
        title.tap()
        let recap = app.buttons["Recap…"]
        XCTAssertTrue(recap.waitForExistence(timeout: 5), "Recap… under the topic")
        recap.tap()
        XCTAssertTrue(app.staticTexts["Recap of #vela"].firstMatch.waitForExistence(timeout: 20), "#vela's Recap")
    }

    func testRecapIsInActivity() {
        launch([])
        button(beginningWith: "Activity").tap()
        let recap = app.buttons["Recap…"]
        XCTAssertTrue(recap.waitForExistence(timeout: 5), "Recap… in Activity's footer")
        recap.tap()
        XCTAssertTrue(app.buttons["Share as Markdown"].waitForExistence(timeout: 20), "a Recap")
    }
}
