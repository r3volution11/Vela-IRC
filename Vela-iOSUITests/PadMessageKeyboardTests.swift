// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The messages from a hardware keyboard on iPad, as on the Mac: ⌥⌘2
/// gives them the focus, the arrows choose a message, Space opens its
/// menu, R replies, a letter goes to the message box and Esc goes back
/// there. iPad only; run it with an iPad Simulator (see PadSidebarTests).
@MainActor
final class PadMessageKeyboardTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
        app.prepareForKeyboardShortcuts()
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    /// The messages while they have the focus: an element named Messages,
    /// whose value is the selected message.
    private var messages: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Messages'")).firstMatch
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Esc. The Simulator's synthesized Esc never reaches the app (nor the
    /// message box, which handles it too; a keyboard's does), so this sends
    /// ⌘., which iPadOS takes as Esc.
    private func escape() {
        app.typeKey(".", modifierFlags: .command)
    }

    private func selected() -> String {
        (messages.value as? String) ?? ""
    }

    private func waitForSelection(changedFrom previous: String, _ message: String) {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            let now = selected()
            if !now.isEmpty, now != previous { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message)
    }

    func testTheKeysChooseAndActOnMessages() throws {
        try launch()

        // ⌥⌘2 (Go → Focus Messages): the newest message is selected.
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(messages.waitForExistence(timeout: 5), "the messages have the focus")
        waitForSelection(changedFrom: "", "a message selected")
        let newest = selected()
        shot("newest selected")

        // ↑ twice: older messages.
        app.typeKey(.upArrow, modifierFlags: [])
        waitForSelection(changedFrom: newest, "↑ selects the message before")
        let older = selected()
        app.typeKey(.upArrow, modifierFlags: [])
        waitForSelection(changedFrom: older, "↑ again")
        let oldest = selected()
        app.typeKey(.downArrow, modifierFlags: [])
        waitForSelection(changedFrom: oldest, "↓ comes back")
        XCTAssertEqual(selected(), older)
        shot("moved")

        // Space: the message's actions, listed in the palette: what a touch
        // and hold offers, and its sender's menu.
        let selectedMessage = selected()
        app.typeKey(" ", modifierFlags: [])
        let copyText = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Copy Text'")).firstMatch
        XCTAssertTrue(copyText.waitForExistence(timeout: 5), "Space lists the message's actions")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Copy Nick'")).firstMatch.exists)
        shot("actions")
        // Esc: back to the messages, the same one selected.
        escape()
        XCTAssertTrue(copyText.waitForNonExistence(timeout: 5), "Esc closes the list")
        XCTAssertTrue(messages.waitForExistence(timeout: 5), "the messages have the focus again")
        XCTAssertEqual(selected(), selectedMessage, "the same message selected")

        // Typing narrows the list; Return runs the action.
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(copyText.waitForExistence(timeout: 5))
        // Key by key, as from a keyboard (typeText would use the on-screen one).
        for letter in "reply" { app.typeKey(String(letter), modifierFlags: []) }
        XCTAssertTrue(copyText.waitForNonExistence(timeout: 5), "typing narrows the list")
        // Return runs it; the Simulator's synthesized Return, like its Esc,
        // never reaches the app (a keyboard's does), so the row is tapped,
        // which runs it the same way.
        // The list's button: a quoted reply's arrow in the messages, an
        // image also called Reply, can come first among all elements (it
        // did on iOS 26, scrolled out of view).
        app.buttons.matching(NSPredicate(format: "label == 'Reply'")).firstMatch.tap()
        let replying = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Replying to'")).firstMatch
        XCTAssertTrue(replying.waitForExistence(timeout: 5), "Reply from the list")
        shot("replying from the list")
        escape()

        // R: a reply straight from the messages.
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(messages.waitForExistence(timeout: 5))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(replying.waitForExistence(timeout: 5), "R replies")

        // A letter typed in the messages goes to the message box.
        escape()
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(messages.waitForExistence(timeout: 5))
        app.typeKey("h", modifierFlags: [])
        let typed = NSPredicate(format: "value CONTAINS 'h'")
        expectation(for: typed, evaluatedWith: composer)
        waitForExpectations(timeout: 5)

        // Esc: back to the message box, the selection gone.
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(messages.waitForExistence(timeout: 5))
        let typedBefore = (composer.value as? String) ?? ""
        escape()
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        expectation(for: focused, evaluatedWith: composer)
        waitForExpectations(timeout: 5)
        // ⌘. comes as "." typing UIKit's name for Esc: nothing typed.
        let typedAfter = (composer.value as? String) ?? ""
        XCTAssertFalse(typedAfter.contains("UIKeyInput"), "Esc typed nothing: \(typedAfter)")
        XCTAssertEqual(typedAfter, typedBefore, "the message box as it was")
        shot("back in the message box")
    }
}
