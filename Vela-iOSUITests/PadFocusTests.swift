// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Focus on iPad: with no sidebar or tabs and maybe no keyboard, the
/// conversation's name opens Go to Conversation, as on iPhone. iPad only;
/// run it with an iPad Simulator (see PadSidebarTests).
@MainActor
final class PadFocusTests: XCTestCase {
    func testTheTitleOpensGoToConversation() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--set", "navigation.style=focus"]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")

        // A button only in Focus (on the Mac it's text).
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the title, a button to other conversations")
        title.tap()
        let search = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Search conversations' OR placeholderValue BEGINSWITH 'Search conversations'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Go to Conversation")

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "focus switcher"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
