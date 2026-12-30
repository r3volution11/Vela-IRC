// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad (and iPhone): File → Close Tab (⌘W) closes the
/// conversation that's open, as in the Mac's main window, asking first
/// where that asks; it closes Settings, and leaves what's behind Activity
/// alone, and a console, without closing Vela's window; the keys
/// staying in the message box as a key moves to the next conversation
/// (and the on-screen keyboard going down as a touch does); and the
/// Activity list's keys: ↑ and ↓, ⌘Z and Esc (Return and Delete too, which
/// the Simulator never passes on from XCUITest; `ActivityKey`'s unit tests
/// check them). Runs on an iPad or an iPhone Simulator.
@MainActor
final class KeyboardActionsTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(_ settings: [String] = [], arguments: [String] = []) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + settings.flatMap { ["--set", $0] } + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func row(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func showSidebar(for row: XCUIElement) {
        let button = app.buttons["Show Networks and Channels"]
        if button.exists, !row.exists { button.tap() }
    }

    private func hideSidebar() {
        let dim = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).firstMatch
        if dim.exists { dim.tap() }
    }

    /// Opens `label`'s conversation from the sidebar, then readies the keys.
    private func open(_ label: String) {
        let row = row(label)
        showSidebar(for: row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), label)
        row.tap()
        hideSidebar()
        app.prepareForKeyboardShortcuts()
    }

    private func escape() {
        app.typeKey(".", modifierFlags: .command)
    }

    // MARK: Close Tab

    func testCommandWClosesTheConversationAndCommandZBringsItBack() {
        launch()
        open("Conversation with marisol")
        app.typeKey("w", modifierFlags: .command)
        let marisol = row("Conversation with marisol")
        showSidebar(for: marisol)
        XCTAssertTrue(marisol.waitForNonExistence(timeout: 5), "⌘W closed marisol's conversation")
        shot("closed")
        hideSidebar()

        app.textViews["composer"].tap()
        app.typeKey("z", modifierFlags: .command)
        showSidebar(for: marisol)
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "⌘Z put it back")
    }

    func testCommandWAsksBeforeRemovingAChannel() {
        launch()
        open("#swift")
        app.typeKey("w", modifierFlags: .command)
        let remove = app.buttons["Remove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "Remove #swift? (channels.confirmRemove)")
        shot("asks")
        // No Cancel button in the popover: a tap outside it puts it away.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.55)).tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "cancelled")
        let swift = row("#swift")
        showSidebar(for: swift)
        XCTAssertTrue(swift.waitForExistence(timeout: 5), "still there")
    }

    /// ⌘W with Settings in front closes Settings, as it closes the Mac's
    /// Settings window: not the conversation behind it, nor Vela's window.
    func testCommandWClosesSettingsAndLeavesTheConversationBehindIt() {
        launch()
        open("Conversation with marisol")
        let composer = app.textViews["composer"]
        let conversation = composer.label
        app.typeKey(",", modifierFlags: .command)
        let settings = app.navigationBars["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(settings.waitForNonExistence(timeout: 5), "⌘W closed Settings")
        expectTheWindowStaysOpen(showing: composer, "the conversation, after ⌘W closed Settings")
        XCTAssertEqual(composer.label, conversation, "the same conversation, still open")
        let marisol = row("Conversation with marisol")
        showSidebar(for: marisol)
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "⌘W didn't close what was behind Settings")
    }

    /// A console has nothing to close: ⌘W does nothing, rather than going on
    /// to iPadOS's Close Window.
    func testCommandWOnAConsoleLeavesTheWindowOpen() {
        launch(arguments: ["--select", "Libera.Chat/*"])
        app.prepareForKeyboardShortcuts()
        app.typeKey("w", modifierFlags: .command)
        expectTheWindowStaysOpen(showing: app.textViews["composer"], "the console, after ⌘W")
    }

    func testCommandWLeavesTheConversationBehindActivityAlone() {
        launch()
        open("Conversation with marisol")
        app.typeKey("a", modifierFlags: [.command, .shift])
        let header = app.staticTexts["Activity"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5), "Activity, from ⇧⌘A")
        app.typeKey("w", modifierFlags: .command)
        expectTheWindowStaysOpen(showing: header, "Activity, after ⌘W")
        escape()
        XCTAssertTrue(header.waitForNonExistence(timeout: 5), "Esc closed Activity")
        let marisol = row("Conversation with marisol")
        showSidebar(for: marisol)
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "⌘W didn't close what was behind Activity")
    }

    /// For 2 seconds, Vela keeps running in front, still showing `element`:
    /// ⌘W closed neither the window (iPadOS's Close Window ends the app,
    /// which has one) nor what's in front. Reading `state` and `exists`
    /// doesn't relaunch an app that's gone, as a tap would.
    private func expectTheWindowStaysOpen(showing element: XCUIElement, _ message: String,
                                          file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            XCTAssertEqual(app.state, .runningForeground, "Vela, still open: \(message)", file: file, line: line)
            XCTAssertTrue(element.exists, message, file: file, line: line)
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
    }

    // MARK: Next Conversation

    /// ⌥⌘↓ with the keys in the message box: the next conversation's
    /// message box has them, as on the Mac, and a letter typed goes in.
    func testNextConversationKeepsTheKeysInTheMessageBox() {
        launch()
        app.prepareForKeyboardShortcuts()
        let before = app.textViews["composer"].label
        app.typeKey(.downArrow, modifierFlags: [.option, .command])
        expectTheKeysInTheMessageBox(after: before)
        shot("next conversation")
    }

    /// ⌘1, then ⌘2, with the keys in the message box: each tab's message
    /// box has them in turn. (⌘1 may be the tab that's open already; ⌘2 is
    /// another.)
    func testCommandNumberKeepsTheKeysInTheMessageBox() {
        launch()
        app.prepareForKeyboardShortcuts()
        // Its buttons are there only for the shortcuts (`shortcutOnly()`),
        // out of the tree.
        XCTAssertFalse(app.buttons["Select Tab 1"].exists, "⌘1's button isn't in the tree")
        let composer = app.textViews["composer"]
        app.typeKey("1", modifierFlags: .command)
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        let first = composer.label
        app.typeKey("2", modifierFlags: .command)
        expectTheKeysInTheMessageBox(after: first)
    }

    /// Go: Next Conversation from Search or Commands, opened with ⇧⌘P: the
    /// field gives the keys back as it closes, and they go on to the next
    /// conversation's message box (#101 and #149 together).
    func testNextConversationFromSearchOrCommandsKeepsTheKeys() {
        launch()
        app.prepareForKeyboardShortcuts()
        let before = app.textViews["composer"].label
        app.typeKey("p", modifierFlags: [.command, .shift])
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Search or Commands")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
        for key in "next" { app.typeKey(String(key), modifierFlags: []) }
        let command = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Go: Next Conversation'")).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 10), "Go: Next Conversation")
        command.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the field, closed")
        expectTheKeysInTheMessageBox(after: before)
    }

    /// ⌘P, then a conversation chosen in its list: the palette's field
    /// gives the keys back as it closes, and the chosen conversation's
    /// message box has them (#150 and #149 together).
    func testGoToConversationKeepsTheKeys() {
        launch()
        app.prepareForKeyboardShortcuts()
        let before = app.textViews["composer"].label
        app.typeKey("p", modifierFlags: .command)
        let field = app.textFields["Go to Conversation"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Go to Conversation")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 10)
        for key in "swif" { app.typeKey(String(key), modifierFlags: []) }
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "#swift")
        row.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "the palette, closed")
        expectTheKeysInTheMessageBox(after: before)
    }

    /// Another conversation chosen by touch, with the on-screen keyboard
    /// up for the message box: it goes down, rather than staying up over
    /// the messages you came to read.
    func testATouchOnAnotherConversationPutsTheKeyboardAway() {
        launch()
        let composer = app.textViews["composer"]
        composer.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the on-screen keyboard, for the message box")
        let before = composer.label
        let marisol = row("Conversation with marisol")
        showSidebar(for: marisol)
        XCTAssertTrue(marisol.waitForExistence(timeout: 5), "marisol's conversation")
        marisol.tap()
        hideSidebar()
        expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "the keyboard, gone with the message box it was for")
        // And it stays down: the next message box doesn't take the keys late.
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            XCTAssertFalse(keyboard.exists, "the keyboard, up again for the next message box")
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        shot("another conversation, by touch")
    }

    /// The message box is another conversation's than `label`'s, has the
    /// keys, and a letter typed goes in (as "J", starting a sentence).
    private func expectTheKeysInTheMessageBox(after label: String) {
        let composer = app.textViews["composer"]
        expectation(for: NSPredicate(format: "label != %@", label), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        let before = (composer.value as? String) ?? ""
        app.typeKey("j", modifierFlags: [])
        expectation(for: NSPredicate(format: "value ==[c] %@", before + "j"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }

    // MARK: Activity

    /// Activity's rows: "wren mentioned you in #vela on Libera.Chat, …".
    private var activityRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS ' on Libera.Chat, ' OR label CONTAINS ' on OFTC, ' OR label CONTAINS ' on Ergo Testnet, '"))
    }

    private func waitForCount(_ count: Int, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(5)
        while activityRows.count != count, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertEqual(activityRows.count, count, message, file: file, line: line)
    }

    func testActivityFromTheKeyboard() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("a", modifierFlags: [.command, .shift])
        let header = app.staticTexts["Activity"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5), "Activity, from ⇧⌘A")
        XCTAssertTrue(activityRows.firstMatch.waitForExistence(timeout: 5), "its entries")
        let count = activityRows.count
        XCTAssertGreaterThan(count, 1)

        // ↓ and ↑ move the selection.
        app.typeKey(.downArrow, modifierFlags: [])
        let selected = activityRows.matching(NSPredicate(format: "selected == true")).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 3), "↓ selected an entry")
        let first = selected.label
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertEqual(selected.label, first, "↓ then ↑ came back to it")

        // Removing one shows Undo in the list. Return and Delete open and
        // remove the selected entry with a keyboard, but the Simulator never
        // hands XCUITest's synthesized Return or Delete to the app (its Esc
        // neither: ⌘. stands in), so the entry's menu removes it here.
        activityRows.firstMatch.press(forDuration: 1.0)
        let remove = app.buttons["Remove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "Remove in the entry's menu")
        remove.tap()
        waitForCount(count - 1, "removed")
        let undo = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Removed from Activity' AND label CONTAINS 'Undo'")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "Undo in the list")
        shot("removed")

        // ⌘Z puts it back; Esc closes the list.
        app.typeKey("z", modifierFlags: .command)
        waitForCount(count, "⌘Z put it back")
        escape()
        XCTAssertTrue(header.waitForNonExistence(timeout: 5), "Esc closed it")
    }
}
