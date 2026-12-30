// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: a command from the menu bar, or
/// its shortcut, never acts out of sight behind the image viewer. The
/// viewer covers the window, and ⌘W asked to remove the channel behind it
/// (taking the viewer away for the question), ⇧⌘] went on to another
/// conversation unseen, and ⌘P opened Go to Conversation under it, with
/// the keys. Now the viewer closes first, and ⌘W closes the viewer alone.
/// Runs on an iPad or an iPhone Simulator.
@MainActor
final class ImageViewerMenuTests: XCTestCase {
    private var app: XCUIApplication!

    private var composer: XCUIElement { app.textViews["composer"] }

    /// The viewer's Close button, while it's open.
    private var close: XCUIElement { app.buttons["Close"].firstMatch }

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        app.prepareForKeyboardShortcuts()
    }

    /// ada's moon phases GIF, near the bottom of the demo channel, opened.
    private func openTheMoon() {
        let gif = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'moon-phases'"))
            .firstMatch
        XCTAssertTrue(gif.waitForExistence(timeout: 30), "the GIF, loaded")
        // With the on-screen keyboard up, as iOS 26.5's Simulator has it,
        // the GIF is up under the title bar: bring it down, short of the
        // keyboard, and hold, so the list stops and the tap opens the GIF.
        let window = app.windows.firstMatch
        for _ in 0..<4 where !gif.isHittable || gif.frame.midY < window.frame.height * 0.25 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(
                forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
                withVelocity: .slow, thenHoldForDuration: 0.5
            )
        }
        XCTAssertTrue(gif.isHittable, "the GIF, in sight")
        gif.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the viewer")
    }

    /// ⌘W closes the viewer, and leaves the channel behind it as it was:
    /// no question about removing it, and it's still the one showing.
    func testCommandWClosesTheViewerAndNotTheTab() {
        let conversation = composer.label
        openTheMoon()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "⌘W closed the viewer")
        let remove = app.buttons.matching(NSPredicate(format: "label == 'Remove' OR label == 'Leave'")).firstMatch
        XCTAssertFalse(remove.waitForExistence(timeout: 2), "no question about closing the channel behind it")
        XCTAssertEqual(composer.label, conversation, "the same conversation, still open")
    }

    /// ⇧⌘] closes the viewer and goes on to the next conversation, in sight.
    func testNextTabClosesTheViewerFirst() {
        let conversation = composer.label
        openTheMoon()
        app.typeKey("]", modifierFlags: [.command, .shift])
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "⇧⌘] closed the viewer")
        expectation(for: NSPredicate(format: "label != %@", conversation), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }

    /// ⌘P closes the viewer and opens Go to Conversation in front, with the
    /// keys.
    func testCommandPClosesTheViewerFirst() {
        openTheMoon()
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "⌘P closed the viewer")
        let field = app.textFields["Go to Conversation"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Go to Conversation")
        XCTAssertTrue(field.isHittable, "Go to Conversation, in front")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
    }
}
