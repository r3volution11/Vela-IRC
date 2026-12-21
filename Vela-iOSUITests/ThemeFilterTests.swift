// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings → Appearance's theme filter (All, Dark, Light, High Contrast).
/// Beside "Theme" as four segments it was wider than every iPhone in
/// portrait: on a 375-point one (a 12 mini, an SE), most of High Contrast
/// ran off the screen's edge, and the title off the other. On an iPhone's
/// width it's a menu now: on the screen, named for VoiceOver with the
/// choice it shows, and each choice in it whole and selectable, at the
/// standard and the largest text size. iPad keeps the segments.
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' \
///       -only-testing:Vela-iOSUITests/ThemeFilterTests
@MainActor
final class ThemeFilterTests: XCTestCase {
    private static let choices = ["All", "Dark", "Light", "High Contrast"]
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    func testEveryFilterIsOnTheScreenAndWhole() throws {
        try checkTheFilter(largestText: false)
    }

    func testEveryFilterIsOnTheScreenAndWholeAtTheLargestTextSize() throws {
        try checkTheFilter(largestText: true)
    }

    private func checkTheFilter(largestText: Bool) throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone's width: iPad keeps the segments")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "appearance"] + (largestText ? Self.largestText : [])
        app.launch()
        let bar = app.navigationBars["Appearance"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "Settings → Appearance")

        // VoiceOver reads its name and the choice it shows: "Show themes,
        // All".
        let filter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show themes'")).firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 10), "the theme filter, named Show themes")
        scrollIntoView(filter, below: bar, in: app)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(filter.frame.minX, window.minX, "the filter starts on the screen: \(filter.frame) in \(window)")
        XCTAssertLessThanOrEqual(filter.frame.maxX, window.maxX, "the filter ends on the screen: \(filter.frame) in \(window)")
        XCTAssertEqual(filter.label, "Show themes, All", "the filter says what it shows")
        let title = app.staticTexts["Theme"]
        XCTAssertTrue(title.exists && title.frame.minX >= window.minX, "the section's title, on the screen")
        shot(largestText ? "filter, largest text" : "filter")

        filter.tap()
        for choice in Self.choices {
            let item = app.buttons[choice].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "\(choice) in the filter's menu")
            XCTAssertGreaterThanOrEqual(item.frame.minX, window.minX, "\(choice) starts on the screen")
            XCTAssertLessThanOrEqual(item.frame.maxX, window.maxX, "\(choice) ends on the screen")
        }
        shot(largestText ? "filter's menu, largest text" : "filter's menu")
        app.buttons["High Contrast"].firstMatch.tap()
        let chosen = app.buttons["Show themes, High Contrast"].firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 5), "High Contrast, chosen and said")
    }

    /// Drags the page up, a part of a screen at a time with no fling, until
    /// `element` is in full view under the navigation bar.
    private func scrollIntoView(_ element: XCUIElement, below bar: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        for _ in 0..<12 {
            let frame = element.frame
            if frame.minY >= bar.frame.maxY + 8, frame.maxY <= window.frame.maxY - 120 { return }
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: frame.minY < bar.frame.maxY ? 0.95 : 0.45))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("the theme filter never came into view: \(element.frame)")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
