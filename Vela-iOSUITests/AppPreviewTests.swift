// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The App Store's app previews for iPhone and iPad: three short videos
/// for each, made of shots that design/app-store/previews/previews-ios.sh
/// records from the Simulator, captions and joins (`shots.py` there lists
/// them, with their captions).
///
/// Each test plays one shot, or two that follow on, in the demo like a
/// person would. It writes "<shot> ready" to the file of markers the
/// script names (`VELA_VIDEO_MARKERS`), waits for the script to start
/// recording (`<markers>.go-<shot>`), plays the shot, and writes
/// "<shot> end". A shot that needs a system setting changed while it
/// records (Increase Contrast, the text size, Light or Dark) asks the
/// script for it: "<shot> sim <n> ui <simctl ui arguments>", answered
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
    private func record(_ name: String, settle: TimeInterval = 0.5) {
        shot = name
        mark("\(name) ready \(Date().timeIntervalSince1970)")
        if let path = environment["VELA_VIDEO_MARKERS"] {
            let deadline = Date().addingTimeInterval(30)
            while !FileManager.default.fileExists(atPath: "\(path).go-\(name)"), Date() < deadline { pause(0.1) }
        }
        pause(settle)
    }

    /// A still moment to end on, then the end of the shot.
    private func finish(hold: TimeInterval = 1) {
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
    private func launch(_ arguments: [String] = [], theme: String? = "Vela Night") {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--preset", "modern"]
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
    private func tap(_ element: XCUIElement, then seconds: TimeInterval = 1.2, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { wait(for: element, file: file, line: line) }
        element.tap()
        pause(seconds)
    }

    /// Touch and hold, for a menu.
    private func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { wait(for: element, file: file, line: line) }
        element.press(forDuration: 0.7)
        // Until the menu has opened: a tap while it grows misses, though
        // its item already says it can be tapped.
        pause(1)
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
    private func closeSettings(then seconds: TimeInterval = 1) {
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
    /// shot about keyboard shortcuts can't show. So the iPad opens each
    /// with its shortcut and picks from its list by touch.
    private func typeInPalette(_ label: String, _ text: String) {
        let field = app.textFields[label].firstMatch
        tap(field, then: 0.25)
        field.typeText(text)
    }


    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// A finger's drag across the screen, at a pace the eye can follow.
    private func drag(from start: (CGFloat, CGFloat), to end: (CGFloat, CGFloat), speed: CGFloat = 900, hold: TimeInterval = 0.15) {
        point(start.0, start.1).press(
            forDuration: 0.05, thenDragTo: point(end.0, end.1),
            withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: hold
        )
    }

    private var composer: XCUIElement { app.textViews["composer"] }

    /// The open conversation's name at the top, "#vela, 42 members".
    private func title(_ channel: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS 'members'", channel)).firstMatch
    }

    /// On iPhone, the sidebar's panel, by its button.
    private func showSidebar(then seconds: TimeInterval = 0.9) {
        guard !isPad else { return }
        tap(app.buttons["Show Networks and Channels"], then: seconds)
    }

    private func skipUnless(pad: Bool) throws {
        try XCTSkipUnless(isPad == pad, pad ? "An iPad shot" : "An iPhone shot")
    }

    // MARK: 1. Make It Yours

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

    /// "29 themes, one tap each.": Settings → Appearance, a light theme,
    /// another dark one, and back to Vela Night.
    func test1_3Themes() {
        launch(["--settings-pane", "appearance", "--settings-section", "vela-dawn"])
        let day = button(startingWith: "Vela Day, ")
        wait(for: day, 40)
        pause(3)
        record("1-3-themes")
        tap(day, then: 1.3)
        tap(button(startingWith: "Tokyo Night, "), then: 1.3)
        tap(button(startingWith: "Vela Night, "), then: 0.5)
        finish(hold: 0.6)
    }

    /// iPhone, "Your channels, a swipe away.": a swipe for the sidebar and
    /// another channel; then, with Settings → Layout → Sidebar set to Rail,
    /// a network's channels from the rail.
    func test1_4Sidebar() throws {
        try skipUnless(pad: false)
        launchConversation()
        record("1-4a-swipe")
        drag(from: (0.03, 0.5), to: (0.8, 0.5))
        pause(1)
        tap(app.buttons["#swift"].firstMatch, then: 0.9)
        finish(hold: 0.3)

        launchConversation(["--set", "sidebar.compactStyle=rail"])
        record("1-4b-rail")
        tap(button(startingWith: "Ergo Testnet"), then: 1.1)
        tap(app.buttons["#ergo"].firstMatch, then: 0.9)
        finish(hold: 0.3)
    }

    /// iPhone, "Every conversation at a glance.": tabs on top, and the tab
    /// overview from its button.
    func test1_5Overview() throws {
        try skipUnless(pad: false)
        launchConversation(["--layout", "tabsOnTop", "--select", "Ergo Testnet/#ergo", "--select", "#vela"])
        record("1-5-overview")
        tap(app.buttons["All Conversations"], then: 2.2)
        tap(button(startingWith: "#swift,"), then: 0.6)
        finish(hold: 0.6)
    }

    /// iPad, "The Mac's sidebar, or a rail with channels.": Settings →
    /// Layout → iPad → Sidebar, Rail and Channels, and the rail.
    func test1_4Rail() throws {
        try skipUnless(pad: true)
        launch(["--settings-pane", "layout", "--settings-section", "ipad"])
        let rail = app.buttons["Rail and Channels"].firstMatch
        wait(for: rail, 40)
        pause(3)
        record("1-4-rail")
        tap(rail, then: 1.3)
        closeSettings(then: 1.1)
        tap(button(startingWith: "Ergo Testnet"), then: 1)
        finish(hold: 0.4)
    }

    /// iPad, "Edge to edge, or floating.": Settings → Layout → iPad →
    /// Panes, Floating.
    func test1_5Floating() throws {
        try skipUnless(pad: true)
        launch(["--settings-pane", "layout", "--settings-section", "ipad"])
        let floating = app.buttons["Floating"].firstMatch
        wait(for: floating, 40)
        pause(3)
        record("1-5-floating")
        tap(floating, then: 1.3)
        closeSettings(then: 1.4)
        finish(hold: 0.6)
    }

    /// iPad, "Modern, Classic IRC or Columns.": the conversation in each
    /// message style (Settings → Presets), one after another. Changed in
    /// Settings, the conversation changes behind it, dimmed: too faint to
    /// follow at this size.
    func test1_6Styles() throws {
        try skipUnless(pad: true)
        for (shot, style) in [("1-6a-modern", "modern"), ("1-6b-classic", "classic"), ("1-6c-columns", "columns")] {
            launchConversation(["--message-style", style])
            record(shot)
            pause(1.2)
            finish(hold: 0.4)
        }
    }

    /// "High-contrast partners, at 7:1.": Increase Contrast turns Vela
    /// Night into Vela Night High Contrast, and Light Mode brings Vela Day
    /// High Contrast (Switch Themes: With Light and Dark Mode).
    func test1_7Contrast() {
        launchConversation(["--set", "appearance.switching=system"], theme: nil)
        record("1-7-contrast")
        sim("ui increase_contrast enabled")
        pause(1.6)
        sim("ui appearance light")
        pause(1.2)
        finish(hold: 1)
    }

    // MARK: 2. Fast and Smart

    /// "Go anywhere in a few letters." (iPhone: the conversation's name,
    /// Go to Conversation…) or "⌘P jumps to any channel." (iPad, with a
    /// keyboard).
    func test2_1Go() {
        launchConversation()
        record("2-1-go")
        if isPad {
            app.typeKey("p", modifierFlags: .command)
            pause(1.3)
        } else {
            press(title("#vela"))
            tap(menuItem("Go to Conversation…"), then: 0.4)
            typeInPalette("Go to Conversation", "sw")
            pause(0.6)
        }
        tap(topmost(startingWith: "#swift"), then: 0.6)
        finish(hold: 0.3)
    }

    /// "Every command, one search away." (iPhone: Commands…, from the
    /// conversation's name as the shot before shows, open as it starts;
    /// "tabs on", Layout: Tabs on Top: Layout: Focus would only take the
    /// sidebar's button away) or "⇧⌘P runs any command." (iPad: the
    /// palette, and down its list of commands). The iPad runs none: a
    /// command puts the focus back in the message box, which brings up the
    /// keyboard on the screen in a Simulator with no keyboard attached
    /// (where a real iPad with one shows nothing), and it types nothing for
    /// the same reason (see `typeInPalette`).
    func test2_2Commands() {
        if isPad {
            launchConversation()
        } else {
            launch(["--palette", "commands"])
            wait(for: app.textFields["Command Palette"].firstMatch, 40)
            pause(3)
        }
        record("2-2-commands")
        if isPad {
            app.typeKey("p", modifierFlags: [.command, .shift])
            pause(1.2)
            // Down the list, by a finger that stops before it lets go.
            let lower = button(startingWith: "Buffer: Catch Me Up")
            let upper = button(startingWith: "Accessibility: Color-Blind")
            if lower.exists, upper.exists {
                lower.press(forDuration: 0.05, thenDragTo: upper, withVelocity: XCUIGestureVelocity(rawValue: 500), thenHoldForDuration: 0.2)
            }
            pause(1)
        } else {
            typeInPalette("Command Palette", "tabs on")
            pause(0.6)
            tap(topmost(startingWith: "Layout: Tabs on Top"), then: 1.1)
        }
        finish(hold: 0.3)
    }

    /// "Catch Me Up on what you missed.": an unread channel, Catch Me Up,
    /// the summary as it's written (the demo's own), and a topic it found.
    func test2_3CatchUp() {
        // On iPhone, the sidebar's panel open as it starts.
        launchConversation(["--set", "intelligence.catchUpThreshold=1"] + (isPad ? [] : ["--panel", "sidebar"]))
        record("2-3-catchup")
        tap(app.buttons["#swift"].firstMatch, then: 0.9)
        tap(app.buttons["Catch Me Up"], then: 2.4)
        tap(button(startingWith: "Nonisolated structs"), then: 0.8)
        finish(hold: 0.3)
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
        record("2-4-recap")
        tap(span, then: 2.8)
        finish(hold: 0.3)
    }

    /// "Translated under the original.": #vela-offtopic, which the demo
    /// translates as its lines arrive (Translate Messages Automatically),
    /// its Spanish, Japanese and German each with English under it (the
    /// demo's own translations). Not Translate from a message's
    /// touch-and-hold menu: there the message keeps the height it had
    /// without its translation, so it shows cut off at the top and bottom.
    func test2_5Translate() {
        // On iPhone, the sidebar's panel open as it starts.
        launchConversation(isPad ? [] : ["--panel", "sidebar"])
        record("2-5-translate")
        tap(app.buttons["#vela-offtopic"].firstMatch, then: 2.6)
        finish(hold: 0.3)
    }

    /// "Every mention, one place.": the bell (⇧⌘A on iPad), and one of
    /// them, in its channel.
    func test2_6Activity() {
        launchConversation()
        record("2-6-activity")
        if isPad {
            app.typeKey("a", modifierFlags: [.command, .shift])
            pause(1.6)
        } else {
            tap(button(startingWith: "Activity"), then: 1.5)
        }
        // slingamn's reply, on a network that's connected in the demo.
        tap(button(startingWith: "Unread, slingamn replied to you"), then: 1.3)
        finish(hold: 0.3)
    }

    /// "Find channels across IRC.": Find Channels (+ on iPhone, ⌘J on
    /// iPad). On iPhone, "rust" and ##rust joined (the card is the button);
    /// on iPad, #python from the busiest on your networks (see
    /// `typeInPalette` for why it types nothing).
    func test2_7Find() {
        // On iPhone, the sidebar's panel open as it starts, for its +.
        launchConversation(isPad ? [] : ["--panel", "sidebar"])
        record("2-7-find")
        if isPad {
            app.typeKey("j", modifierFlags: .command)
            pause(1.8)
            tap(topmost(startingWith: "#python,"), then: 1.4)
        } else {
            tap(app.buttons["Add"].firstMatch, then: 0.6)
            tap(menuItem("Find Channels…"), then: 0.9)
            let field = app.textFields["Search channels and topics"].firstMatch
            tap(field, then: 0.25)
            // Search: the keyboard goes, and the results are in view.
            field.typeText("rust\n")
            pause(1)
            tap(topmost(startingWith: "##rust,"), then: 1.1)
        }
        finish(hold: 0.2)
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
        record("3-1-icloud")
        tap(toggle, then: 2.4)
        finish(hold: 0.6)

        record("3-2-choose", settle: 0.4)
        drag(from: (0.5, 0.75), to: (0.5, isPad ? 0.45 : 0.3), speed: 700, hold: 0.3)
        pause(0.8)
        // Settings That Sync: two groups kept on this device. (Its Themes is
        // the second switch of that name, after What Syncs' own.)
        let themes = app.switches.matching(NSPredicate(format: "label == 'Themes'")).allElementsBoundByIndex.last { $0.isHittable }
        tap(themes ?? app.switches["Themes"].firstMatch, then: 0.9)
        tap(app.switches["Notifications and Activity"].firstMatch, then: 0.9)
        finish(hold: 0.4)
    }

    /// "Text as big as you like.": the text size, a step at a time, from
    /// the usual to the largest (Settings → Accessibility → Display & Text
    /// Size, which the script sets with simctl).
    func test3_3Text() {
        launchConversation()
        record("3-3-text")
        for size in ["x-large", "xx-large", "xxx-large", "accessibility-medium", "accessibility-large",
                     "accessibility-x-large", "accessibility-xx-large", "accessibility-xxx-large"] {
            sim("ui content_size \(size)")
            pause(0.35)
        }
        finish(hold: 0.8)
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
        tap(menu, then: 0.8)
        tap(menuItem("Always"), then: 1.6)
        finish(hold: 0.4)

        record("3-5-nicks", settle: 0.4)
        tap(app.switches["Color-blind-friendly nick colors"].firstMatch, then: 0.9)
        closeSettings(then: 1.6)
        finish(hold: 0.3)
    }

    /// "What's sent where, in plain words.": Settings → AI Privacy.
    func test3_6Privacy() {
        launch(["--settings-pane", "aiPrivacy"])
        wait(for: app.staticTexts["What a Provider Gets"].firstMatch, 40)
        pause(3)
        record("3-6-privacy")
        pause(0.6)
        drag(from: (0.5, 0.78), to: (0.5, 0.48), speed: 260, hold: 0.4)
        pause(1.2)
        finish(hold: 0.4)
    }
}
