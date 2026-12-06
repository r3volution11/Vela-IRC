// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings → Appearance → App Icon on iPhone: picking an icon selects it
/// (and puts it on the Home Screen, which a UI test can't see), and the
/// standard icon goes back.
@MainActor
final class AppIconTests: XCTestCase {
    func testPickingAnIconChangesTheHomeScreenIcon() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "appearance"]
        app.launch()
        let midnight = app.buttons["Midnight icon"]
        XCTAssertTrue(midnight.waitForExistence(timeout: 20), "the App Icon picker")
        for _ in 0..<12 where !midnight.isHittable { app.swipeUp() }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "app icons"
        shot.lifetime = .keepAlways
        add(shot)

        pick(midnight)
        // Back to the standard icon, for the next test.
        pick(app.buttons["Vela icon"])
    }

    /// Taps `icon` and waits until it's the one in use, answering iOS's
    /// "You have changed the icon" alert when it shows (it can come a
    /// moment late, or not at all in the Simulator).
    private func pick(_ icon: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["OK"]
        if ok.exists { ok.tap() }
        icon.tap()
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if ok.exists { ok.tap() }
            if icon.isSelected, !ok.exists { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTFail("\(icon.label) isn't in use", file: file, line: line)
    }
}
