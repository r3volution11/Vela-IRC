// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tiles on iPad: splitting from the keyboard (⌘D, ⇧⌘D, ⌃⌘W, as on the
/// Mac) and by touch (a row's Open in New Tile, a tile's header menu and
/// its Tile button), a divider taking a finger beside its line, a sidebar
/// row dragged onto the tiles, a tap making a tile the active one (a
/// scroll leaving it as it was), the keys going to the active tile's
/// message box, the tiles folding in a
/// narrow window (its header clear of iPadOS's window controls), and Find
/// in Conversation finding in the active tile.
///
/// Each tile is a group VoiceOver reads as its conversation, with "Tile 2
/// of 3" for its value and the active one selected (`TileAccessibility`).
///
/// iPad only; on iPhone they're skipped. Keys are typed with `typeKey`
/// (Packages/VelaKit/AGENTS.md, Test Quirks). Run them with an iPad
/// Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' \
///       -only-testing:Vela-iOSUITests/PadTileTests
@MainActor
final class PadTileTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// More launch arguments for every test, |-separated, from
    /// `TEST_RUNNER_PAD_TILE_ARGUMENTS` (`xcodebuild` passes it on without
    /// the prefix): `--set|accessibility.reduceMotion=true` runs the suite
    /// with Vela's motion calmed.
    private static var extraArguments: [String] {
        guard let joined = ProcessInfo.processInfo.environment["PAD_TILE_ARGUMENTS"], !joined.isEmpty else { return [] }
        return joined.split(separator: "|").map(String.init)
    }

    /// Without the member list, two tiles fit side by side on a 13-inch
    /// iPad held upright (with it, they fold).
    ///
    /// - Parameter keyboard: The test types shortcuts: the active tile's
    ///   message box takes a key first (`prepareForKeyboardShortcuts`).
    private func launch(_ arguments: [String] = [], keyboard: Bool = false) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--tiles", "--set", "memberList.visible=false"] + arguments
            + Self.extraArguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].firstMatch.waitForExistence(timeout: 30), "the conversation")
        if keyboard {
            // As `prepareForKeyboardShortcuts` does, in the active tile.
            let composer = activeComposer
            composer.tap()
            app.typeKey(.rightArrow, modifierFlags: [])
        }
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

    /// Tile `number` of `count`, whether or not the others are folded away.
    private func tile(_ number: Int, of count: Int) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH %@", "Tile \(number) of \(count)")).firstMatch
    }

    /// The tiles on screen, out of `count`.
    private func tilesShown(of count: Int) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH %@", "Tile ")).allElementsBoundByIndex
            .filter { ($0.value as? String)?.contains("of \(count)") == true }.count
    }

    /// The active tile's message box: the one in the selected tile, or
    /// the window's one.
    private var activeComposer: XCUIElement {
        let active = app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH 'Tile ' AND selected == true")).firstMatch
        return active.exists ? active.textViews["composer"] : app.textViews["composer"].firstMatch
    }

    /// A point in `tile`'s messages where a tap does nothing else: by its
    /// leading edge, a third of the way down (left of the lines, and in
    /// #swift, above its few).
    private func blank(in tile: XCUIElement) -> XCUICoordinate {
        tile.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.3)).withOffset(CGVector(dx: 8, dy: 0))
    }

    private func waitUntil(_ condition: @autoclosure () -> Bool, _ message: String, timeout: TimeInterval = 10,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message, file: file, line: line)
    }

    /// Fails if `condition` stops holding within `duration`.
    private func staysTrue(_ condition: @autoclosure () -> Bool, for duration: TimeInterval, _ message: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end {
            guard condition() else { return XCTFail(message, file: file, line: line) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private func waitForSelected(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(element.exists && element.isSelected, message, file: file, line: line)
    }

    private func waitForKeyboardFocus(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 10), .completed, message, file: file, line: line)
    }

    private func type(_ text: String) {
        for character in text {
            app.typeKey(String(character), modifierFlags: [])
        }
    }

    // MARK: Splitting

    /// ⌘D splits the conversation to the right, into an empty tile with Go
    /// to Conversation ready; ⇧⌘D splits down; ⌃⌘W closes the active tile.
    /// They're the iPad menu bar's View → Tiles, as on the Mac.
    func testTheKeysSplitAndClose() throws {
        try launch(keyboard: true)

        app.typeKey("d", modifierFlags: .command)
        let second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10), "⌘D: a second tile")
        waitForSelected(second, "the new tile is the active one")
        XCTAssertTrue(second.staticTexts["Choose a Conversation"].waitForExistence(timeout: 5), "an empty tile")
        XCTAssertFalse(tile(1, of: 2).isSelected, "the first isn't")
        shot("split right")

        app.typeKey("d", modifierFlags: [.command, .shift])
        let third = tile(3, of: 3)
        XCTAssertTrue(third.waitForExistence(timeout: 10), "⇧⌘D: a third tile")
        waitForSelected(third, "the newest is the active one")
        shot("split down")

        app.typeKey("w", modifierFlags: [.control, .command])
        XCTAssertTrue(third.waitForNonExistence(timeout: 10), "⌃⌘W: closed")
        XCTAssertTrue(tile(2, of: 2).waitForExistence(timeout: 5), "two left")
    }

    /// ⌘D from one conversation, its message box with the keys: the new
    /// tile's search field has them, and what's typed lands there, never
    /// in #vela's message box. Then ⇧⌘D from two tiles: the same for the
    /// third. (Return can't be typed in the Simulator, so a row is tapped.)
    func testSplittingPutsTheKeysInTheNewTilesField() throws {
        try launch(keyboard: true)
        let vela = activeComposer
        waitForKeyboardFocus(vela, "#vela's message box has the keys to begin with")

        app.typeKey("d", modifierFlags: .command)
        let second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10), "⌘D: a second tile")
        let field = second.textFields["Choose a conversation for this tile"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "an empty tile")
        waitForKeyboardFocus(field, "the new tile's search field has the keys")
        type("swi")
        // (A message box's first letter may start with a capital.)
        let velaBox = tile(1, of: 2).textViews["composer"]
        func typed(_ element: XCUIElement) -> String { ((element.value as? String) ?? "").lowercased() }
        waitUntil(typed(field) == "swi" || typed(velaBox).contains("swi"), "typing landed somewhere")
        XCTAssertEqual(typed(field), "swi", "typed in the search field")
        XCTAssertFalse(typed(velaBox).contains("swi"), "not in #vela's message box: \(typed(velaBox))")
        shot("split right, typed")

        // #swift in the new tile, by touch; then ⇧⌘D from its message box.
        second.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "#swift")).firstMatch.tap()
        let swift = second.textViews["composer"]
        XCTAssertTrue(swift.waitForExistence(timeout: 10), "#swift in the new tile")
        swift.tap()
        waitForKeyboardFocus(swift, "#swift's message box has the keys")
        app.typeKey("d", modifierFlags: [.command, .shift])
        let third = tile(3, of: 3)
        XCTAssertTrue(third.waitForExistence(timeout: 10), "⇧⌘D: a third tile")
        let thirdField = third.textFields["Choose a conversation for this tile"]
        XCTAssertTrue(thirdField.waitForExistence(timeout: 5), "an empty tile")
        waitForKeyboardFocus(thirdField, "the third tile's search field has the keys")
        type("vel")
        let swiftBox = tile(2, of: 3).textViews["composer"]
        waitUntil(typed(thirdField) == "vel" || typed(swiftBox).contains("vel"), "typing landed somewhere")
        XCTAssertEqual(typed(thirdField), "vel", "typed in its search field")
        XCTAssertFalse(typed(swiftBox).contains("vel"), "not in #swift's message box: \(typed(swiftBox))")
        shot("split down, typed")
    }

    /// By touch: a sidebar row's Open in New Tile, then the new tile's
    /// header menu (touch and hold its name): Split Down, and Stacked.
    func testTheMenusSplitByTouch() throws {
        try launch()

        let row = sidebarRow("swift")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "#swift in the sidebar")
        row.press(forDuration: 1.2)
        let open = app.buttons["Open in New Tile"]
        XCTAssertTrue(open.waitForExistence(timeout: 5), "in the row's menu")
        shot("row menu")
        open.tap()
        let second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10), "#swift in a new tile")
        waitForSelected(second, "the new tile is active")
        XCTAssertTrue(second.staticTexts["#swift"].exists, "showing #swift")

        // The tile's header: touch and hold its name.
        second.staticTexts["#swift"].press(forDuration: 1.2)
        let splitDown = app.buttons["Split Down"]
        XCTAssertTrue(splitDown.waitForExistence(timeout: 5), "in the header's menu")
        XCTAssertTrue(app.buttons["Stacked"].exists, "with the arrangements, on iPad")
        shot("header menu")
        splitDown.tap()
        XCTAssertTrue(tile(3, of: 3).waitForExistence(timeout: 10), "a third tile, below #swift")

        // Stacked: one above the other, from the header's menu again.
        let vela = tile(1, of: 3)
        vela.staticTexts["#vela"].press(forDuration: 1.2)
        let stacked = app.buttons["Stacked"]
        XCTAssertTrue(stacked.waitForExistence(timeout: 5))
        stacked.tap()
        let one = tile(1, of: 3), two = tile(2, of: 3)
        waitUntil(one.exists && two.exists && one.frame.maxY <= two.frame.minY + 1 && abs(one.frame.minX - two.frame.minX) < 1,
                  "stacked: tile 2 under tile 1")
        shot("stacked")
    }

    /// The Tile button in a tile's header opens the same menu, for a
    /// finger that doesn't know to touch and hold: Split Down from it.
    func testTheTileButtonOpensTheTilesMenu() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let button = second.buttons["tile-menu"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the Tile button in #swift's header")
        XCTAssertEqual(button.label, "Tile")
        XCTAssertTrue(tile(1, of: 2).buttons["tile-menu"].exists, "and in #vela's")
        button.tap()
        let splitDown = app.buttons["Split Down"]
        XCTAssertTrue(splitDown.waitForExistence(timeout: 5), "the tile's menu")
        XCTAssertTrue(app.buttons["Grid"].exists, "with the arrangements")
        shot("tile button menu")
        splitDown.tap()
        XCTAssertTrue(tile(3, of: 3).waitForExistence(timeout: 10), "a third tile, below #swift")
    }

    // MARK: Dividers

    /// The divider between tiles takes a finger 20 points across it, not
    /// only on its line: a drag starting 8 points beside the line moves it.
    func testTheDividerTakesAFingerBesideItsLine() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let divider = app.sliders.matching(NSPredicate(format: "label BEGINSWITH 'Divider between'")).firstMatch
        XCTAssertTrue(divider.waitForExistence(timeout: 10), "the divider")
        let frame = divider.frame
        XCTAssertGreaterThanOrEqual(frame.width, 19.5, "a finger's width across: \(frame)")
        let before = percent(divider)
        let start = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).withOffset(CGVector(dx: 8, dy: 0))
        start.press(forDuration: 0.4, thenDragTo: start.withOffset(CGVector(dx: -120, dy: 0)))
        waitUntil(percent(divider) < before - 3, "moved left: \(divider.value ?? "") from \(before)%")
        shot("divider moved")
    }

    /// A divider's place, from VoiceOver's "48 percent".
    private func percent(_ divider: XCUIElement) -> Int {
        (divider.value as? String).flatMap { Int($0.prefix { $0.isNumber }) } ?? -1
    }

    // MARK: Dragging

    /// A sidebar row dragged onto the conversation (the system's drag and
    /// drop: touch, hold and move): let go by its right edge, it splits,
    /// the row's conversation in the new half; in the middle of a tile, it
    /// takes that tile's place.
    func testARowDraggedOntoTheTilesSplitsOrReplaces() throws {
        try launch()
        let composer = app.textViews["composer"].firstMatch
        let media = sidebarRow("media")
        XCTAssertTrue(media.waitForExistence(timeout: 10), "#media in the sidebar")

        // By the conversation's right edge, halfway down the window.
        let window = app.windows.firstMatch
        let edge = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: composer.frame.maxX - 24, dy: window.frame.height / 2))
        drag(media, to: edge)
        let second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10), "dropped by the edge: a second tile")
        XCTAssertTrue(second.staticTexts["#media"].waitForExistence(timeout: 5), "showing #media")
        waitForSelected(second, "the new tile is active")
        shot("dragged to the edge")

        // Onto the middle of the first tile: #macdev in #vela's place.
        let first = tile(1, of: 2)
        let macdev = sidebarRow("macdev")
        drag(macdev, to: first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        XCTAssertTrue(first.staticTexts["#macdev"].waitForExistence(timeout: 10), "dropped in the middle: #macdev in its place")
        XCTAssertEqual(tilesShown(of: 2), 2, "still two tiles")
        shot("dragged to the middle")
    }

    /// Touches `element`, holds it until it lifts, and moves it slowly to
    /// `point`, resting there a moment before letting go.
    private func drag(_ element: XCUIElement, to point: XCUICoordinate) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1.0, thenDragTo: point, withVelocity: .slow, thenHoldForDuration: 1.0)
    }

    /// The sidebar's row for `channel`.
    private func sidebarRow(_ channel: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "#\(channel)", channel)).firstMatch
    }

    // MARK: A short conversation

    /// #swift, shorter than its tile and opened with lines unread, shows
    /// whole: its newest line just above the message box, not under it,
    /// at the standard and the largest text sizes; and a line sent there
    /// shows above the message box too.
    func testAShortConversationInATileShowsWhole() throws {
        for largest in [false, true] {
            try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"]
                + (largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []))
            let swift = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH '#swift' AND value BEGINSWITH 'Tile 2 of 2'")).firstMatch
            XCTAssertTrue(swift.waitForExistence(timeout: 10), "#swift's tile")
            let newest = swift.staticTexts["SE-0466 has all the details"]
            let composer = swift.textViews["composer"]
            XCTAssertTrue(newest.waitForExistence(timeout: 10), "#swift's newest line")
            let size = largest ? "at the largest text size" : "at the standard size"
            waitUntil(newest.frame.maxY <= composer.frame.minY, "the newest line above the message box \(size): \(newest.frame), \(composer.frame)")
            // And held there once the list has landed.
            staysTrue(newest.frame.maxY <= composer.frame.minY, for: 1.5, "the newest line stays above the message box \(size): \(newest.frame), \(composer.frame)")
            shot(largest ? "short, largest text" : "short")

            // A line sent: the list, still short, shows it above the box.
            composer.tap()
            app.typeKey(.rightArrow, modifierFlags: [])
            // After a test that brought up the on-screen keyboard, the
            // Simulator can keep showing it, and its autocorrection takes
            // the tap on Send (Packages/VelaKit/AGENTS.md, Test Quirks):
            // that part needs a keyboard's keys, so it's left out then.
            let keyboard = app.keyboards.firstMatch
            if keyboard.waitForExistence(timeout: 2), keyboard.frame.height > 150 {
                print("PadTileTests: the on-screen keyboard is up; sending is left out \(size)")
                app.terminate()
                continue
            }
            type("ok")
            swift.buttons["Send message"].tap()
            let sent = swift.staticTexts.matching(NSPredicate(format: "label ==[c] 'ok'")).firstMatch
            XCTAssertTrue(sent.waitForExistence(timeout: 10), "the line sent \(size)")
            waitUntil(sent.frame.maxY <= composer.frame.minY, "the line sent above the message box \(size): \(sent.frame), \(composer.frame)")
            staysTrue(sent.frame.maxY <= composer.frame.minY, for: 1.5, "the line sent stays above the message box \(size): \(sent.frame), \(composer.frame)")
            app.terminate()
        }
    }

    // MARK: The active tile

    /// A tap in another tile makes it the active one (as a click does on
    /// the Mac), and a tap in its message box puts the keys there: what's
    /// typed lands in that tile.
    func testATouchMakesATileActiveAndTheKeysFollow() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1, of: 2), second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        waitForSelected(first, "#vela's tile is active")

        // A tap in the other tile's messages, where there are none yet:
        // active, nothing else.
        blank(in: second).tap()
        waitForSelected(second, "a tap makes #swift's tile active")
        XCTAssertFalse(first.isSelected)
        shot("tapped")

        // Its message box: the keys go there.
        let composer = second.textViews["composer"]
        composer.tap()
        waitForKeyboardFocus(composer, "#swift's message box has the keys")
        app.typeKey(.rightArrow, modifierFlags: [])
        // (The first letter of a message starts with a capital.)
        type("hi")
        waitUntil((composer.value as? String)?.lowercased() == "hi", "typed in #swift's tile")
        XCTAssertNotEqual((first.textViews["composer"].value as? String)?.lowercased(), "hi", "not in #vela's")

        // The first tile's message box, tapped: active again, with the keys.
        let firstComposer = first.textViews["composer"]
        firstComposer.tap()
        waitForSelected(first, "a tap in #vela's message box makes its tile active")
        waitForKeyboardFocus(firstComposer, "#vela's message box has the keys")
        shot("tapped back")
    }

    /// Typing in #vela's tile, a scroll in #swift's (a finger dragged on its
    /// messages, either way) moves them and nothing else: #vela's tile stays
    /// active, its message box keeps the keys, and what's typed goes there.
    /// Then a tap in #swift's messages makes its tile active.
    func testAScrollInAnotherTileLeavesTheKeysWhereTheyAre() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1, of: 2), second = tile(2, of: 2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        waitForSelected(first, "#vela's tile is active")
        let composer = first.textViews["composer"]
        composer.tap()
        waitForKeyboardFocus(composer, "#vela's message box has the keys")
        app.typeKey(.rightArrow, modifierFlags: [])

        let upper = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let lower = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        upper.press(forDuration: 0.05, thenDragTo: lower)
        lower.press(forDuration: 0.05, thenDragTo: upper)
        staysTrue(first.isSelected && !second.isSelected, for: 1, "#vela's tile stays the active one")
        waitForKeyboardFocus(composer, "#vela's message box keeps the keys")
        type("ok")
        waitUntil((composer.value as? String)?.lowercased() == "ok", "typed in #vela's tile")
        XCTAssertNotEqual((second.textViews["composer"].value as? String)?.lowercased(), "ok", "not in #swift's")
        shot("scrolled")

        blank(in: second).tap()
        waitForSelected(second, "a tap makes #swift's tile active")
        XCTAssertFalse(first.isSelected)
    }

    /// ⌘] and ⌘[ go round the tiles, the active tile's message box taking
    /// the keys, so typing lands there.
    func testTheKeysGoToTheActiveTilesMessageBox() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"], keyboard: true)
        let first = tile(1, of: 2), second = tile(2, of: 2)

        app.typeKey("]", modifierFlags: .command)
        waitForSelected(second, "⌘]: the next tile")
        let composer = second.textViews["composer"]
        waitForKeyboardFocus(composer, "its message box has the keys")
        type("ok")
        waitUntil((composer.value as? String)?.lowercased() == "ok", "typed in #swift's tile")

        app.typeKey("[", modifierFlags: .command)
        waitForSelected(first, "⌘[: back")
        waitForKeyboardFocus(first.textViews["composer"], "#vela's message box has the keys")
        shot("keys")
    }

    // MARK: Folding

    /// Two tiles side by side in a wide window; in a window as narrow as
    /// Split View's, they fold to the active one, whose header says which
    /// of how many it is, with a menu of the others. The window is resized
    /// with its corner, as someone would, and put back after.
    ///
    /// Last of these (by name): iPadOS keeps the window's size for the
    /// next launch.
    func testWindowsTooNarrowFoldTheTiles() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        XCTAssertTrue(tile(1, of: 2).waitForExistence(timeout: 10))
        XCTAssertEqual(tilesShown(of: 2), 2, "both tiles in a full window")
        shot("full window")

        let window = app.windows.firstMatch
        let full = window.frame
        // The window's corner, dragged in to a third of the screen's width.
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -4, dy: -4))
        let target = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: full.width * 0.4, dy: full.height - 4))
        addTeardownBlock { @MainActor in self.restoreWindow(to: full) }
        corner.press(forDuration: 0.6, thenDragTo: target)
        waitUntil(window.frame.width < full.width * 0.6, "the window narrower: \(window.frame) from \(full)", timeout: 15)
        tree("narrow")
        shot("narrow window")

        // Folded: only the active tile, saying so.
        waitUntil(tilesShown(of: 2) == 1, "one tile shown")
        let shown = tile(2, of: 2)
        XCTAssertTrue(shown.exists, "the active one")
        XCTAssertTrue((shown.value as? String)?.contains("folded") == true, "the others folded away: \(shown.value ?? "")")
        XCTAssertTrue(shown.buttons["Tiles, 2 of 2"].exists, "its header's menu of the others")
        XCTAssertFalse(shown.buttons["tile-menu"].exists, "in place of the Tile button")

        // iPadOS's window controls, over the window's top-leading corner,
        // leave the header's first button clear.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let controls = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'window-controls:'")).firstMatch
        let sidebarButton = app.buttons["Show Networks and Channels"].firstMatch
        XCTAssertTrue(controls.waitForExistence(timeout: 5), "iPadOS's window controls")
        XCTAssertTrue(sidebarButton.waitForExistence(timeout: 5), "the sidebar's button")
        waitUntil(!controls.frame.intersects(sidebarButton.frame),
                  "the window controls \(controls.frame) clear of the sidebar's button \(sidebarButton.frame)")
    }

    /// Puts the window back as it was, full size: the Zoom button among
    /// iPadOS's window controls (which SpringBoard draws).
    private func restoreWindow(to frame: CGRect) {
        let window = app.windows.firstMatch
        guard window.exists, window.frame.width < frame.width - 1 else { return }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let controls = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'window-controls:'")).firstMatch
        guard controls.waitForExistence(timeout: 5) else { return XCTFail("iPadOS's window controls") }
        controls.tap()
        let zoom = springboard.buttons["Zoom-button"]
        guard zoom.waitForExistence(timeout: 5) else { return XCTFail("the Zoom button") }
        zoom.tap()
        waitUntil(window.frame.width >= frame.width - 1, "the window back as it was: \(window.frame), not \(frame)", timeout: 10)
    }

    // MARK: Find

    /// ⌘F finds in the active tile's conversation; making another tile
    /// active closes the find bar.
    func testFindIsInTheActiveTile() throws {
        try launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"], keyboard: true)
        let first = tile(1, of: 2), second = tile(2, of: 2)
        waitForSelected(second, "#swift's tile is active")

        app.typeKey("f", modifierFlags: .command)
        let field = app.searchFields["find.searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "⌘F: the find bar")
        // "nonisolated" is said in #swift, never in #vela.
        type("nonisolated")
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", "1 of [0-9]+", "1 of [0-9]+")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 10), "found in #swift")
        tree("find")
        shot("find in the active tile")

        // The other tile, touched: the bar closes.
        blank(in: first).tap()
        waitForSelected(first, "#vela's tile is active")
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "activating another tile closes it")
    }
}
