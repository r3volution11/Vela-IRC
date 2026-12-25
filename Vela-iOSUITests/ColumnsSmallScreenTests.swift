// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Columns on an iPhone (#113): its name and time give way, so oskar_away
/// shows as "oskar…" and the time loses its AM/PM (and, on a 375-point
/// iPhone, goes under the name, from the left or the right edge), but
/// only the drawing changes. VoiceOver reads the whole nick and the whole time, and the
/// message's menu opens as in every layout. The largest text sizes, where
/// the columns stack, are `LargeTextTests.testColumns`.
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/ColumnsSmallScreenTests
@MainActor
final class ColumnsSmallScreenTests: XCTestCase {
    func testANickCutShortIsReadWhole() {
        checkANickCutShort(position: "left")
    }

    /// With the time at the right edge, which on the smallest screens goes
    /// under the name too.
    func testANickCutShortIsReadWholeWithTimesOnTheRight() {
        checkANickCutShort(position: "right")
    }

    private func checkANickCutShort(position: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        // --columns-samples: oskar_away's line and felix's join near the end.
        // Columns chosen for Narrow windows, as Keep Columns chooses it: an
        // iPhone held upright is Narrow, which shows Modern otherwise
        // (`WindowSizeTests`).
        app.launchArguments = [
            "--demo", "--set", "chat.layout=columns", "--set", "chat.layoutBySize.narrow=columns",
            "--set", "chat.timestampPosition.columns=\(position)",
            "--columns-samples", "--demo-arrivals", "0",
        ]
        app.launch()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
        let message = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'oskar_away, back. the Columns layout fits my phone now'"))
            .firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10), "oskar_away's message, read with the whole nick")
        // The time as the system says it, with its AM or PM, though the
        // row draws "9:37".
        XCTAssertNotNil(message.label.range(of: #", \d{1,2}:\d{2}\s?[AP]M$"#, options: .regularExpression), "the whole time: \(message.label)")
        let join = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'felix joined #vela, '"))
            .firstMatch
        XCTAssertTrue(join.exists, "felix's join, read with its time")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "columns, times \(position)"
        shot.lifetime = .keepAlways
        add(shot)
        message.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5), "the message's menu")
    }
}
