// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Vela 2.7's window sizes on iPad, in a window resized by its corner: the
/// drag is live (`UIWindowScene.Geometry.isInteractivelyResizing`), so the
/// message style changes as the conversation's own room crosses its line,
/// mid-drag, and the conversation keeps showing its messages all through
/// it, at the newest line and scrolled up. (An iPhone's turn once blanked
/// the list as a restyle landed inside UIKit's animation.)
///
/// The narrow window needs iPadOS's Windowed Apps (a new Simulator's
/// setting): the test drags the window's corner, as `PadSidebarTests`
/// does, and is skipped with Full Screen Apps.
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
///       -only-testing:Vela-iOSUITests/PadWindowSizeTests
@MainActor
final class PadWindowSizeTests: XCTestCase {
    private var app: XCUIApplication!
    /// The screen's width sideways (SpringBoard's frame stays upright).
    private var screenWidth = 0.0

    /// The newest line in the demo's #vela.
    private static let newest = "new concurrency defaults"

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
    }

    override func tearDown() async throws {
        if let app, app.state == .runningForeground, screenWidth > 0 { try? resizeWindow(fill: true) }
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ arguments: [String]) {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--select", "Libera.Chat/#vela"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].firstMatch.waitForExistence(timeout: 30), "the conversation")
        waitForStill()
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame
        screenWidth = max(screen.width, screen.height)
        // iPadOS keeps a window's size from launch to launch.
        if app.windows.firstMatch.frame.width < screenWidth - 1 { try? resizeWindow(fill: true) }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func line(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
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

    /// Until the window's frame stops moving.
    private func waitForStill(timeout: TimeInterval = 5) {
        var last = ""
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            let now = "\(app.windows.firstMatch.frame)"
            if now == last { return }
            last = now
        }
    }

    /// Drags the window's corner in by `by` points, slowly, as a hand
    /// would, or with `fill`, out until it fills the screen. (A window
    /// filling the screen shrinks about its middle, by twice the drag.)
    private func resizeWindow(by: Double = 0, fill: Bool = false) throws {
        let window = app.windows.firstMatch
        let screen = screenWidth
        let inset = 12.0
        for _ in 0..<(fill ? 3 : 1) where !fill || window.frame.width < screen - 1 {
            let frame = window.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let corner = origin.withOffset(CGVector(dx: frame.maxX - inset, dy: frame.maxY - inset))
            let to = fill ? screen - 2 : frame.maxX - inset - by
            corner.press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: to, dy: frame.maxY - inset)),
                         withVelocity: XCUIGestureVelocity(300), thenHoldForDuration: 0.3)
            waitForStill()
        }
    }

    /// Columns in a window filling the screen sideways; the corner dragged
    /// in until the conversation is too narrow for its text, so it shows
    /// Modern, and back out, so Columns comes back. Each drag at the newest
    /// line, then scrolled up, and the conversation's newest line (or the
    /// line being read) in view after each.
    func testAResizedWindowRestylesAsItCrosses() throws {
        launch(["--window-sizes", "on", "--message-style", "columns", "--size-card-stays"])
        let full = app.windows.firstMatch.frame.width
        XCTAssertGreaterThanOrEqual(full, screenWidth - 1, "the window fills the screen")
        let newest = line(Self.newest)
        XCTAssertTrue(newest.waitForExistence(timeout: 10), "the newest line")
        XCTAssertFalse(app.buttons["Keep Columns"].exists, "Columns fits the whole screen")
        shot("full width, Columns")

        try resizeWindow(by: full * 0.22)
        try XCTSkipIf(app.windows.firstMatch.frame.width >= full - 1, "a narrow window needs Windowed Apps in the iPad's Multitasking settings")
        waitUntil(newest.exists && newest.isHittable, "the newest line in view after the drag in")
        let narrowed = app.buttons["Keep Columns"].waitForExistence(timeout: 5)
        shot("narrowed to \(Int(app.windows.firstMatch.frame.width)) pt, \(narrowed ? "Modern and the card" : "no card")")

        try resizeWindow(fill: true)
        waitUntil(newest.exists && newest.isHittable, "the newest line in view after the drag out")
        waitUntil(!app.buttons["Keep Columns"].exists, "Columns back, the card gone")
        shot("full width again, Columns")

        // Scrolled up: lines well above the newest, the top of the
        // conversation still above them.
        let list = app.scrollViews.firstMatch
        list.swipeDown(velocity: .fast)
        waitForStill()
        XCTAssertFalse(newest.isHittable, "scrolled up")
        shot("scrolled up, Columns")
        try resizeWindow(by: full * 0.22)
        waitForStill()
        XCTAssertFalse(newest.isHittable, "still up the conversation after the drag in")
        shot("scrolled up, narrowed")
        try resizeWindow(fill: true)
        waitForStill()
        XCTAssertFalse(newest.isHittable, "still up the conversation after the drag out")
        shot("scrolled up, full width again")
    }
}
