// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings opens from a control on the screen in every window layout, at
/// the standard text size and the largest, with no touch and hold or swipe:
/// the header's gear; the sidebar's button, then its gear; or More, then
/// Settings…. In Vela 2.0, with tabs or in Focus, only touching and holding
/// the conversation's name led to Settings, and with tabs in the title bar
/// nothing did. Runs on an iPhone and on an iPad (in landscape the iPad has
/// the Mac's panes, upright the same; a narrow iPad window is the iPhone's
/// layout).
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/SettingsReachabilityTests
@MainActor
final class SettingsReachabilityTests: XCTestCase {
    private var app: XCUIApplication!

    private static let layouts: [(name: String, arguments: [String])] = [
        ("Sidebar", ["--layout", "sidebar"]),
        ("Sidebar, rail", ["--layout", "sidebar", "--set", "sidebar.compactStyle=rail", "--set", "sidebar.collapsed=true"]),
        ("Tabs on Top", ["--layout", "tabsOnTop"]),
        ("Tabs at the bottom", ["--layout", "tabsOnTop", "--set", "tabs.placement=bottom"]),
        ("Tabs in Title Bar", ["--layout", "tabsInTitleBar"]),
        ("Focus", ["--layout", "focus"]),
    ]

    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws {
        // Every layout is checked, and each one that fails is named.
        continueAfterFailure = true
    }

    private func launch(_ arguments: [String]) {
        app?.terminate()
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
    }

    /// A button on the screen, ready for a finger.
    private func visibleButton(_ label: String, timeout: TimeInterval = 2) -> XCUIElement? {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        guard button.waitForExistence(timeout: timeout), button.isHittable else { return nil }
        return button
    }

    /// Opens Settings by what's on the screen and says how, or nil when
    /// nothing there leads to it.
    private func openSettingsByVisibleControls() -> String? {
        if let gear = visibleButton("Settings") {
            gear.tap()
            return "the gear"
        }
        if let sidebar = visibleButton("Show Networks and Channels") {
            sidebar.tap()
            if let gear = visibleButton("Settings", timeout: 3) {
                gear.tap()
                return "the sidebar, then its gear"
            }
            sidebar.tap()
        }
        // "More", or "More, 2 new in Activity".
        let more = app.buttons.matching(NSPredicate(format: "label == 'More' OR label BEGINSWITH 'More,'"))
            .allElementsBoundByIndex.first(where: \.isHittable)
        if let more {
            more.tap()
            // Settings… is the menu's first item, above its fold at every
            // text size: no scrolling.
            if let item = visibleButton("Settings…", timeout: 3) {
                item.tap()
                return "More, then Settings…"
            }
        }
        return nil
    }

    private func checkEveryLayout(extraArguments: [String] = []) {
        for layout in Self.layouts {
            XCTContext.runActivity(named: layout.name) { _ in
                launch(layout.arguments + extraArguments)
                guard let how = openSettingsByVisibleControls() else {
                    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                    shot.name = "\(layout.name): no way to Settings"
                    shot.lifetime = .keepAlways
                    add(shot)
                    XCTFail("\(layout.name): nothing on the screen opens Settings")
                    return
                }
                XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "\(layout.name): Settings opened from \(how)")
            }
        }
    }

    func testSettingsOpensFromTheScreenInEveryLayout() {
        checkEveryLayout()
    }

    func testSettingsOpensFromTheScreenAtTheLargestTextSize() {
        checkEveryLayout(extraArguments: Self.largestText)
    }

    /// A window layout chosen for the window's size (Settings → Layout → By
    /// Window Size, with the window sizes on) is laid out as its own is:
    /// each one, chosen for a window forced to Narrow over the Sidebar,
    /// still has a way to Settings on the screen.
    func testSettingsOpensWithALayoutChosenForTheSize() {
        for choice in ["sidebar", "tabsOnTop", "tabsInTitleBar", "focus"] {
            XCTContext.runActivity(named: choice) { _ in
                launch(["--layout", "sidebar", "--window-sizes", "on", "--window-size", "narrow", "--set", "navigation.layoutBySize.narrow=\(choice)"])
                guard let how = openSettingsByVisibleControls() else {
                    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                    shot.name = "\(choice) for Narrow: no way to Settings"
                    shot.lifetime = .keepAlways
                    add(shot)
                    XCTFail("\(choice) for Narrow: nothing on the screen opens Settings")
                    return
                }
                XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "\(choice) for Narrow: Settings opened from \(how)")
            }
        }
    }
}
