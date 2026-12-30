// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The full-screen image viewer on iPhone: a tap on an image opens it
/// (not the browser), and a swipe or Close takes it away. With a keyboard,
/// ⌘= zooms, ⌘0 shows the actual size and Esc closes.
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

    /// The zoom VoiceOver reads on the image ("Fit to screen", "Zoom 150%")
    /// once `key` is pressed with ⌘.
    private func expectZoom(_ zoom: String, after key: String) {
        app.typeKey(key, modifierFlags: .command)
        let image = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Animated image'")).firstMatch
        expectation(for: NSPredicate(format: "value == %@", zoom), evaluatedWith: image)
        waitForExpectations(timeout: 10)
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

    /// The keys are on buttons there only for their shortcuts
    /// (`shortcutOnly()`), which XCUITest no longer finds: the one Close is
    /// the button on the screen. ⌘+ and ⌘− reach the app from the iOS 27.2
    /// Simulator's synthesized keys only now and then, whatever the code,
    /// so this presses ⌘= and ⌘0.
    func testTheKeyboardZoomsAndCloses() throws {
        // The iOS 26 Simulator passes no modifier keys to an app launched
        // again in the same run until a text view has taken a key
        // (`prepareForKeyboardShortcuts`), which leaves the keys in the
        // message box, behind the viewer.
        guard #available(iOS 27, *) else { throw XCTSkip("The iOS 26 Simulator drops ⌘ after a relaunch") }
        let close = openTheMoon()
        XCTAssertEqual(app.buttons.matching(identifier: "Close").count, 1, "only the Close on the screen")
        XCTAssertFalse(app.buttons["Zoom In"].exists, "the keys' buttons aren't in the tree")
        expectZoom("Zoom 150%", after: "=")
        expectZoom("Zoom 200%", after: "=")
        expectZoom("Fit to screen", after: "0")
        // Esc: the Simulator's own never reaches the app; iOS takes ⌘. as Esc.
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "closed")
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
