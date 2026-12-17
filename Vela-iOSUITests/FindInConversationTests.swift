// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Find in Conversation on iPhone and iPad: the system's find bar
/// (`UIFindInteraction`). ⌘F opens it from the message box with a
/// keyboard, as Edit → Find does; on iPhone, touching and holding the
/// conversation's name offers Find in Conversation… too. Typing finds
/// words in the conversation, newest first ("1 of 17"); the bar's arrows
/// and ⌘G step through them.
///
/// Keys are typed with `typeKey`, letter by letter: `typeText` brings up
/// the on-screen keyboard, after which the hardware keys stop arriving
/// (Packages/VelaKit/AGENTS.md, Test Quirks).
@MainActor
final class FindInConversationTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the conversation")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tree(_ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name
        tree.lifetime = .keepAlways
        add(tree)
    }

    /// The system find bar's field.
    private var findField: XCUIElement { app.searchFields["find.searchField"] }

    /// Text anywhere on screen reading `text` ("4 of 17").
    private func label(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
    }

    private func type(_ text: String) {
        for character in text {
            app.typeKey(String(character), modifierFlags: [])
        }
    }

    /// The bar as a demo render opens it (`--find`): the words typed, on
    /// the fourth match.
    func testTheBarShowsTheCountNewestFirst() {
        launch(["--find", "the", "--find-current", "4"])
        let count = label(containing: "4 of 17")
        let found = count.waitForExistence(timeout: 20)
        tree("find bar")
        shot("find bar")
        XCTAssertTrue(found, "the system's find bar, on the fourth match of 17")
        XCTAssertTrue(findField.exists, "its field")
        // Done closes it.
        app.buttons["find.doneButton"].tap()
        XCTAssertTrue(findField.waitForNonExistence(timeout: 10), "closed")
        XCTAssertTrue(count.waitForNonExistence(timeout: 5))
    }

    /// ⌘F from the message box opens the system's find bar; typing finds,
    /// newest first; ⌘G goes to the next, older, match.
    func testCommandFOpensTheFindBar() throws {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("f", modifierFlags: .command)
        let opened = findField.waitForExistence(timeout: 10)
        tree("after command f")
        XCTAssertTrue(opened, "the find bar's field, from ⌘F")
        type("the")
        XCTAssertTrue(label(containing: "1 of 17").waitForExistence(timeout: 10), "17 found, on the newest")
        app.typeKey("g", modifierFlags: .command)
        XCTAssertTrue(label(containing: "2 of 17").waitForExistence(timeout: 10), "⌘G: the next, older")
        app.typeKey("g", modifierFlags: [.command, .shift])
        XCTAssertTrue(label(containing: "1 of 17").waitForExistence(timeout: 10), "⇧⌘G: back")
        shot("command f")
    }

    /// Another conversation closes it: it finds in one at a time.
    func testAnotherConversationClosesIt() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad's sidebar")
        launch(["--find", "the"])
        XCTAssertTrue(label(containing: "1 of 17").waitForExistence(timeout: 20), "the find bar")
        let swift = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift' OR label BEGINSWITH 'swift'")).firstMatch
        XCTAssertTrue(swift.waitForExistence(timeout: 10), "#swift in the sidebar")
        swift.tap()
        XCTAssertTrue(findField.waitForNonExistence(timeout: 10), "closed in #swift")
    }

    /// On iPhone, touch and hold the conversation's name: Find in
    /// Conversation… opens the same find bar.
    func testTheConversationsMenuOpensTheFindBar() throws {
        launch()
        let title = app.staticTexts["#vela"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.press(forDuration: 1.2)
        let item = app.buttons["Find in Conversation…"]
        XCTAssertTrue(item.waitForExistence(timeout: 10), "in the conversation's menu")
        item.tap()
        let opened = findField.waitForExistence(timeout: 10)
        tree("from the menu")
        XCTAssertTrue(opened, "the find bar's field")
        findField.typeText("the")
        XCTAssertTrue(label(containing: "1 of 17").waitForExistence(timeout: 10), "17 found, on the newest")
        shot("from the menu")
    }
}
