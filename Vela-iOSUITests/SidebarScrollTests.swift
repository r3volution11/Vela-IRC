// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The sidebar on iPhone and iPad with more than fits (`--demo-busy`): a
/// finger's drag scrolls it to its end, without opening what it started
/// on (#98: a drag gesture on its content, for the Mac's reordering, kept
/// it from scrolling), and a channel still moves from its menu. On iPhone
/// the sidebar is the panel over the conversation (`--panel sidebar`).
/// Run them with an iPhone or an iPad Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17' \
///       -only-testing:Vela-iOSUITests/SidebarScrollTests
@MainActor
final class SidebarScrollTests: XCTestCase {
    private var app: XCUIApplication!

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func launch(_ arguments: [String]) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments + (isPhone ? ["--panel", "sidebar"] : [])
        app.launch()
        self.app = app
        XCTAssertTrue(row("#vela").waitForExistence(timeout: 30), "the sidebar's #vela")
    }

    /// A conversation's row in the sidebar, by its name.
    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// The row, while it's the open conversation's. A query, so asking
    /// whether it exists doesn't fail once the row has gone, as it does
    /// on iPhone when the sidebar's panel goes away.
    private func openRow(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", name)).firstMatch
    }

    /// The sidebar's list: the scroll view with #vela's row in it.
    private var sidebar: XCUIElement {
        app.scrollViews.containing(NSPredicate(format: "label == %@", "#vela")).firstMatch
    }

    private func waitUntil(_ condition: () -> Bool, _ message: @autoclosure () -> String, timeout: TimeInterval = 20,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message(), file: file, line: line)
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// A finger's drag up the sidebar, from low in it to high, held still
    /// at the end so it doesn't fling.
    private func dragUp() {
        let start = sidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.8))
        let end = sidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    func testAFingerScrollsTheSidebarToItsEnd() {
        launch(["--demo-busy"])
        let vela = row("#vela")
        // The last channel of the last network, far below the fold.
        let last = row("#random")
        XCTAssertTrue(last.exists, "Andromeda's #random")
        XCTAssertFalse(last.isHittable, "#random should start out of sight")
        let top = vela.frame.minY
        shot("1 start")

        dragUp()
        waitUntil({ vela.frame.minY < top - 100 }, "one drag should scroll the sidebar: #vela is still at \(vela.frame.minY), from \(top)")
        shot("2 after one drag")
        // A drag scrolls, and never opens the row it started on.
        XCTAssertTrue(vela.isSelected, "#vela should still be the open conversation")

        for _ in 0..<12 where !last.isHittable { dragUp() }
        waitUntil({ last.isHittable }, "#random should come into sight at the sidebar's end")
        shot("3 at the end")
        XCTAssertTrue(vela.isSelected, "#vela should still be the open conversation")

        // What's down there opens with a tap.
        last.tap()
        waitUntil({ !openRow("#vela").exists }, "#random should open")
        if !isPhone {
            XCTAssertTrue(openRow("#random").waitForExistence(timeout: 10), "#random should be the open conversation")
        }
        shot("4 opened")
    }

    /// Without a drag to reorder on a touch screen, a channel moves from
    /// its menu (`BufferMoveMenuItems`); that still works. It takes about
    /// two minutes: while the menu is open, XCTest never sees the app go
    /// idle, so the touch that opens it and the one on Move Down each wait
    /// out its minute first.
    func testMoveDownFromTheMenuStillMovesAChannel() {
        launch([])
        let swift = row("#swift")
        let macdev = row("#macdev")
        XCTAssertLessThan(swift.frame.minY, macdev.frame.minY, "#swift starts above #macdev")
        swift.press(forDuration: 1.2)
        let move = app.buttons.matching(NSPredicate(format: "label == %@", "Move Down")).firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 10), "the menu's Move Down")
        move.tap()
        waitUntil({ swift.frame.minY > macdev.frame.minY }, "#swift should move below #macdev")
        shot("moved down")
    }
}
