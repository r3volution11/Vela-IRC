// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Vela Dev's `--show-touches` (Debug builds; `ShowTouches` in VelaUI's
/// DevTools), which draws touches and the keys pressed for recordings,
/// takes none of them: with it on, a tap still opens a conversation, a drag
/// still scrolls it, a touch and hold still opens a message's menu, and the
/// keyboard's shortcuts still work. It goes at a pace to watch: record the
/// Simulator while it runs (`xcrun simctl io <udid> recordVideo`) to see
/// the marks (a white ring with a rainbow band inside, there the whole time
/// a finger is down) and the caption. Runs on an
/// iPhone or an iPad, in the demo's theme or the one
/// `TEST_RUNNER_VELA_SHOW_TOUCHES_THEME` names in xcodebuild's environment.
@MainActor
final class ShowTouchesTests: XCTestCase {
    private var app: XCUIApplication!

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    func testTouchesAndKeysStillReachVela() {
        continueAfterFailure = false
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--show-touches"]
        // TEST_RUNNER_VELA_SHOW_TOUCHES_THEME="Vela Day" for a light theme.
        if let theme = ProcessInfo.processInfo.environment["VELA_SHOW_TOUCHES_THEME"] {
            app.launchArguments += ["--theme", theme]
        }
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the conversation")
        pause(1)

        // A drag down #vela's conversation goes back through it.
        let x: CGFloat = isPad ? 0.6 : 0.5
        point(x, 0.3).press(forDuration: 0.05, thenDragTo: point(x, 0.75), withVelocity: XCUIGestureVelocity(rawValue: 700), thenHoldForDuration: 0.2)
        let jump = app.buttons["Jump to Present"]
        XCTAssertTrue(jump.waitForExistence(timeout: 5), "the drag went through: scrolled back")
        pause(0.6)
        jump.tap()
        XCTAssertTrue(jump.waitForNonExistence(timeout: 5), "the tap went through: back at the newest")
        pause(1)

        // A touch and hold on wren's mention opens its menu; a tap outside
        // closes it. The mark stays the whole time the finger is down.
        let mention = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'")).firstMatch
        XCTAssertTrue(mention.waitForExistence(timeout: 5), "wren's mention")
        mention.press(forDuration: 1.2)
        let reply = app.buttons["Reply"]
        XCTAssertTrue(reply.waitForExistence(timeout: 5), "the hold went through: the message's menu")
        pause(1)
        point(0.9, 0.3).tap()
        XCTAssertTrue(reply.waitForNonExistence(timeout: 5), "the menu closed")
        pause(1)

        // A tap opens #swift from the sidebar (on iPhone, shown first).
        let swift = app.buttons.matching(NSPredicate(format: "label == '#swift'")).firstMatch
        let showSidebar = app.buttons["Show Networks and Channels"]
        if showSidebar.exists, !swift.exists {
            showSidebar.tap()
            pause(0.8)
        }
        XCTAssertTrue(swift.waitForExistence(timeout: 5), "#swift in the sidebar")
        swift.tap()
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift' AND label CONTAINS 'members'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the tap went through: #swift is open")
        let hide = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).firstMatch
        if hide.exists { hide.tap() }
        pause(1)

        // Keys: typing, then ⇧⌘P opens Search or Commands and ⌘. (Esc, as
        // the Simulator passes it on) closes it.
        app.prepareForKeyboardShortcuts()
        for character in "hello" {
            app.typeKey(String(character), modifierFlags: [])
            pause(0.12)
        }
        pause(1.2)
        app.typeKey("p", modifierFlags: [.command, .shift])
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "⇧⌘P went through")
        pause(1.2)
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "⌘. went through")
        pause(2)
    }
}
