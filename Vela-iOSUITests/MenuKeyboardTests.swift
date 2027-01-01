// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A menu brings up no on-screen keyboard while one of Vela's invisible
/// key holders has the keys, such as a sheet's: on iOS 27.2 one came up
/// as a menu opened in Settings, a Recap or any other sheet that holds a
/// keyboard's keys (#221), such as Settings → Accessibility's "Use a
/// high-contrast theme". A text field in the sheet still brings up the
/// on-screen keyboard, and with a keyboard the keys still reach the sheet
/// after its menu closes. Runs on an iPhone or an iPad Simulator.
///
/// The `testRecap…` and `testSettings…` tests come first by name, and
/// `testWithAKeyboard…` last: once XCUITest has typed a key in a run, the
/// Simulator acts as if a keyboard were attached for the rest of it, and
/// iOS brings up no on-screen keyboard at all. After another test that
/// types keys, in the same run, they pass whatever happens: run this
/// suite on its own. (The messages', the sidebar's and Activity's key
/// holders take the keys only from a keyboard, so no on-screen one came
/// up for them; the image viewer's and Undo's share the fix.)
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/MenuKeyboardTests
@MainActor
final class MenuKeyboardTests: XCTestCase {
    private var app: XCUIApplication!

    private var composer: XCUIElement { app.textViews["composer"] }

    private func launch(_ arguments: [String] = []) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        self.app = app
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Watches for a keyboard for a while: it came up a moment after the
    /// menu, and again as the menu settled.
    private func expectNoKeyboard(_ step: String, watching seconds: TimeInterval = 2,
                                  file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if app.keyboards.count > 0 {
                shot("keyboard: \(step)")
                XCTFail("an on-screen keyboard came up: \(step)", file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private func expectKeyboard(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, app.keyboards.count == 0 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertGreaterThan(app.keyboards.count, 0, "the on-screen keyboard: \(step)", file: file, line: line)
    }

    private func expectFocus(on element: XCUIElement, _ message: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !focused.evaluate(with: element) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(focused.evaluate(with: element), message, file: file, line: line)
    }

    /// The button a menu shows: the last one with the label that's on the
    /// screen (the menu's, over the page's own).
    private func menuItem(_ label: String) -> XCUIElement {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let deadline = Date().addingTimeInterval(5)
        repeat {
            if let item = query.allElementsBoundByIndex.last(where: \.isHittable) { return item }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return query.firstMatch
    }

    private func visibleButton(_ label: String, timeout: TimeInterval = 2) -> XCUIElement? {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        guard button.waitForExistence(timeout: timeout), button.isHittable else { return nil }
        return button
    }

    // MARK: Settings

    private var highContrastMenu: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use a high-contrast theme'")).firstMatch
    }

    /// Settings → Accessibility's "Use a high-contrast theme": opened, and
    /// a choice picked.
    private func useTheHighContrastMenu() {
        XCTAssertTrue(highContrastMenu.waitForExistence(timeout: 30), "Accessibility's high-contrast menu")
        highContrastMenu.tap()
        let choice = menuItem("With Increase Contrast")
        XCTAssertTrue(choice.exists, "the menu, open")
        expectNoKeyboard("the high-contrast menu, open")
        choice.tap()
        XCTAssertTrue(highContrastMenu.waitForExistence(timeout: 5))
        expectNoKeyboard("a choice picked", watching: 1)
    }

    /// The ways SettingsReachabilityTests finds: the gear, the sidebar's
    /// gear, or More → Settings….
    private func openSettingsByTouch() {
        if let gear = visibleButton("Settings") {
            gear.tap()
            return
        }
        if let sidebar = visibleButton("Show Networks and Channels") {
            sidebar.tap()
            if let gear = visibleButton("Settings", timeout: 3) {
                gear.tap()
                return
            }
            sidebar.tap()
        }
        let more = app.buttons.matching(NSPredicate(format: "label == 'More' OR label BEGINSWITH 'More,'"))
            .allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(more, "a way to Settings")
        more?.tap()
        visibleButton("Settings…", timeout: 3)?.tap()
    }

    /// As the App Store preview opens it: straight into the pane.
    func testSettingsMenuFromALaunchIntoThePane() {
        launch(["--settings-pane", "accessibility"])
        useTheHighContrastMenu()
    }

    /// By touch, as most people get there: the gear (in the sidebar on a
    /// narrow iPhone, or More → Settings…), then Accessibility.
    func testSettingsMenuByTouch() {
        launch()
        XCTAssertTrue(composer.waitForExistence(timeout: 30), "the message box")
        openSettingsByTouch()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings")
        let pane = app.buttons["Accessibility"].firstMatch
        XCTAssertTrue(pane.waitForExistence(timeout: 10), "Accessibility in Settings")
        pane.tap()
        useTheHighContrastMenu()
    }

    /// With a keyboard: Esc reaches Settings after its menu closes, and
    /// closes it, and the message box has the keys again (#221, #163).
    func testWithAKeyboardEscReachesSettingsAfterItsMenu() {
        launch()
        app.prepareForKeyboardShortcuts()
        expectFocus(on: composer, "the message box, with the keys")
        // ⌘, now and then never reaches the app from the Simulator's keys:
        // pressed again, it does.
        let settings = app.navigationBars["Settings"]
        for _ in 0..<2 where !settings.exists {
            app.typeKey(",", modifierFlags: .command)
            _ = settings.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(settings.exists, "Settings, from ⌘,")
        let pane = app.buttons["Accessibility"].firstMatch
        XCTAssertTrue(pane.waitForExistence(timeout: 10), "Accessibility in Settings")
        pane.tap()
        useTheHighContrastMenu()

        // Esc: ⌘., which iOS takes as Esc (the Simulator's own never
        // reaches the app).
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(highContrastMenu.waitForNonExistence(timeout: 10), "Esc closed Settings")
        expectFocus(on: composer, "the message box has the keys again")
    }

    /// A text field in Settings brings up the keyboard, before a menu and
    /// after one: Advanced's search.
    func testSettingsTextFieldStillBringsUpTheKeyboard() {
        launch(["--settings-pane", "advanced"])
        let search = app.textFields
            .matching(NSPredicate(format: "label BEGINSWITH 'Search settings' OR placeholderValue BEGINSWITH 'Search settings'"))
            .firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 30), "Advanced's search field")
        search.tap()
        expectFocus(on: search, "the search field, tapped")
        expectKeyboard("the search field, before a menu")

        // Back to the list, with the keyboard down, then the menu.
        let back = app.navigationBars.buttons["Settings"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "back to Settings")
        back.tap()
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, app.keyboards.count > 0 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertEqual(app.keyboards.count, 0, "the keyboard went down with the search")
        let accessibility = app.buttons["Accessibility"].firstMatch
        for _ in 0..<8 where !(accessibility.exists && accessibility.isHittable) { app.swipeDown() }
        accessibility.tap()
        useTheHighContrastMenu()

        app.navigationBars.buttons["Settings"].firstMatch.tap()
        let advanced = app.buttons["Advanced"].firstMatch
        for _ in 0..<8 where !(advanced.exists && advanced.isHittable) { app.swipeUp() }
        advanced.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Advanced's search field again")
        search.tap()
        expectFocus(on: search, "the search field, tapped after the menu")
        expectKeyboard("the search field, after a menu")
    }

    /// A Recap's When menu (the channel's, as its log: no Apple
    /// Intelligence needed).
    func testRecapMenu() {
        launch(["--recap"])
        let when = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'When:'")).firstMatch
        XCTAssertTrue(when.waitForExistence(timeout: 30), "the Recap sheet's When menu")
        when.tap()
        let choice = menuItem("Last 3 days")
        XCTAssertTrue(choice.exists, "the menu, open")
        expectNoKeyboard("the When menu, open")
        choice.tap()
        XCTAssertTrue(app.buttons["Share as Markdown"].waitForExistence(timeout: 5), "the Recap, still open")
        expectNoKeyboard("a span picked", watching: 1)
    }
}
