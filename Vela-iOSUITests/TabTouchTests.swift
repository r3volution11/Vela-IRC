// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tabs by touch on iPhone and iPad: a tap anywhere on one selects it, also
/// on its # or picture, which only a pointer turns into a × (#308).
@MainActor
final class TabTouchTests: XCTestCase {
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--layout", "tabsOnTop", "--select", "#vela"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 30))
        return app
    }

    private func tab(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    func testATapOnATabsHashSelectsIt() {
        let app = launch()
        for name in ["#swift", "#vela"] {
            let tab = tab(name, in: app)
            XCTAssertTrue(tab.waitForExistence(timeout: 10), name)
            // Once to go there, and once on the open one.
            for _ in 0..<2 {
                tab.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 17, dy: 0)).tap()
                XCTAssertFalse(app.buttons["Leave"].waitForExistence(timeout: 2), "it doesn't ask to leave \(name)")
                let box = app.textViews.matching(NSPredicate(format: "label CONTAINS %@ OR placeholderValue CONTAINS %@", name, name)).firstMatch
                XCTAssertTrue(box.waitForExistence(timeout: 10), "\(name) is open")
            }
        }
    }

    /// A private conversation closes without asking, so a stray tap on its
    /// picture took it away.
    func testATapOnAConversationsPictureSelectsIt() {
        let app = launch(["--select", "marisol", "--select", "#vela"])
        let tab = tab("marisol", in: app)
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        var swipes = 0
        while !tab.isHittable, swipes < 6 {
            self.tab("#macdev", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: self.tab("#vela", in: app).coordinate(withNormalizedOffset: .zero))
            swipes += 1
        }
        for _ in 0..<2 {
            tab.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 17, dy: 0)).tap()
            let box = app.textViews.matching(NSPredicate(format: "label CONTAINS 'marisol'")).firstMatch
            XCTAssertTrue(box.waitForExistence(timeout: 10), "the conversation is open")
        }
        XCTAssertTrue(tab.exists, "and still there")
    }

    /// Leaving is in the menu, and asks in an alert with a Cancel.
    func testLeavingFromTheMenuAsksInAnAlert() {
        let app = launch()
        let tab = tab("#vela", in: app)
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.press(forDuration: 1.2)
        let leave = app.buttons["Leave Channel"]
        XCTAssertTrue(leave.waitForExistence(timeout: 10))
        leave.tap()
        let alert = app.alerts["Leave #vela?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "ask"
        shot.lifetime = .keepAlways
        add(shot)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.textViews.matching(NSPredicate(format: "label CONTAINS '#vela'")).firstMatch.exists, "still in it")
    }
}
