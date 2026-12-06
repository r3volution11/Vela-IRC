// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The emoji and GIF picker on iPhone: a popover over the message box, as
/// on the Mac, not a sheet that hides the conversation.
@MainActor
final class ComposerPickerTests: XCTestCase {
    func testPickerIsAPopoverThatLeavesTheConversationShowing() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()

        let button = app.buttons["Emoji and GIFs"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the picker button")
        button.tap()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] 'Search'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "the picker's search field")

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "picker"
        shot.lifetime = .keepAlways
        add(shot)

        // A popover above the message box, its arrow on it, leaving the
        // conversation showing around it; a sheet would cover the screen.
        // (Everything outside a popover taps to close it, so nothing there
        // counts as hittable: check where it is instead.)
        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.exists, "a popover, not a sheet")
        let composer = app.textViews["composer"]
        XCTAssertLessThanOrEqual(popover.frame.maxY, composer.frame.minY + 8, "the picker above the message box")
        XCTAssertLessThan(popover.frame.height, app.windows.firstMatch.frame.height * 0.7, "the conversation still showing")
    }
}
