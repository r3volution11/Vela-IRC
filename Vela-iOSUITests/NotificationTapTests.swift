// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Notifications on iPhone and iPad, from the mention to the tap, through
/// the system: `--demo-notification` has someone mention you in #media
/// some seconds after launch.
@MainActor
final class NotificationTapTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(mentionAfter seconds: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--select", "#vela", "--demo-notification", "\(seconds)"]
        app.launch()
        return app
    }

    /// The first mention asks whether Vela may send notifications.
    private func allowNotifications() {
        let app = launch(mentionAfter: 1)
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        app.terminate()
    }

    private var banner: XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "could you look at this?")).firstMatch
    }

    private func mediaIsOpen(in app: XCUIApplication) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR placeholderValue CONTAINS %@", "Message #media", "Message #media", "Message #media"))
            .firstMatch.waitForExistence(timeout: 30)
    }

    /// It used to crash Vela as it opened (#298).
    func testTappingAMentionOpensItsChannel() {
        allowNotifications()
        let app = launch(mentionAfter: 12)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(banner.waitForExistence(timeout: 40), "a mention in the background notifies")
        banner.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "Vela opens")
        XCTAssertTrue(mediaIsOpen(in: app), "on the mention's channel")
        XCTAssertEqual(app.state, .runningForeground, "and stays open")
    }

    /// Nothing of Vela runs: the tap launches it.
    func testTappingAMentionAfterVelaQuitOpensVela() {
        allowNotifications()
        let app = launch(mentionAfter: 8)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(banner.waitForExistence(timeout: 40))
        app.terminate()
        if banner.exists, banner.isHittable {
            banner.tap()
        } else {
            // Gone from the top of the screen: in Notification Center.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.01))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.8)))
            XCTAssertTrue(banner.waitForExistence(timeout: 20))
            banner.tap()
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 40), "Vela opens")
        RunLoop.current.run(until: Date().addingTimeInterval(5))
        XCTAssertEqual(app.state, .runningForeground, "and stays open")
    }
}
