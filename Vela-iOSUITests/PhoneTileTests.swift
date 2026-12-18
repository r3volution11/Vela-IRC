// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tiles on iPhone: two at most, one above the other upright and side by
/// side in landscape, whatever arrangement was saved; folded to the active
/// one at the accessibility text sizes, with "1 of 2" in its header; the
/// sidebar's panel over both, opened from either tile for that tile; the
/// keys typed into the active tile; and the lower tile's message box above
/// the on-screen keyboard.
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

    /// #vela above #swift, #swift active, unless the arguments say
    /// otherwise; the member list's setting on, as it is by default.
    private func launch(_ arguments: [String] = ["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"]) {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--tiles"] + arguments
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
        // At its newest line first: a short tile (an SE's) opens #swift at
        // its first unread line, further up.
        let present = second.buttons["Jump to Present"]
        if present.waitForExistence(timeout: 3) {
            present.tap()
            XCTAssertTrue(present.waitForNonExistence(timeout: 5), "at #swift's newest line")
        }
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
        // is above it (the tile it's in shown, whatever happens to the other).
        let box = second.textViews["composer"]
        waitUntil(box.exists && box.frame.maxY <= keyboard.frame.minY + 0.5,
                  "#swift's message box above the keyboard: \(box.frame), the keyboard \(keyboard.frame)")
        waitUntil(box.isHittable, "and in reach")
        XCTAssertEqual((box.value as? String)?.lowercased(), typed, "typed in #swift's")
        // Its newest line above the message box, not under it.
        let newest = second.staticTexts["SE-0466 has all the details"]
        waitUntil(newest.exists && newest.frame.maxY <= box.frame.minY + 0.5,
                  "#swift's newest line above the message box: \(newest.frame), \(box.frame)")
        shot("keyboard up")
    }
}
