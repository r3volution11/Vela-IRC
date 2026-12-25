// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Vela 2.7's window sizes on iPhone, turned: the message layout follows
/// the conversation's width and the window layout the window's, as the
/// phone turns. They're on in every build since 2.7; the tests still pass
/// `--window-sizes on`, which wins over a `--window-sizes off` before it, and
/// `--window-sizes off` where they check that Vela lays out as 2.6 did.
///
/// Run them with an iPhone Simulator (the sideways rail needs a Plus or Pro
/// Max, whose sideways layout has both lists; others skip it):
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
///       -only-testing:Vela-iOSUITests/WindowSizeTests
@MainActor
final class WindowSizeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
    }

    override func tearDown() async throws {
        // The next test (and the next class) starts upright.
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ arguments: [String]) {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--select", "Libera.Chat/#vela"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].firstMatch.waitForExistence(timeout: 30), "the conversation")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func waitUntil(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String, timeout: TimeInterval = 15,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message(), file: file, line: line)
    }

    /// `condition` holds all through the next `duration` seconds.
    private func holds(_ condition: @autoclosure () -> Bool, for duration: TimeInterval, _ message: @autoclosure () -> String,
                       file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end {
            guard condition() else {
                XCTFail(message(), file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private func turn(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        let window = app.windows.firstMatch
        if orientation.isLandscape {
            waitUntil(window.frame.width > window.frame.height, "sideways")
        } else {
            waitUntil(window.frame.width < window.frame.height, "upright")
        }
    }

    /// Columns upright is too narrow for its text, so the conversation shows
    /// Modern and the card says so; turned sideways there's room, so Columns
    /// is back and the card has gone; upright again, Modern and the card,
    /// since nobody answered it. (`--size-card-stays` keeps the card from
    /// going by itself while the phone turns.)
    ///
    /// A Plus or Pro Max sideways has the lists beside the conversation,
    /// which leave Columns too little room still: Modern and the card stay,
    /// all through the turn and after it. The turn's sizes commit once it's
    /// over, so the style doesn't come and go as it ends (it did while a
    /// turn's sizes were predicted before it: Columns for a moment, then
    /// Modern and the card again).
    func testTheMessageStyleFollowsTheTurn() {
        launch(["--window-sizes", "on", "--message-style", "columns", "--size-card-stays"])
        let keep = app.buttons["Keep Columns"]
        XCTAssertTrue(keep.waitForExistence(timeout: 15), "upright: Modern for Columns, and the card")
        shot("upright, Modern")
        // How wide it'll be sideways, read while it's still: the window's
        // frame mid-turn is somewhere on the way.
        let sideways = app.windows.firstMatch.frame.height

        turn(.landscapeLeft)
        if sideways >= 896 {
            holds(keep.exists, for: 3, "sideways on a Plus or Pro Max: the lists leave Columns no room, so the card stays")
            shot("sideways, Modern beside the lists")
        } else {
            waitUntil(!keep.exists, "sideways: Columns fits, and the card goes")
            shot("sideways, Columns")
        }

        turn(.portrait)
        XCTAssertTrue(keep.waitForExistence(timeout: 15), "upright again: Modern, and the card again")
        shot("upright again, Modern")
    }

    /// With the window sizes off, Columns stays Columns upright, as in 2.6,
    /// and no card shows.
    func testOffColumnsStaysColumns() {
        launch(["--window-sizes", "off", "--message-style", "columns"])
        turn(.landscapeLeft)
        turn(.portrait)
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        XCTAssertFalse(app.buttons["Keep Columns"].exists, "no card with the window sizes off")
    }

    /// A Plus or Pro Max held sideways has the sidebar and the member list
    /// side by side, and a window that wide is Medium: with the member list
    /// shown, the sidebar steps back to its rail (Show Sidebar), as in a
    /// Medium iPad or Mac window. With the window sizes off, both lists
    /// stay, as in 2.6.
    func testSidewaysOnTheBiggestPhonesTheSidebarStepsBack() throws {
        for on in [true, false] {
            launch(["--window-sizes", on ? "on" : "off", "--set", "memberList.visible=true"])
            turn(.landscapeLeft)
            let window = app.windows.firstMatch
            try XCTSkipUnless(window.frame.width >= 896, "a Plus or Pro Max: \(window.frame.width) points sideways")
            let showSidebar = app.buttons["Show Sidebar"]
            if on {
                XCTAssertTrue(showSidebar.waitForExistence(timeout: 10), "on: the sidebar at its rail by the member list")
                shot("sideways, the rail")
            } else {
                RunLoop.current.run(until: Date().addingTimeInterval(1.5))
                XCTAssertFalse(showSidebar.exists, "off: both lists, as in 2.6")
                shot("sideways, both lists (off)")
            }
            turn(.portrait)
            app.terminate()
        }
    }
}
