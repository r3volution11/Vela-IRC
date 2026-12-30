// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: what's typed in one of Settings →
/// Advanced's token fields is kept when you leave it without pressing
/// Return, as on the Mac. Go on to another field, or close Settings,
/// and it's a value. Before, it was lost: the field never said it had lost the keys
/// on iOS, so nothing committed it. Runs on an iPad or an iPhone Simulator.
@MainActor
final class TokenFieldCommitTests: XCTestCase {
    private var app: XCUIApplication!

    private func type(_ text: String) {
        for character in text { app.typeKey(String(character), modifierFlags: []) }
    }

    private func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    private var search: XCUIElement {
        app.textFields
            .matching(NSPredicate(format: "label BEGINSWITH 'Search settings' OR placeholderValue BEGINSWITH 'Search settings'"))
            .firstMatch
    }

    /// Highlights: Words (`highlight.words`)'s field, where a word is typed.
    private var words: XCUIElement { app.textFields["Add to Highlights: Words"] }

    /// A value of Highlights: Words: its chip.
    private func chip(_ word: String) -> XCUIElement { app.staticTexts[word].firstMatch }

    private func expectFocus(on element: XCUIElement, _ message: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !focused.evaluate(with: element) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(focused.evaluate(with: element), message, file: file, line: line)
    }

    func testLeavingATokenFieldKeepsWhatWasTyped() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        app.prepareForKeyboardShortcuts()

        openAdvanced()
        // ⌘F and the setting's key: its row alone.
        app.typeKey("f", modifierFlags: .command)
        expectFocus(on: search, "⌘F put the keys in the search field")
        type("highlight.words")
        XCTAssertTrue(words.waitForExistence(timeout: 10), "Highlights: Words")

        // Into its field, a word, and Settings closed with ⌘W, with no Return.
        words.tap()
        expectFocus(on: words, "the keys in Highlights: Words")
        type("yy")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Advanced"].waitForNonExistence(timeout: 10), "⌘W closed Settings")

        // Open again: the word is there.
        openAdvanced()
        if !words.exists {
            app.typeKey("f", modifierFlags: .command)
            expectFocus(on: search, "⌘F, again")
            type("highlight.words")
        }
        XCTAssertTrue(words.waitForExistence(timeout: 10), "Highlights: Words, again")
        XCTAssertTrue(chip("yy").waitForExistence(timeout: 10), "closing Settings kept the word typed")

        // Another word, and on to another field (the search field).
        words.tap()
        expectFocus(on: words, "the keys back in Highlights: Words")
        type("zz")
        search.tap()
        expectFocus(on: search, "the keys in the search field")
        XCTAssertTrue(chip("zz").waitForExistence(timeout: 10), "leaving the field kept the word")
        XCTAssertTrue(chip("yy").exists, "the first word, still there")
    }

    /// Settings (⌘,) on Advanced.
    private func openAdvanced() {
        let advancedBar = app.navigationBars["Advanced"]
        // ⌘, now and then never reaches the app from the Simulator's keys:
        // pressed again, it does.
        for _ in 0..<2 where !app.navigationBars["Settings"].exists && !advancedBar.exists {
            app.typeKey(",", modifierFlags: .command)
            _ = app.navigationBars["Settings"].waitForExistence(timeout: 5) || advancedBar.exists
        }
        guard !advancedBar.exists else { return }
        XCTAssertTrue(app.navigationBars["Settings"].exists, "Settings, from ⌘,")
        // Near the end of the list, which makes its rows as they scroll in.
        let advanced = app.buttons["Advanced"].firstMatch
        for _ in 0..<8 where !(advanced.exists && advanced.isHittable) { app.swipeUp() }
        advanced.tap()
        XCTAssertTrue(advancedBar.waitForExistence(timeout: 10), "Settings → Advanced")
    }
}
