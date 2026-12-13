// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Translations on iPhone and iPad, with the demo's canned translations:
/// Translate from a message's touch-and-hold menu makes room for the
/// translation (once, while recording the App Store previews, the row kept
/// its height without it, cut off at the top and bottom), and opening
/// #vela-offtopic, which translates its lines as they arrive, leaves none
/// of them stuck on "Translating from…".
@MainActor
final class TranslationTouchTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func message(startingWith prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// marisol's Spanish line, and the messages before and after it.
    private var spanish: XCUIElement { message(startingWith: "marisol, ¡Qué envidia") }
    private var before: XCUIElement { message(startingWith: "priya, the colours") }
    private var after: XCUIElement { message(startingWith: "kenji, ") }
    private var caption: XCUIElement { app.buttons["Translated from Spanish"].firstMatch }

    /// The Spanish line's row holds its text and translation: it starts
    /// below the message before it, and it and its caption end above the
    /// message after it. Waits for the list to settle.
    private func assertRowFits(_ context: String, file: StaticString = #filePath, line: UInt = #line) {
        var report = ""
        let deadline = Date().addingTimeInterval(10)
        repeat {
            let row = spanish.frame
            let bottom = caption.exists ? max(row.maxY, caption.frame.maxY) : row.maxY
            report = "row \(row), caption \(caption.exists ? caption.frame : .null), before \(before.frame), after \(after.frame)"
            if row.minY >= before.frame.maxY - 0.5, bottom <= after.frame.minY + 0.5 { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline
        shot("cut off, \(context)")
        XCTFail("\(context): the Spanish line runs into its neighbors: \(report)", file: file, line: line)
    }

    /// Touch and hold the Spanish line, and choose `item` from its menu.
    private func choose(_ item: String) {
        XCTAssertTrue(spanish.waitForExistence(timeout: 10), "the Spanish line")
        spanish.press(forDuration: 1.0)
        let button = app.buttons[item]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(item) in its menu")
        button.tap()
    }

    func testTranslateFromTheMenuMakesRoomForTheTranslation() {
        launch(["--select", "#vela-offtopic", "--set", "translation.autoTranslate=[]"])
        XCTAssertTrue(spanish.waitForExistence(timeout: 10), "the Spanish line")
        XCTAssertTrue(before.exists && after.exists, "the messages around it")
        XCTAssertFalse(caption.exists, "no translation yet")
        // Translated, from the translator; hidden; translated again, from
        // what it translated the first time.
        for round in 1...2 {
            choose("Translate")
            XCTAssertTrue(caption.waitForExistence(timeout: 10), "the translation, round \(round)")
            assertRowFits("translated, round \(round)")
            if round == 1 { shot("translated") }
            choose("Hide Translation")
            XCTAssertTrue(caption.waitForNonExistence(timeout: 10), "the translation, hidden, round \(round)")
            assertRowFits("hidden, round \(round)")
        }
    }

    func testOpeningAnAutoTranslatedChannelTranslatesEveryLine() {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        launch(isPad ? [] : ["--panel", "sidebar"])
        let channel = app.buttons["#vela-offtopic"].firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 10), "#vela-offtopic in the sidebar")
        channel.tap()
        for language in ["Spanish", "Japanese", "German"] {
            XCTAssertTrue(app.buttons["Translated from \(language)"].firstMatch.waitForExistence(timeout: 15), "the \(language) line, translated")
        }
        let translating = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Translating from'")).firstMatch
        XCTAssertTrue(translating.waitForNonExistence(timeout: 10), "a line still translating")
        shot("translated")
    }
}
