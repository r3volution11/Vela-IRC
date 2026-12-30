// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The title bar's topic and Activity on iPhone open as popovers under it,
/// not as sheets with their content adrift in the middle.
@MainActor
final class HeaderPopoverTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    /// The title: one element with the member count ("#vela, 42 members"),
    /// a button since tapping it shows the topic.
    private var title: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
    }

    private func assertPopoverUnderTheTitleBar(_ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 5), "\(what): a popover, not a sheet", file: file, line: line)
        XCTAssertGreaterThan(popover.frame.minY, title.frame.minY, "\(what): under the title bar", file: file, line: line)
        XCTAssertLessThan(popover.frame.height, app.windows.firstMatch.frame.height * 0.75, "\(what): the conversation still showing", file: file, line: line)
    }

    /// You're an op in the demo's #vela, so the topic is a field.
    func testTappingTheNameOpensTheTopicToEdit() {
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the title, a button to the topic")
        title.tap()
        assertPopoverUnderTheTitleBar("the topic")
        let field = app.textViews["Topic"].exists ? app.textViews["Topic"] : app.textFields["Topic"]
        XCTAssertTrue(field.exists, "a field for the topic")
        XCTAssertTrue((field.value as? String ?? "").contains("bugs and ideas welcome"), "holding the topic")
        let set = app.buttons["Set Topic"]
        XCTAssertFalse(set.isEnabled, "nothing to set until it changes")
        field.tap()
        field.typeText(" · 2.0 soon")
        XCTAssertTrue(set.isEnabled)
    }

    func testActivityOpensUnderTheBell() {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Activity'")).firstMatch.tap()
        assertPopoverUnderTheTitleBar("Activity")
        XCTAssertTrue(app.buttons["Mark All Read"].exists)
    }
}
