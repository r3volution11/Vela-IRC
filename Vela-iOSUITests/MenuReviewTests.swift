// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Pictures of the context menus for a review page: a channel's, its
/// name's, a message's, a person's and a network's, by night and by day.
/// `VELA_MENU_ICONS` is `appearance.menuIcons` (`none`, `main` or `all`),
/// and names the pictures. Skipped without it.
@MainActor
final class MenuReviewTests: XCTestCase {
    private var app: XCUIApplication!
    private var look: String { ProcessInfo.processInfo.environment["VELA_MENU_ICONS"] ?? "" }
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func launch(_ theme: String, _ arguments: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "09:41", "--holiday-date", "2026-05-12",
                               "--theme", theme, "--preset", "modern", "--set", "appearance.menuIcons=\(look)"] + arguments
        app.launch()
        self.app = app
        settle(5)
    }

    private func settle(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String, _ theme: String) {
        settle(1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(look)-\(isPhone ? "iphone" : "ipad")-\(name)-\(theme == "Vela Day" ? "day" : "night")"
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func press(_ element: XCUIElement, _ what: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), what)
        element.press(forDuration: 1.2)
    }

    private func open(_ submenu: String, as name: String, _ theme: String) {
        let item = app.buttons[submenu].firstMatch
        guard item.waitForExistence(timeout: 3) else { return }
        item.tap()
        shot(name, theme)
    }

    private func row(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The name's menu with the app's items kept in view, and its submenu.
    func testNameMenu() throws {
        try XCTSkipIf(look.isEmpty, "VELA_MENU_ICONS isn't set")
        continueAfterFailure = true
        if !isPhone { XCUIDevice.shared.orientation = .landscapeLeft }
        for theme in ["Vela Night", "Vela Day"] {
            launch(theme)
            press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch, "the name")
            shot("name2", theme)
            open("#vela", as: "name2-channel", theme)
            launch(theme, isPhone ? ["--panel", "sidebar"] : [])
            press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Libera.Chat'")).firstMatch, "the network")
            shot("network2", theme)
        }
    }

    func testSetting() throws {
        try XCTSkipIf(look.isEmpty, "VELA_MENU_ICONS isn't set")
        for theme in ["Vela Night", "Vela Day"] {
            launch(theme, ["--settings-pane", "appearance", "--settings-section", "menus"])
            shot("setting", theme)
        }
    }

    func testMenus() throws {
        try XCTSkipIf(look.isEmpty, "VELA_MENU_ICONS isn't set")
        continueAfterFailure = true
        if !isPhone { XCUIDevice.shared.orientation = .landscapeLeft }
        for theme in ["Vela Night", "Vela Day"] {
            let sidebar = isPhone ? ["--panel", "sidebar"] : []
            launch(theme, sidebar)
            press(row("#swift"), "#swift in the sidebar")
            shot("channel", theme)
            open("Options", as: "channel-options", theme)

            launch(theme, sidebar)
            press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Libera.Chat'")).firstMatch, "the network")
            shot("network", theme)

            launch(theme)
            press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#vela' AND label CONTAINS 'members'")).firstMatch, "the name")
            shot("name", theme)

            launch(theme)
            press(app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'")).firstMatch, "the message")
            shot("message", theme)
            open("wren", as: "message-person", theme)

            launch(theme, isPhone ? ["--panel", "members"] : ["--set", "memberList.visible=true"])
            press(app.buttons["kenji"].firstMatch, "kenji")
            shot("person", theme)
            open("Moderate", as: "person-moderate", theme)
        }
    }

    /// What VoiceOver gets of each open menu, with and without icons, and
    /// the menus at the largest text size, whatever it takes to reach them.
    func testReadAloud() throws {
        try XCTSkipIf(look.isEmpty, "VELA_MENU_ICONS isn't set")
        continueAfterFailure = true
        func say(_ menu: String) {
            settle(1)
            for item in app.buttons.allElementsBoundByIndex + app.switches.allElementsBoundByIndex where item.isHittable {
                print("MENU \(look) \(menu) | \(item.label) | \(item.value ?? "") | \(item.isEnabled) | \(item.identifier)")
            }
            shot("read-\(menu)", "Vela Night")
        }
        launch("Vela Night", isPhone ? ["--panel", "sidebar"] : [])
        press(row("#swift"), "#swift"); say("channel")
        launch("Vela Night")
        let message = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'can you review the sidebar rail PR'")).firstMatch
        for _ in 0..<8 where !(message.exists && message.isHittable) { app.swipeDown(velocity: .slow); settle(1) }
        press(message, "the message"); say("message")
        launch("Vela Night", isPhone ? ["--panel", "members"] : ["--set", "memberList.visible=true"])
        press(app.buttons["kenji"].firstMatch, "kenji"); say("person")
    }
}
