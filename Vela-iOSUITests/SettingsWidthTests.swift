// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A Settings page is as wide as Settings, never wider: on iPad, AI
/// Providers opened from the palette ("AI: Manage Providers…") was laid out
/// at the window's width before the sheet had its own, and kept it, cut off
/// on both sides.
@MainActor
final class SettingsWidthTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The open page's scroll view sits within Settings, whose navigation
    /// bar is as wide as the sheet.
    private func assertPageFits(_ title: String, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[title].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "\(title), open", file: file, line: line)
        let sheet = bar.frame
        // The page's own scroll view starts under the bar's top edge.
        let page = app.scrollViews.allElementsBoundByIndex.map(\.frame)
            .filter { $0.minY >= sheet.minY - 20 && $0.minY <= sheet.maxY && $0.width > 0 }
        XCTAssertFalse(page.isEmpty, "\(title)'s page", file: file, line: line)
        for frame in page {
            XCTAssertGreaterThanOrEqual(frame.minX, sheet.minX - 0.5, "\(context): the page starts left of Settings, \(frame) in \(sheet)", file: file, line: line)
            XCTAssertLessThanOrEqual(frame.maxX, sheet.maxX + 0.5, "\(context): the page runs past Settings, \(frame) in \(sheet)", file: file, line: line)
        }
    }

    /// The palette's "AI: Manage Providers…": Settings opens straight at AI
    /// Providers. On iPad the page was sometimes laid out before the sheet
    /// had its size (in about one run in five), so this goes a few times.
    func testManageProvidersFromThePaletteFitsSettings() {
        XCUIDevice.shared.orientation = .portrait
        for run in 1...5 {
            let app = XCUIApplication()
            app.launchArguments = ["--demo", "--palette", "commands"]
            app.launch()
            self.app = app
            let field = app.textFields["Search or Commands"]
            XCTAssertTrue(field.waitForExistence(timeout: 30), "the palette")
            field.tap()
            field.typeText("manage providers")
            let command = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'AI: Manage Providers'")).firstMatch
            XCTAssertTrue(command.waitForExistence(timeout: 10), "AI: Manage Providers…")
            command.tap()
            assertPageFits("AI Providers", "run \(run)")
            if run == 1 { shot("AI Providers") }
            app.terminate()
        }
    }

    /// By Window Size, open (as the window size's card's Layout Settings…
    /// opens it), in Messages and in Layout: the page and each size's menu,
    /// its longest Automatic too ("Automatic (Sidebar, Rail with Members)"),
    /// stay within Settings.
    func testByWindowSizeFitsSettings() {
        XCUIDevice.shared.orientation = .portrait
        for (pane, title, menus) in [
            ("messages", "Messages", ["Message Style in Narrow Windows", "Message Style in Medium Windows", "Message Style in Wide Windows", "Message Style in Short Windows", "Density in Short Windows"]),
            ("layout", "Layout", ["Window Layout in Narrow Windows", "Window Layout in Medium Windows", "Window Layout in Wide Windows", "Window Layout in Short Windows"]),
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--demo", "--window-sizes", "on", "--message-style", "columns", "--settings-pane", pane, "--settings-section", "bySize"]
            app.launch()
            self.app = app
            assertPageFits(title, "By Window Size in \(title)")
            let sheet = app.navigationBars[title].firstMatch.frame
            for name in menus {
                let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
                if !menu.exists { app.swipeUp() }
                XCTAssertTrue(menu.waitForExistence(timeout: 5), "\(name) in \(title)")
                XCTAssertGreaterThanOrEqual(menu.frame.minX, sheet.minX - 0.5, "\(name) starts left of Settings: \(menu.frame)")
                XCTAssertLessThanOrEqual(menu.frame.maxX, sheet.maxX + 0.5, "\(name) runs past Settings: \(menu.frame)")
            }
            shot("By Window Size in \(title)")
            app.terminate()
        }
    }
}
