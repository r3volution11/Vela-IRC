// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A Settings page says its name once: as its large title at the top, and
/// in the navigation bar once that has scrolled away. Advanced, which has
/// no large title, keeps its name in the bar.
@MainActor
final class SettingsTitleTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ pane: String, extra: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--holiday-date", "2026-05-12", "--settings-pane", pane] + extra
        app.launch()
        self.app = app
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func check(_ context: String, extra: [String] = []) {
        open("accessibility", extra: extra)
        // UIKit still has the title, for the bar's name and the back button.
        let bar = app.navigationBars["Accessibility"]
        XCTAssertTrue(bar.waitForExistence(timeout: 60), "\(context): Settings → Accessibility")
        let inBar = bar.staticTexts["Accessibility"]
        let all = app.staticTexts.matching(NSPredicate(format: "label == 'Accessibility'"))
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 30), "\(context): the large title")
        XCTAssertTrue(inBar.waitForNonExistence(timeout: 30), "\(context): only the large title says the name")
        XCTAssertEqual(all.count, 1, "\(context): the name, once")
        shot("\(context) top")

        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue(inBar.waitForExistence(timeout: 30), "\(context): scrolled, the bar says the name")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        shot("\(context) scrolled")

        for _ in 0..<4 where inBar.exists { app.scrollViews.firstMatch.swipeDown() }
        XCTAssertTrue(inBar.waitForNonExistence(timeout: 30), "\(context): back at the top, once again")
    }

    func testAPageSaysItsNameOnce() {
        XCUIDevice.shared.orientation = .portrait
        check("night", extra: ["--theme", "Vela Night"])
    }

    func testADayThemeToo() {
        XCUIDevice.shared.orientation = .portrait
        check("day", extra: ["--theme", "Vela Day"])
    }

    func testTheLargestTextToo() {
        XCUIDevice.shared.orientation = .portrait
        check("largest", extra: ["--theme", "Vela Night", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    func testAdvancedKeepsItsNameInTheBar() {
        XCUIDevice.shared.orientation = .portrait
        open("advanced")
        let bar = app.navigationBars["Advanced"]
        XCTAssertTrue(bar.waitForExistence(timeout: 60), "Settings → Advanced")
        XCTAssertTrue(bar.staticTexts["Advanced"].waitForExistence(timeout: 30), "its name")
        shot("advanced")
    }
}
