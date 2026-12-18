// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Vela at the largest text size (Larger Accessibility Sizes, all the way
/// up): the conversation, the nickname card, the palette, Settings,
/// Activity, Discover, the tab overview, a Recap, message search, the
/// rail's channels, the emoji picker and What's New (and tiles, on
/// iPad), each with a screenshot to look over for text
/// that's cut off or overlapping. iPhone; run them with an iPhone
/// Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/LargeTextTests
@MainActor
final class LargeTextTests: XCTestCase {
    private var app: XCUIApplication!

    /// The largest of the text sizes, for this launch only.
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private func launch(_ arguments: [String] = [], waitForComposer: Bool = true) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments + Self.largestText
        app.launch()
        self.app = app
        if waitForComposer {
            XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
        }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func element(beginningWith prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// A header button, or the item of the same name in the header's More
    /// menu, where the buttons fold when the title is short of room.
    private func tapHeaderButton(_ prefix: String) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        if button.waitForExistence(timeout: 3), button.isHittable {
            button.tap()
            return
        }
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More'")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "the header's More menu")
        more.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(prefix) in the More menu")
        item.tap()
    }

    func testTheConversation() {
        launch()
        let title = element(beginningWith: "#vela")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the channel's name in the header")
        XCTAssertTrue(title.isHittable)
        shot("conversation")
    }

    /// Tiles on iPad: at the largest size two don't fit side by side, so
    /// the active one shows alone, its header saying which of how many it
    /// is, with a menu of the others.
    func testTiles() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "tiles are on iPad")
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let folded = element(beginningWith: "Tiles, 2 of 2")
        XCTAssertTrue(folded.waitForExistence(timeout: 10), "folded, saying which tile this is")
        XCTAssertTrue(folded.isHittable)
        XCTAssertTrue(element(beginningWith: "#swift").isHittable, "the active tile's conversation")
        shot("tiles folded")
        folded.tap()
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5), "the other tile in the menu")
        shot("tiles menu")
    }

    /// A network asking for another nickname: the card in its console,
    /// and scrolled to its links.
    func testTheNicknameCard() {
        launch(["--nick-taken"])
        let title = app.staticTexts["Choose Another Nickname"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the card")
        shot("nickname card")
        let card = app.scrollViews.containing(NSPredicate(format: "label == %@", "Choose Another Nickname")).firstMatch
        let disconnect = app.buttons["Disconnect"]
        for _ in 1...4 where !card.frame.contains(disconnect.frame) {
            card.swipeUp()
        }
        XCTAssertTrue(card.frame.contains(disconnect.frame), "the links, scrolled to")
        shot("nickname card, scrolled")
    }

    func testTheCommandPalette() {
        launch(["--palette", "commands"])
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 5), "the palette")
        shot("palette commands")
    }

    func testGoToConversation() {
        launch(["--palette", "buffers"])
        XCTAssertTrue(element(beginningWith: "Go to Conversation").waitForExistence(timeout: 5), "the palette")
        shot("palette buffers")
    }

    func testSettingsAppearance() {
        launch(["--settings-pane", "appearance"], waitForComposer: false)
        XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 20), "Settings → Appearance")
        shot("settings appearance")
        app.swipeUp()
        shot("settings appearance, further down")
        app.swipeUp()
        app.swipeUp()
        shot("settings appearance, presets")
    }

    func testSettingsNetworks() {
        launch(["--settings-pane", "networks"], waitForComposer: false)
        XCTAssertTrue(app.navigationBars["Networks"].waitForExistence(timeout: 20), "Settings → Networks")
        shot("settings networks")
        app.swipeUp()
        shot("settings networks, further down")
    }

    func testSettingsPresets() {
        launch(["--settings-pane", "presets"], waitForComposer: false)
        XCTAssertTrue(app.navigationBars["Presets"].waitForExistence(timeout: 20), "Settings → Presets")
        shot("settings presets")
        app.swipeUp()
        shot("settings presets, further down")
    }

    func testActivity() {
        launch()
        tapHeaderButton("Activity")
        XCTAssertTrue(app.buttons["Mark All Read"].waitForExistence(timeout: 5), "Activity")
        shot("activity")
    }

    func testDiscover() {
        launch(["--discover"], waitForComposer: false)
        XCTAssertTrue(element(beginningWith: "Discover").waitForExistence(timeout: 20), "Discover")
        shot("discover")
        app.swipeUp()
        shot("discover, channels")
    }

    func testTheTabOverview() {
        launch(["--tab-overview"], waitForComposer: false)
        XCTAssertTrue(app.navigationBars["Conversations"].waitForExistence(timeout: 20), "the overview")
        shot("tab overview")
    }

    func testARecap() {
        launch(["--recap"], waitForComposer: false)
        let title = app.staticTexts["Recap of #vela"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the Recap sheet")
        XCTAssertTrue(app.buttons["Done"].isHittable, "Done on screen")
        shot("recap")
    }

    func testMessageSearch() {
        launch()
        tapHeaderButton("Search")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the search panel")
        field.tap()
        field.typeText("the")
        // Results come after a short pause in typing.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        shot("message search")
    }

    func testTheRailsChannels() {
        launch(["--set", "sidebar.compactStyle=rail", "--panel", "sidebar"])
        XCTAssertTrue(element(beginningWith: "#swift").waitForExistence(timeout: 5), "the network's channels beside the rail")
        shot("rail and channels")
    }

    func testTheEmojiPicker() {
        launch()
        let smiley = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Emoji'")).firstMatch
        XCTAssertTrue(smiley.waitForExistence(timeout: 5), "the picker's button")
        smiley.tap()
        XCTAssertTrue(element(beginningWith: "Search emoji").waitForExistence(timeout: 5), "the picker")
        shot("emoji picker")
    }

    func testWhatsNew() {
        launch(["--palette", "commands"])
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 5), "the palette")
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("What's New")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "What's New")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "What's New in the palette")
        row.tap()
        XCTAssertTrue(element(beginningWith: "What's New in Vela").waitForExistence(timeout: 10), "What's New")
        shot("whats new")
    }
}
