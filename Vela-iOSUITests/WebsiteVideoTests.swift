// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The iPhone and iPad videos on velairc.app
/// (`website/public/videos/<device>-<flow>.mp4`): each test plays one flow
/// in the demo like a person would, slowly enough to follow, while
/// `website/scripts/videos.sh` records the Simulator's screen.
///
/// A test launches the demo, lets it settle, then writes "<flow> ready" to
/// the file of markers the script names (`VELA_VIDEO_MARKERS`) and waits
/// for the script to start recording (it makes `<markers>.go-<flow>`); it
/// writes "<flow> end" once the flow has played and held still a moment.
/// The script cuts the clip to those marks.
///
/// Every test skips unless `VELA_WEBSITE_VIDEOS=1` is set for the test
/// runner (`TEST_RUNNER_VELA_WEBSITE_VIDEOS=1` in xcodebuild's
/// environment), so a run of the whole target passes over them. The demo
/// runs in Vela Night (`VELA_VIDEO_THEME` for another) with its clock at
/// 9:41, the status bar's time; the iPad turns to landscape. The demo's
/// pictures are bundled with the app (`DemoMedia`), so none need the
/// network.
@MainActor
final class WebsiteVideoTests: XCTestCase {
    private var app: XCUIApplication!
    private let environment = ProcessInfo.processInfo.environment
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUp() async throws {
        try XCTSkipUnless(environment["VELA_WEBSITE_VIDEOS"] == "1", "Only for website/scripts/videos.sh")
        continueAfterFailure = false
        Quiescence.skip()
    }

    // MARK: Recording

    private func mark(_ flow: String, _ event: String) {
        guard let path = environment["VELA_VIDEO_MARKERS"], let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data("\(flow) \(event) \(Date().timeIntervalSince1970)\n".utf8))
        try? file.close()
    }

    /// The flow is ready to play: once the script is recording, a still
    /// moment to start on.
    private func record(_ flow: String) {
        mark(flow, "ready")
        if let path = environment["VELA_VIDEO_MARKERS"] {
            let deadline = Date().addingTimeInterval(20)
            while !FileManager.default.fileExists(atPath: "\(path).go-\(flow)"), Date() < deadline { pause(0.1) }
        }
        pause(1)
    }

    /// A still moment to end on, then the end of the clip.
    private func finish(_ flow: String) {
        pause(1.4)
        mark(flow, "end")
    }

    // MARK: Like a person

    /// The demo in Vela Night at 9:41, the iPad in landscape, dated a day
    /// with no holiday touches (no December snow or Santa on the welcome
    /// scene), as the site's screenshots are.
    private func launch(_ arguments: [String] = []) {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo", "--demo-clock", "9:41", "--holiday-date", "2026-05-12", "--window-sizes", "off",
            "--theme", environment["VELA_VIDEO_THEME"] ?? "Vela Night",
        ] + arguments
        app.launch()
        self.app = app
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func labeled(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func button(startingWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func wait(for element: XCUIElement, _ timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element)", file: file, line: line)
    }

    /// A tap, then a moment to see what it did. (`waitForExistence` takes
    /// a second before it first looks, too long between two taps.)
    private func tap(_ element: XCUIElement, then seconds: TimeInterval = 1.4, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { wait(for: element, file: file, line: line) }
        element.tap()
        pause(seconds)
    }

    /// Touch and hold, for a menu.
    private func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { wait(for: element, file: file, line: line) }
        element.press(forDuration: 0.8)
        // Until the menu has opened: a tap while it grows misses.
        pause(1)
    }

    /// Types into `field` at XCUITest's steady pace, a little quicker than
    /// most people (a key at a time is slower than anyone: each key waits
    /// on the field).
    private func type(_ text: String, into field: XCUIElement) {
        field.typeText(text)
    }

    /// The last of the buttons labeled `label` that can be tapped: a menu's
    /// item rather than a sidebar row of the same name under it.
    private func menuItem(_ label: String) -> XCUIElement {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let deadline = Date().addingTimeInterval(5)
        repeat {
            if let item = query.allElementsBoundByIndex.last(where: { $0.isHittable }) { return item }
            pause(0.2)
        } while Date() < deadline
        return query.firstMatch
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// A finger's drag across the screen, at a pace the eye can follow.
    private func drag(from start: (CGFloat, CGFloat), to end: (CGFloat, CGFloat), speed: CGFloat = 900) {
        point(start.0, start.1).press(
            forDuration: 0.05, thenDragTo: point(end.0, end.1),
            withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: 0.15
        )
    }

    /// Scrolls up a little at a time until `element` can be tapped.
    private func scroll(toReveal element: XCUIElement) {
        for _ in 0..<4 where !(element.exists && element.isHittable) {
            drag(from: (0.5, 0.7), to: (0.5, 0.42), speed: 600)
            // Until it stops: a tap while it glides only stops it.
            pause(1)
        }
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    // MARK: The flows

    /// quick-connect: Find Your People on a first launch, a topic, a
    /// channel, Quick Connect with a nickname typed, and the channel open.
    func testQuickConnect() {
        launch(["--no-networks"])
        wait(for: app.staticTexts["Welcome to Vela"], 30)
        pause(3)
        record("quick-connect")

        tap(app.buttons["Programming"], then: 1.2)
        // On an iPhone the topic's channels are below the screen, made as
        // they scroll in.
        let card = app.buttons["##programming, Libera.Chat · 827 people"]
        scroll(toReveal: card)
        pause(0.5)
        tap(card, then: 1.4)

        let nickname = app.textFields["Nickname"]
        tap(nickname, then: 0.6)
        let current = (nickname.value as? String) ?? ""
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + "visitor", into: nickname)
        pause(0.8)
        tap(app.buttons["Connect and Join"], then: 0.3)
        wait(for: composer, 15)
        let channel = button(startingWith: "##programming")
        if !channel.exists { wait(for: channel, 5) }
        finish("quick-connect")
    }

    /// discover: a search and what it finds, then a topic's channels.
    func testDiscover() {
        launch(["--discover"])
        wait(for: app.staticTexts["What are you into?"], 30)
        pause(3)
        record("discover")

        let field = app.textFields["Rust, retro computing, jazz, Debian, chess…"]
        tap(field, then: 0.6)
        type("python", into: field)
        pause(0.6)
        // Search: the keyboard goes, and the results are in view.
        field.typeText("\n")
        wait(for: labeled("#python, Libera.Chat · 1,317 people"))
        pause(1.6)
        tap(app.buttons["Clear the search"], then: 0.6)
        tap(app.buttons["Linux and Unix"], then: 1)
        if !isPad {
            drag(from: (0.5, 0.72), to: (0.5, 0.38), speed: 500)
        }
        pause(1)
        finish("discover")
    }

    /// navigation: on iPhone, the sidebar's and the members' panels by
    /// swipes, and another channel; on iPad, the sidebar collapsed to its
    /// rail and back, picking channels from each.
    func testNavigation() {
        launch()
        wait(for: composer, 30)
        pause(4)
        record("navigation")

        if isPad {
            tap(app.buttons["Collapse Sidebar"], then: 1.4)
            tap(app.buttons["#swift"].firstMatch, then: 1.4)
            tap(app.buttons["Expand Sidebar"], then: 1.4)
            tap(app.buttons["#vela"].firstMatch, then: 1)
        } else {
            // A swipe right: networks and channels.
            drag(from: (0.08, 0.5), to: (0.8, 0.5))
            pause(1)
            tap(app.buttons["#swift"].firstMatch, then: 1.2)
            // A swipe left: who's here.
            drag(from: (0.92, 0.5), to: (0.2, 0.5))
            pause(1.4)
            drag(from: (0.3, 0.5), to: (0.95, 0.5))
            pause(0.8)
            drag(from: (0.08, 0.5), to: (0.8, 0.5))
            pause(0.9)
            tap(app.buttons["#vela"].firstMatch, then: 0.8)
        }
        finish("navigation")
    }

    /// tabs: tabs on top, a few tabs, another network's stack, and on
    /// iPhone every conversation as cards.
    func testTabs() {
        // Ergo Testnet's stack opens on #ergo, picked before #vela, rather
        // than on its console.
        launch(["--layout", "tabsOnTop", "--select", "Ergo Testnet/#ergo", "--select", "#vela"])
        wait(for: composer, 30)
        pause(3)
        record("tabs")

        tap(app.buttons["#swift"].firstMatch, then: 1.2)
        tap(app.buttons["#macdev"].firstMatch, then: 1.2)
        tap(app.buttons["Ergo Testnet"].firstMatch, then: 1.4)
        if isPad {
            tap(app.buttons["Libera.Chat"].firstMatch, then: 1)
            tap(app.buttons["#vela"].firstMatch, then: 0.8)
        } else {
            tap(app.buttons["All Conversations"], then: 2.4)
            tap(button(startingWith: "#vela,"), then: 0.4)
        }
        finish("tabs")
    }

    /// image-viewer: ada's moon phases GIF, full screen, zoomed in and out.
    func testImageViewer() {
        launch()
        let image = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'moon-phases'")).firstMatch
        wait(for: image, 40)
        pause(4)
        record("image-viewer")

        tap(image, then: 1)
        let close = app.buttons["Close"].firstMatch
        wait(for: close)
        let viewer = app.windows.firstMatch
        viewer.pinch(withScale: 2.2, velocity: 1.2)
        pause(1.4)
        // A double tap fits it to the screen again.
        point(0.5, 0.45).doubleTap()
        pause(1.2)
        tap(close, then: 0.8)
        finish("image-viewer")
    }

    /// catch-up: an unread channel, its Catch Me Up, the summary as it's
    /// written (the demo's own), and a topic it found.
    func testCatchUp() {
        launch(["--set", "intelligence.catchUpThreshold=1"])
        wait(for: composer, 30)
        pause(3)
        record("catch-up")

        if !isPad { tap(app.buttons["Show Networks and Channels"], then: 0.9) }
        tap(app.buttons["#swift"].firstMatch, then: 1.2)
        tap(app.buttons["Catch Me Up"], then: 2.6)
        tap(button(startingWith: "Nonisolated structs"), then: 1.2)
        finish("catch-up")
    }

    /// recap: Recap… from the channel's menu, a longer stretch and the
    /// whole network, and the summary (the demo's own).
    func testRecap() {
        launch()
        wait(for: composer, 30)
        pause(3)
        record("recap")

        if !isPad { tap(app.buttons["Show Networks and Channels"], then: 0.8) }
        press(app.buttons["#vela"].firstMatch)
        tap(app.buttons["Recap…"].firstMatch, then: 1.4)
        // Nothing in #vela is unread, so it asks how far back to go.
        tap(app.buttons["4 hours"].firstMatch, then: 2)
        tap(button(startingWith: "Where:"), then: 0.8)
        tap(menuItem("Libera.Chat"), then: 3)
        finish("recap")
    }

    /// command-palette: Commands… from the conversation's name, a search,
    /// and a command run.
    func testCommandPalette() {
        launch()
        wait(for: composer, 30)
        pause(3)
        record("command-palette")

        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch)
        tap(app.buttons["Commands…"], then: 1.2)
        let field = app.textFields["Search or Commands"]
        tap(field, then: 0.5)
        type("members", into: field)
        pause(1.2)
        tap(button(containing: "Toggle Member List"), then: 1.2)
        if isPad {
            // The iPad's keyboard stays for the message box; its own key
            // puts it away.
            let hide = app.keyboards.buttons["Hide keyboard"]
            if hide.exists { tap(hide, then: 0.6) }
        }
        finish("command-palette")
    }

    /// themes: Settings → Appearance at Vela's own themes, a light one,
    /// two more dark ones, and back to Vela Night.
    func testThemes() {
        launch(["--settings-pane", "appearance", "--settings-section", "vela-dawn"])
        let day = button(startingWith: "Vela Day, ")
        wait(for: day, 30)
        pause(3)
        record("themes")

        tap(day, then: 1.6)
        tap(button(startingWith: "Tokyo Night, "), then: 1.6)
        tap(button(startingWith: "Vela Midnight, "), then: 1.6)
        tap(button(startingWith: "Vela Night, "), then: 0.8)
        finish("themes")
    }

    /// tiles, for What's New in 2.5 (iPad; the iPhone has no clip of it
    /// yet), with the touches shown: touch and hold #swift in the sidebar
    /// and Open in New Tile, then marisol's conversation dragged from the
    /// sidebar onto the bottom of #swift's tile (text, not #macdev's
    /// GIFs, which would make the file bigger), and a tap on #vela's tile
    /// to switch to it.
    func testTiles() throws {
        try XCTSkipUnless(isPad, "iPad only")
        // Without the member list, as on the Mac: it comes and goes with
        // the active tile's conversation, and the tiles would jump.
        launch(["--show-touches", "--set", "memberList.visible=false"])
        wait(for: composer, 30)
        // Fully loaded before the first touch: the demo's pictures and
        // previews, and whatever the first frames build.
        pause(6)
        let swift = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift'")).firstMatch

        // Once before the camera rolls: a Debug build in the Simulator
        // takes 150-400 ms over the first context menu and the first
        // split, building their views for the first time, and a fraction
        // of that ever after. The clip shows the app as it is once used.
        swift.press(forDuration: 1.0)
        pause(0.9)
        tap(menuItem("Open in New Tile"), then: 1.2)
        wait(for: tile(2, of: 2))
        let menus = app.buttons.matching(identifier: "tile-menu").allElementsBoundByIndex.filter(\.isHittable)
        try XCTUnwrap(menus.max { $0.frame.minX < $1.frame.minX }, "no tile menu").tap()
        tap(menuItem("Close Tile"), then: 1.0)
        XCTAssertTrue(tile(2, of: 2).waitForNonExistence(timeout: 10), "the warm-up's tile didn't close")
        // And marisol's menu, whose preview is her conversation: shown,
        // then put away with a tap beside it.
        let marisol = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Conversation with marisol'")).firstMatch
        marisol.press(forDuration: 1.0)
        pause(0.9)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.1)).tap()
        pause(1.0)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == 'Open in New Tile'")).allElementsBoundByIndex.contains { $0.isHittable },
                       "marisol's menu didn't go away")
        pause(3)
        record("tiles")

        swift.press(forDuration: 1.0)
        pause(0.9)
        tap(menuItem("Open in New Tile"), then: 1.2)
        let second = tile(2, of: 2)
        wait(for: second)

        // The system's drag and drop: touch, hold until it lifts, move at
        // a hand's pace (400 points a second, about 370 pixels in the
        // clip), and hold over the drop target before letting go.
        let target = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86))
        marisol.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: target, withVelocity: XCUIGestureVelocity(rawValue: 400), thenHoldForDuration: 0.7)
        wait(for: tile(3, of: 3))
        pause(1.0)

        // A tap in #vela's messages makes it the active tile: beside
        // doug's "on it", clear of the GIF, the links and the names.
        let first = tile(1, of: 3)
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.68)).tap()
        pause(1.2)
        finish("tiles")
    }

    /// Tile `number` of `count`, by what VoiceOver says of where it is.
    private func tile(_ number: Int, of count: Int) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH %@", "Tile \(number) of \(count)")).firstMatch
    }

    /// activity: the bell, the list of mentions and replies, and one of
    /// them, in its channel.
    func testActivity() {
        launch()
        wait(for: composer, 30)
        pause(3)
        record("activity")

        tap(button(startingWith: "Activity"), then: 1.8)
        // slingamn's reply, on a network that's connected in the demo.
        tap(button(startingWith: "Unread, slingamn replied to you"), then: 2)
        finish("activity")
    }
}

/// XCUITest waits for the app to go quiet before and after every touch,
/// and the demo never quite does (its GIFs play, its images load), so a
/// recording had dead seconds between taps. For the videos only (these
/// and the App Store's previews, `AppPreviewTests`), those waits return
/// at once: each test paces itself, waiting for what it taps. XCUITest's
/// own methods (`XCUIApplicationProcess`'s, and
/// `XCAXClient_iOS`'s for SpringBoard), swapped for ones that do nothing
/// where they're found with a type that returns nothing; elsewhere
/// XCUITest waits as it always does.
enum Quiescence {
    @MainActor private static var done = false

    @MainActor static func skip() {
        guard !done else { return }
        done = true
        let none2: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
        let none3: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
        let none4: @convention(block) (AnyObject, Bool, AnyObject?, Bool) -> Void = { _, _, _, _ in }
        replace("XCUIApplicationProcess", "waitForQuiescenceIncludingAnimationsIdle:isPreEvent:", with: none3)
        replace("XCUIApplicationProcess", "waitForQuiescenceIncludingAnimationsIdle:usingActivity:isPreEvent:", with: none4)
        replace("XCAXClient_iOS", "waitForQuiescenceOnAllForegroundApplicationsAsPreEvent:", with: none2)
    }

    private static func replace(_ className: String, _ selector: String, with block: Any) {
        guard let type = NSClassFromString(className),
              let method = class_getInstanceMethod(type, NSSelectorFromString(selector)) else { return }
        let returns = method_copyReturnType(method)
        defer { free(returns) }
        guard String(cString: returns) == "v" else { return }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
