// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The full-screen image viewer on iPhone: a tap on an image opens it
/// (not the browser), and a swipe or Close takes it away.
///
/// The demo's images are bundled with the app (`DemoMedia`), so these
/// don't need the network.
@MainActor
final class ImageViewerTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// ada's moon phases GIF, near the bottom of the demo channel.
    private func openTheMoon() -> XCUIElement {
        let image = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'moon-phases'"))
            .firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 30), "the GIF, loaded")
        image.tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the viewer")
        return close
    }

    func testATapOpensTheViewerAndCloseClosesIt() {
        let close = openTheMoon()
        XCTAssertEqual(app.state, .runningForeground, "still in Vela, not the browser")
        XCTAssertTrue(app.buttons["Share"].exists)
        XCTAssertTrue(app.buttons["Copy Image"].exists)
        XCTAssertTrue(app.buttons["Pause"].exists || app.buttons["Play"].exists, "an animation can pause")
        shot("viewer")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "closed")
    }

    func testSwipingDownCloses() {
        let close = openTheMoon()
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "swiped away")
    }

    func testATapHidesTheButtonsAndDoubleTapZooms() {
        let close = openTheMoon()
        let window = app.windows.firstMatch
        let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        middle.doubleTap()
        sleep(1)
        shot("zoomed")
        XCTAssertTrue(close.exists, "a double tap leaves the buttons")
        middle.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 3), "a tap hides them")
        middle.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 3), "and shows them again")
    }

    func testShareOffersTheImage() {
        _ = openTheMoon()
        app.buttons["Share"].tap()
        // The system's share sheet, over the viewer.
        let sheet = app.otherElements["ActivityListView"].firstMatch
        let copy = app.buttons["Copy"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10) || copy.waitForExistence(timeout: 1), "the share sheet")
        shot("share")
    }
}
