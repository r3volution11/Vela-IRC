// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// How fast the shots play (Doug, Dec 12: "make sure you're doing things
/// with enough time for people to see what needs to be done"): each
/// action at a pace a first-time viewer can follow, and each result on the
/// screen long enough to read. compose.py cuts each shot about 0.9 s of
/// still screen after its transition in, before the first action, and
/// holds its last result 1.2–1.6 s before the transition out; the
/// recordings leave room for both, so no frame has to be frozen to fill.
///
/// The times are what a test waits once a tap returns. XCUITest's tap
/// lands some way into the call and the next one looks for its element
/// before it taps, so a tap comes about half a second to a second after
/// the last call's wait ends.
private enum Pace {
    /// From the start of a recording to its first action: the transition
    /// in (up to 0.8 s), still screen, and some to spare.
    static let lead: TimeInterval = 2.0
    /// From the start of a recording that carries on the last one
    /// (compose.py's cut, where only the caption changes): time to read
    /// the new caption before the action.
    static let carryOn: TimeInterval = 1.1
    /// A result, held long enough to read.
    static let read: TimeInterval = 1.0
    /// A summary or translations, which take longer to read.
    static let readLong: TimeInterval = 2.0
    /// One step of a few, such as a menu and then its item: the next tap
    /// lands about 0.6–0.8 s after this one.
    static let step: TimeInterval = 0.15
    /// After the last result: its hold, the transition out, and some to
    /// spare.
    static let tail: TimeInterval = 2.6
    /// Keys a second when typing: a person types about 6–8.
    static let keysPerSecond: Double = 7
    /// Points a second for a drag or a scroll the eye can follow.
    static let dragSpeed: CGFloat = 550
}

/// The App Store's app previews for iPhone and iPad: three short videos
/// for each, made of shots that design/app-store/previews/previews-ios.sh
/// records from the Simulator, and compose.py there captions and joins
/// (it lists them, with their captions and transitions).
///
/// Each test plays one shot, or two that follow on, in the demo like a
/// person would, at the pace above (`Pace`). It writes "<shot> ready" to
/// the file of markers the script names (`VELA_VIDEO_MARKERS`), waits for
/// the script to start recording (`<markers>.go-<shot>`), plays the shot,
/// and writes "<shot> end". A shot that needs a system setting changed
/// while it records (Increase Contrast, the text size, Light or Dark) asks
/// the script for it: "<shot> sim <n> ui <simctl ui arguments>", answered
/// with `<markers>.sim-<n>` once it's done, since only the Mac can run
/// simctl.
///
/// Every test skips unless `VELA_APP_PREVIEWS=1` is set for the test
/// runner, so a run of the whole target passes over them. The demo runs in
/// Vela Night (unless a shot is about the themes) with the Modern preset
/// and its clock at 9:41, the status bar's time; the iPad turns to
/// landscape. The tests named for one device skip on the other.
/// `VELA_PREVIEW_PEEK=<folder>` saves a screenshot and the accessibility
/// tree at each `peek`, for working on a shot.
@MainActor
final class AppPreviewTests: XCTestCase {
    private var app: XCUIApplication!
    private let environment = ProcessInfo.processInfo.environment
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// The shot being played, for the markers.
    private var shot = "setup"

    /// `VELA_MOON_DATE=2026-12-31` (the scripts pass it on): #vela's Moon
    /// GIF holds that day's Moon (`--demo-moon-date`), so shots retaken
    /// later match ones taken that day. Here and in WebsiteScreenshotTests.
    nonisolated static var moonDate: [String] {
        guard let day = ProcessInfo.processInfo.environment["VELA_MOON_DATE"], !day.isEmpty else { return [] }
        return ["--demo-moon-date", day]
    }

    override func setUp() async throws {
        try XCTSkipUnless(environment["VELA_APP_PREVIEWS"] == "1", "Only for design/app-store/previews/previews-ios.sh")
        continueAfterFailure = false
        Quiescence.skip()
    }

    override func tearDown() async throws {
        // Whatever a shot changed in the Simulator's settings goes back,
        // for the next shot (and the person whose Simulator it is).
        if environment["VELA_APP_PREVIEWS"] == "1" {
            sim("ui increase_contrast disabled")
            sim("ui appearance dark")
            sim("ui content_size large")
        }
    }

    // MARK: Recording

    private func mark(_ line: String) {
        guard let path = environment["VELA_VIDEO_MARKERS"], let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data("\(line)\n".utf8))
        try? file.close()
    }

    /// Ready to play `name`: once the script is recording, a still moment
    /// to start on.
    private func record(_ name: String, settle: TimeInterval = Pace.lead) {
        shot = name
        mark("\(name) ready \(Date().timeIntervalSince1970)")
        if let path = environment["VELA_VIDEO_MARKERS"] {
            let deadline = Date().addingTimeInterval(30)
            while !FileManager.default.fileExists(atPath: "\(path).go-\(name)"), Date() < deadline { pause(0.1) }
        }
        pause(settle)
    }

    /// A still moment to end on, then the end of the shot.
    private func finish(hold: TimeInterval = Pace.tail) {
        pause(hold)
        mark("\(shot) end \(Date().timeIntervalSince1970)")
        peek("\(shot)-end")
    }

    private var simRequests = 0

    /// Has the script run `xcrun simctl <command>` on this Simulator (only
    /// `ui …`), and waits until it has.
    private func sim(_ command: String) {
        guard let path = environment["VELA_VIDEO_MARKERS"] else { return }
        simRequests += 1
        let id = "\(ProcessInfo.processInfo.processIdentifier)-\(simRequests)"
        mark("\(shot) sim \(id) \(command)")
        let deadline = Date().addingTimeInterval(20)
        while !FileManager.default.fileExists(atPath: "\(path).sim-\(id)"), Date() < deadline { pause(0.05) }
    }

    /// A screenshot and the accessibility tree, in `VELA_PREVIEW_PEEK`.
    private func peek(_ name: String) {
        guard let folder = environment["VELA_PREVIEW_PEEK"], let app else { return }
        let base = URL(fileURLWithPath: folder).appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(name)")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: base.appendingPathExtension("png"))
        try? app.debugDescription.write(to: base.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
    }

    // MARK: Like a person

    /// The demo at 9:41 with the Modern preset, in Vela Night unless
    /// `theme` is nil (the arguments then choose), the iPad in landscape.
    /// #vela's Moon GIF holds the real Moon's phase (`--demo-moon-today`),
    /// as in the site's screenshots, rather than running through a month
    /// every 2 s, or `VELA_MOON_DATE`'s (`moonDate`).
    private func launch(_ arguments: [String] = [], theme: String? = "Vela Night") {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--demo-moon-today", "--preset", "modern"] + Self.moonDate
            + (theme.map { ["--theme", $0] } ?? []) + arguments
        app.launch()
        self.app = app
    }

    /// Launches, and waits for the conversation to settle.
    private func launchConversation(_ arguments: [String] = [], theme: String? = "Vela Night", settle: TimeInterval = 3) {
        launch(arguments, theme: theme)
        wait(for: composer, 40)
        pause(settle)
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func pause(until date: Date) {
        let seconds = date.timeIntervalSinceNow
        if seconds > 0 { pause(seconds) }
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
        if !element.waitForExistence(timeout: timeout) {
            peek("\(shot)-missing")
            XCTFail("\(element)", file: file, line: line)
        }
    }

    /// A tap, then a moment to see what it did.
    private func tap(_ element: XCUIElement, then seconds: TimeInterval = Pace.read, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { wait(for: element, file: file, line: line) }
        element.tap()
        pause(seconds)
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

    /// The last button whose label starts with `prefix` that can be
    /// tapped: a result in the palette or a sheet, over the sidebar's row
    /// of the same name.
    private func topmost(startingWith prefix: String) -> XCUIElement {
        let query = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
        let deadline = Date().addingTimeInterval(5)
        repeat {
            if let item = query.allElementsBoundByIndex.last(where: { $0.isHittable }) { return item }
            pause(0.2)
        } while Date() < deadline
        return query.firstMatch
    }

    /// Settings put away: a swipe down on iPhone, where it's a sheet; a tap
    /// beside it on iPad, where it floats over the conversation.
    private func closeSettings(then seconds: TimeInterval = Pace.read) {
        if isPad {
            point(0.94, 0.55).tap()
        } else {
            // A flick: the sheet goes the rest of the way by itself.
            drag(from: (0.5, 0.09), to: (0.5, 0.6), speed: 3000, hold: 0)
        }
        pause(seconds)
    }

    /// Types into the command palette's field on iPhone, where a tap
    /// brings up the keyboard.
    ///
    /// The iPad shots type nothing: with a keyboard attached, the palette's
    /// field (and Find Channels') takes the keys as it opens, but the
    /// Simulator has no keyboard attached unless Simulator.app connects the
    /// Mac's, and XCUITest's keys don't count as one. A field focused there
    /// brings up the keyboard on the screen until a key arrives, which a
    /// shot about keyboard shortcuts can't show. So the iPad opens its
    /// commands by touch (`padCommands`), and types into nothing.
    private func typeInPalette(_ label: String, _ text: String) {
        let field = app.textFields[label].firstMatch
        // The keyboard comes up, and a moment to see it.
        tap(field, then: 0.4)
        typeSlowly(text, into: field)
    }

    /// Types at a person's pace (`Pace.keysPerSecond`): XCUITest's own
    /// typing of a whole string is faster than the eye can follow, and a
    /// key a call is slower than a person (each call takes about 0.3 s),
    /// so it types as many keys as are due, two at most at once.
    private func typeSlowly(_ text: String, into field: XCUIElement) {
        let characters = Array(text)
        let started = Date()
        var typed = 0
        while typed < characters.count {
            let due = Int(Date().timeIntervalSince(started) * Pace.keysPerSecond) + 1
            let count = min(max(due - typed, 1), 2, characters.count - typed)
            field.typeText(String(characters[typed..<typed + count]))
            typed += count
            pause(until: started.addingTimeInterval(Double(typed) / Pace.keysPerSecond))
        }
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// A finger's drag across the screen, at a pace the eye can follow.
    private func drag(from start: (CGFloat, CGFloat), to end: (CGFloat, CGFloat), speed: CGFloat = Pace.dragSpeed, hold: TimeInterval = 0.15) {
        point(start.0, start.1).press(
            forDuration: 0.05, thenDragTo: point(end.0, end.1),
            withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: hold
        )
    }

    /// Down a Settings page and back, unrecorded, so its lower rows have
    /// been drawn once before the take: on the iPad, the list stops for
    /// 0.15–0.3 s the first time a group of rows comes into view, in every
    /// take. It goes with no flick, then back up by as far as `anchor`, a
    /// row on screen both at the top and down the page, moved, and a little
    /// more, until `anchor` is where it started: the top of the page, and no
    /// further, so Settings isn't pulled down.
    private func warmUpScroll(_ anchor: XCUIElement, from start: CGFloat, to end: CGFloat) {
        wait(for: anchor)
        let top = anchor.frame.minY
        let height = app.windows.firstMatch.frame.height
        drag(from: (0.5, start), to: (0.5, end), speed: 400, hold: 0.3)
        pause(0.8)
        for _ in 0..<3 {
            let left = top - anchor.frame.minY
            if left < 1 { break }
            drag(from: (0.5, end), to: (0.5, min(0.95, end + (left + 12) / height)), speed: 400, hold: 0.3)
            pause(0.8)
        }
        XCTAssertEqual(anchor.frame.minY, top, accuracy: 1, "\(shot): the page is back at the top")
        // Long enough for the scroll bar to fade.
        pause(1.5)
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    /// On iPhone, Commands… from #vela's name, touched and held: the
    /// title is one button with the member count ("#vela, 10 members").
    private func openCommandsFromName() {
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        wait(for: title)
        title.press(forDuration: 1.2)
        tap(menuItem("Commands…"), then: 1.0)
    }

    /// On iPhone, the sidebar's panel, by its button.
    private func showSidebar(then seconds: TimeInterval = 0.9) {
        guard !isPad else { return }
        tap(app.buttons["Show Networks and Channels"], then: seconds)
    }

    private func skipUnless(pad: Bool) throws {
        try XCTSkipUnless(isPad == pad, pad ? "An iPad shot" : "An iPhone shot")
    }

    /// Tile `number` of `count`, by what VoiceOver says of where it is.
    private func tile(_ number: Int, of count: Int) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH %@", "Tile \(number) of \(count)")).firstMatch
    }

    // MARK: 1. Make It Yours

    /// Tiles, 2.5's headline, first: #swift, touched and held in the
    /// sidebar (on iPhone, its panel), and Open in New Tile: beside #vela
    /// on iPad ("Tiles: up to four conversations in one window."), below
    /// it on iPhone ("Tiles: two conversations at once."). Without the
    /// member list on iPad, as on the site: it comes and goes with the
    /// active tile's conversation. (A drag onto a tile as well, as the
    /// site's clip has, ran the iPad's preview past 30 s.)
    ///
    /// Once before the camera rolls, as WebsiteVideoTests' testTiles does:
    /// a Debug build in the Simulator takes a moment over the first context
    /// menu and the first split, building their views for the first time,
    /// and the shot shows the app as it is once used.
    func test1_0Tiles() throws {
        launchConversation(["--set", "memberList.visible=false"], settle: 6)
        let swift = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#swift'")).firstMatch
        for warmUp in [true, false] {
            showSidebar()
            if warmUp {
                pause(1)
            } else {
                pause(3)
                record("1-0-tiles")
            }
            swift.press(forDuration: 1.0)
            pause(0.9)
            tap(menuItem("Open in New Tile"), then: 1.2)
            wait(for: tile(2, of: 2))
            guard warmUp else { break }
            // The new tile's menu, the right one on iPad and the lower on
            // iPhone, and Close Tile.
            let menus = app.buttons.matching(identifier: "tile-menu").allElementsBoundByIndex.filter(\.isHittable)
            let menu = isPad ? menus.max { $0.frame.minX < $1.frame.minX } : menus.max { $0.frame.minY < $1.frame.minY }
            try XCTUnwrap(menu, "no tile menu").tap()
            tap(menuItem("Close Tile"), then: 1.0)
            XCTAssertTrue(tile(2, of: 2).waitForNonExistence(timeout: 10), "the warm-up's tile didn't close")
        }
        finish()
    }

    /// "Make Vela yours.": #vela in Vela Night.
    func test1_1Night() {
        launchConversation(settle: 4)
        record("1-1-night")
        // The demo's channel carries on: someone is typing.
        pause(2.6)
        finish(hold: 0.6)
    }

    /// "Day and night themes, switched at sunset.": Vela Day, then Vela
    /// Night as night starts at 9:42 by the demo's clock, a minute after
    /// it starts (Switch Themes: At Set Times). The script cuts the shot
    /// around the fade.
    func test1_2Sunset() {
        let launched = Date()
        launchConversation([
            "--set", "appearance.switching=times",
            "--set", "appearance.dayStarts=07:00",
            "--set", "appearance.nightStarts=09:42",
        ], theme: nil)
        let started = Date()
        // The switch is a minute and a second after the demo's clock
        // starts, somewhere between `launched` and `started`.
        pause(until: launched.addingTimeInterval(55))
        record("1-2-sunset")
        pause(until: started.addingTimeInterval(65))
        finish(hold: 0)
    }

    /// "29 themes, one tap each.": Settings → Appearance, and a light
    /// theme. (One tap: tapping back to a dark one after flickered.)
    func test1_3Themes() {
        launch(["--settings-pane", "appearance", "--settings-section", "vela-dawn"])
        let day = button(startingWith: "Vela Day, ")
        wait(for: day, 40)
        pause(2)
        // Vela Day and back, unrecorded: after a tap, Vela keeps the old
        // colors about 0.22 s the first time a theme is applied, and
        // about 0.15 s after that, then changes them all at once.
        tap(day, then: 1.5)
        tap(button(startingWith: "Vela Night, "), then: 2)
        record("1-3-themes")
        tap(day, then: 0)
        finish()
    }

    /// iPhone, "Your channels, a swipe away.": a swipe for the sidebar and
    /// another channel; then, with Settings → Layout → Sidebar set to Rail,
    /// a network's channels from the rail, and one of them.
    func test1_4Sidebar() throws {
        try skipUnless(pad: false)
        launchConversation()
        // The sidebar once first, unrecorded, and put away by a tap on the
        // conversation beside it: the first time, it came in about 0.13 s
        // late, so the swipe's first frames were missing in every take.
        // After this, it slides in from the first frame.
        drag(from: (0.03, 0.5), to: (0.8, 0.5))
        pause(1.2)
        point(0.92, 0.5).tap()
        pause(1.5)
        record("1-4a-swipe")
        drag(from: (0.03, 0.5), to: (0.8, 0.5))
        pause(1.4)
        tap(app.buttons["#swift"].firstMatch, then: 0)
        finish()

        launchConversation(["--set", "sidebar.compactStyle=rail"])
        record("1-4b-rail")
        tap(button(startingWith: "Ergo Testnet"))
        tap(app.buttons["#ergo"].firstMatch, then: 0)
        finish()
    }

    /// iPhone, "Every conversation at a glance.": tabs on top, and the tab
    /// overview from its button.
    func test1_5Overview() throws {
        try skipUnless(pad: false)
        launchConversation(["--layout", "tabsOnTop", "--select", "Ergo Testnet/#ergo", "--select", "#vela"])
        record("1-5-overview")
        tap(app.buttons["All Conversations"], then: 1.7)
        tap(button(startingWith: "#swift,"), then: 0)
        finish()
    }

    /// iPad, "Edge to edge, or floating." and then "The Mac's sidebar, or
    /// a rail with channels.", one take: Settings → Layout → iPad, Panes:
    /// Floating, then Sidebar: Rail and Channels, Settings put away, and
    /// another network's channels from the rail.
    func test1_4Layout() throws {
        try skipUnless(pad: true)
        launch(["--settings-pane", "layout", "--settings-section", "ipad"])
        let floating = app.buttons["Floating"].firstMatch
        let rail = app.buttons["Rail and Channels"].firstMatch
        wait(for: floating, 40)
        pause(3)
        record("1-4-layout")
        // Floating, held long enough for its caption to give way to the
        // rail's and that to be read before the next tap.
        tap(floating, then: 2.1)
        tap(rail)
        closeSettings(then: 1.5)
        tap(button(startingWith: "Ergo Testnet"), then: 0)
        finish()
    }

    /// iPad, "Modern, Classic IRC, Columns or your own.": the conversation in each
    /// message style (Settings → Presets), one after another. Changed in
    /// Settings, the conversation changes behind it, dimmed: too faint to
    /// follow at this size.
    func test1_6Styles() throws {
        try skipUnless(pad: true)
        for (shot, style) in [("1-6a-modern", "modern"), ("1-6b-classic", "classic"), ("1-6c-columns", "columns")] {
            launchConversation(["--message-style", style])
            record(shot, settle: 0.5)
            finish(hold: 2.8)
        }
    }

    /// "High-contrast partners, at 7:1.": Increase Contrast turns Vela
    /// Night into Vela Night High Contrast, and Light Mode brings Vela Day
    /// High Contrast (Switch Themes: With Light and Dark Mode).
    func test1_7Contrast() {
        launchConversation(["--set", "appearance.switching=system"], theme: nil)
        record("1-7-contrast")
        sim("ui increase_contrast enabled")
        // The iPhone's preview ends on Vela Night High Contrast, held
        // before its fade; the iPad's goes on to the light one.
        pause(isPad ? 1.7 : 2.8)
        sim("ui appearance light")
        // The light one held to the end, before the preview fades.
        finish(hold: isPad ? 3.2 : Pace.tail)
    }

    // MARK: 2. Fast and Smart

    /// "Every command, one search away." (iPhone: Commands…, from the
    /// conversation's name, open as it starts; "tabs on", Layout: Tabs on
    /// Top: Layout: Focus would only take the sidebar's button away) or
    /// "Every command, a touch away." (iPad: `padCommands`).
    func test2_2Commands() throws {
        if isPad {
            try padCommands()
            return
        }
        launch(["--palette", "commands"])
        let field = app.textFields["Search or Commands"].firstMatch
        wait(for: field, 40)
        pause(2)
        // Tabs on Top and back to Sidebar, unrecorded, then Commands… again
        // from the conversation's name: the first switch to Tabs on Top
        // takes longest (78 ms on an iPhone 15 Pro, about 51 ms after; in
        // the Simulator, about 0.2 s, much of it Swift's conformance
        // lookups, which a device has precomputed), and every take showed
        // the old layout that long after the card closed.
        typeInPalette("Search or Commands", "tabs on")
        pause(0.6)
        tap(topmost(startingWith: "Layout: Tabs on Top"), then: 1.5)
        openCommandsFromName()
        typeInPalette("Search or Commands", "sidebar")
        pause(0.6)
        tap(topmost(startingWith: "Layout: Sidebar"), then: 3)
        openCommandsFromName()
        wait(for: field)
        pause(2)
        record("2-2-commands")
        typeInPalette("Search or Commands", "tabs on")
        pause(1.2)
        tap(topmost(startingWith: "Layout: Tabs on Top"), then: 0)
        finish()
    }

    /// The iPad's commands: #vela's name in the title bar, touched and
    /// held, Commands…, and down its list by a finger. By touch, not ⇧⌘P
    /// as in 2.5's palette: since 2.7, ⇧⌘P gives Search or Commands' field
    /// the keys (a key was pressed, so a keyboard is attached), and the
    /// Simulator, which has none unless Simulator.app connects the Mac's,
    /// brings up the keyboard on the screen within a quarter of a second
    /// of each key, sooner than XCUITest can press another (a real iPad
    /// with a keyboard never shows it). Opened by touch, the list leaves the keyboard down,
    /// and the arrow keys don't reach it. It runs no command: a command
    /// puts the focus back in the message box, which brings up the
    /// keyboard on the screen too. The menu once first, unrecorded, and
    /// put away by a tap beside it: a Debug build in the Simulator takes a
    /// moment over its first context menu. Not the list: opened a second
    /// time, after its ×, it brought up the keyboard on the screen too.
    private func padCommands() throws {
        launchConversation()
        let name = try XCTUnwrap(
            app.staticTexts.matching(NSPredicate(format: "label == '#vela'")).allElementsBoundByIndex
                .filter { $0.frame.minY < 120 && $0.frame.minX > 150 }
                .min { $0.frame.minY < $1.frame.minY },
            "#vela's name in the title bar"
        )
        let field = app.textFields["Search or Commands"]
        name.press(forDuration: 0.8)
        pause(0.9)
        wait(for: menuItem("Commands…"))
        // Beside the menu, on the member list's empty end: the tap only
        // puts the menu away.
        point(0.95, 0.85).tap()
        pause(1.5)
        record("2-2-commands")
        name.press(forDuration: 0.8)
        pause(0.9)
        tap(menuItem("Commands…"), then: 0.8)
        wait(for: field)
        // Down the list: a finger on Catch Me Up, near its end, drawn up to
        // where Differentiate Without Color is, near its top, and let go.
        // Two rows, not all of them: XCUITest takes a moment over each.
        let low = button(startingWith: "Buffer: Catch Me Up").frame
        let high = button(startingWith: "Accessibility: Differentiate").frame
        let window = app.windows.firstMatch.frame
        drag(
            from: (low.midX / window.width, low.midY / window.height),
            to: (low.midX / window.width, high.midY / window.height),
            speed: Pace.dragSpeed * 0.6, hold: 0.3
        )
        finish()
    }

    /// "Catch Me Up on what you missed.": an unread channel, Catch Me Up,
    /// the summary as it's written (the demo's own), and a topic it found.
    func test2_3CatchUp() {
        // On iPhone, the sidebar's panel open as it starts.
        launchConversation(["--set", "intelligence.catchUpThreshold=1"] + (isPad ? [] : ["--panel", "sidebar"]))
        record("2-3-catchup")
        // #swift, with its Catch Me Up button to see before it's tapped.
        tap(app.buttons["#swift"].firstMatch, then: 1.5)
        // Written (in about a second), then read.
        tap(app.buttons["Catch Me Up"], then: 1 + Pace.readLong)
        tap(button(startingWith: "Nonisolated structs"), then: 0)
        finish()
    }

    /// "Recap any channel." (iPad: "…, over any span."): #vela's Recap
    /// (Recap… in its menu), open as it starts. Nothing in #vela is unread,
    /// so it asks how far back to go: the last four hours, summarized (the
    /// demo's own).
    func test2_4Recap() {
        launch(["--recap", "--recap-output", "summary"])
        let span = app.buttons["4 hours"].firstMatch
        wait(for: span, 40)
        pause(3)
        // The question, read before it's answered.
        record("2-4-recap", settle: Pace.lead + 0.3)
        tap(span, then: 0)
        // Written, then read.
        finish(hold: 1.5 + Pace.readLong + 0.9)
    }

    /// "Translated under the original.": #vela-offtopic, which the demo
    /// translates as its lines arrive (Translate Messages Automatically),
    /// its Spanish, Japanese and German each with English under it (the
    /// demo's own translations). Not Translate from a message's
    /// touch-and-hold menu: there the message keeps the height it had
    /// without its translation, so it shows cut off at the top and bottom.
    func test2_5Translate() {
        // #vela-offtopic first, until its lines are translated: the first
        // translation from Japanese takes several seconds in the
        // Simulator, too long to watch. Then #vela, and on iPhone the
        // sidebar's panel open as it starts.
        launchConversation(["--select", "#vela-offtopic"], settle: 0)
        let translated = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Translated from Japanese'")).firstMatch
        wait(for: translated, 40)
        showSidebar()
        tap(app.buttons["#vela"].firstMatch)
        showSidebar()
        pause(2)
        record("2-5-translate")
        tap(app.buttons["#vela-offtopic"].firstMatch, then: 0)
        finish(hold: 1 + Pace.readLong + 0.9)
    }

    /// "Every mention, one place.": the bell (⇧⌘A on iPad), and one of
    /// them, in its channel.
    func test2_6Activity() {
        launchConversation()
        record("2-6-activity")
        // slingamn's reply, on a network that's connected in the demo.
        let reply = button(startingWith: "Unread, slingamn replied to you")
        if isPad {
            app.typeKey("a", modifierFlags: [.command, .shift])
            // Now and then the first ⇧⌘A goes astray (and the take is
            // recorded again).
            if !reply.waitForExistence(timeout: 3) { app.typeKey("a", modifierFlags: [.command, .shift]) }
            // Finding the reply takes a while here: the list is up about
            // 1.5 s before the tap.
            pause(0.5)
        } else {
            tap(button(startingWith: "Activity"), then: 1.6)
        }
        tap(reply, then: 0)
        finish()
    }

    // MARK: 3. Yours, Everywhere

    /// "iCloud Sync, when you turn it on." and "You choose what syncs.":
    /// Settings → iCloud Sync (a folder stands in for iCloud Drive), Sync
    /// with iCloud, then what syncs.
    func test3_1Sync() {
        launch(["--icloud", "--settings-pane", "sync"])
        let toggle = app.switches["Sync with iCloud"].firstMatch
        wait(for: toggle, 40)
        pause(3)
        record("3-1-icloud", settle: 1.4)
        tap(toggle, then: 0)
        finish(hold: 2)

        // The first time Settings That Sync's rows came into view, the list
        // stopped for 0.15–0.23 s mid-drag in every take. (The iPhone's
        // shot didn't stall.)
        if isPad { warmUpScroll(app.switches["Passwords"].firstMatch, from: 0.8, to: 0.25) }
        record("3-2-choose", settle: Pace.carryOn)
        // Far enough for both switches to show whole.
        drag(from: (0.5, 0.8), to: (0.5, 0.25), speed: 400, hold: 0.3)
        // Finding the switch takes most of a second more.
        pause(0.5)
        // Settings That Sync: two groups kept on this device. (Its Themes is
        // the second switch of that name, after What Syncs' own; asking
        // each whether it can be tapped would take seconds.)
        tap(app.switches.matching(NSPredicate(format: "label == 'Themes'")).element(boundBy: 1), then: Pace.step)
        tap(app.switches["Notifications and Activity"].firstMatch, then: 0)
        finish()
    }

    /// "Text as big as you like.": the text size, a step at a time, from
    /// the usual to the largest (Settings → Accessibility → Display & Text
    /// Size, which the script sets with simctl).
    func test3_3Text() {
        launchConversation()
        record("3-3-text")
        // simctl's names for them (an unknown one fails, and that step is
        // skipped): each step shows for about 0.4 s.
        for size in ["extra-large", "extra-extra-large", "extra-extra-extra-large", "accessibility-medium",
                     "accessibility-large", "accessibility-extra-large", "accessibility-extra-extra-large",
                     "accessibility-extra-extra-extra-large"] {
            sim("ui content_size \(size)")
            pause(0.28)
        }
        finish()
    }

    /// "High contrast, at 7:1." and "Nick colors for color blindness.":
    /// Settings → Accessibility, a high-contrast theme always, then
    /// color-blind-friendly nick colors, and the conversation in them.
    func test3_4Accessibility() {
        launch(["--settings-pane", "accessibility"])
        let menu = button(startingWith: "Use a high-contrast theme")
        wait(for: menu, 40)
        pause(3)
        record("3-4-contrast")
        tap(menu, then: 0.5)
        tap(menuItem("Always"), then: 0)
        finish(hold: 2)

        record("3-5-nicks", settle: Pace.carryOn)
        // The switch, held a moment, then Settings put away to see the
        // nicks in it. (The iPhone's swipe comes at once; the iPad's tap
        // looks for the spot first.)
        tap(app.switches["Color-blind-friendly nick colors"].firstMatch, then: isPad ? 0.4 : 1.0)
        closeSettings(then: Pace.tail)
        finish(hold: 0)
    }

    /// "What's sent where, in plain words.": Settings → AI Privacy.
    func test3_6Privacy() {
        launch(["--settings-pane", "aiPrivacy"])
        let heading = app.staticTexts["What a Provider Gets"].firstMatch
        wait(for: heading, 40)
        pause(3)
        // As Your Providers came into view, the list stopped twice, for
        // 0.17–0.32 s, in every take. (The iPhone's shot didn't stall.)
        if isPad { warmUpScroll(heading, from: 0.78, to: 0.48) }
        record("3-6-privacy", settle: Pace.lead + 0.4)
        drag(from: (0.5, 0.78), to: (0.5, 0.48), speed: 220, hold: 0.4)
        finish(hold: Pace.tail + 0.6)
    }
}
