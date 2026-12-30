// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: a sheet over the conversation,
/// such as Settings or a Recap, takes the keys from the message box behind
/// it, and closing it gives them back, as closing the Mac's Settings
/// window does (#163). Letters never went in behind a sheet, but the keys
/// the message box answers itself did: Tab completed a nick there, and ↑,
/// Esc and ⌘Z went to it too. The image viewer takes them as well, and its
/// own shortcuts work (#206). Runs on an iPad or an iPhone Simulator.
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

    /// The image viewer, opened with the keys in the message box: ⌘= and
    /// ⌘0 zoom it, ⌘. closes it, and nothing typed meanwhile goes in behind
    /// it. Before, they all went to the message box, and the viewer stayed
    /// open (#206). Tab stays in the viewer too: on iPad, UIKit's Tab focus
    /// moved the keys behind it, to the nick suggestion (iPadOS 26) or a
    /// message's text (iPadOS 27), then the message box, where Tab
    /// completed the nick and the letter after it went in ("nadia: q").
    func testTheImageViewerTakesTheKeysAndGivesThemBack() {
        launch()
        let before = typeTheStartOfANick()
        // ada's moon phases GIF, near the bottom of the demo channel.
        let gif = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'moon-phases'"))
            .firstMatch
        XCTAssertTrue(gif.waitForExistence(timeout: 30), "the GIF, loaded")
        // With the on-screen keyboard up, as iOS 26.5's Simulator has it,
        // the GIF is up under the title bar: bring it down, short of the
        // keyboard, which a drag into would put away, and hold, so the list
        // stops and the tap opens the GIF rather than stopping the list.
        let window = app.windows.firstMatch
        for _ in 0..<4 where !gif.isHittable || gif.frame.midY < window.frame.height * 0.25 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(
                forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
                withVelocity: .slow, thenHoldForDuration: 0.5
            )
        }
        XCTAssertTrue(gif.isHittable && gif.frame.midY >= window.frame.height * 0.25, "the GIF, in sight")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        gif.tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the viewer")
        // Three: from the suggestion behind the viewer, iPadOS 26 took two
        // more to reach the message box.
        for _ in 0..<3 { app.typeKey(.tab, modifierFlags: []) }
        app.typeKey("q", modifierFlags: [])
        // ⌘= and ⌘0: the iOS 27.2 Simulator passes ⌘+ and ⌘− on to the app
        // only now and then.
        let image = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Animated image'")).firstMatch
        expectZoom("Zoom 150%", of: image, after: "=")
        expectZoom("Fit to screen", of: image, after: "0")
        // Esc: the Simulator's own never reaches the app; iOS takes ⌘. as Esc.
        app.typeKey(".", modifierFlags: .command)
        expectTheKeysBack(closed: close, before: before)
    }

    /// The zoom VoiceOver reads on the viewer's `image` once `key` is
    /// pressed with ⌘.
    private func expectZoom(_ zoom: String, of image: XCUIElement, after key: String) {
        app.typeKey(key, modifierFlags: .command)
        expectation(for: NSPredicate(format: "value == %@", zoom), evaluatedWith: image)
        waitForExpectations(timeout: 10)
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
        expectTheKeysBack(closed: sheet, before: before, file: file, line: line)
    }

    /// Once `sheet` has gone, the message box has what it had before it
    /// opened and the keys again, and a letter typed goes in.
    private func expectTheKeysBack(closed sheet: XCUIElement, before: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "the sheet, closed", file: file, line: line)
        XCTAssertEqual(value(of: composer), before, "nothing changed behind the sheet", file: file, line: line)
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
        app.typeKey("j", modifierFlags: [])
        expectation(for: NSPredicate(format: "value ==[c] %@", before + "j"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
