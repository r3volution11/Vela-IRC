// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Vision
import XCTest

/// Vela at the largest text size (Larger Accessibility Sizes, all the way
/// up): the conversation, in Columns too, the nickname sheet, the palette,
/// Settings, Activity, Discover, the tab overview, a Recap, message search,
/// the rail's channels, the emoji picker, What's New, the member list,
/// tiles and the sidebar's card with no networks, each with a screenshot to
/// look over for text that's cut off or overlapping; and Customize
/// Appearance's pages, read off the screen whole, with their step
/// ("2 of 4") at the standard sizes too. Written for iPhone, and they pass
/// on an iPad too, where the sidebar is beside the conversation, wider by
/// the member list's room: at this size the list starts hidden, and shown,
/// the sidebar steps back to its rail (`PadSidebarTests`).
/// Run them with an iPhone Simulator:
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

    /// Columns (#114): its time and name columns were wider than an
    /// iPhone at this size, and the conversation showed no messages. Its
    /// columns give way and then stack, the name and time on a line above
    /// each message, which gets the conversation's whole width.
    func testColumns() {
        checkColumns(position: "left")
    }

    /// The same with the time at the right edge.
    func testColumnsWithTimesOnTheRight() {
        checkColumns(position: "right")
    }

    private func checkColumns(position: String) {
        // Columns chosen for Narrow and Medium windows: at this text size an
        // iPhone, and an iPad, is Narrow, which shows Modern otherwise (and
        // offers Columns in a sheet: `testTheWindowSizeSheet`).
        launch(["--set", "chat.layout=columns", "--set", "chat.layoutBySize.narrow=columns", "--set", "chat.layoutBySize.medium=columns",
                "--set", "chat.timestampPosition.columns=\(position)", "--demo-arrivals", "0"])
        let message = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'picking night palettes'"))
            .firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10), "theo's message, the latest")
        let window = app.windows.firstMatch.frame
        let frame = message.frame
        shot("columns, times \(position)")
        XCTAssertTrue(window.intersects(frame), "on the screen: \(frame) in \(window)")
        // A row's insets are 20 points each side; on an iPad the sidebar
        // or member list may share the window.
        XCTAssertGreaterThan(frame.width, min(window.width, 700) * 0.6, "the message's width: \(frame) in \(window)")
    }

    /// Tiles: at the largest size two don't fit side by side on iPad, nor
    /// one above the other on iPhone, so the active one shows alone, its
    /// header saying which of how many it is, with a menu of the others.
    /// The conversation's name beside it keeps its word whole, a little
    /// smaller where it needs to, rather than breaking it: #vela's, beside
    /// "10", was "#vel / a".
    func testTiles() throws {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        let folded = element(beginningWith: "Tiles, 2 of 2")
        XCTAssertTrue(folded.waitForExistence(timeout: 10), "folded, saying which tile this is")
        XCTAssertTrue(folded.isHittable)
        XCTAssertTrue(element(beginningWith: "#swift").isHittable, "the active tile's conversation")
        assertHeaderNameOnOneLine("#swift")
        shot("tiles folded")
        // The menu's item for #vela's tile: on iPad, after the sidebar's
        // row of the same name.
        let named = app.buttons.matching(NSPredicate(format: "label == '#vela'"))
        let rows = named.count
        folded.tap()
        let deadline = Date().addingTimeInterval(5)
        while named.count <= rows, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertGreaterThan(named.count, rows, "the other tile in the menu")
        let other = named.element(boundBy: named.count - 1)
        shot("tiles menu")
        other.tap()
        XCTAssertTrue(element(beginningWith: "Tiles, 1 of 2").waitForExistence(timeout: 10), "#vela's tile, shown instead")
        assertHeaderNameOnOneLine("#vela")
        shot("tiles, the other")
    }

    /// A channel's member count beside its name in a tile's header, with
    /// the "1 of 2" control wider for a mention in the hidden tile: on one
    /// line, and smaller than the name, the two shrinking together where
    /// they need to. (It was a big "10" beside a shrunken "#vela" on
    /// iPhone, and "1 / 0" on iPad.)
    func testTheHeadersMemberCount() throws {
        launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "1", "--demo-arrivals", "0"])
        let folded = app.buttons["Tiles, 1 of 2"]
        XCTAssertTrue(folded.waitForExistence(timeout: 10), "folded to one")
        let deadline = Date().addingTimeInterval(30)
        while (folded.value as? String)?.contains("mention") != true, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue((folded.value as? String)?.contains("mention") == true, "#swift's mention, an @: \(folded.value ?? "")")
        let header = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '#vela, ' AND label ENDSWITH ' members'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10), "#vela's header")
        let name = header.staticTexts["#vela"]
        let count = header.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' members'")).firstMatch
        XCTAssertTrue(name.exists, "the name")
        XCTAssertTrue(count.exists, "the member count, beside it")
        // One line: under one and a half of its lines at its full size
        // (`Font.ui(size: 11)`).
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        let countLine = UIFont.systemFont(ofSize: (11 * 16 / 13 * body.pointSize / 17).rounded(), weight: .medium).lineHeight
        XCTAssertLessThan(count.frame.height, countLine * 1.5, "the count on one line: \(count.frame), a line \(countLine)")
        // Smaller than the name: 11 points to its 14, at whatever step they
        // take together.
        XCTAssertLessThan(count.frame.height, name.frame.height * 0.9, "the count smaller than the name: \(count.frame), \(name.frame)")
        shot("tiles, the header's member count")
    }

    /// The active tile's header's name ("#vela, 10 members") on one line:
    /// under one and a half of its lines at this size (`Font.ui(size:
    /// 14)`), where it was two, its word broken.
    private func assertHeaderNameOnOneLine(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH ' members'", "\(name), ")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "\(name)'s header", file: file, line: line)
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        let lineHeight = UIFont.systemFont(ofSize: (14 * 16 / 13 * body.pointSize / 17).rounded(), weight: .semibold).lineHeight
        XCTAssertLessThan(title.frame.height, lineHeight * 1.5, "\(name) on one line: \(title.frame), a line \(lineHeight)", file: file, line: line)
    }

    /// A network asking for another nickname: at this size a sheet, its
    /// words scrolling above the form and the links pinned at its foot,
    /// all of them in reach without scrolling. On iPad the sheet is tall
    /// enough for its words: all of them show above the form. (Fitted to
    /// its content it was about 635 points tall, the words a sliver.)
    func testTheNicknameSheet() throws {
        launch(["--nick-taken"])
        let title = app.staticTexts["Choose Another Nickname"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the sheet")
        shot("nickname sheet")
        for name in ["Connect", "Edit Network…", "Disconnect", "Not Now"] {
            XCTAssertTrue(app.buttons[name].isHittable, "\(name), in reach")
        }
        if UIDevice.current.userInterfaceIdiom == .pad {
            let field = app.textFields["Nickname to try on Libera.Chat"]
            XCTAssertTrue(field.exists, "the nickname's field")
            // The sheet's words, in its column: the console's line behind
            // it says so too.
            let column = field.frame.insetBy(dx: -24, dy: 0)
            let words = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "taken on Libera.Chat")).allElementsBoundByIndex
                .first { $0.frame.minX >= column.minX && $0.frame.maxX <= column.maxX }
            let frame = try XCTUnwrap(words?.frame, "the sheet's words")
            XCTAssertLessThanOrEqual(frame.maxY, field.frame.minY, "the words whole above the form: \(frame), the field at \(field.frame)")
        }
    }

    /// The window size's card, at this size a sheet like the other
    /// cards, with no timer: its words above Keep Columns and Layout
    /// Settings…, both in reach. Swiping it away keeps Modern, as its × does.
    func testTheWindowSizeSheet() {
        launch(["--window-sizes", "on", "--window-size", "narrow", "--message-style", "columns"], waitForComposer: false)
        let words = element(beginningWith: "Messages are in Modern here")
        XCTAssertTrue(words.waitForExistence(timeout: 20), "the sheet")
        shot("window size sheet")
        for name in ["Keep Columns", "Layout Settings…"] {
            XCTAssertTrue(app.buttons[name].isHittable, "\(name), in reach")
        }
        // Longer than a card would stay: a sheet doesn't go by itself.
        XCTAssertFalse(words.waitForNonExistence(timeout: 12), "still there")
        app.buttons["Keep Columns"].tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 10), "answered")
    }

    /// No networks yet: the sidebar's card (in its panel on iPhone, beside
    /// the welcome screen on iPad), its words wrapped whole, smaller where
    /// a word needs it, never broken inside.
    func testTheEmptySidebarCard() {
        launch(["--no-networks", "--panel", "sidebar"], waitForComposer: false)
        XCTAssertTrue(app.staticTexts["No networks yet"].waitForExistence(timeout: 20), "the card")
        for id in ["setUp", "findChannels", "addNetwork"] {
            XCTAssertTrue(app.buttons["emptySidebarCard.\(id)"].exists, id)
        }
        shot("empty sidebar card")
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
        // By name: on iPad the member list's filter is a field too.
        let field = app.textFields["Search or Commands"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the search panel")
        field.tap()
        field.typeText("the")
        // Results come after a short pause in typing.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        shot("message search")
    }

    /// iPad: the member list shown, so the sidebar steps back to its rail
    /// under the conversation. The rail's initials fit their tiles (they
    /// showed "…" at this size), and a touch and hold shows a name large.
    /// With the window sizes off (`--window-sizes off`): on, at this size
    /// every iPad window is Narrow, with panels, as on iPhone.
    func testTheSidebarSteppedBack() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only: on iPhone the member list is a panel")
        launch(["--set", "memberList.visible=true", "--window-sizes", "off"])
        XCTAssertTrue(app.buttons["Show Sidebar"].waitForExistence(timeout: 10), "the sidebar stepped back")
        let swift = app.buttons.matching(NSPredicate(format: "label == '#swift'")).firstMatch
        XCTAssertTrue(swift.exists && swift.isHittable, "#swift's tile in the strip")
        shot("sidebar stepped back")
    }

    /// The member list (on iPad beside the conversation, the sidebar
    /// stepped back for it; on iPhone its panel): "Members" whole, as it
    /// wasn't beside its count ("M…"), and each member's mark whole before
    /// their name: "@kenji", not "(kenji", which a 10-point column made of
    /// a 24-point "@". The marks are hidden from VoiceOver (a row says
    /// "operator"), so they're read off the screen with text recognition.
    ///
    /// On iPad with the window sizes off (`--window-sizes off`), as in
    /// `testTheSidebarSteppedBack`; on, it's the panel, as on iPhone.
    func testTheMemberList() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        launch(isPad ? ["--set", "memberList.visible=true", "--window-sizes", "off"] : ["--panel", "members"])
        let list = element(beginningWith: "Members of")
        XCTAssertTrue(list.waitForExistence(timeout: 10), "the member list")
        let wanted = ["Members", "@kenji", "+ada"]
        var lines: [String] = []
        // Until the panel has slid in and the text reads.
        let deadline = Date().addingTimeInterval(30)
        repeat {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            lines = try recognizedLines(in: list.frame)
        } while !wanted.allSatisfy({ word in lines.contains { $0.hasPrefix(word) } }) && Date() < deadline
        shot("member list")
        for word in wanted {
            XCTAssertTrue(lines.contains { $0.hasPrefix(word) }, "\(word) whole in the member list, which reads: \(lines)")
        }
    }

    /// The lines of text on the screen in `frame`, spaces taken out.
    private func recognizedLines(in frame: CGRect) throws -> [String] {
        let image = XCUIScreen.main.screenshot().image
        let scale = image.scale
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: pixels.integral), "the screen in \(frame)")
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: crop).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.replacingOccurrences(of: " ", with: "") }
    }

    /// Settings → Layout's last section, When There's No Room for Both
    /// Lists: on iPad (and the Mac), not iPhone.
    func testSettingsLayoutWhenThereIsNoRoom() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only: iPhone's member list is a panel")
        launch(["--settings-pane", "layout", "--settings-scroll", "9999"], waitForComposer: false)
        XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 20), "Settings → Layout")
        let title = app.staticTexts["When There's No Room for Both Lists"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the section")
        XCTAssertTrue(app.buttons["Make Room for the Conversation"].exists, "its choices")
        XCTAssertTrue(app.buttons["Keep Both Open"].exists)
        shot("settings layout, when there's no room")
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
        let field = app.textFields["Search or Commands"].firstMatch
        field.tap()
        field.typeText("What's New")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "What's New")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "What's New in the palette")
        row.tap()
        XCTAssertTrue(element(beginningWith: "What's New in Vela").waitForExistence(timeout: 10), "What's New")
        shot("whats new")
    }

    // MARK: Customize Appearance's step

    /// "2 of 4" whole between Back and Next, or above them where it doesn't
    /// fit, at each of the standard text sizes below the accessibility ones
    /// (those always put it above): read off the screen, never "2…". On a
    /// 375-point iPhone it was cut at the default size, offered only a third
    /// of the bar.
    func testTheGuidesStepAtTheStandardSizes() throws {
        continueAfterFailure = false
        var problems: [String] = []
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXL", "UICTContentSizeCategoryXXL", "UICTContentSizeCategoryXXXL"] {
            let app = XCUIApplication()
            app.launchArguments = ["--demo", "--no-networks", "--setup-guide", "layout", "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            self.app = app
            let step = app.staticTexts["Step 2 of 4"].firstMatch
            XCTAssertTrue(step.waitForExistence(timeout: 20), "the step, at \(size)")
            // Until the page has slid in.
            RunLoop.current.run(until: Date().addingTimeInterval(1))
            let window = app.windows.firstMatch.frame
            let frame = step.frame
            let screen = XCUIScreen.main.screenshot()
            let lines = try Self.recognizedText(in: frame.insetBy(dx: -8, dy: -4), of: screen.image).map(\.text)
            let read = lines.joined(separator: " ")
            if !window.contains(frame) || !Self.letters(read).contains("2of4") || read.contains("…") || read.contains("...") {
                problems.append("\(size): \"\(read)\" in \(frame)")
                shot("guide step, \(size)")
            }
            app.terminate()
        }
        XCTAssertTrue(problems.isEmpty, "Set Up Vela's step: \(problems.joined(separator: "; "))")
    }

    // MARK: Customize Appearance, read whole

    /// Customize Appearance's pages (Set Up Vela, as the welcome screen
    /// opens them), read off the screen from top to bottom: no text cut
    /// short or cut off. The accessibility audit's clipped-text check is
    /// left out on these pages (it tries 12 text sizes, and Vela builds the
    /// guide again for each, which ran past the audit's time on CI's slow
    /// runners), so this is what catches it, at the size where it happens.
    ///
    /// Two checks, a screen at a time as the page scrolls: each line of
    /// text shows its first and last words (a line cut off at a frame's
    /// edge loses one), and no line ends in "…" unless something on the
    /// screen is named with one ("Customize…"), which catches a name cut
    /// short inside a card or a button too, whose text VoiceOver reads as
    /// one label.
    func testCustomizeAppearanceTheme() throws { try readWhole(page: "theme", title: "Choose a Theme") }
    func testCustomizeAppearanceLayout() throws { try readWhole(page: "layout", title: "Choose a Layout") }
    func testCustomizeAppearanceText() throws { try readWhole(page: "text", title: "Text and Spacing") }
    func testCustomizeAppearanceSidebar() throws { try readWhole(page: "sidebar", title: "Sidebar and Panels") }

    private func readWhole(page: String, title: String) throws {
        launch(["--no-networks", "--setup-guide", page], waitForComposer: false)
        XCTAssertTrue(element(beginningWith: title).waitForExistence(timeout: 20), title)
        // Until the page has slid in.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        let window = app.windows.firstMatch.frame
        var startsRead = Set<String>(), endsRead = Set<String>(), onScreen = Set<String>()
        var problems: [String] = []
        var previous: [CGRect] = []
        for step in 0..<30 {
            let tree = try app.snapshot()
            let guide = try XCTUnwrap(
                Self.nodes(in: tree).filter { $0.node.label == "Set Up Vela" }.max { $0.node.frame.width < $1.node.frame.width },
                "Set Up Vela"
            )
            // The page's own scroll view, between the title and the step
            // and buttons pinned above and below it.
            let scroller = try XCTUnwrap(Self.nodes(in: guide.node).first { $0.node.elementType == .scrollView }, "the page's scroll view").node
            let scrolled = Set(Self.nodes(in: scroller).map { Self.key($0.node) })
            // Clear of its edges, where it fades what's under the bars
            // (only below at first: nothing is under the bar above yet).
            let visible = scroller.frame.intersection(window)
            let inView = CGRect(x: visible.minX, y: visible.minY + (step == 0 ? 0 : 16), width: visible.width, height: visible.height - (step == 0 ? 16 : 32))
            let all = Self.nodes(in: guide.node)
            let texts = all.filter { $0.node.elementType == .staticText && !$0.inPicture && $0.node.label.contains(where: \.isLetter) }
            let frames = texts.map(\.node.frame)
            // At the end, a drag moves nothing.
            if step > 0, frames == previous { break }
            previous = frames
            let pictures = all.filter { $0.node.elementType == .image }.map(\.node.frame)
            let screen = XCUIScreen.main.screenshot().image
            shot("customize \(page), largest text, \(step + 1)")

            for text in texts {
                let label = Self.drawn(text.node.label)
                guard !startsRead.contains(label) || !endsRead.contains(label) else { continue }
                let frame = text.node.frame
                if frame.minX >= window.minX - 1, frame.maxX <= window.maxX + 1, frame.intersects(inView), frame.height >= 20 { onScreen.insert(label) }
                // In the scroll view, or pinned above or below it.
                let region = scrolled.contains(Self.key(text.node)) ? inView : window
                let shown = frame.intersection(region)
                // At least a line of it (or all of it) on the screen: a
                // sliver of a line can't be read.
                guard !shown.isNull, shown.width >= frame.width - 1, frame.height >= 20,
                      shown.height >= min(frame.height, Self.line) else { continue }
                let topShown = frame.minY >= region.minY, bottomShown = frame.maxY <= region.maxY
                guard topShown || bottomShown else { continue }
                let lines = try Self.recognizedText(in: shown.insetBy(dx: -6, dy: topShown && bottomShown ? -4 : 0), of: screen).map(\.text)
                let seen = Self.letters(lines.joined())
                let words = label.split(separator: " ").map { Self.letters(String($0)) }.filter { !$0.isEmpty }
                guard let first = words.first, let last = words.last else { continue }
                if topShown, !startsRead.contains(label) {
                    startsRead.insert(label)
                    if !seen.contains(first) { problems.append("\"\(label)\" starts \"\(lines.joined(separator: " / "))\"") }
                }
                if bottomShown, !endsRead.contains(label) {
                    endsRead.insert(label)
                    if !seen.contains(last) || (lines.joined().contains("…") && !label.contains("…")) {
                        problems.append("\"\(label)\" ends \"\(lines.joined(separator: " / "))\"")
                    }
                }
            }

            // Anything on the screen cut short with "…", whatever it's in
            // (a card's or a button's name, which VoiceOver reads as one
            // label), but the pictures of Vela, whose lines are cut short
            // as a window's would be, and the step's dots: on the last page
            // the first three are the small ones, and read as "..." before
            // "4 of 4".
            let named = all.map(\.node.label).filter { $0.contains("…") }.map(Self.letters)
            let page = guide.node.frame.intersection(window)
            let steps = all.filter { $0.node.label.hasPrefix("Step ") }
                .map { CGRect(x: window.minX, y: $0.node.frame.minY, width: window.width, height: $0.node.frame.height) }
            for line in try Self.recognizedText(in: page, of: screen) where line.text.contains("…") || line.text.contains("...") {
                let center = CGPoint(x: line.frame.midX, y: line.frame.midY)
                guard !pictures.contains(where: { $0.contains(center) }), !steps.contains(where: { $0.contains(center) }),
                      !scroller.frame.contains(center) || inView.contains(center) else { continue }
                let before = Self.letters(String(line.text.prefix { $0 != "…" && $0 != "." }))
                if !named.contains(where: { !before.isEmpty && $0.contains(before) }) {
                    problems.append("a line cut short: \"\(line.text)\"")
                }
            }

            let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (inView.maxY - 20) / window.height))
            let to = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (inView.maxY - 20 - inView.height * 0.75) / window.height))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        // A text that was on the screen but never shown whole enough to
        // read: cut to less than a line, say.
        for label in onScreen.subtracting(startsRead).subtracting(endsRead).sorted() {
            problems.append("\"\(label)\" never shown enough to read")
        }
        print("Customize Appearance, \(page): read \(startsRead.union(endsRead).count) texts")
        XCTAssertGreaterThanOrEqual(endsRead.count, 5, "\(title): texts read off the screen: \(endsRead.sorted())")
        XCTAssertTrue(problems.isEmpty, "\(title) at the largest text size: \(problems.joined(separator: "; "))")
    }

    /// A line of text at the largest text size, in points, and then some.
    private static let line: CGFloat = 72

    /// An element as a snapshot names it, the same from one walk of the
    /// tree to the next.
    private static func key(_ node: any XCUIElementSnapshot) -> String {
        "\(node.elementType.rawValue)|\(node.label)|\(node.frame)"
    }

    /// Every element under `root`, and whether it's inside a picture (an
    /// image, such as the preview of Vela, whose lines are drawn as a
    /// window's would be and are hidden from VoiceOver).
    private static func nodes(in root: any XCUIElementSnapshot) -> [(node: any XCUIElementSnapshot, inPicture: Bool)] {
        var found: [(node: any XCUIElementSnapshot, inPicture: Bool)] = []
        var queue: [(node: any XCUIElementSnapshot, inPicture: Bool)] = root.children.map { ($0, false) }
        while !queue.isEmpty {
            let next = queue.removeFirst()
            found.append(next)
            let inPicture = next.inPicture || next.node.elementType == .image
            queue.append(contentsOf: next.node.children.map { ($0, inPicture) })
        }
        return found
    }

    /// The words a label's text shows. A page's title is heard with its
    /// step ("Choose a Theme, step 1 of 4"), and the step shows only its
    /// numbers ("1 of 4").
    private static func drawn(_ label: String) -> String {
        if let step = label.range(of: #", step \d+ of \d+$"#, options: .regularExpression) {
            return String(label[..<step.lowerBound])
        }
        if label.range(of: #"^Step \d+ of \d+$"#, options: .regularExpression) != nil {
            return String(label.dropFirst("Step ".count))
        }
        return label
    }

    /// Letters and digits only, lowercased: what text recognition and a
    /// label have in common, whatever the punctuation and spacing.
    private static func letters(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// The lines of text in `frame` of `image`, top to bottom, each with
    /// where it is on the screen.
    ///
    /// Read accurately and, where that finds no text at all, read again
    /// fast. In the iOS 27.2 Simulator the accurate pass finds nothing in
    /// Choose a Layout's Columns row, its name beside a picture of columns
    /// of dashes, though it reads the name alone, and the fast pass reads
    /// "Columns" (#202). A line cut short still loses its words either way.
    private static func recognizedText(in frame: CGRect, of image: UIImage) throws -> [(text: String, frame: CGRect)] {
        let scale = image.scale
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).integral
        guard let crop = image.cgImage?.cropping(to: pixels), crop.width > 2, crop.height > 2 else { return [] }
        var results: [VNRecognizedTextObservation] = []
        for level in [VNRequestTextRecognitionLevel.accurate, .fast] where results.isEmpty {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: crop).perform([request])
            results = request.results ?? []
        }
        let cropped = CGRect(x: pixels.minX / scale, y: pixels.minY / scale, width: CGFloat(crop.width) / scale, height: CGFloat(crop.height) / scale)
        return results
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { result in
                guard let text = result.topCandidates(1).first?.string else { return nil }
                let box = result.boundingBox
                return (text, CGRect(
                    x: cropped.minX + box.minX * cropped.width, y: cropped.minY + (1 - box.maxY) * cropped.height,
                    width: box.width * cropped.width, height: box.height * cropped.height
                ))
            }
    }
}
