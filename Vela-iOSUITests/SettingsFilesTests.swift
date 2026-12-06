// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// What Settings takes from the Files app on iPhone: a theme to import, a
/// client certificate, and a folder for chat logs. Each button brings up
/// the system's document picker, which Cancel puts away.
@MainActor
final class SettingsFilesTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(pane: String, extra: [String] = []) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", pane] + extra
        app.launch()
        self.app = app
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Scrolls Settings until `button` is on screen, then taps it.
    private func scrollTo(_ button: XCUIElement) {
        for _ in 0..<12 where !(button.exists && button.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(button.isHittable, "\(button)")
    }

    /// The document picker came up; Cancel closes it.
    private func assertDocumentPicker(_ what: String) {
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "\(what): the Files picker")
        shot(what)
        cancel.tap()
    }

    func testThemeImportOpensTheFilesPicker() {
        launch(pane: "appearance")
        let importTheme = app.buttons["Import Theme…"]
        XCTAssertTrue(importTheme.waitForExistence(timeout: 20))
        scrollTo(importTheme)
        importTheme.tap()
        assertDocumentPicker("theme import")
    }

    func testChatLogsFolderOpensTheFilesPicker() {
        launch(pane: "messages")
        let choose = app.buttons["Choose a folder for chat logs"]
        XCTAssertTrue(choose.waitForExistence(timeout: 20))
        scrollTo(choose)
        shot("chat logs")
        XCTAssertTrue(app.buttons["Show the chat logs folder in the Files app"].exists)
        choose.tap()
        assertDocumentPicker("chat logs folder")
    }
}
