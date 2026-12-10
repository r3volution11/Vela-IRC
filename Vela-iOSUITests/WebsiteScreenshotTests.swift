// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The iPhone and iPad screenshots on velairc.app that need a touch, which
/// a launch argument can't give: a message's menu and the image viewer on
/// iPhone, and an iPad turned to landscape. `website/scripts/screenshots-ios.sh`
/// runs this class on Simulators of its own and saves the screenshots it
/// attaches (each named after its file in
/// `website/public/screenshots/ios/`, with a take number); the iPad stays
/// in landscape after
/// `testTurnIPadToLandscape`, for the shots the script takes next.
///
/// Every test skips unless `VELA_WEBSITE_SCREENSHOTS=1` is set for the
/// test runner (`TEST_RUNNER_VELA_WEBSITE_SCREENSHOTS=1` in xcodebuild's
/// environment), so a run of the whole target passes over them. The demo's
/// images load from Wikimedia Commons, so the image viewer needs the
/// network.
@MainActor
final class WebsiteScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["VELA_WEBSITE_SCREENSHOTS"] == "1",
            "Only for website/scripts/screenshots-ios.sh"
        )
        continueAfterFailure = false
    }

    /// The demo in Palenight, the dark theme of the site's screenshots,
    /// with its clock at the status bar's 9:41 (the script's `clock`).
    private func launch() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--theme", "Palenight"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
    }

    /// Lets images load and animations finish, without a bare sleep.
    private func settle(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// The whole screen, status bar included, kept with the results: three
    /// takes a second apart (`<name>-take1`…), as the Simulator now and
    /// then draws the Dynamic Island over the status bar. The script keeps
    /// the first take without it.
    private func shot(_ name: String) {
        for take in 1...3 {
            if take > 1 { settle(1) }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(name)-take\(take)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// iphone-message-menu: the menu for wren's mention of you, with your
    /// most used reactions above it.
    func testMessageMenu() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        launch()
        let message = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'"))
            .firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10), "the message")
        // The GIF and link card above it, loaded.
        settle(6)
        message.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5), "the message's menu")
        settle(1.5)
        shot("iphone-message-menu")
    }

    /// iphone-image-viewer: ada's spinning earth, full screen.
    func testImageViewer() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        launch()
        let image = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'Rotating_earth'"))
            .firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 30), "the GIF, loaded")
        settle(2)
        image.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "the viewer")
        settle(2)
        shot("iphone-image-viewer")
    }

    /// Turns the iPad to landscape, where the sidebar, the conversation and
    /// the member list all have room. The Simulator stays turned when the
    /// test ends.
    func testTurnIPadToLandscape() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let deadline = Date().addingTimeInterval(10)
        while window.frame.width <= window.frame.height, Date() < deadline { settle(0.2) }
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "in landscape")
    }
}
