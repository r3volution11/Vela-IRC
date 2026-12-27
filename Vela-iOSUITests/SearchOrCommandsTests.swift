// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Search or Commands on iPhone and iPad: on a full-screen iPad, the field
/// at the start of the title bar's buttons, its results dropping down from
/// it; on iPhone (and in a narrow iPad window), a magnifying glass whose
/// panel has a field of its own. Typing searches messages; ">" first lists
/// commands and settings, a switch checked while it's on; ⇧⌘F and ⇧⌘P open
/// it with a keyboard; ⌘. (Esc, as the Simulator delivers it) closes it.
///
/// Keys are typed with `typeKey`, letter by letter: `typeText` brings up
/// the on-screen keyboard, after which the hardware keys stop arriving
/// (Packages/VelaKit/AGENTS.md, Test Quirks).
@MainActor
final class SearchOrCommandsTests: XCTestCase {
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
        // iPadOS keeps a window's size from launch to launch: start each
        // test with the window filling the screen.
        if UIDevice.current.userInterfaceIdiom == .pad, app.windows.firstMatch.frame.width < screenWidth - 1 {
            XCTAssertTrue(restoreWindow(to: CGRect(x: 0, y: 0, width: screenWidth, height: 0)),
                          "the window filling the screen: \(app.windows.firstMatch.frame)")
        }
    }

    /// The screen's width as the iPad is held (SpringBoard's frame stays
    /// upright).
    private var screenWidth: CGFloat {
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame
        return XCUIDevice.shared.orientation.isLandscape ? max(screen.width, screen.height) : min(screen.width, screen.height)
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The window is wide enough for the iPad's regular layout.
    private var isRegular: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && app.windows.firstMatch.frame.width >= 700
    }

    /// What opens it: the title bar's field at rest (a search field), or
    /// the magnifying glass (a button).
    private var opener: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Search or Commands'")).firstMatch
    }

    /// The field you type in, while it's open.
    private var field: XCUIElement { app.textFields["Search or Commands"] }

    private func type(_ text: String) {
        for character in text {
            app.typeKey(String(character), modifierFlags: [])
        }
    }

    /// Until the window's frame stops moving.
    private func waitForStill(timeout: TimeInterval = 5) {
        var last = ""
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            let now = "\(app.windows.firstMatch.frame)"
            if now == last { return }
            last = now
        }
    }

    /// Puts the window back to `frame`'s width with the Zoom button among
    /// iPadOS's window controls (the window's corner can be under the
    /// keyboard's shortcuts bar once the message box has the keyboard),
    /// and says whether it got there.
    @discardableResult
    private func restoreWindow(to frame: CGRect) -> Bool {
        guard let app, app.state == .runningForeground else { return false }
        let window = app.windows.firstMatch
        guard window.frame.width < frame.width - 1 else { return true }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let controls = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'window-controls:'")).firstMatch
        guard controls.waitForExistence(timeout: 5) else { return false }
        controls.tap()
        let zoom = springboard.buttons["Zoom-button"]
        guard zoom.waitForExistence(timeout: 5) else { return false }
        zoom.tap()
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, window.frame.width < frame.width - 1 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        waitForStill()
        return window.frame.width >= frame.width - 1
    }

    private func row(beginningWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func waitForFocus(_ element: XCUIElement) {
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: element)
        waitForExpectations(timeout: 10)
    }

    /// Checks the field still has the keys and all of `typed`, then closes
    /// the panel with its Close button (×), beside the field, and waits for
    /// it to go. In a narrow iPad window this, not ⌘., is what the test can
    /// trust. Each of XCUITest's key presses attaches a hardware keyboard
    /// and takes it away again, so the Simulator's on-screen keyboard comes
    /// back up for a field opened by a tap, and a ⌘. pressed while it's up
    /// can miss the field. A real iPad has no ⌘. without a keyboard, nor an
    /// on-screen keyboard with one. On iPhone, `testTypingSearchesMessages`
    /// closes the same panel with ⌘..
    private func closeWithItsButton(after typed: String, file: StaticString = #filePath, line: UInt = #line) {
        waitForFocus(field)
        XCTAssertEqual(field.value as? String, typed, "what was typed, all in the field", file: file, line: line)
        // Other buttons say Close too, such as a dimmed sidebar's.
        let fieldFrame = field.frame
        let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex
            .first { abs($0.frame.midY - fieldFrame.midY) < max(fieldFrame.height, 44) }
        XCTAssertNotNil(close, "the panel's ×, beside its field", file: file, line: line)
        close?.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "closed", file: file, line: line)
    }

    /// Opens it by touch, ready to type.
    private func open() {
        XCTAssertTrue(opener.waitForExistence(timeout: 10), "the field or the magnifying glass")
        opener.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the field to type in")
        waitForFocus(field)
    }

    func testTypingSearchesMessages() {
        launch()
        app.prepareForKeyboardShortcuts()
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        let regular = isRegular
        XCTAssertEqual(opener.elementType, regular ? .searchField : .button, regular ? "the field" : "a magnifying glass")
        open()
        if regular {
            // In the title bar, where the field at rest was.
            XCTAssertLessThan(field.frame.midY - app.windows.firstMatch.frame.minY, 110, "the field, in the title bar")
        }
        type("release")
        let found = row(beginningWith: "nadia, reads the release notes")
        XCTAssertTrue(found.waitForExistence(timeout: 10), "a message found")
        // Under the field.
        XCTAssertGreaterThan(found.frame.minY, field.frame.maxY)
        shot("searching")

        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "closed")
        XCTAssertTrue(opener.waitForExistence(timeout: 5), "the field at rest, back")
    }

    /// ">" lists commands and settings; a switch is checked while it's on,
    /// and choosing it flips it.
    func testGreaterThanListsCommandsAndASwitchFlips() {
        launch()
        app.prepareForKeyboardShortcuts()
        open()
        type("> new line")
        let newLine = row(beginningWith: "Chat: Show New Line")
        XCTAssertTrue(newLine.waitForExistence(timeout: 10), "a switch among the commands")
        XCTAssertTrue(newLine.label.contains(", on"), "checked while it's on: \(newLine.label)")
        shot("commands")
        newLine.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "closed after running it")

        // Again from the keyboard (⇧⌘P), which keeps the Simulator's keys
        // on its hardware keyboard: a tap on the field could bring up the
        // on-screen one, after which typed keys stop arriving.
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        type("new line")
        let after = row(beginningWith: "Chat: Show New Line")
        XCTAssertTrue(after.waitForExistence(timeout: 10))
        XCTAssertFalse(after.label.contains(", on"), "off now: \(after.label)")
        after.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    /// ⇧⌘F opens it on messages, as on the Mac; ⇧⌘P switches it to
    /// commands, and ⇧⌘F back; again, it closes.
    func testShiftCommandF() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("f", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForExistence(timeout: 10), "open on messages")
        waitForFocus(field)
        type("release")
        XCTAssertTrue(row(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10), "a message found")
        // Each switch makes the field anew: wait for it to have the keys.
        app.typeKey("p", modifierFlags: [.command, .shift])
        expectation(for: NSPredicate(format: "value == '> '"), evaluatedWith: field)
        waitForExpectations(timeout: 5)
        waitForFocus(field)
        app.typeKey("f", modifierFlags: [.command, .shift])
        expectation(for: NSPredicate(format: "value != '> '"), evaluatedWith: field)
        waitForExpectations(timeout: 5)
        waitForFocus(field)
        app.typeKey("f", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "closed")
    }

    /// ⇧⌘P opens it on commands, ">" filled in, and again closes it; one
    /// Backspace after "> " goes back to messages.
    func testShiftCommandP() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForExistence(timeout: 10), "open on commands")
        waitForFocus(field)
        XCTAssertEqual(field.value as? String, "> ")
        type("bigger")
        XCTAssertTrue(row(beginningWith: "Text: Bigger").waitForExistence(timeout: 10), "a command found")
        shot("shift command p")
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "closed")

        // Backspace last, and from the on-screen keyboard: the Simulator's
        // hardware Backspace (typeKey) deletes nothing in any text field or
        // view, and after typeText its hardware keys stop arriving.
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        waitForFocus(field)
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        expectation(for: NSPredicate(format: "value != '> ' AND value != '>'"), evaluatedWith: field)
        waitForExpectations(timeout: 5)
        field.typeText("release")
        XCTAssertTrue(row(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10), "messages again")
    }

    /// The menus' shortcuts still reach Vela beside Edit → Search
    /// Messages… (⇧⌘F): ⇧⌘E in the Edit menu, ⌘P and ⇧⌘A in Go. A ⌘F
    /// there, beside iPadOS's own Find, made UIKit drop the menu it was
    /// in, shortcuts and all.
    func testTheMenusShortcutsStillWork() {
        launch()
        app.prepareForKeyboardShortcuts()
        app.typeKey("p", modifierFlags: .command)
        // The palette's field (the title's actions and the menu bar have
        // "Go to Conversation…" too).
        let goTo = app.textFields["Go to Conversation"]
        XCTAssertTrue(goTo.waitForExistence(timeout: 10), "Go to Conversation, from ⌘P")
        // ⌘P again closes it.
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(goTo.waitForNonExistence(timeout: 5), "Go to Conversation, closed by ⌘P")

        app.typeKey("a", modifierFlags: [.command, .shift])
        let activity = app.staticTexts["Activity"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 10), "Activity, from ⇧⌘A")
        app.typeKey("a", modifierFlags: [.command, .shift])
        XCTAssertTrue(activity.waitForNonExistence(timeout: 5), "Activity, closed by ⇧⌘A")

        app.textViews["composer"].tap()
        app.typeKey("e", modifierFlags: [.command, .shift])
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Search emoji'")).firstMatch.waitForExistence(timeout: 10),
            "the emoji picker, from ⇧⌘E"
        )
    }

    /// A narrow iPad window (Windowed Apps or Stage Manager) has the
    /// iPhone's magnifying glass, and its panel a field of its own. Runs
    /// where the iPad has Windowed Apps on, dragging the window's corner
    /// in; full screen, where it doesn't move, it's skipped. The window
    /// goes back to its size after, as iPadOS keeps it for the next launch.
    func testANarrowIPadWindowHasAMagnifyingGlass() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        // VELA_SEARCH_THEME picks the theme, for stills in both.
        launch(ProcessInfo.processInfo.environment["VELA_SEARCH_THEME"].map { ["--theme", $0] } ?? [])
        let window = app.windows.firstMatch
        let start = window.frame
        // If the test stops early, the next launch fills the window.
        addTeardownBlock { @MainActor in self.restoreWindow(to: start) }
        // Narrower than the regular layout's 700 points, and wider than an
        // iPhone mini's 375, where the title bar folds its buttons into
        // More. A window filling the screen shrinks about its middle, by
        // twice the drag, so each drag is half of what's left to go.
        for _ in 0..<4 where window.frame.width >= 700 {
            let frame = window.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let corner = origin.withOffset(CGVector(dx: frame.maxX - 4, dy: frame.maxY - 4))
            let by = (frame.width - 560) / 2
            corner.press(forDuration: 0.6, thenDragTo: origin.withOffset(CGVector(dx: frame.maxX - 4 - by, dy: frame.maxY - 4)))
            waitForStill()
        }
        // Full Screen Apps has no corner to drag: nothing to narrow.
        try XCTSkipIf(window.frame.width >= 700, "Full Screen Apps: no window to narrow")
        XCTAssertGreaterThan(window.frame.width, 400, "narrow, but no narrower than an iPhone: \(window.frame)")
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        XCTAssertEqual(opener.elementType, .button, "a magnifying glass")
        shot("narrow window")
        app.prepareForKeyboardShortcuts()
        open()
        type("release")
        XCTAssertTrue(row(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10))
        shot("narrow window, searching")
        closeWithItsButton(after: "release")
        open()
        type("> unread")
        XCTAssertTrue(row(beginningWith: "Go: Next Unread").waitForExistence(timeout: 10))
        shot("narrow window, commands")
        closeWithItsButton(after: "> unread")
        XCTAssertTrue(restoreWindow(to: start), "the window back as it was: \(window.frame), not \(start)")
    }

    /// At the largest text size, a magnifying glass on the iPad too (on
    /// iPhone the title bar's buttons fold into More, with Search Messages
    /// in it), and the panel has its own field.
    func testTheLargestTextHasAMagnifyingGlass() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.prepareForKeyboardShortcuts()
        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More'")).firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 10), "the title bar's buttons, folded")
            more.tap()
            let search = app.buttons["Search Messages"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5), "Search Messages in More")
            search.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            waitForFocus(field)
        } else {
            XCTAssertTrue(opener.waitForExistence(timeout: 10))
            XCTAssertEqual(opener.elementType, .button, "a magnifying glass")
            open()
        }
        type("release")
        XCTAssertTrue(row(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10))
        shot("largest text")
    }
}
