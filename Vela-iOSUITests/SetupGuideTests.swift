// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The first launch and the setup guide on iPhone: Choose a Nickname and
/// its ways straight past it, the welcome screen's two buttons, Customize
/// Appearance's pages, the empty sidebar's card, and a network asking for
/// another nickname. Demo mode opens the guide only when asked
/// (`--setup-guide nick` stands in for a first launch).
///
/// Typing is with `typeKey`, letter by letter: `typeText` switches to the
/// on-screen keyboard, after which hardware keys stop arriving. Buttons
/// are tapped rather than Return pressed (Return never reaches the app in
/// the Simulator).
@MainActor
final class SetupGuideTests: XCTestCase {
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + arguments
        app.launch()
        return app
    }

    /// Anything named `label` exactly: a page's title is drawn over the
    /// scene, not a plain text.
    private func element(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func type(_ text: String, in app: XCUIApplication) {
        for character in text {
            app.typeKey(String(character), modifierFlags: [])
        }
    }

    private func firstLaunch() -> XCUIApplication {
        let app = launch(["--no-networks", "--setup-guide", "nick"])
        XCTAssertTrue(element("Choose a Nickname", in: app).waitForExistence(timeout: 20), "Choose a Nickname")
        return app
    }

    // MARK: Choose a Nickname

    /// Continue keeps the nickname as Your Nickname and goes on to the
    /// welcome screen, whose button then shows it.
    func testChooseANicknameThenTheWelcomeScreen() {
        let app = firstLaunch()
        // Once the page has slid in: each on the screen, none scrolled away.
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let screen = app.windows.firstMatch.frame
        for exit in ["Skip", "Set Up a Bouncer…", "Add a Network…", "Continue"] {
            let button = app.buttons[exit]
            XCTAssertTrue(button.waitForExistence(timeout: 5), exit)
            XCTAssertTrue(screen.contains(button.frame) && !button.frame.isEmpty, "\(exit) in view at once: \(button.frame)")
        }
        let field = app.textFields["Nickname"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        type("visitor", in: app)
        XCTAssertEqual(field.value as? String, "visitor")
        XCTAssertTrue(element(containing: "Preview: visitor", in: app).exists, "the chat line shows it")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].waitForExistence(timeout: 10), "the welcome screen")
        XCTAssertTrue(app.buttons["Your nickname, visitor"].waitForExistence(timeout: 5), "the welcome screen's button shows it")
    }

    /// A nickname networks wouldn't take is said in words, and Continue
    /// stays put.
    func testANicknameThatWontDoIsSaid() {
        let app = firstLaunch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(element(containing: "Choose a nickname, or Skip.", in: app).waitForExistence(timeout: 5), "none chosen")
        app.textFields["Nickname"].tap()
        type("1doug", in: app)
        XCTAssertTrue(element(containing: "can't start with a digit", in: app).waitForExistence(timeout: 5))
        app.buttons["Continue"].tap()
        XCTAssertTrue(element("Choose a Nickname", in: app).exists, "still on the page")
    }

    func testSkipGoesStraightToVela() {
        let app = firstLaunch()
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].waitForExistence(timeout: 10), "the welcome screen")
        XCTAssertTrue(app.buttons["Choose a Nickname"].exists, "no nickname kept")
    }

    /// Set Up a Bouncer…: Add Network's bouncer form, with Back to its
    /// chooser.
    func testSetUpABouncerOpensTheBouncerForm() {
        let app = firstLaunch()
        app.buttons["Set Up a Bouncer…"].tap()
        XCTAssertTrue(app.staticTexts["Connect a Bouncer"].waitForExistence(timeout: 10), "the bouncer form")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Through a Bouncer'")).firstMatch.waitForExistence(timeout: 5), "the chooser")
    }

    /// Add a Network…: the network form, past the chooser.
    func testAddANetworkOpensTheDirectForm() {
        let app = firstLaunch()
        app.buttons["Add a Network…"].tap()
        XCTAssertTrue(app.staticTexts["Add Network"].waitForExistence(timeout: 10), "the network form")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Through a Bouncer'")).firstMatch.exists, "not the chooser")
        XCTAssertTrue(app.staticTexts["Identity"].exists, "the whole form")
    }

    /// The welcome screen's Choose a Nickname: the page on its own, Not
    /// Now to go back, Continue to keep one.
    func testChooseANicknameFromTheWelcomeScreen() {
        let app = launch(["--no-networks"])
        let button = app.buttons["Choose a Nickname"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the welcome screen's button")
        button.tap()
        XCTAssertTrue(element("Choose a Nickname", in: app).waitForExistence(timeout: 5), "the page")
        XCTAssertFalse(app.buttons["Set Up a Bouncer…"].exists, "the first launch's ways past it only")
        app.buttons["Not Now"].tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5), "back, nothing kept")

        button.tap()
        app.textFields["Nickname"].tap()
        type("ada", in: app)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Your nickname, ada"].waitForExistence(timeout: 10), "kept, and shown")
    }

    // MARK: Customize Appearance

    /// Four pages: Next, Back, Done on the last, and Not Now from any.
    func testCustomizeAppearancesPages() {
        let app = launch(["--no-networks"])
        let button = app.buttons["Customize Appearance"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the welcome screen's button")
        button.tap()
        XCTAssertTrue(element("Choose a Theme, step 1 of 4", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back"].exists, "nothing before the first")
        app.buttons["Next"].tap()
        XCTAssertTrue(element("Choose a Layout, step 2 of 4", in: app).waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(element("Choose a Theme, step 1 of 4", in: app).waitForExistence(timeout: 5))
        app.buttons["Next"].tap()
        app.buttons["Next"].tap()
        XCTAssertTrue(element("Text and Spacing, step 3 of 4", in: app).waitForExistence(timeout: 5))
        app.buttons["Not Now"].tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5), "back to the welcome screen")

        // It resumes where it was left, and Done ends it.
        button.tap()
        XCTAssertTrue(element("Text and Spacing, step 3 of 4", in: app).waitForExistence(timeout: 5), "where it was left")
        app.buttons["Next"].tap()
        XCTAssertTrue(element("Sidebar and Panels, step 4 of 4", in: app).waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5), "back to the welcome screen")
    }

    // MARK: Choose a Layout

    /// Choose a Layout offers every message style, Custom the fourth, each
    /// a button VoiceOver names, the current one selected. On iPhone the
    /// row scrolls sideways, as Window Layout's four do; Custom is reached
    /// in it, and picking it selects it without the row saying it's
    /// customized.
    func testChooseALayoutOffersCustom() {
        let app = launch(["--no-networks", "--setup-guide", "layout"])
        XCTAssertTrue(element("Choose a Layout, step 2 of 4", in: app).waitForExistence(timeout: 20), "Choose a Layout")
        for style in ["Modern", "Classic IRC", "Columns", "Custom"] {
            let button = app.buttons[style]
            XCTAssertTrue(button.waitForExistence(timeout: 5), style)
            XCTAssertEqual(button.isSelected, style == "Modern", "\(style) selected")
        }

        let custom = app.buttons["Custom"]
        custom.tap()
        let picked = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: custom)
        wait(for: [picked], timeout: 5)
        XCTAssertFalse(app.buttons["Modern"].isSelected, "Modern, no longer")
        XCTAssertFalse(element("Message Style, customized", in: app).exists, "Custom is a choice, not customized")
    }

    // MARK: What's behind the guide

    /// Under Set Up Vela the welcome screen is out of the accessibility
    /// tree, and Not Now brings it back. On iPhone the guide covers the
    /// screen and hides what's under it; on iPad it takes the welcome
    /// screen's place beside the sidebar.
    ///
    /// VoiceOver never read the welcome screen under the guide. Walking
    /// UIKit's accessibility elements (the API VoiceOver follows) found
    /// only the guide, even while an `.accessibilityHidden(false)` under
    /// the guide's hide kept the welcome screen in the tree. This test
    /// reads that tree, the one Apple's audit checks, so an audit of the
    /// guide checks only the guide. XCUITest's tree also lists SwiftUI
    /// elements hidden outside a scroll view: the header's Show Networks
    /// and Channels shows up in it under the guide, though VoiceOver
    /// passes it by. So this test checks the welcome screen's own
    /// elements, inside its scroll view, and not that button.
    func testTheWelcomeScreenIsOutOfTheTreeUnderTheGuide() {
        let app = launch(["--no-networks", "--setup-guide", "layout"])
        XCTAssertTrue(element("Choose a Layout, step 2 of 4", in: app).waitForExistence(timeout: 20), "the guide")
        let welcome = [
            ("its title", app.staticTexts["Welcome to Vela"]),
            ("Choose a Nickname", app.buttons["Choose a Nickname"]),
            ("Customize Appearance", app.buttons["Customize Appearance"]),
            ("Show Popular Channels", app.buttons["Show Popular Channels"]),
        ]
        for (name, element) in welcome {
            XCTAssertTrue(element.waitForNonExistence(timeout: 5), "the welcome screen's \(name), under the guide")
        }

        app.buttons["Not Now"].tap()
        for (name, element) in welcome {
            XCTAssertTrue(element.waitForExistence(timeout: 10), "the welcome screen's \(name), back")
        }
    }

    // MARK: The empty sidebar's card

    /// The card's own buttons, by identifier: the welcome screen behind
    /// the panel has buttons of the same names.
    private func cardButton(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["emptySidebarCard.\(id)"]
    }

    private func card(_ arguments: [String] = []) -> XCUIApplication {
        let app = launch(["--no-networks", "--panel", "sidebar"] + arguments)
        XCTAssertTrue(app.staticTexts["No networks yet"].waitForExistence(timeout: 20), "the card")
        return app
    }

    /// Set Up Vela: Choose a Nickname, then the four pages; Skip there goes
    /// on to the theme.
    func testTheCardsSetUpVela() {
        let app = card()
        XCTAssertEqual(cardButton("setUp", in: app).label, "Set Up Vela")
        cardButton("setUp", in: app).tap()
        XCTAssertTrue(element("Choose a Nickname, step 1 of 5", in: app).waitForExistence(timeout: 5))
        app.buttons["Skip"].tap()
        XCTAssertTrue(element("Choose a Theme, step 2 of 5", in: app).waitForExistence(timeout: 5))
        app.buttons["Not Now"].tap()
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].waitForExistence(timeout: 5))
    }

    /// With a nickname already, the card's button is Customize Appearance.
    func testTheCardsCustomizeAppearance() {
        let app = card(["--set", "identity.nick=doug"])
        XCTAssertEqual(cardButton("setUp", in: app).label, "Customize Appearance")
        cardButton("setUp", in: app).tap()
        XCTAssertTrue(element("Choose a Theme, step 1 of 4", in: app).waitForExistence(timeout: 5))
    }

    func testTheCardsFindChannels() {
        let app = card()
        cardButton("findChannels", in: app).tap()
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 10), "Discover")
    }

    func testTheCardsAddANetwork() {
        let app = card()
        cardButton("addNetwork", in: app).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Through a Bouncer'")).firstMatch.waitForExistence(timeout: 10), "the chooser")
    }

    // MARK: A network asking for another nickname

    /// The sheet over Libera.Chat's console, the suggestion ready: Connect
    /// answers it.
    func testTheNicknameSheetAnswers() {
        let app = launch(["--nick-taken"])
        XCTAssertTrue(app.staticTexts["Choose Another Nickname"].waitForExistence(timeout: 20), "the sheet")
        let field = app.textFields["Nickname to try on Libera.Chat"]
        XCTAssertEqual(field.value as? String, "doug_", "the suggestion")
        app.buttons["Connect"].tap()
        XCTAssertTrue(app.staticTexts["Choose Another Nickname"].waitForNonExistence(timeout: 5), "answered")
        XCTAssertTrue(element(containing: "Trying the nickname doug_", in: app).waitForExistence(timeout: 5), "said in the console")
    }

    /// Elsewhere on the network, a bubble with Choose… to the console.
    func testTheBubbleGoesToTheConsole() {
        let app = launch(["--nick-taken", "--select", "Libera.Chat/#vela"])
        XCTAssertTrue(element("Libera.Chat needs another nickname", in: app).waitForExistence(timeout: 20), "the bubble")
        app.buttons["Choose…"].tap()
        XCTAssertTrue(app.staticTexts["Choose Another Nickname"].waitForExistence(timeout: 5), "the console's sheet")
    }

    /// Swiping the sheet away is Not Now: the bubble says the network is
    /// still waiting, and Choose… asks again.
    func testSwipingTheSheetAwayPutsItOff() {
        let app = launch(["--nick-taken"])
        let title = app.staticTexts["Choose Another Nickname"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the sheet")
        // Dragged down by its grabber, 20 points above the title (which has
        // 28 of padding over it). 1.2 titles up was just above the sheet's
        // top edge, on the dimmed conversation: iOS 26 leaves a drag from
        // there alone, where iOS 27 lets it take the sheet.
        let grabber = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -20))
        grabber.press(forDuration: 0.05, thenDragTo: grabber.withOffset(CGVector(dx: 0, dy: 500)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "put off")
        XCTAssertTrue(element("Libera.Chat needs another nickname", in: app).waitForExistence(timeout: 5), "the bubble")
        app.buttons["Choose…"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5), "asked again")
    }

    // MARK: The offer to Vela 1's people

    /// Set Up Vela's offer, a card above the message box: on an iPhone
    /// turned on its side too, its last line says where to find it later.
    func testTheOfferCardSaysWhereItLivesInLandscape() {
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch(["--setup-guide-offer", "--select", "Libera.Chat/#vela"])
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(element("Make Vela 2 Yours", in: app).waitForExistence(timeout: 20), "the card")
        XCTAssertTrue(element("You can find it later in Settings → Presets.", in: app).exists, "its last line")
        XCTAssertTrue(app.buttons["Not Now"].isHittable, "Not Now")
        XCTAssertTrue(app.buttons["Customize Appearance"].isHittable, "Customize Appearance")
    }
}
