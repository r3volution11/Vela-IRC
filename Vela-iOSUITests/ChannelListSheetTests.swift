// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A network's channel list on iPhone ("Channels on Libera.Chat"): its
/// header lays out in rows at a phone's width, so the title wraps by whole
/// words and Refresh and Done keep their size (they were squeezed a few
/// letters to a line: "Chann/els on", "Refr/esh", "Don/e"), at the
/// standard and the largest text size. iPhone; run it with an iPhone
/// Simulator.
@MainActor
final class ChannelListSheetTests: XCTestCase {
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private func checkHeader(_ extraArguments: [String], shotName: String) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--channel-list", "Libera.Chat"] + extraArguments
        app.launch()

        let title = app.staticTexts["Channels on Libera.Chat"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the channel list, its whole name read as one")
        let refresh = app.buttons["Refresh"].firstMatch
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(refresh.exists && done.exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = shotName
        shot.lifetime = .keepAlways
        add(shot)

        // A button's label on one line: wider than it is tall (a squeezed
        // one wraps a letter or two to a line and grows tall).
        for button in [refresh, done] {
            XCTAssertGreaterThan(button.frame.width, button.frame.height * 0.9, "\(button.label) isn't squeezed: \(button.frame)")
        }
        let window = app.windows.firstMatch.frame
        for element in [title, refresh, done] {
            XCTAssertGreaterThanOrEqual(element.frame.minX, window.minX, "\(element.label) starts on screen")
            XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX + 0.5, "\(element.label) ends on screen")
        }
        // The title gets most of the width, not a sliver beside the
        // buttons and the filter.
        XCTAssertGreaterThan(title.frame.width, window.width * 0.35, "the title has room: \(title.frame)")

        done.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Done closes it")
    }

    /// A row is the button: a tap joins the channel, and the sheet closes
    /// on it, as Find Channels does. iPhone and iPad.
    func testTappingAChannelJoinsItAndClosesTheList() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--channel-list", "Libera.Chat"]
        app.launch()
        let title = app.staticTexts["Channels on Libera.Chat"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        // The list is the network's own: no network in the row's name.
        let row = app.buttons["#archlinux, 1,561 people"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "one button, named for the channel and its people")
        XCTAssertFalse(app.buttons["Join"].exists, "no Join buttons")
        row.tap()

        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "the list closes on joining")
        let channel = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "#archlinux")).firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 5), "#archlinux is open")
    }

    func testTheHeaderFitsAnIPhone() throws {
        try checkHeader([], shotName: "channel list")
    }

    func testTheHeaderAtTheLargestTextSize() throws {
        try checkHeader(Self.largestText, shotName: "channel list, largest text")
    }
}
