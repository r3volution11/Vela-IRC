// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// With a keyboard on iPad and iPhone: ⌘F in Settings → Advanced puts the
/// keys in its search field, and Esc clears it, as on the Mac (#207). ⌘F
/// did nothing: the field ignored the request, and with the keys in the
/// message box as Settings opened, they stayed behind the sheet, out of
/// reach of its shortcuts; Esc closed Settings. Runs on an iPad or an
/// iPhone Simulator.
@MainActor
final class SettingsSearchKeysTests: XCTestCase {
    private var app: XCUIApplication!

    private var composer: XCUIElement { app.textViews["composer"] }

    private func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    private func expectFocus(on element: XCUIElement, _ message: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !focused.evaluate(with: element) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(focused.evaluate(with: element), message, file: file, line: line)
    }

    func testCommandFSearchesAdvancedFromTheMessageBox() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        // It taps the message box first, which also gets the iOS 27.2
        // Simulator passing XCUITest's keys on.
        app.prepareForKeyboardShortcuts()
        expectFocus(on: composer, "the message box, with the keys")
        let before = value(of: composer)

        // ⌘, now and then never reaches the app from the Simulator's keys:
        // pressed again, it does.
        let settings = app.navigationBars["Settings"]
        for _ in 0..<2 where !settings.exists {
            app.typeKey(",", modifierFlags: .command)
            _ = settings.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(settings.exists, "Settings, from ⌘,")
        // Near the end of the list, which makes its rows as they scroll in.
        let advanced = app.buttons["Advanced"].firstMatch
        for _ in 0..<8 where !(advanced.exists && advanced.isHittable) { app.swipeUp() }
        advanced.tap()
        XCTAssertTrue(app.navigationBars["Advanced"].waitForExistence(timeout: 10), "Settings → Advanced")

        let search = app.textFields
            .matching(NSPredicate(format: "label BEGINSWITH 'Search settings' OR placeholderValue BEGINSWITH 'Search settings'"))
            .firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Advanced's search field")
        app.typeKey("f", modifierFlags: .command)
        expectFocus(on: search, "⌘F put the keys in the search field")
        // One letter: with the on-screen keyboard up, as the Simulator
        // now and then has it, each step waits a minute for the app to idle.
        app.typeKey("t", modifierFlags: [])
        expectation(for: NSPredicate(format: "value == 't'"), evaluatedWith: search)
        waitForExpectations(timeout: 10)

        // Esc (⌘., which iOS takes as Esc: the Simulator's own never
        // reaches the app) clears it, as on the Mac, and Settings stays.
        app.typeKey(".", modifierFlags: .command)
        expectation(for: NSPredicate(format: "value != 't'"), evaluatedWith: search)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.navigationBars["Advanced"].exists, "Settings, still open")
        expectFocus(on: search, "the search field keeps the keys")

        // In the empty field, Esc closes Settings, which gives the message
        // box its keys back (#163), with nothing typed in it meanwhile.
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Advanced"].waitForNonExistence(timeout: 10), "Settings, closed")
        expectFocus(on: composer, "the message box has the keys again")
        XCTAssertEqual(value(of: composer), before, "nothing went in behind Settings")
    }
}
