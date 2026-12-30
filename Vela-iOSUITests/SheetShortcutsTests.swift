// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: a sheet's own shortcuts reach it,
/// whatever had the keys as it opened, and closing it gives them back.
///
/// With the messages selected (⌥⌘2), the keys stayed with them as a
/// Recap opened: Esc didn't close it, and ↑ and ↓ moved the selection
/// behind it. With a nick started in the message box, a Recap or Find
/// Channels opened at once had the keys, but lost them to the window
/// behind it a second or so later, most times: then Esc closed neither.
/// Every sheet now takes the keys as it opens (`takesKeysFromBehind()`,
/// which `SheetKeysSourceTests` holds for each one). Runs on an iPad or
/// an iPhone Simulator.
@MainActor
final class SheetShortcutsTests: XCTestCase {
    private var app: XCUIApplication!

    private var composer: XCUIElement { app.textViews["composer"] }

    private func launch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        app.prepareForKeyboardShortcuts()
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }

    private func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    /// Esc. The Simulator's own never reaches the app; iOS takes ⌘. as Esc.
    private func escape() {
        app.typeKey(".", modifierFlags: .command)
    }

    func testEscClosesARecapOpenedFromTheMessageBox() {
        launch()
        let before = typeTheStartOfANick()
        app.typeKey("r", modifierFlags: [.command, .shift])
        let share = app.buttons["Share as Markdown"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the Recap sheet, from ⇧⌘R")
        // Done writing: while it writes, ⌘. stops it.
        XCTAssertTrue(app.buttons["Stop"].waitForNonExistence(timeout: 30), "the Recap, done writing")
        expectEscToClose(share, before: before)
    }

    func testEscClosesFindChannelsOpenedFromTheMessageBox() {
        launch()
        let before = typeTheStartOfANick()
        app.typeKey("j", modifierFlags: .command)
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10), "Find Channels, from ⌘J")
        expectEscToClose(done, before: before)
    }

    /// With the messages selected, a Recap takes the keys (↑ doesn't move
    /// the selection behind it, and a letter doesn't go on to the message
    /// box), Esc closes it, and the messages have the keys again: ↑ selects
    /// the message before.
    func testASheetGivesTheMessagesTheirKeysBack() {
        launch()
        let messages = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Messages'")).firstMatch
        // ⌥⌘2 (Go → Focus Messages): the newest message is selected. Now
        // and then iPad 26.5's Simulator is slow with it, or loses it:
        // pressed again, it comes. Given time first, since one that came
        // after the Recap opened would take the keys behind it.
        let selected = NSPredicate(format: "value != nil AND value != ''")
        for _ in 0..<2 where !(messages.exists && selected.evaluate(with: messages)) {
            app.typeKey("2", modifierFlags: [.option, .command])
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline, !(messages.exists && selected.evaluate(with: messages)) {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        XCTAssertTrue(messages.exists && selected.evaluate(with: messages), "⌥⌘2 selected a message")
        let newest = value(of: messages)
        let typed = value(of: composer)

        app.typeKey("r", modifierFlags: [.command, .shift])
        let share = app.buttons["Share as Markdown"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the Recap sheet, from ⇧⌘R")
        XCTAssertTrue(app.buttons["Stop"].waitForNonExistence(timeout: 30), "the Recap, done writing")
        app.typeKey(.upArrow, modifierFlags: [])
        app.typeKey("q", modifierFlags: [])
        escape()
        XCTAssertTrue(share.waitForNonExistence(timeout: 10), "Esc closed the Recap")
        XCTAssertEqual(value(of: composer), typed, "the letter didn't go in behind the Recap")

        XCTAssertTrue(messages.waitForExistence(timeout: 10), "the messages have the keys again")
        XCTAssertEqual(value(of: messages), newest, "↑ didn't move the selection behind the Recap")
        app.typeKey(.upArrow, modifierFlags: [])
        expectation(for: NSPredicate(format: "value != %@", newest), evaluatedWith: messages)
        waitForExpectations(timeout: 10)
    }

    /// "nad", in the message box, and on at once, as people type: a sheet
    /// opened before nadia's suggestion showed over the box had the keys,
    /// then most times lost them to the window behind it a second or so
    /// later. Waited for, the suggestion came first and the sheet kept them.
    private func typeTheStartOfANick() -> String {
        for key in "nad" { app.typeKey(String(key), modifierFlags: []) }
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, value(of: composer).lowercased() != "nad" {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertEqual(value(of: composer).lowercased(), "nad", "nad, in the message box")
        return value(of: composer)
    }

    /// With `sheet` open, a letter doesn't reach the message box behind it,
    /// and Esc closes it; then the message box has the keys again, with
    /// what it had.
    private func expectEscToClose(_ sheet: XCUIElement, before: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        // A moment after it opened, as a person would: with a nick started,
        // the keys went back behind the sheet a second or so after it
        // opened, so pressed at once, Esc worked.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        app.typeKey("q", modifierFlags: [])
        escape()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Esc closed the sheet", file: file, line: line)
        XCTAssertEqual(value(of: composer), before, "nothing went in behind the sheet", file: file, line: line)
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
