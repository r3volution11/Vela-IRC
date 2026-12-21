// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tiles on iPhone: two at most, one above the other upright and side by
/// side in landscape, whatever arrangement was saved; folded to the active
/// one at the accessibility text sizes, with "1 of 2" in its header; the
/// sidebar's panel over both, opened from either tile for that tile; the
/// keys typed into the active tile; and with the on-screen keyboard up,
/// the tile you type in above it and the other folded to its header (one
/// button that switches to it; an empty tile hides), while in landscape
/// the two stay side by side.
///
/// Each tile is a group VoiceOver reads as its conversation, with "Tile 2
/// of 2" for its value and the active one selected (`TileAccessibility`).
///
/// iPhone only; on iPad they're skipped (`PadTileTests` has the iPad's).
/// Keys are typed with `typeKey`, and the on-screen keyboard's test runs
/// last, by name: once `typeText` has brought it up, the Simulator stops
/// taking `typeKey` (Packages/VelaKit/AGENTS.md, Test Quirks). Run them
/// with an iPhone Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17' \
///       -only-testing:Vela-iOSUITests/PhoneTileTests
@MainActor
final class PhoneTileTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "iPhone only")
    }

    override func tearDown() async throws {
        // The next test (and the next class) starts upright.
        XCUIDevice.shared.orientation = .portrait
    }

    /// More launch arguments for every test, |-separated, from
    /// `TEST_RUNNER_PHONE_TILE_ARGUMENTS` (`xcodebuild` passes it on
    /// without the prefix): `--set|accessibility.reduceMotion=true` runs
    /// the suite with Vela's motion calmed.
    private static var extraArguments: [String] {
        guard let joined = ProcessInfo.processInfo.environment["PHONE_TILE_ARGUMENTS"], !joined.isEmpty else { return [] }
        return joined.split(separator: "|").map(String.init)
    }

    /// #vela above #swift, #swift active, unless the arguments say
    /// otherwise; the member list's setting on, as it is by default.
    private func launch(_ arguments: [String] = ["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"]) {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--tiles"] + arguments + Self.extraArguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].firstMatch.waitForExistence(timeout: 30), "the conversation")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Tile `number` of `count`, whether or not the others are folded away.
    private func tile(_ number: Int, of count: Int = 2) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH %@", "Tile \(number) of \(count)")).firstMatch
    }

    /// The tiles on screen, out of `count`.
    private func tilesShown(of count: Int = 2) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH %@", "Tile ")).allElementsBoundByIndex
            .filter { ($0.value as? String)?.contains("of \(count)") == true }.count
    }

    private func waitUntil(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String, timeout: TimeInterval = 15,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message(), file: file, line: line)
    }

    private func waitForSelected(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(element.exists && element.isSelected, message, file: file, line: line)
    }

    private func type(_ text: String) {
        for character in text {
            app.typeKey(String(character), modifierFlags: [])
        }
    }

    /// One frame above the other, as wide as each other.
    private func stacked(_ top: CGRect, _ bottom: CGRect) -> Bool {
        top.maxY <= bottom.minY + 1 && abs(top.minX - bottom.minX) < 1 && abs(top.width - bottom.width) < 1
    }

    /// One frame beside the other, as tall as each other.
    private func besideEachOther(_ leading: CGRect, _ trailing: CGRect) -> Bool {
        leading.maxX <= trailing.minX + 1 && abs(leading.minY - trailing.minY) < 1 && abs(leading.height - trailing.height) < 1
    }

    // MARK: The screen's shape

    /// Upright, one above the other; turned, side by side; upright again,
    /// one above the other. The arrangement saved (Side by Side here)
    /// doesn't matter: the screen's shape does. Each keeps its
    /// conversation, and the active one stays active.
    func testTheTilesFollowTheScreensShape() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2", "--tile-arrangement", "sideBySide"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10), "two tiles")
        waitUntil(stacked(first.frame, second.frame), "upright: #swift under #vela, \(first.frame) and \(second.frame)")
        XCTAssertTrue(first.staticTexts["#vela"].exists && second.staticTexts["#swift"].exists)
        XCTAssertEqual(first.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tiles, '")).count, 0, "not folded")
        shot("upright")

        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        waitUntil(window.frame.width > window.frame.height, "landscape")
        waitUntil(besideEachOther(first.frame, second.frame), "turned: side by side, \(first.frame) and \(second.frame)")
        XCTAssertEqual(tilesShown(), 2, "both, on every iPhone at the standard text size")
        waitForSelected(second, "#swift's tile is still the active one")
        // The divider between them is a finger's width across.
        let divider = app.sliders.matching(NSPredicate(format: "label BEGINSWITH 'Divider between'")).firstMatch
        XCTAssertTrue(divider.exists, "the divider")
        XCTAssertGreaterThanOrEqual(divider.frame.width, 19.5, "a finger's width: \(divider.frame)")
        shot("landscape")

        XCUIDevice.shared.orientation = .portrait
        waitUntil(window.frame.width < window.frame.height, "upright again")
        waitUntil(stacked(first.frame, second.frame), "upright again: one above the other, \(first.frame) and \(second.frame)")
    }

    // MARK: The accessibility sizes

    /// At the first accessibility text size and beyond, two tiles don't
    /// fit an iPhone either way: the active one shows alone, its header
    /// saying "2 of 2", with a menu of the others that goes to them. At the
    /// largest standard size an iPhone 17 keeps both (an SE, the smallest,
    /// folds sooner).
    func testTheAccessibilitySizesFoldTheTiles() {
        let tiles = ["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"]
        for size in ["UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL"] {
            launch(tiles + ["-UIPreferredContentSizeCategoryName", size])
            let shown = tile(2)
            XCTAssertTrue(shown.waitForExistence(timeout: 10), "the active tile, at \(size)")
            waitUntil(tilesShown() == 1, "one tile shown at \(size)")
            XCTAssertTrue((shown.value as? String)?.contains("folded") == true, "the others folded away: \(shown.value ?? "")")
            let folded = app.buttons["Tiles, 2 of 2"]
            XCTAssertTrue(folded.exists, "its header says which tile it is, at \(size)")
            XCTAssertTrue(folded.isHittable)
            XCTAssertFalse(app.buttons["tile-menu"].exists, "\"2 of 2\" in the Tile button's place")
            shot("folded, \(size)")
            // Turned, they're still folded.
            XCUIDevice.shared.orientation = .landscapeLeft
            let window = app.windows.firstMatch
            waitUntil(window.frame.width > window.frame.height, "landscape")
            waitUntil(tilesShown() == 1, "still one tile turned, at \(size)")
            XCUIDevice.shared.orientation = .portrait
            waitUntil(window.frame.width < window.frame.height, "upright again")
        }

        // Its menu goes to the other tile (once the header has settled
        // from turning: a tap mid-turn lands where it was).
        let chip = app.buttons["Tiles, 2 of 2"]
        var last = CGRect.null
        waitUntil({ let now = chip.frame; defer { last = now }; return chip.isHittable && now == last }(), "the header settled upright")
        chip.tap()
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5), "#vela in the menu")
        shot("folded menu")
        other.tap()
        waitForSelected(tile(1), "#vela's tile, shown instead")
        waitUntil(tilesShown() == 1, "still one shown")

        // The largest standard size: both, on an iPhone 17 (393 points or
        // more wide); an SE's 375 has room for one.
        launch(tiles + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        XCTAssertTrue(tile(2).waitForExistence(timeout: 10))
        if app.windows.firstMatch.frame.width >= 393 {
            waitUntil(tilesShown() == 2, "both tiles at the largest standard size")
            shot("largest standard size")
        }
    }

    /// Folded to one, the "2 of 2" control says what's new in the other
    /// tile, out of sight: a dot for new lines, an "@" once one mentions
    /// you, and VoiceOver hears "Tiles, 2 of 2, #vela: 1 mention, 3
    /// unread". (`--demo-arrivals` brings the lines, in Debug builds.)
    func testTheFoldedControlSaysWhatsNewInTheOtherTile() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "--demo-arrivals", "0"])
        let chip = app.buttons["Tiles, 2 of 2"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "folded to one")
        waitUntil((chip.value as? String) == "#vela: 1 mention, 3 unread", "the control says what's new in #vela: \(chip.value ?? "")")
        shot("folded control, an @")
        // Its menu goes to #vela, which is read; #swift, hidden now, has
        // nothing new.
        var last = CGRect.null
        waitUntil({ let now = chip.frame; defer { last = now }; return chip.isHittable && now == last }(), "the header settled")
        chip.tap()
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5), "#vela in the menu")
        other.tap()
        waitForSelected(tile(1), "#vela's tile, shown instead")
        let back = app.buttons["Tiles, 1 of 2"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        waitUntil((back.value as? String ?? "").isEmpty, "nothing new in #swift: \(back.value ?? "")")
    }

    // MARK: The sidebar's panel

    /// The sidebar slides over both tiles, from either tile's button; a
    /// conversation chosen there goes into the tile whose button opened it.
    func testTheSidebarsPanelCoversBothTilesAndFillsTheOneItCameFrom() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let opener = first.buttons["Show Networks and Channels"]
        XCTAssertTrue(opener.exists, "#vela's tile has the sidebar's button")
        XCTAssertTrue(second.buttons["Show Networks and Channels"].exists, "and so does #swift's")
        let both = first.frame.union(second.frame)
        opener.tap()
        waitForSelected(first, "the touch makes #vela's tile active")
        let dimmed = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).firstMatch
        XCTAssertTrue(dimmed.waitForExistence(timeout: 5), "the panel's dimmed conversation")
        XCTAssertTrue(dimmed.frame.insetBy(dx: -1, dy: -1).contains(both), "over both tiles: \(dimmed.frame), the tiles \(both)")
        shot("sidebar over both")
        let media = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#media'")).firstMatch
        XCTAssertTrue(media.waitForExistence(timeout: 5), "#media in the sidebar")
        media.tap()
        XCTAssertTrue(dimmed.waitForNonExistence(timeout: 5), "the panel goes")
        waitUntil(tile(1).staticTexts["#media"].exists, "#media in the top tile")
        XCTAssertTrue(tile(2).staticTexts["#swift"].exists, "#swift still below")
    }

    // MARK: The members' panel

    /// Members from #swift's tile, with #vela's active: the panel shows
    /// #swift's members. Mention in one's menu puts their nick in #swift's
    /// message box, not #vela's, with the keyboard there, and the panel
    /// goes rather than covering the tiles.
    func testMentionFromTheMembersPanelGoesToItsTilesMessageBox() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        waitForSelected(first, "#vela's tile is active")
        let opener = second.buttons["Members"]
        XCTAssertTrue(opener.exists, "#swift's tile has the members' button")
        opener.tap()
        waitForSelected(second, "the button makes #swift's tile active")
        let panel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Members of #swift'")).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "#swift's members")
        let mina = panel.buttons["mina"]
        XCTAssertTrue(mina.waitForExistence(timeout: 5), "mina in #swift's members")
        mina.press(forDuration: 1.2)
        let mention = app.buttons["Mention"]
        XCTAssertTrue(mention.waitForExistence(timeout: 5), "mina's menu")
        mention.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "the panel went away")
        let box = second.textViews["composer"]
        waitUntil(box.exists && (box.value as? String) == "mina: ", "mina's nick in #swift's message box: \(box.value ?? "")")
        let focused = second.textViews.matching(NSPredicate(format: "identifier == 'composer' AND hasKeyboardFocus == true")).firstMatch
        waitUntil(focused.exists, "the keyboard in #swift's message box")
        waitUntil(box.isHittable, "uncovered")
        // (With the on-screen keyboard up, #vela folds to its header.)
        let other = first.textViews["composer"]
        if other.exists {
            XCTAssertNotEqual(other.value as? String, "mina: ", "not in #vela's")
        }
        shot("mentioned in #swift's tile")
    }

    /// The members' panel is over both tiles, so a touch in it is the
    /// panel's: a row over the other tile is picked there, without making
    /// that tile active, which would put the panel away under the finger.
    func testATouchInTheMembersPanelStaysInThePanel() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        waitForSelected(first, "#vela's tile is active")
        let lowerTile = second.frame
        first.buttons["Members"].tap()
        let panel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Members of #vela'")).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "#vela's members")
        let wren = panel.buttons["wren"]
        XCTAssertTrue(wren.waitForExistence(timeout: 5), "wren in #vela's members")
        XCTAssertGreaterThan(wren.frame.midY, lowerTile.minY, "wren's row over #swift's tile: \(wren.frame), #swift \(lowerTile)")
        wren.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertTrue(panel.exists, "the panel stayed")
        XCTAssertTrue(wren.isSelected, "wren picked in it")
        shot("wren picked over #swift's tile")
        // Put away, #vela's tile is still the active one.
        app.buttons["Hide Members"].tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        waitForSelected(tile(1), "#vela's tile still active")
    }

    /// A conversation picked in the sidebar's panel where its row is over
    /// the other tile still goes into the tile whose button opened it: the
    /// touch is the panel's, not the tile's under it.
    func testTheSidebarsPanelFillsItsTileFromARowOverTheOther() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let lowerTile = second.frame
        first.buttons["Show Networks and Channels"].tap()
        waitForSelected(first, "the touch makes #vela's tile active")
        XCTAssertTrue(app.buttons["Hide Networks and Channels"].waitForExistence(timeout: 5), "the sidebar's panel")
        let candidates = ["#ergo", "#debian", "#vela-offtopic", "#media", "#macdev"]
        let rows = candidates.map { name in
            (name, app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch)
        }
        // Touched near its foot, well over #swift's tile.
        let inset: CGFloat = 4
        guard let (name, row) = rows.first(where: { $0.1.exists && $0.1.isHittable && $0.1.frame.maxY - inset > lowerTile.minY + 8 }) else {
            let seen = rows.map { "\($0.0): \($0.1.exists ? "\($0.1.frame)" : "missing")" }.joined(separator: "; ")
            XCTFail("no conversation in the sidebar over #swift's tile (\(lowerTile)): \(seen)")
            return
        }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (row.frame.height - inset) / row.frame.height)).tap()
        XCTAssertTrue(app.buttons["Hide Networks and Channels"].waitForNonExistence(timeout: 5), "the panel goes")
        waitUntil(tile(1).staticTexts[name].exists, "\(name) in the top tile, whose button opened the sidebar")
        XCTAssertTrue(tile(2).staticTexts["#swift"].exists, "#swift still below")
    }

    // MARK: Typing

    /// A tap in the other tile's message box makes it active and puts the
    /// keys there: what's typed lands in that tile, not the other.
    func testTypingGoesToTheActiveTile() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        waitForSelected(first, "#vela's tile is active")

        let composer = second.textViews["composer"]
        composer.tap()
        waitForSelected(second, "a tap makes #swift's tile active")
        // As `prepareForKeyboardShortcuts` does: a key first, so the
        // Simulator takes the keys as a keyboard's.
        app.typeKey(.rightArrow, modifierFlags: [])
        type("hi")
        waitUntil((composer.value as? String)?.lowercased() == "hi", "typed in #swift's tile: \(composer.value ?? "")")
        // (With the on-screen keyboard up, the tiles fold to the active one.)
        let other = first.textViews["composer"]
        if other.exists {
            XCTAssertNotEqual((other.value as? String)?.lowercased(), "hi", "not in #vela's")
        }
        shot("typed")
    }

    // MARK: The on-screen keyboard

    /// With the on-screen keyboard up for the lower tile, its message box
    /// is above the keyboard, and its newest line above the message box.
    /// Last by name: `typeText` leaves the Simulator on its on-screen
    /// keyboard.
    func testWithTheOnScreenKeyboardTheLowerMessageBoxStaysAboveIt() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        // At its newest line first: #swift opens at its first unread line,
        // the newest further down (with Jump to Present in a short tile, an
        // SE's), and stays there as the keyboard comes up.
        let present = second.buttons["Jump to Present"]
        if present.waitForExistence(timeout: 3) {
            present.tap()
            XCTAssertTrue(present.waitForNonExistence(timeout: 5), "at #swift's newest line")
        }
        let newest = second.staticTexts["SE-0466 has all the details"]
        for _ in 0..<3 where !(newest.exists && newest.isHittable) {
            second.scrollViews.firstMatch.swipeUp()
        }
        waitUntil(newest.exists && newest.isHittable, "#swift at its newest line")
        let composer = second.textViews["composer"]
        composer.tap()
        waitForSelected(second, "a tap makes #swift's tile active")
        let keyboard = app.keyboards.firstMatch
        var typed = ""
        if !(keyboard.waitForExistence(timeout: 3) && keyboard.frame.height > 150) {
            // After keys typed as a keyboard's, the Simulator keeps its
            // on-screen keyboard down until something is typed on it.
            app.typeText("o")
            typed = "o"
        }
        waitUntil(keyboard.exists && keyboard.frame.height > 150, "the on-screen keyboard")
        app.typeText("k")
        typed += "k"
        // Once the keyboard and the tiles have landed, #swift's message box
        // is above it (#vela folded to its header above #swift).
        let box = second.textViews["composer"]
        waitUntil(box.exists && box.frame.maxY <= keyboardTop(keyboard) + 0.5,
                  "#swift's message box above the keyboard: \(box.frame), the keyboard's top \(keyboardTop(keyboard))")
        waitUntil(box.isHittable, "and in reach")
        XCTAssertEqual((box.value as? String)?.lowercased(), typed, "typed in #swift's")
        // Its newest line above the message box, not under it.
        waitUntil(newest.exists && newest.frame.maxY <= box.frame.minY + 0.5,
                  "#swift's newest line above the message box: \(newest.frame), \(box.frame)")
        shot("keyboard up")
    }

    /// The on-screen keyboard, brought up for tile `number`'s message box
    /// with `text` typed on it.
    private func typeOnScreen(_ text: String, inTile number: Int) -> XCUIElement {
        let composer = tile(number).textViews["composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 10), "tile \(number)'s message box")
        composer.tap()
        waitForSelected(tile(number), "a tap makes tile \(number) active")
        app.typeText(text)
        let keyboard = app.keyboards.firstMatch
        waitUntil(keyboard.exists && keyboard.frame.height > 150, "the on-screen keyboard")
        return keyboard
    }

    /// The top of the on-screen keyboard: of its bar of typing predictions,
    /// above the keys' own element.
    private func keyboardTop(_ keyboard: XCUIElement) -> CGFloat {
        let predictions = app.otherElements["Typing Predictions"]
        return predictions.exists ? min(predictions.frame.minY, keyboard.frame.minY) : keyboard.frame.minY
    }

    /// The folded tile's header: one button.
    private var foldedHeader: XCUIElement { app.buttons["folded-tile"] }

    /// Swiped down from the active tile's newest lines, past the keyboard.
    private func swipeTheKeyboardAway() {
        let keyboard = app.keyboards.firstMatch
        let window = app.windows.firstMatch
        let origin = window.coordinate(withNormalizedOffset: .zero)
        var isUp: Bool { keyboard.exists && keyboard.frame.height > 150 }
        for _ in 0..<3 where isUp {
            let box = app.textViews.matching(NSPredicate(format: "identifier == 'composer' AND hasKeyboardFocus == true")).firstMatch
            let startY = (box.exists ? box.frame.minY : window.frame.midY) - 36
            // Left of the middle, clear of Jump to Present.
            let x = window.frame.width * 0.2
            origin.withOffset(CGVector(dx: x, dy: startY))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: window.frame.maxY - 8)),
                       withVelocity: .default, thenHoldForDuration: 0.1)
            let deadline = Date().addingTimeInterval(3)
            while isUp, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        }
        waitUntil(!isUp, "the keyboard swiped away")
    }

    /// Upright, the tile you type in grows and the other folds to its
    /// header, one button above the keyboard's tile ("#vela, folded");
    /// the message box you type in stays above the keyboard. Tapping the
    /// folded header switches: the keyboard stays up, the keys go to that
    /// tile, and the other folds in its place, its strip above the
    /// keyboard. Swiped away, the two are as they were.
    func testWithTheOnScreenKeyboardTheOtherTileFoldsToItsHeader() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        let first = tile(1), second = tile(2)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let atRest = (first.frame, second.frame)
        let keyboard = typeOnScreen("o", inTile: 2)

        // #vela folds to its header, at the top; #swift has the rest.
        waitUntil(foldedHeader.exists && foldedHeader.label == "#vela, folded", "#vela folded to its header")
        let strip = foldedHeader.frame
        waitUntil(foldedHeader.frame == strip && foldedHeader.frame.height < 100, "a header's height: \(foldedHeader.frame)")
        XCTAssertEqual(strip.minY, atRest.0.minY, accuracy: 1, "where #vela's tile was")
        XCTAssertTrue(foldedHeader.isHittable)
        let box = second.textViews["composer"]
        waitUntil(box.frame.maxY <= keyboardTop(keyboard) + 0.5 && box.isHittable,
                  "#swift's message box above the keyboard: \(box.frame), the keyboard's top \(keyboardTop(keyboard))")
        XCTAssertGreaterThan(box.frame.minY - strip.maxY, atRest.1.height * 0.6, "#swift grew: \(box.frame), the strip \(strip)")
        shot("folded, typing in the lower tile")

        // Tapped, the folded header switches; the keyboard stays.
        foldedHeader.tap()
        waitForSelected(first, "#vela's tile is the active one")
        waitUntil(foldedHeader.exists && foldedHeader.label == "#swift, folded", "#swift folded now")
        XCTAssertTrue(keyboard.exists && keyboard.frame.height > 150, "the keyboard stayed up")
        let lower = foldedHeader.frame
        waitUntil(foldedHeader.frame == lower && abs(foldedHeader.frame.maxY - keyboardTop(keyboard)) <= 1,
                  "#swift's strip just above the keyboard: \(foldedHeader.frame), the keyboard's top \(keyboardTop(keyboard))")
        let upperBox = first.textViews["composer"]
        waitUntil(upperBox.frame.maxY <= foldedHeader.frame.minY + 0.5 && upperBox.isHittable,
                  "#vela's message box above #swift's strip: \(upperBox.frame), \(foldedHeader.frame)")
        app.typeText("k")
        waitUntil((upperBox.value as? String)?.lowercased() == "k", "typed in #vela's: \(upperBox.value ?? "")")
        XCTAssertEqual((box.value as? String)?.lowercased(), "o", "#swift's kept what it had")
        shot("folded, typing in the upper tile")

        // The keyboard away: both as they were.
        swipeTheKeyboardAway()
        XCTAssertTrue(foldedHeader.waitForNonExistence(timeout: 5), "nothing folded")
        waitUntil(abs(first.frame.height - atRest.0.height) <= 1 && abs(second.frame.height - atRest.1.height) <= 1,
                  "both as they were: \(first.frame), \(second.frame); at rest \(atRest)")
        XCTAssertTrue(stacked(first.frame, second.frame))
    }

    /// The folded tile is out of sight, so what arrives there is unread:
    /// its header says "3 new · 1 mention" in its topic's place, and its
    /// button tells VoiceOver "1 mention, 3 unread". Tapped, the tile is
    /// read, and the other, folded in its place, has nothing new: its
    /// topic shows. (`--demo-arrivals` brings the lines, in Debug builds.)
    func testWithTheOnScreenKeyboardTheFoldedHeaderSaysWhatsNew() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1", "--demo-arrivals", "0"])
        XCTAssertTrue(tile(2).waitForExistence(timeout: 10))
        let keyboard = typeOnScreen("o", inTile: 2)
        waitUntil(foldedHeader.exists && foldedHeader.label == "#vela, folded", "#vela folded to its header")
        waitUntil((foldedHeader.value as? String) == "1 mention, 3 unread", "what arrived in #vela: \(foldedHeader.value ?? "")")
        shot("folded header, 3 new · 1 mention")

        foldedHeader.tap()
        waitForSelected(tile(1), "#vela's tile is the active one")
        waitUntil(foldedHeader.exists && foldedHeader.label == "#swift, folded", "#swift folded now")
        XCTAssertTrue(keyboard.exists && keyboard.frame.height > 150, "the keyboard stayed up")
        XCTAssertEqual(foldedHeader.value as? String ?? "", "", "nothing new in #swift")
        shot("folded header, the topic")
    }

    /// An empty tile hides while you type in the other, which has the
    /// whole height, and comes back when the keyboard goes down.
    func testWithTheOnScreenKeyboardAnEmptyTileHides() {
        launch(["--tile", "#vela", "--tile", "empty", "--active-tile", "1"])
        let first = tile(1)
        let choose = app.staticTexts["Choose a Conversation"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10), "the empty tile")
        let keyboard = typeOnScreen("o", inTile: 1)
        let box = first.textViews["composer"]
        waitUntil(box.frame.maxY <= keyboardTop(keyboard) + 0.5 && box.isHittable, "#vela's message box above the keyboard")
        waitUntil(!choose.isHittable, "the empty tile hidden")
        XCTAssertFalse(foldedHeader.exists, "no header to fold to")
        XCTAssertEqual(first.frame.maxY, keyboardTop(keyboard), accuracy: 1, "#vela down to the keyboard: \(first.frame)")
        shot("empty tile hidden")
        swipeTheKeyboardAway()
        waitUntil(choose.isHittable, "the empty tile back")
    }

    /// In landscape, the keyboard leaves the two side by side.
    func testWithTheOnScreenKeyboardLandscapeKeepsBoth() {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1"])
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        waitUntil(window.frame.width > window.frame.height, "landscape")
        let first = tile(1), second = tile(2)
        waitUntil(besideEachOther(first.frame, second.frame), "side by side")
        let keyboard = typeOnScreen("o", inTile: 2)
        let box = second.textViews["composer"]
        waitUntil(box.frame.maxY <= keyboardTop(keyboard) + 0.5, "#swift's message box above the keyboard: \(box.frame), \(keyboard.frame)")
        XCTAssertTrue(besideEachOther(first.frame, second.frame), "still side by side: \(first.frame), \(second.frame)")
        XCTAssertEqual(tilesShown(), 2, "both")
        XCTAssertFalse(foldedHeader.exists, "nothing folded")
        shot("landscape, keyboard up")
    }
}
