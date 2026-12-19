// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The iPhone and iPad screenshots on velairc.app that need a touch, which
/// a launch argument can't give: a message's menu, the image viewer,
/// Activity under the bell, an accent or icon picked, the settings
/// editor's Modified filter, a page scrolled to something, a Recap topic's
/// More Detail, an iPhone's tiles turned side by side; and an iPad turned
/// to landscape. (A Settings pane scrolled
/// down is a launch argument, `--settings-scroll`.)
/// `website/scripts/screenshots-ios.sh` runs this class on Simulators of
/// its own and saves the screenshots it attaches (each named after its
/// file in `website/public/screenshots/ios/`, with a take number); the iPad
/// stays in landscape after `testTurnIPadToLandscape`, for the shots the
/// script takes next.
///
/// `testShots` takes the shots named in `VELA_WEBSITE_SHOTS`
/// (`TEST_RUNNER_VELA_WEBSITE_SHOTS` in xcodebuild's environment) for its
/// device: on an iPhone, `iphone-activity` is `take("activity")`, and the
/// `ipad-` names are left to the iPad. Every shot is in Vela Night, or
/// Vela Day where it says so, with the Modern preset and the demo's clock
/// at the status bar's 9:41 (the script's `clock`).
///
/// Every test skips unless `VELA_WEBSITE_SCREENSHOTS=1` is set for the
/// test runner (`TEST_RUNNER_VELA_WEBSITE_SCREENSHOTS=1`), so a run of the
/// whole target passes over them. The demo's images load from Wikimedia
/// Commons, so the image viewer needs the network.
@MainActor
final class WebsiteScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    private static let dark = "Vela Night"
    private static let light = "Vela Day"

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var device: String { isPad ? "ipad" : "iphone" }

    override func setUp() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["VELA_WEBSITE_SCREENSHOTS"] == "1",
            "Only for website/scripts/screenshots-ios.sh"
        )
        continueAfterFailure = false
    }

    /// The demo in `theme` (Vela Night unless it's Vela Day), on #vela with
    /// the Mac shots' Modern preset, with its clock at the status bar's
    /// 9:41, the Simulator's appearance to match and an iPad in landscape.
    /// Waits for the message box unless `waitsForComposer` is false.
    private func launch(_ arguments: [String] = [], theme: String = dark, waitsForComposer: Bool = true) {
        XCUIDevice.shared.appearance = theme == Self.light ? .light : .dark
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41", "--theme", theme, "--preset", "modern"] + arguments
        app.launch()
        self.app = app
        if waitsForComposer {
            XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
        }
    }

    /// Lets images load and animations finish, without a bare sleep.
    private func settle(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// The whole screen, status bar included, kept with the results: three
    /// takes a second apart (`<name>-take1`…), as the Simulator now and
    /// then draws the Dynamic Island over the status bar. The script keeps
    /// the first take without it.
    private func shot(_ name: String) {
        for take in 1...3 {
            if take > 1 { settle(1) }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(name)-take\(take)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// Turns the iPad to landscape, where the sidebar, the conversation and
    /// the member list all have room. The Simulator stays turned when the
    /// test ends.
    func testTurnIPadToLandscape() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let deadline = Date().addingTimeInterval(10)
        while window.frame.width <= window.frame.height, Date() < deadline { settle(0.2) }
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "in landscape")
    }

    // MARK: - Shots by name

    /// The shots named in `VELA_WEBSITE_SHOTS` for this Simulator's device
    /// (`iphone-activity ipad-activity`: an iPhone takes the first). One
    /// that can't be reached fails, and the rest still run.
    func testShots() throws {
        let names = (ProcessInfo.processInfo.environment["VELA_WEBSITE_SHOTS"] ?? "")
            .split(separator: " ")
            .filter { $0.hasPrefix("\(device)-") }
            .map { String($0.dropFirst(device.count + 1)) }
        try XCTSkipIf(names.isEmpty, "No \(device) shots asked for (VELA_WEBSITE_SHOTS)")
        continueAfterFailure = true
        for name in names {
            XCTContext.runActivity(named: name) { _ in
                do {
                    try take(name)
                } catch {
                    XCTFail("\(device)-\(name): \(error)")
                }
            }
        }
    }

    private struct ShotError: Error, CustomStringConvertible {
        let description: String
    }

    /// Waits for `element`, or gives up on the shot.
    @discardableResult
    private func need(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        guard element.waitForExistence(timeout: timeout) else { throw ShotError(description: "no \(what)") }
        return element
    }

    /// One shot, by its name without the device.
    private func take(_ name: String) throws {
        let shotName = "\(device)-\(name)"
        switch name {
        case "message-menu":
            // The menu for wren's mention of you, with your most used
            // reactions above it.
            launch()
            let message = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'"))
                .firstMatch
            try need(message, "message")
            // The GIF and link card above it, loaded.
            settle(6)
            message.press(forDuration: 1.0)
            try need(app.buttons["Reply"], "message's menu", timeout: 5)

        case "image-viewer":
            // ada's spinning earth, full screen.
            launch()
            let image = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Animated image' AND label CONTAINS 'Rotating_earth'"))
                .firstMatch
            try need(image, "GIF, loaded", timeout: 30)
            settle(2)
            image.tap()
            try need(app.buttons["Close"], "viewer", timeout: 5)
            settle(0.5)

        case "media-videos-compact":
            // #media with videos at their smallest: the Vimeo link's one
            // line, above the screen on an iPhone until it's scrolled to.
            launch(["--select", "#media", "--set", "media.videos=compact"])
            settle(4)
            let video = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'vimeo.com/1084537'"))
                .firstMatch
            try scroll(video, to: 0.2, searchingUp: true)
            settle(2)

        case "activity":
            // The bell's list of mentions, highlight words and replies,
            // open under the bell in #vela's header.
            launch()
            settle(4)
            try need(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Activity'")).firstMatch, "bell").tap()
            try need(app.buttons["Mark All Read"], "Activity list")
            settle(2)

        case "accent-purple":
            // #vela with an accent other than Vela Night's own cyan, picked
            // in Settings → Appearance, as people do.
            launch(["--settings-pane", "appearance", "--settings-scroll", accentScroll], waitsForComposer: false)
            try pickAccent()
            try need(app.navigationBars.buttons.element(boundBy: 0), "Back").tap()
            try need(app.buttons["Done"], "Done").tap()
            try need(app.textViews["composer"], "message box")
            settle(6)

        case "settings-accent":
            // Appearance's Message Box, then the accent row with a swatch
            // picked, above the first theme cards.
            launch(["--settings-pane", "appearance", "--settings-scroll", accentScroll], waitsForComposer: false)
            try pickAccent()

        case "settings-app-icon", "app-icon":
            // The end of Appearance: the Home Screen icon picker with
            // Sunrise picked (and put on the Home Screen), then Vela's icon
            // again after the shot.
            launch(["--settings-pane", "appearance", "--settings-scroll", "9999"], waitsForComposer: false)
            let sunrise = try need(app.buttons["Sunrise icon"], "App Icon picker", timeout: 20)
            settle(2)
            try pickIcon(sunrise)
            settle(1.5)
            shot(shotName)
            // Best effort: the Simulator is the script's own, and deleted.
            try? pickIcon(app.buttons["Vela icon"])
            return

        case "settings-editor-modified":
            // Settings → Advanced, filtered to what settings.json sets.
            launch(["--settings-pane", "advanced"], waitsForComposer: false)
            try need(app.buttons["Modified settings only"], "Modified", timeout: 20).tap()
            settle(1.5)

        case "welcome-topic":
            // A first launch with Programming picked: the search has the
            // screen (the scene and the title slid away), the topic a token
            // in it, and the topic's channels' cards under it.
            launch(["--no-networks", "--topic", "programming"], waitsForComposer: false)
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "##programming, ")).firstMatch
            try need(card, "a topic's channels", timeout: 20)

        case "recap-day":
            // A Recap of #vela in Vela Day, scrolled to Topics, with More
            // Detail open on the first one (the demo's summaries are canned).
            launch(["--recap", "--recap-span", "240", "--recap-output", "summary"], theme: Self.light, waitsForComposer: false)
            let more = try need(app.buttons["More Detail"].firstMatch, "More Detail", timeout: 30)
            let topics = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Topics'")).firstMatch
            // Just under the sheet's bars: an iPhone's page runs under them.
            let top: CGFloat? = isPad ? nil : 0.235
            try scroll(topics, to: top)
            more.tap()
            settle(4)
            try scroll(topics, to: top)

        case "tiles-side-by-side":
            // iPhone's two tiles turned side by side (upright, they're one
            // above the other): #vela, the active one, and #vela-offtopic.
            // The iPad's is a launch, in the script's `shots`. Upright
            // again afterwards, for the shots after it.
            guard !isPad else { throw ShotError(description: "the iPad's tiles-side-by-side is the script's") }
            launch(["--tiles", "--tile", "#vela", "--tile", "#vela-offtopic", "--active-tile", "1"])
            defer { XCUIDevice.shared.orientation = .portrait }
            XCUIDevice.shared.orientation = .landscapeLeft
            let tiles = app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH 'Tile '"))
            let first = tiles.matching(NSPredicate(format: "value BEGINSWITH 'Tile 1 of 2'")).firstMatch
            let second = tiles.matching(NSPredicate(format: "value BEGINSWITH 'Tile 2 of 2'")).firstMatch
            try need(second, "two tiles")
            let deadline = Date().addingTimeInterval(15)
            func beside() -> Bool {
                let window = app.windows.firstMatch.frame, leading = first.frame, trailing = second.frame
                return window.width > window.height && leading.maxX <= trailing.minX + 1 && abs(leading.minY - trailing.minY) < 1
            }
            while !beside(), Date() < deadline { settle(0.2) }
            guard beside() else { throw ShotError(description: "no tiles side by side: \(first.frame), \(second.frame)") }
            // #vela's GIF and link card, and #vela-offtopic's picture.
            settle(6)
            shot(shotName)
            return

        default:
            throw ShotError(description: "no shot called \(name)")
        }
        settle(1.5)
        shot(shotName)
    }

    /// How far Settings → Appearance scrolls for its Message Box section
    /// at the top, with the accent row under it (`--settings-scroll`).
    private var accentScroll: String { isPad ? "610" : "650" }

    /// Picks an accent other than Vela Night's default in Settings →
    /// Appearance, scrolled to it (`accentScroll`).
    private func pickAccent() throws {
        let row = try need(app.otherElements["\(Self.dark) accent color"], "accent row", timeout: 20)
        settle(2)
        let swatch = row.buttons["Purple"]
        guard swatch.exists else {
            let names = row.buttons.allElementsBoundByIndex.map(\.label).joined(separator: ", ")
            throw ShotError(description: "no Purple accent (there's \(names))")
        }
        swatch.tap()
        settle(1)
    }

    /// Taps `icon` and waits until it's the one in use, answering iOS's
    /// "You have changed the icon" alert (as `AppIconTests` does). The
    /// alert can come a few seconds late, so it's done once the icon has
    /// been in use for 4 seconds with no alert.
    private func pickIcon(_ icon: XCUIElement) throws {
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["OK"]
        if ok.exists { ok.tap() }
        icon.tap()
        let deadline = Date().addingTimeInterval(16)
        var quietSince: Date?
        while Date() < deadline {
            if ok.exists {
                ok.tap()
                quietSince = nil
            } else if icon.isSelected {
                let since = quietSince ?? Date()
                quietSince = since
                if Date().timeIntervalSince(since) >= 4 { return }
            }
            settle(0.3)
        }
        throw ShotError(description: "\(icon.label) isn't in use")
    }

    /// Scrolls the page until `element`'s top is `fraction` of the way down
    /// the screen (nil: just under the navigation bar, or the sheet's top),
    /// in slow drags that hold still before they let go, so the page
    /// doesn't coast. A lazy list builds what's off screen only as it comes
    /// near, so the page is dragged until the element exists: down the page,
    /// or up it (`searchingUp`, for a conversation, which opens at its end).
    private func scroll(_ element: XCUIElement, to fraction: CGFloat?, searchingUp: Bool = false) throws {
        let window = app.windows.firstMatch.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func drag(by distance: CGFloat, in frame: CGRect) {
            let x = frame.midX
            // Down the page from near its bottom; up it from well below its
            // top, under any bars over it (a Recap's run over its page).
            let startY = distance > 0 ? frame.maxY - 60 : frame.minY + frame.height * 0.3
            origin.withOffset(CGVector(dx: x, dy: startY))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: startY - distance)),
                       withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        // The page: the scroll view under the element once it exists; until
        // then, the middle of the screen (or of the sheet on an iPad).
        var page = CGRect(x: window.midX - 150, y: window.minY + 160, width: 300, height: window.height - 320)
        for _ in 0..<8 where !element.exists || (searchingUp && element.frame.maxY < window.minY + 100) {
            drag(by: page.height * (searchingUp ? -0.6 : 0.6), in: page)
        }
        guard element.exists else { throw ShotError(description: "no \(element.description)") }
        let pages = app.scrollViews.allElementsBoundByIndex.filter { view in
            view.frame.minX <= element.frame.midX && element.frame.midX <= view.frame.maxX && view.frame.height > 200
        }
        // The innermost: the narrowest that holds it (a sheet's page over the
        // window behind it).
        if let narrowest = pages.min(by: { $0.frame.width < $1.frame.width }) { page = narrowest.frame }
        let bar = app.navigationBars.allElementsBoundByIndex
            .filter { $0.frame.minX <= element.frame.midX && element.frame.midX <= $0.frame.maxX }
            .map(\.frame.maxY).max()
        let target = fraction.map { window.minY + window.height * $0 } ?? (bar ?? page.minY) + 14
        // Drags start below the navigation bar, where they move the page.
        if let bar { page = page.divided(atDistance: max(0, bar - page.minY), from: .minYEdge).remainder }
        var last = CGFloat.nan
        for _ in 0..<12 {
            let top = element.frame.minY
            let distance = top - target
            if abs(distance) <= 8 || top == last { break }
            last = top
            let room = distance > 0 ? page.height - 140 : page.height * 0.6
            if abs(distance) < 80 {
                // A short, slow drag reads as a touch and hold (a card's
                // menu): past the spot, then back.
                let past: CGFloat = distance > 0 ? 120 : -120
                drag(by: distance + past, in: page)
                drag(by: -past, in: page)
            } else {
                drag(by: max(-room, min(room, distance)), in: page)
            }
        }
        settle(0.5)
    }
}
