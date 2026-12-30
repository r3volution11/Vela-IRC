// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The panels over the conversation on iPhone, without a swipe: with the
/// header's buttons off (`navigation.panelButtons`), ⌃⌘S, ⇧⌘M, ⌥⌘1 and
/// ⌥⌘4 from a keyboard show the sidebar and the members with the keyboard
/// in them, and put them away; Esc does too. iPhone only (an iPad is wide
/// enough for the panes side by side); run it with an iPhone Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/CompactPanelTests
@MainActor
final class CompactPanelTests: XCTestCase {
    private var app: XCUIApplication!

    override func tearDown() async throws {
        // The next test (and the next class) starts upright.
        XCUIDevice.shared.orientation = .portrait
    }

    /// The demo with `settings` (each `--set`), and any more `arguments`.
    private func launch(_ settings: [String], arguments: [String] = []) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments + settings.flatMap { ["--set", $0] }
        app.launch()
        self.app = app
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
        // Every test here types shortcuts (⌘. for Esc too).
        app.prepareForKeyboardShortcuts()
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The area with the keyboard focus, when it's `name`: an element only
    /// while it has the focus, whose value is what's chosen there.
    private func area(_ name: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'keyboard-focus-area' AND label == %@", name)).firstMatch
    }

    /// The dimmed conversation under a panel: a Close button.
    private var closeButton: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).firstMatch
    }

    private func value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }

    private func waitForValue(of element: XCUIElement, changedFrom previous: String, _ message: String) {
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            let now = value(of: element)
            if !now.isEmpty, now != previous { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail("\(message); still \(previous)")
    }

    /// Esc: the Simulator's synthesized Esc never reaches the app, so ⌘.,
    /// which iOS takes as Esc.
    private func escape() {
        app.typeKey(".", modifierFlags: .command)
    }

    /// An accessibility text size, Accessibility Large, for a launch.
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    /// ⌥⌘1 (Go → Focus Sidebar): networks and channels, the keyboard on the
    /// conversation you're in, ↓ selecting as it goes; Esc puts the panel
    /// away and goes back to the message box. (⌃⌘S does the same from a
    /// keyboard; the Simulator's synthesized ⌃⌘S never reaches the app.)
    func testTheSidebarsPanelFromTheKeyboard() throws {
        try sidebarsPanelFromTheKeyboard()
    }

    /// The same at an accessibility text size, where Esc, sending the
    /// keyboard back to the message box, froze Vela (issue #97).
    func testTheSidebarsPanelFromTheKeyboardAtALargeTextSize() throws {
        try sidebarsPanelFromTheKeyboard(arguments: Self.largeText)
    }

    private func sidebarsPanelFromTheKeyboard(arguments: [String] = []) throws {
        try launch(["navigation.panelButtons=false"], arguments: arguments)
        XCTAssertFalse(app.buttons["Show Networks and Channels"].exists, "no buttons for the panels")

        app.typeKey("1", modifierFlags: [.option, .command])
        let sidebar = area("Sidebar")
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "the sidebar's panel, with the keyboard in it")
        XCTAssertTrue(closeButton.exists, "over the conversation")
        let start = value(of: sidebar)
        XCTAssertTrue(start.hasPrefix("#vela"), start)
        shot("sidebar panel")

        // ↓ selects as it goes; the panel stays.
        app.typeKey(.downArrow, modifierFlags: [])
        waitForValue(of: sidebar, changedFrom: start, "↓ selects the next row")
        XCTAssertTrue(closeButton.exists, "the panel stays as the keys move")
        shot("sidebar panel, moved")

        // Esc puts it away, back to the message box.
        escape()
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 5), "Esc puts the panel away")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 5)
    }

    /// ⇧⌘M (View → Toggle Member List) and ⌥⌘4: the members, the keyboard
    /// in them; ⇧⌘M again or Esc put them away.
    func testTheMembersPanelFromTheKeyboard() throws {
        try membersPanelFromTheKeyboard()
    }

    /// The same at an accessibility text size, where ⇧⌘M, putting the
    /// members away and the keyboard back in the message box, froze Vela
    /// (issue #97).
    func testTheMembersPanelFromTheKeyboardAtALargeTextSize() throws {
        try membersPanelFromTheKeyboard(arguments: Self.largeText)
    }

    private func membersPanelFromTheKeyboard(arguments: [String] = []) throws {
        try launch(["navigation.panelButtons=false"], arguments: arguments)
        app.typeKey("m", modifierFlags: [.shift, .command])
        let members = area("Members")
        XCTAssertTrue(members.waitForExistence(timeout: 5), "the members' panel, with the keyboard in it")
        XCTAssertTrue(closeButton.exists)
        shot("members panel")
        app.typeKey("m", modifierFlags: [.shift, .command])
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 5), "⇧⌘M puts it away")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 5)

        app.typeKey("4", modifierFlags: [.option, .command])
        XCTAssertTrue(members.waitForExistence(timeout: 5), "⌥⌘4 shows the members' panel")
        escape()
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 5), "Esc puts it away")
    }

    /// With nothing open, the empty title bar has the sidebar's button
    /// too, and the sidebar has Discover beside its own and Settings at
    /// the bottom.
    func testTheSidebarsButtonWithNothingOpen() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--no-selection"]
        app.launch()
        self.app = app
        let show = app.buttons["Show Networks and Channels"]
        XCTAssertTrue(show.waitForExistence(timeout: 20), "the sidebar's button, with nothing open")
        show.tap()
        let hide = app.buttons["Hide Networks and Channels"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5), "the sidebar's panel")
        let discover = app.buttons["Discover"]
        XCTAssertTrue(discover.exists)
        XCTAssertEqual(discover.frame.midY, hide.frame.midY, accuracy: 1, "Discover beside the toggle")
        XCTAssertTrue(app.buttons["Settings"].exists, "Settings at the bottom")
        shot("sidebar panel, nothing open")
        discover.tap()
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 5), "Discover")
    }

    /// Under a panel, VoiceOver reaches the panel and the dimmed Close
    /// button, not the messages it covers. (The window's own
    /// `.accessibilityHidden(false)`, with no palette open, undid the
    /// conversation's hiding, and every message under the sidebar could be
    /// read.)
    func testTheMessagesUnderAPanelAreHidden() throws {
        try launch([])
        let message = app.staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH 'wren, doug: can you review'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10), "a message, with no panel open")
        app.buttons["Show Networks and Channels"].tap()
        XCTAssertTrue(app.buttons["Hide Networks and Channels"].waitForExistence(timeout: 5), "the sidebar's panel")
        XCTAssertTrue(closeButton.exists, "the dimmed conversation's Close button")
        XCTAssertTrue(message.waitForNonExistence(timeout: 5), "the messages under the panel are hidden")
        // The dimmed conversation beside the panel.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5), "and back with the panel put away")
    }

    /// A panel shown by a swipe, with the message box keeping the keyboard:
    /// Esc puts it away too.
    func testEscPutsAwayAPanelShownByASwipe() throws {
        try launch([])
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "a swipe left shows the members")
        escape()
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 5), "Esc puts it away")
    }

    /// Moving the keyboard between areas shows the panel it goes into and
    /// puts away the one it leaves: the members' for ⌥⌘4, the sidebar's
    /// for ⌥⌘1, none for the messages (⌥⌘2) they'd cover. F6 goes the same
    /// way (the Simulator's synthesized F6 never reaches the app).
    func testTheAreasShowAndPutAwayThePanels() throws {
        try launch(["navigation.panelButtons=false"])
        app.typeKey("1", modifierFlags: [.option, .command])
        XCTAssertTrue(area("Sidebar").waitForExistence(timeout: 5), "⌥⌘1 shows the sidebar's panel")
        app.typeKey("4", modifierFlags: [.option, .command])
        XCTAssertTrue(area("Members").waitForExistence(timeout: 5), "⌥⌘4: the members' panel instead")
        XCTAssertFalse(area("Sidebar").exists)
        app.typeKey("2", modifierFlags: [.option, .command])
        XCTAssertTrue(closeButton.waitForNonExistence(timeout: 5), "⌥⌘2: no panel over the messages")
        XCTAssertFalse(area("Members").exists)
    }

    /// The members panel shows a way to put it away: Hide Members, on its
    /// edge facing the conversation (as the sidebar's button is on its
    /// side). A swipe or a tap on the dimmed conversation works too, but
    /// nothing shows them.
    func testHideMembersPutsThePanelAway() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--panel", "members"]
        app.launch()
        self.app = app
        let panel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Members of'")).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 20), "the members' panel")
        let hide = app.buttons["Hide Members"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5), "the panel's Hide Members button")
        XCTAssertGreaterThanOrEqual(hide.frame.width, 44, "a finger's width")
        XCTAssertGreaterThanOrEqual(hide.frame.height, 44, "a finger's height")
        shot("members panel")
        hide.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "the panel went away")
        XCTAssertTrue(composer.waitForExistence(timeout: 5), "the conversation is back")
    }

    /// Mention in a member's menu puts their nick in the message box and
    /// brings the keyboard up there: the panel goes, rather than staying
    /// over the conversation being written in.
    func testMentionPutsTheMembersPanelAway() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--panel", "members"]
        app.launch()
        self.app = app
        let panel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Members of'")).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 20), "the members' panel")
        let kenji = panel.buttons["kenji"]
        XCTAssertTrue(kenji.waitForExistence(timeout: 5), "kenji in #vela's members")
        kenji.press(forDuration: 1.2)
        let mention = app.buttons["Mention"]
        XCTAssertTrue(mention.waitForExistence(timeout: 5), "kenji's menu")
        shot("kenji's menu")
        mention.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "the panel went away")
        XCTAssertFalse(closeButton.exists, "nothing dims the conversation")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: composer)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(composer.value as? String, "kenji: ", "kenji's nick in the message box")
        XCTAssertTrue(composer.isHittable, "uncovered")
        shot("mentioned")
    }

    /// The members panel follows the finger, as iOS's own panels do: a
    /// short, slow drag lets it spring back; past halfway it goes; a drag
    /// in from the edge brings it back.
    func testTheMembersPanelFollowsADrag() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--panel", "members"]
        app.launch()
        self.app = app
        let panel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Members of'")).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 20), "the members' panel")
        let openX = panel.frame.minX
        let window = app.windows.firstMatch
        func point(_ x: CGFloat) -> XCUICoordinate {
            window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.55))
        }

        // A little way right, slowly: it springs back.
        point(0.5).press(forDuration: 0.05, thenDragTo: point(0.62), withVelocity: .slow, thenHoldForDuration: 0.2)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertTrue(panel.exists, "still open")
        XCTAssertEqual(panel.frame.minX, openX, accuracy: 2, "back in place")

        // Most of the way, slowly: it goes.
        point(0.3).press(forDuration: 0.05, thenDragTo: point(0.98), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 3), "the panel went away")

        // In from the right edge, past halfway: it's back.
        point(0.97).press(forDuration: 0.05, thenDragTo: point(0.25), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(panel.waitForExistence(timeout: 3), "the panel came back")
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(panel.frame.minX, openX, accuracy: 2, "all the way open")
    }

    // MARK: Swipes on what scrolls sideways

    /// Channels for the demo's first network to join, so its tabs don't
    /// fit an iPhone's width.
    private static let moreChannels = ["#linux", "#python", "#rust", "#haskell", "#emacs", "#vim"]

    /// The demo with `arguments`, and with `TEST_RUNNER_VELA_SHOW_TOUCHES=1`
    /// in xcodebuild's environment, the touches drawn (`--show-touches`) for
    /// recording the Simulator while it runs (`xcrun simctl io <udid>
    /// recordVideo`).
    private func launchForSwipes(_ arguments: [String]) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
        continueAfterFailure = false
        app?.terminate()
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        if ProcessInfo.processInfo.environment["VELA_SHOW_TOUCHES"] == "1" {
            app.launchArguments.append("--show-touches")
        }
        app.launch()
        self.app = app
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
    }

    private var membersPanel: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Members of'")).firstMatch
    }

    private var sidebarPanel: XCUIElement { app.buttons["Hide Networks and Channels"] }

    /// A finger's drag from `start` to `end`, at a person's pace.
    private func swipe(from start: XCUICoordinate, to end: XCUICoordinate) {
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(rawValue: 700), thenHoldForDuration: 0.1)
    }

    /// Scrolls the messages until `element` is all in view, between the
    /// title bar and the message box: up to older messages while it isn't
    /// there, then a little either way. Slow drags with a hold at the end,
    /// so the list doesn't coast past it.
    private func scrollIntoView(_ element: XCUIElement, _ name: String) {
        let window = app.windows.firstMatch
        let origin = window.coordinate(withNormalizedOffset: .zero)
        func drag(by distance: CGFloat) {
            let x = window.frame.midX
            let y = window.frame.midY - distance / 2
            origin.withOffset(CGVector(dx: x, dy: y)).press(
                forDuration: 0.05,
                thenDragTo: origin.withOffset(CGVector(dx: x, dy: y + distance)),
                withVelocity: XCUIGestureVelocity(rawValue: 400),
                thenHoldForDuration: 0.3
            )
        }
        for _ in 0..<16 {
            let top = app.buttons["Show Networks and Channels"].frame.maxY + 8
            let bottom = composer.frame.minY - 8
            guard element.waitForExistence(timeout: 2), element.isHittable else {
                drag(by: (bottom - top) * 0.6)
                continue
            }
            let frame = element.frame
            if frame.minY >= top, frame.maxY <= bottom { return }
            // Down to show its top, or up to show its bottom.
            drag(by: frame.minY < top ? min(top - frame.minY + 20, (bottom - top) * 0.6) : -min(frame.maxY - bottom + 20, (bottom - top) * 0.6))
        }
        XCTFail("\(name), all in view: \(element.frame)")
    }

    /// Whether `element` stays away for `duration`. Polled: a failed
    /// `waitForExistence` stops to describe the whole screen, which in the
    /// busy demo takes seconds.
    private func staysAway(_ element: XCUIElement, for duration: TimeInterval = 1.5) -> Bool {
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            if element.exists { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return !element.exists
    }

    /// Waits for `condition`, up to `timeout`.
    private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    /// With tabs at the top or the bottom and more channels than fit, a
    /// swipe along the channels' tab row scrolls it, and one along either
    /// row of tabs leaves the members where they are; one across the
    /// conversation still brings them in. (The tab row's swipe dragged the
    /// members in with it, issue #76.) Tabs in the title bar are at the top
    /// on iPhone.
    func testASwipeAlongTheTabRowScrollsItAndNotThePanels() throws {
        let joins = Self.moreChannels.flatMap { ["--join", $0] }
        for placement in ["top", "bottom"] {
            try launchForSwipes(["--layout", "tabsOnTop", "--set", "tabs.placement=\(placement)"] + joins)
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Channels on'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "the tab row, \(placement)")
            let last = row.buttons[Self.moreChannels.last!]
            XCTAssertTrue(last.waitForExistence(timeout: 10), "\(Self.moreChannels.last!) joined, \(placement)")
            XCTAssertTrue(
                waitUntil { last.frame.minX >= row.frame.maxX - 1 },
                "more tabs than fit, the last off the screen, \(placement): \(last.frame) in \(row.frame)"
            )
            shot("tab row, \(placement)")

            // Along the row, to the left: the row scrolls, the members stay.
            let startX = last.frame.minX
            swipe(
                from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)),
                to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
            )
            XCTAssertTrue(waitUntil { last.frame.minX < startX - 100 }, "the row scrolled, \(placement): \(last.frame.minX), from \(startX)")
            XCTAssertFalse(membersPanel.waitForExistence(timeout: 1.5), "the members stay away, \(placement)")
            XCTAssertFalse(closeButton.exists, "nothing over the conversation, \(placement)")
            shot("tab row scrolled, \(placement)")

            // Back the other way: the row scrolls back.
            swipe(
                from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)),
                to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
            )
            XCTAssertTrue(waitUntil { last.frame.minX > startX - 100 }, "the row scrolled back, \(placement)")
            XCTAssertFalse(closeButton.waitForExistence(timeout: 1.5), "nothing over the conversation, \(placement)")

            // The networks' row, whose tabs shrink to fit: still the tabs'.
            let networks = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Networks'")).firstMatch
            XCTAssertTrue(networks.waitForExistence(timeout: 5), "the networks' row, \(placement)")
            swipe(
                from: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
                to: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            )
            XCTAssertFalse(membersPanel.waitForExistence(timeout: 1.5), "the members stay away from the networks' row, \(placement)")
            XCTAssertFalse(closeButton.exists, "nothing over the conversation, \(placement)")

            // Across the conversation: the members come in.
            let window = app.windows.firstMatch
            swipe(
                from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)),
                to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            )
            XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the conversation shows the members, \(placement)")
            XCTAssertTrue(closeButton.exists, "over the conversation, \(placement)")
            shot("members, \(placement)")
        }
    }

    /// With two tiles on iPhone, the networks' row starts with the Tiles tab
    /// and the tiles' own row of tabs is under it: a swipe along either is
    /// the tabs', and the members stay away. One across a tile brings them.
    func testASwipeAlongTheTilesRowsLeavesThePanels() throws {
        try launchForSwipes(["--layout", "tabsOnTop", "--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let rows = [
            ("the networks' row", app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Networks'")).firstMatch),
            // Not the Tiles tab, a button in the networks' row.
            ("the tiles' row", app.scrollViews.matching(NSPredicate(format: "label == 'Tiles'")).firstMatch),
        ]
        for (name, row) in rows {
            XCTAssertTrue(row.waitForExistence(timeout: 10), name)
            swipe(
                from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
                to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            )
            XCTAssertFalse(membersPanel.waitForExistence(timeout: 1.5), "the members stay away from \(name)")
            XCTAssertFalse(closeButton.exists, "nothing over the tiles after \(name)")
        }
        shot("tiles, rows swiped")
        let window = app.windows.firstMatch
        swipe(
            from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.35)),
            to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35))
        )
        XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across a tile shows the members")
    }

    /// The suggestions over the message box scroll sideways once they don't
    /// fit: a swipe along them scrolls them, not the sidebar in (or the
    /// members), and one across the conversation still brings it.
    func testASwipeAlongTheSuggestionsScrollsThemAndNotThePanels() throws {
        try launchForSwipes([])
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        // Everyone here, after @: more than fit.
        composer.typeText("@")
        let bar = app.descendants(matching: .any).matching(identifier: "Suggestions").firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the suggestions")
        let last = bar.buttons.allElementsBoundByIndex.last
        XCTAssertNotNil(last)
        guard let last else { return }
        XCTAssertTrue(
            waitUntil { last.frame.minX >= bar.frame.maxX - 1 },
            "more suggestions than fit: \(last.frame) in \(bar.frame)"
        )
        shot("suggestions")

        // To the right first: they're at their start, and the sidebar stays.
        swipe(
            from: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)),
            to: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        )
        XCTAssertFalse(sidebarPanel.waitForExistence(timeout: 1.5), "the sidebar stays away")
        XCTAssertFalse(closeButton.exists, "nothing over the conversation")

        // To the left: they scroll, and the members stay.
        let startX = last.frame.minX
        swipe(
            from: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)),
            to: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        )
        XCTAssertTrue(waitUntil { last.frame.minX < startX - 100 }, "the suggestions scrolled: \(last.frame.minX), from \(startX)")
        XCTAssertFalse(membersPanel.waitForExistence(timeout: 1.5), "the members stay away")
        XCTAssertFalse(closeButton.exists, "nothing over the conversation")
        shot("suggestions scrolled")

        // Across the messages, to the right: the sidebar comes in.
        let window = app.windows.firstMatch
        swipe(
            from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.3)),
            to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3))
        )
        XCTAssertTrue(sidebarPanel.waitForExistence(timeout: 5), "a swipe across the conversation shows the sidebar")
        shot("sidebar")
    }

    /// With two tiles side by side in landscape, the divider between them
    /// is dragged sideways too: either way, it moves, and neither panel
    /// comes in. A swipe across a tile still brings the members. (At the
    /// accessibility text sizes an iPhone folds the tiles to one, with no
    /// divider: `PhoneTileTests`.)
    func testADragAlongTheDividerBetweenTilesMovesItAndNotThePanels() throws {
        try launchForSwipes(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        XCTAssertTrue(waitUntil { window.frame.width > window.frame.height }, "landscape")
        let divider = app.sliders.matching(NSPredicate(format: "label BEGINSWITH 'Divider between'")).firstMatch
        // The biggest iPhones held sideways (Medium) have the sidebar beside
        // the tiles, at its rail by the member list: no panels to keep
        // away, and each tile near its narrowest.
        try XCTSkipIf(app.buttons["Show Sidebar"].waitForExistence(timeout: 3), "the sidebar's rail and the member list beside the tiles: no panels")
        if !divider.waitForExistence(timeout: 10) {
            let folded = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tiles, '")).firstMatch.exists
            try XCTSkipIf(folded, "the tiles fold to one at this text size: no divider")
            XCTFail("the divider between the tiles")
        }
        func percent() -> Int { Int(value(of: divider).split(separator: " ").first ?? "") ?? -1 }
        func middle() -> XCUICoordinate { divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }
        let start = percent()
        XCTAssertGreaterThan(start, 0, "the divider's share: \(value(of: divider))")
        shot("tiles side by side")

        // To the left: the divider moves, the members stay away.
        swipe(from: middle(), to: middle().withOffset(CGVector(dx: -150, dy: 0)))
        XCTAssertTrue(waitUntil { percent() < start - 5 }, "the divider moved left: \(value(of: divider)), from \(start)")
        XCTAssertTrue(staysAway(closeButton, for: 1.5), "nothing over the tiles")
        XCTAssertFalse(membersPanel.exists, "the members stay away")
        shot("divider dragged left")

        // To the right: it moves back past the middle, the sidebar stays away.
        let left = percent()
        swipe(from: middle(), to: middle().withOffset(CGVector(dx: 250, dy: 0)))
        XCTAssertTrue(waitUntil { percent() > left + 15 }, "the divider moved right: \(value(of: divider)), from \(left)")
        XCTAssertTrue(staysAway(closeButton, for: 1.5), "nothing over the tiles")
        XCTAssertFalse(sidebarPanel.exists, "the sidebar stays away")
        shot("divider dragged right")

        // Across the left tile, clear of the divider: the members come in.
        swipe(
            from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)),
            to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        )
        XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across a tile shows the members")
        shot("members over the tiles")
    }

    /// The busy demo (`--demo-busy`), with tabs at the top and at the
    /// bottom: Libera.Chat's 32 channels run far past an iPhone's width,
    /// and six networks share their row. Swipe after swipe along the
    /// channels' row scrolls it on, and back again; neither that row nor
    /// the networks' ever brings the members in. A swipe across the
    /// conversation still does.
    func testSwipesAlongTheBusyDemosRowsOfTabsScrollThemAndNotThePanels() throws {
        for placement in ["top", "bottom"] {
            try launchForSwipes(["--demo-busy", "--layout", "tabsOnTop", "--set", "tabs.placement=\(placement)"])
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Channels on'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "the tab row, \(placement)")
            let first = row.buttons["#vela"]
            XCTAssertTrue(first.waitForExistence(timeout: 10), "#vela's tab, \(placement)")
            let start = first.frame.minX
            shot("busy tab row, \(placement)")

            // Three swipes to the left: each scrolls the row on, and the
            // members stay away.
            var x = start
            for number in 1...3 {
                swipe(
                    from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)),
                    to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
                )
                XCTAssertTrue(staysAway(closeButton, for: 1), "nothing over the conversation after swipe \(number), \(placement)")
                XCTAssertTrue(waitUntil { first.frame.minX < x - 100 }, "swipe \(number) scrolled the row on, \(placement): \(first.frame.minX), from \(x)")
                x = first.frame.minX
            }
            XCTAssertFalse(membersPanel.exists, "the members stay away, \(placement)")
            shot("busy tab row scrolled, \(placement)")

            // Back to the right, as far as it goes: the start again.
            for number in 1...4 where abs(first.frame.minX - start) >= 2 {
                swipe(
                    from: row.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)),
                    to: row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
                )
                XCTAssertTrue(staysAway(closeButton, for: 1), "nothing over the conversation after swipe \(number) back, \(placement)")
            }
            XCTAssertTrue(waitUntil { abs(first.frame.minX - start) < 2 }, "back at the start, \(placement): \(first.frame.minX), from \(start)")
            XCTAssertFalse(sidebarPanel.exists, "no sidebar either, \(placement)")

            // The networks' row, six networks: both ways, still the tabs'.
            let networks = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Networks'")).firstMatch
            XCTAssertTrue(networks.waitForExistence(timeout: 5), "the networks' row, \(placement)")
            swipe(
                from: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)),
                to: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            )
            XCTAssertTrue(staysAway(closeButton, for: 1.5), "nothing over the conversation from the networks' row, \(placement)")
            swipe(
                from: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)),
                to: networks.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
            )
            XCTAssertTrue(staysAway(closeButton, for: 1.5), "nothing over the conversation from the networks' row, back, \(placement)")

            // Across the conversation: the members come in.
            let window = app.windows.firstMatch
            swipe(
                from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)),
                to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            )
            XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the conversation shows the members, \(placement)")
            shot("busy, members, \(placement)")
        }
    }

    /// The emoji and GIF picker is a popover over the message box, not part
    /// of the conversation: swipes across its emoji and along its row of
    /// categories leave the panels where they are, and the picker open.
    func testSwipesAcrossThePickerLeaveThePanels() throws {
        try launchForSwipes([])
        let button = app.buttons.matching(NSPredicate(format: "label == 'Emoji and GIFs' OR label == 'Emoji'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the picker's button")
        button.tap()
        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 5), "the picker")
        shot("picker")
        // Left across the emoji, right along the categories.
        for (name, from, to, y) in [("the emoji", 0.85, 0.1, 0.6), ("the categories", 0.1, 0.9, 0.23)] {
            swipe(
                from: popover.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y)),
                to: popover.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y))
            )
            XCTAssertTrue(staysAway(closeButton, for: 1.5), "no panel after a swipe across \(name)")
            XCTAssertFalse(membersPanel.exists || sidebarPanel.exists, "no panel after a swipe across \(name)")
            XCTAssertTrue(popover.exists, "the picker stays open after a swipe across \(name)")
        }
    }

    // MARK: Drags that are text's or a player's

    /// Touching and holding the message box's text until the cursor lifts,
    /// then dragging, moves the cursor: neither the members (to the left)
    /// nor the sidebar (to the right) come in with it. One across the
    /// conversation still brings the members. (Issue #90.)
    func testMovingTheCursorInTheMessageBoxLeavesThePanels() throws {
        try launchForSwipes([])
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        // One line, so the drags are along it.
        let text = "moving the cursor along this line"
        composer.typeText(text)
        XCTAssertEqual(value(of: composer), text)
        shot("message box")

        for (from, to, toward) in [(0.85, 0.15, "left"), (0.15, 0.85, "right")] {
            composer.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5)).press(
                forDuration: 1,
                thenDragTo: composer.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5)),
                withVelocity: XCUIGestureVelocity(rawValue: 300),
                thenHoldForDuration: 0.2
            )
            XCTAssertFalse(membersPanel.waitForExistence(timeout: 1.5), "the members stay away, dragging the cursor \(toward)")
            XCTAssertFalse(sidebarPanel.exists, "the sidebar stays away, dragging the cursor \(toward)")
            XCTAssertFalse(closeButton.exists, "nothing over the conversation, dragging the cursor \(toward)")
            if toward == "left" {
                // The cursor went with the finger, away from the end.
                composer.typeText("X")
                let now = value(of: composer)
                XCTAssertTrue(now.contains("X") && !now.hasSuffix("X"), "the cursor moved: \(now)")
                shot("cursor moved")
            }
        }
        XCTAssertEqual(value(of: composer).count, text.count + 1, "the text as it was, with what was typed")

        let window = app.windows.firstMatch
        swipe(
            from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.3)),
            to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        )
        XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the conversation shows the members")
    }

    /// The members' Filter field, while it isn't being typed in, is part of
    /// the panel: a swipe to the right that starts on it puts the members
    /// away, as one anywhere else in the panel does. Once you're typing in
    /// it, a drag there is the text's, and the panel stays.
    func testASwipeFromTheMembersFilterPutsThePanelAway() throws {
        try launchForSwipes([])
        let window = app.windows.firstMatch
        let filter = app.textFields["Filter"]
        func swipeRightFromTheFilter() {
            XCTAssertTrue(filter.waitForExistence(timeout: 5), "the Filter field")
            XCTAssertTrue(waitUntil { filter.isHittable && filter.frame.maxX <= window.frame.maxX + 1 }, "the panel all the way in")
            // On its text: the field's frame takes in the magnifying glass
            // before it, which at the larger sizes is a tenth of the way in.
            swipe(
                from: filter.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)),
                to: window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.maxX - 8, dy: filter.frame.midY))
            )
        }
        func showTheMembers() {
            swipe(
                from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)),
                to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            )
            XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the conversation shows the members")
        }

        // The panel gone: its Filter field with it, or off the screen.
        func filterIsGone() -> Bool {
            !filter.exists || !filter.isHittable || filter.frame.minX >= window.frame.maxX - 1
        }

        showTheMembers()
        shot("members, Filter")
        swipeRightFromTheFilter()
        XCTAssertTrue(membersPanel.waitForNonExistence(timeout: 5), "a swipe from the Filter field put the members away")
        XCTAssertTrue(waitUntil(filterIsGone), "the Filter field went with the panel: \(filter.frame)")
        XCTAssertFalse(closeButton.exists, "nothing over the conversation")

        // Typing in it: the drag is the field's, and the panel stays where
        // it is. (While the Filter has the keyboard, the panel isn't read as
        // "Members of", so the field is what's checked.)
        showTheMembers()
        filter.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        filter.typeText("a")
        let typingFrame = filter.frame
        swipeRightFromTheFilter()
        XCTAssertFalse(
            waitUntil(filterIsGone, timeout: 1.5),
            "the members stay while the Filter is being typed in: \(filter.exists) \(filter.isHittable) \(filter.frame), was \(typingFrame)"
        )
        XCTAssertEqual(filter.frame.minX, typingFrame.minX, accuracy: 2, "the panel didn't move")
        XCTAssertTrue(closeButton.exists, "still over the conversation")
        shot("members, typing in the Filter")
    }

    /// A YouTube or Vimeo video playing in a message is a web page Vela
    /// can't see into, so a drag that starts on the player is the player's:
    /// along its timeline, about 22 points above its bottom edge, to the
    /// right and to the left, it brings in neither the sidebar nor the
    /// members. One across the messages still brings the members. (Issue
    /// #91.) The demo's own videos are files, so each posts its link (Big
    /// Buck Bunny, on YouTube in #vela and on Vimeo in #media). These need
    /// the network.
    func testADragAlongAWebVideosTimelineLeavesThePanels() throws {
        for (provider, channel, link) in [
            ("YouTube", "#vela", "https://www.youtube.com/watch?v=aqz-KE-bpKQ"),
            ("Vimeo", "#media", "https://vimeo.com/1084537"),
        ] {
            try launchForSwipes(["--select", channel])
            composer.tap()
            composer.typeText("\(link)\n")
            let window = app.windows.firstMatch
            // The keyboard away, and back to the newest message.
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
            let jump = app.buttons["Jump to Present"]
            if jump.waitForExistence(timeout: 2) { jump.tap() }
            let play = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH 'Play video' AND label CONTAINS %@", provider)
            ).firstMatch
            XCTAssertTrue(play.waitForExistence(timeout: 20), "the \(provider) embed")
            XCTAssertTrue(app.buttons["Show Networks and Channels"].waitForExistence(timeout: 10), "the title bar")
            // Above the screen at the larger text sizes.
            scrollIntoView(play, "the \(provider) embed in \(channel)")
            play.tap()
            let player = app.webViews.matching(NSPredicate(format: "label BEGINSWITH %@", "\(provider) player")).firstMatch
            XCTAssertTrue(player.waitForExistence(timeout: 15), "the \(provider) player")
            XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "\(provider) playing in its message")
            // Loaded, then its controls shown.
            sleep(4)
            player.tap()
            shot("\(provider) controls")

            let frame = player.frame
            let timeline = (frame.height - 22) / frame.height
            for (from, to, toward) in [(0.1, 0.9, "right"), (0.9, 0.1, "left")] {
                swipe(
                    from: player.coordinate(withNormalizedOffset: CGVector(dx: from, dy: timeline)),
                    to: player.coordinate(withNormalizedOffset: CGVector(dx: to, dy: timeline))
                )
                XCTAssertFalse(sidebarPanel.waitForExistence(timeout: 1.5), "the sidebar stays away, \(provider)'s timeline \(toward)")
                XCTAssertFalse(membersPanel.exists, "the members stay away, \(provider)'s timeline \(toward)")
                XCTAssertFalse(closeButton.exists, "nothing over the conversation, \(provider)'s timeline \(toward)")
            }
            shot("\(provider) timeline dragged")

            // Across the messages, away from the player and the message box.
            let height = window.frame.height
            let y = [0.25, 0.4, 0.6, 0.75].first { dy in
                let point = dy * height
                return (point < frame.minY - 30 || point > frame.maxY + 30) && point < composer.frame.minY - 30
            } ?? 0.25
            swipe(
                from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: y)),
                to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: y))
            )
            XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the messages shows the members, \(provider)")
        }
    }

    /// A video file plays in the system's player, whose timeline keeps its
    /// own drags: along it, to the right and to the left, neither the
    /// sidebar nor the members come in. One across the messages still
    /// brings the members. It needs the network, for a short clip from
    /// MDN's examples.
    func testADragAlongAVideoFilesTimelineLeavesThePanels() throws {
        try launchForSwipes([])
        composer.tap()
        composer.typeText("https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4\n")
        let window = app.windows.firstMatch
        // The keyboard away, and back to the newest message.
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
        let jump = app.buttons["Jump to Present"]
        if jump.waitForExistence(timeout: 2) { jump.tap() }
        let play = app.buttons["Play video: flower.mp4"]
        XCTAssertTrue(play.waitForExistence(timeout: 20), "the file's embed")
        XCTAssertTrue(app.buttons["Show Networks and Channels"].exists, "the title bar")
        scrollIntoView(play, "the file's embed")
        let frame = play.frame
        play.tap()
        sleep(1)
        // Its controls shown, and paused, so they stay (the clip is only 5
        // seconds long).
        let middle = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY))
        middle.tap()
        XCTAssertTrue(app.buttons["Go Forward 10 Seconds"].waitForExistence(timeout: 5), "AVKit's controls")
        let pause = app.buttons["Pause"]
        if pause.exists { pause.tap() }
        // The timeline: the widest of the player's "Current position"
        // sliders (a 124-point one in a 310-point player at Accessibility
        // Large; there's a tiny one too).
        var timeline: XCUIElement?
        XCTAssertTrue(waitUntil {
            timeline = app.sliders.matching(NSPredicate(format: "label == 'Current position'")).allElementsBoundByIndex
                .filter { frame.insetBy(dx: -2, dy: -2).contains($0.frame) && $0.frame.width > 60 }
                .max { $0.frame.width < $1.frame.width }
            return timeline != nil
        }, "the player's timeline: \(app.sliders.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" }) in \(frame)")
        guard let timeline else { return }
        shot("video file's controls")

        for (from, to, toward) in [(0.1, 0.9, "right"), (0.9, 0.1, "left")] {
            if !timeline.isHittable { middle.tap() }
            XCTAssertTrue(timeline.isHittable, "the timeline, \(toward)")
            swipe(
                from: timeline.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5)),
                to: timeline.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
            )
            XCTAssertFalse(sidebarPanel.waitForExistence(timeout: 1.5), "the sidebar stays away, the timeline \(toward)")
            XCTAssertFalse(membersPanel.exists, "the members stay away, the timeline \(toward)")
            XCTAssertFalse(closeButton.exists, "nothing over the conversation, the timeline \(toward)")
        }
        shot("video file's timeline dragged")

        swipe(
            from: window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.25)),
            to: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25))
        )
        XCTAssertTrue(membersPanel.waitForExistence(timeout: 5), "a swipe across the messages shows the members")
    }
}
