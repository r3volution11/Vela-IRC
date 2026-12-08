// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Focus on iPad: with no sidebar or tabs and maybe no keyboard, the
/// conversation's name opens Go to Conversation, as on iPhone; with a
/// keyboard, ⌥⌘1, ⌥⌘4 and F6 put it on the sidebar, the tabs and the
/// member list, as on the Mac. iPad only; run it with an iPad Simulator
/// (see PadSidebarTests).
@MainActor
final class PadFocusTests: XCTestCase {
    private var app: XCUIApplication!

    /// - Parameter keyboard: The test types shortcuts
    ///   (`prepareForKeyboardShortcuts`).
    private func launch(_ settings: [String] = [], keyboard: Bool = true) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + settings.flatMap { ["--set", $0] }
        app.launch()
        self.app = app
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
        if keyboard { app.prepareForKeyboardShortcuts() }
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTheTitleOpensGoToConversation() throws {
        try launch(["navigation.style=focus"], keyboard: false)

        // A button only in Focus (on the Mac it's text).
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the title, a button to other conversations")
        title.tap()
        let search = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Search conversations' OR placeholderValue BEGINSWITH 'Search conversations'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Go to Conversation")
        shot("focus switcher")
    }

    // MARK: The keyboard

    /// The area with the keyboard focus, when it's `name` ("Sidebar",
    /// "Tabs", "Members"): an element only while it has the focus, whose
    /// value is what's chosen there.
    private func area(_ name: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'keyboard-focus-area' AND label == %@", name)).firstMatch
    }

    private func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    private func waitForValue(of element: XCUIElement, changedFrom previous: String, _ message: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            let now = value(of: element)
            if !now.isEmpty, now != previous { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail("\(message); still \(previous)", file: file, line: line)
    }

    private func waitForComposerFocus() {
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 5)
    }

    /// Esc. The Simulator's synthesized Esc never reaches the app (a
    /// keyboard's does), so this sends ⌘., which iPadOS takes as Esc.
    private func escape() {
        app.typeKey(".", modifierFlags: .command)
    }

    /// The sidebar from the keyboard, and the areas taking and letting go
    /// of the focus as the Mac's do: before, ⌥⌘1 and ⌥⌘4 did nothing on
    /// iPad, and F6 never got past the member list.
    func testTheKeysMoveThroughTheSidebar() throws {
        try launch(["memberList.visible=true"])

        // ⌥⌘1 (Go → Focus Sidebar): the conversation you're in.
        app.typeKey("1", modifierFlags: [.option, .command])
        let sidebar = area("Sidebar")
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "the sidebar has the focus")
        XCTAssertTrue(value(of: sidebar).hasPrefix("#vela"), "on #vela: \(value(of: sidebar))")
        shot("sidebar focused")

        // ↓ selects the next channel as it goes, the focus staying here.
        app.typeKey(.downArrow, modifierFlags: [])
        waitForValue(of: sidebar, changedFrom: "#vela", "↓ selects the next row")
        let next = value(of: sidebar)
        XCTAssertTrue(sidebar.exists, "the sidebar keeps the focus")
        // ↑ comes back.
        app.typeKey(.upArrow, modifierFlags: [])
        waitForValue(of: sidebar, changedFrom: next, "↑ comes back")
        XCTAssertTrue(value(of: sidebar).hasPrefix("#vela"))

        // Typing a name goes to it.
        let beforeTyping = value(of: sidebar)
        app.typeKey("s", modifierFlags: [])
        app.typeKey("w", modifierFlags: [])
        waitForValue(of: sidebar, changedFrom: beforeTyping, "typing goes to #swift")
        XCTAssertTrue(value(of: sidebar).hasPrefix("#swift"), "on #swift: \(value(of: sidebar))")
        XCTAssertTrue(app.staticTexts["#swift"].waitForExistence(timeout: 3), "#swift open")
        shot("typed to swift")

        // ⌥⌘2: on to the messages, the sidebar letting go (so F6 knows
        // where the focus is: the Simulator's synthesized F6 never reaches
        // the app). Then ⌥⌘4, the members, and ⌥⌘1 back.
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5), "the sidebar lets go")
        let members = area("Members")
        app.typeKey("4", modifierFlags: [.option, .command])
        XCTAssertTrue(members.waitForExistence(timeout: 5), "⌥⌘4: the members")
        let first = value(of: members)
        XCTAssertFalse(first.isEmpty, "a member highlighted")
        app.typeKey(.downArrow, modifierFlags: [])
        waitForValue(of: members, changedFrom: first, "↓ highlights the next member")
        shot("members focused")
        app.typeKey("1", modifierFlags: [.option, .command])
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "⌥⌘1: the sidebar again")
        XCTAssertFalse(members.exists, "the members let go")

        // Esc: the message box.
        escape()
        XCTAssertTrue(sidebar.waitForNonExistence(timeout: 5))
        waitForComposerFocus()
    }

    /// ⌥⌘4, Space for a member's actions, Esc back, Esc to the message box.
    func testTheMemberListFromTheKeyboard() throws {
        try launch(["memberList.visible=true"])
        app.typeKey("4", modifierFlags: [.option, .command])
        let members = area("Members")
        XCTAssertTrue(members.waitForExistence(timeout: 5), "⌥⌘4: the members have the focus")
        app.typeKey(.downArrow, modifierFlags: [])
        let highlighted = value(of: members)

        // Space: their actions, in the palette, as a touch and hold shows them.
        app.typeKey(" ", modifierFlags: [])
        let copyNick = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Copy Nick'")).firstMatch
        XCTAssertTrue(copyNick.waitForExistence(timeout: 5), "Space lists the member's actions")
        shot("member actions")
        escape()
        XCTAssertTrue(copyNick.waitForNonExistence(timeout: 5), "Esc closes the list")
        XCTAssertTrue(members.waitForExistence(timeout: 5), "the members have the focus again")
        XCTAssertEqual(value(of: members), highlighted, "the same member")

        // Esc: the message box.
        escape()
        XCTAssertTrue(members.waitForNonExistence(timeout: 5))
        waitForComposerFocus()
    }

    /// With tabs, ⌥⌘1 puts the keyboard on the channel tabs: → selects the
    /// next, Esc goes back to the message box.
    func testTheKeysMoveThroughTheTabs() throws {
        try launch(["navigation.style=tabs"])
        app.typeKey("1", modifierFlags: [.option, .command])
        let tabs = area("Tabs")
        XCTAssertTrue(tabs.waitForExistence(timeout: 5), "⌥⌘1: the tabs have the focus")
        let start = value(of: tabs)
        XCTAssertTrue(start.hasPrefix("Channels"), start)
        app.typeKey(.rightArrow, modifierFlags: [])
        waitForValue(of: tabs, changedFrom: start, "→ selects the next tab")
        shot("tabs focused")
        escape()
        XCTAssertTrue(tabs.waitForNonExistence(timeout: 5))
        waitForComposerFocus()
    }

    /// Rail and Channels: the keys go through the channels beside the rail.
    func testTheKeysMoveThroughTheRailsChannels() throws {
        try launch(["sidebar.wideStyle=railAndChannels"])
        app.typeKey("1", modifierFlags: [.option, .command])
        let sidebar = area("Sidebar")
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "⌥⌘1: the channels have the focus")
        let start = value(of: sidebar)
        app.typeKey(.downArrow, modifierFlags: [])
        waitForValue(of: sidebar, changedFrom: start, "↓ selects the next channel")
        shot("rail and channels focused")
    }
}
