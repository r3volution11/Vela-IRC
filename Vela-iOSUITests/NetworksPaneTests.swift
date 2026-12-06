// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings → Networks on iPhone.
@MainActor
final class NetworksPaneTests: XCTestCase {
    /// Selecting a network adds Connect or Disconnect under the list; the
    /// page must still fit the screen (it grew past it, which looked like
    /// zooming in). Double-tapping opens the editor.
    func testSelectingANetworkKeepsThePageOnScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "networks"]
        app.launch()

        let row = app.staticTexts["Libera.Chat"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "the Libera.Chat row")
        let window = app.windows.firstMatch.frame
        row.tap()
        let disconnect = app.buttons["Disconnect"]
        XCTAssertTrue(disconnect.waitForExistence(timeout: 5), "Disconnect for the selected network")
        for element in [row, disconnect, app.buttons["Add Network…"]] {
            XCTAssertGreaterThanOrEqual(element.frame.minX, window.minX, "\(element) starts on screen")
            XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX, "\(element) ends on screen")
        }

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "selected"
        shot.lifetime = .keepAlways
        add(shot)

        row.doubleTap()
        XCTAssertTrue(app.staticTexts["Edit “Libera.Chat”"].waitForExistence(timeout: 5), "the network editor")
    }
}
