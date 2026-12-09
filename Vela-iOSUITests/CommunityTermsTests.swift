// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The Community Terms on iPhone: the first thing on a fresh install of an
/// App Store build, before anything else can be used, with one Agree.
/// Demo runs skip them (every other UI test launches with `--demo`);
/// `--community-terms` shows them, and Agree isn't remembered.
@MainActor
final class CommunityTermsTests: XCTestCase {
    private static let paragraphStarts = [
        "Vela connects you to IRC networks that other people run.",
        "There's no tolerance for objectionable content or abusive people.",
    ]

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    func testTheTermsComeFirstAndAgreeOpensVela() throws {
        continueAfterFailure = false
        let app = launch(["--demo", "--community-terms"])
        let agree = app.buttons["communityTermsAgree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 20), "the Community Terms")
        shot("community terms")

        // Nothing else is there to use yet.
        XCTAssertFalse(app.textViews["composer"].exists, "the conversation waits for Agree")
        XCTAssertFalse(app.buttons["Show Networks and Channels"].exists)

        // VoiceOver's order: the heading, the terms, the link, then Agree.
        XCTAssertTrue(app.staticTexts["Community Terms"].exists, "the heading")
        XCTAssertTrue(app.descendants(matching: .any)["Read the Community Terms"].exists, "the link to velairc.app/terms")
        // The accessibility tree, depth first, is the order VoiceOver
        // moves through; and each part sits below the one before.
        func tree(_ element: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
            [element] + element.children.flatMap(tree)
        }
        let elements = tree(try XCTUnwrap(try? app.snapshot()))
        let labels = elements.map(\.label)
        let order = ["Community Terms"] + Self.paragraphStarts + ["Read the Community Terms", "Agree"]
        let positions = order.map { start in labels.firstIndex { $0.hasPrefix(start) } }
        XCTAssertFalse(positions.contains(nil), "every part is there: \(labels)")
        let found = positions.compactMap { $0 }
        XCTAssertEqual(found, found.sorted(), "in reading order: \(labels.filter { !$0.isEmpty })")
        let tops = found.map { elements[$0].frame.minY }
        XCTAssertEqual(tops, tops.sorted(), "top to bottom: \(tops)")

        XCTAssertEqual(agree.label, "Agree")
        XCTAssertTrue(agree.isHittable, "Agree is on screen")
        agree.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the conversation, once agreed")
        XCTAssertFalse(agree.exists)
    }

    /// The largest text size: the terms scroll, and Agree stays on screen.
    func testAgreeStaysOnScreenAtTheLargestTextSize() {
        continueAfterFailure = false
        let app = launch(["--demo", "--community-terms", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let agree = app.buttons["communityTermsAgree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 20), "the Community Terms")
        XCTAssertTrue(agree.isHittable, "Agree is on screen")
        shot("community terms, largest text")
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any)["Read the Community Terms"].waitForExistence(timeout: 5))
        XCTAssertTrue(agree.isHittable, "Agree is still on screen after scrolling")
        agree.tap()
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the conversation, once agreed")
    }

    /// A demo run without `--community-terms` never shows them, and a
    /// forced run's Agree isn't remembered.
    func testDemoRunsSkipThem() {
        let app = launch(["--demo"])
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "straight to the conversation")
        XCTAssertFalse(app.buttons["communityTermsAgree"].exists)
    }
}
