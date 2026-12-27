// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: a sheet over the conversation,
/// such as Settings or a Recap, takes the keys from the message box behind
/// it, and closing it gives them back, as closing the Mac's Settings
/// window does (#163). Letters never went in behind a sheet, but the keys
/// the message box answers itself did: Tab completed a nick there, and ↑,
/// Esc and ⌘Z went to it too. Runs on an iPad or an iPhone Simulator.
@MainActor
final class SheetKeysTests: XCTestCase {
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

    func testSettingsTakesTheKeysAndGivesThemBack() {
        launch()
        let before = typeTheStartOfANick()
        app.typeKey(",", modifierFlags: .command)
        let settings = app.navigationBars["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings, from ⌘,")
        expectTheKeysOutOfTheMessageBox(behind: settings, after: before, closing: app.buttons["Done"].firstMatch)
    }

    func testARecapTakesTheKeysAndGivesThemBack() {
        launch()
        let before = typeTheStartOfANick()
        app.typeKey("r", modifierFlags: [.command, .shift])
        let share = app.buttons["Share as Markdown"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the Recap sheet, from ⇧⌘R")
        expectTheKeysOutOfTheMessageBox(behind: share, after: before, closing: app.buttons["Done"].firstMatch)
    }

    /// "nad", in the message box: Tab there would complete nadia.
    private func typeTheStartOfANick() -> String {
        for key in "nad" { app.typeKey(String(key), modifierFlags: []) }
        expectation(for: NSPredicate(format: "value ==[c] 'nad'"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        return value(of: composer)
    }

    /// With `sheet` open, Tab and a letter don't reach the message box
    /// behind it; after `close` is tapped, the message box has the keys
    /// again, and a letter typed goes in.
    private func expectTheKeysOutOfTheMessageBox(behind sheet: XCUIElement, after before: String, closing close: XCUIElement,
                                                 file: StaticString = #filePath, line: UInt = #line) {
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey("q", modifierFlags: [])
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the sheet's Done", file: file, line: line)
        close.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "the sheet, closed", file: file, line: line)
        XCTAssertEqual(value(of: composer), before, "nothing changed behind the sheet", file: file, line: line)
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        app.typeKey("j", modifierFlags: [])
        expectation(for: NSPredicate(format: "value ==[c] %@", before + "j"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
