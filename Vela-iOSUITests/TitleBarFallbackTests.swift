// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Tabs in the title bar give way where they don't fit
/// (`tabs.titleBarFallback`). On an iPhone held upright the title bar never
/// has room for three channel tabs beside its buttons, so Tabs in Title Bar
/// shows its fallback: by default tabs on top, under the channel title
/// bar, as many as Tabs on Top shows. In Vela 2.0 not one channel tab fit.
@MainActor
final class TitleBarFallbackTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(_ arguments: [String]) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--layout", "tabsInTitleBar"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
    }

    /// The channel tabs on the screen, in the row of `network`'s channels.
    private func channelTabsOnScreen() -> Int {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Channels on'")).firstMatch
        guard row.waitForExistence(timeout: 5) else { return 0 }
        return row.buttons.matching(NSPredicate(format: "label BEGINSWITH '#'")).allElementsBoundByIndex.filter(\.isHittable).count
    }

    func testAnIPhoneShowsTabsOnTop() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone: the title bar never has room there")
        launch([])
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the channel title bar, over the tabs")
        XCTAssertGreaterThanOrEqual(channelTabsOnScreen(), 3, "channel tabs that fit")
    }

    func testAnIPhoneCanShowTheSidebarInstead() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone")
        launch(["--set", "tabs.titleBarFallback=sidebar"])
        XCTAssertTrue(app.buttons["Show Networks and Channels"].waitForExistence(timeout: 5), "the sidebar's button")
    }

    func testKeepingThemInTheTitleBar() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone")
        launch(["--set", "tabs.titleBarFallback=none"])
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch
        XCTAssertFalse(title.waitForExistence(timeout: 3), "no channel title bar: the tabs stay in it")
        XCTAssertTrue(app.buttons["All Conversations"].exists, "All Conversations, for the tabs that don't fit")
    }
}
