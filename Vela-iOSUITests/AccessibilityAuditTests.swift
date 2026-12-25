// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Apple's accessibility audit (`performAccessibilityAudit`) over Vela on
/// iPhone: the conversation (with the sidebar, tabs and Focus), every
/// Settings pane, the palette, the
/// sidebar's and the members' panels, the welcome screen, the setup guide
/// and the empty sidebar's card, Quick Connect,
/// Discover, Find Channels, a Recap and the emoji picker, and some of them
/// again at the largest text size. The
/// audit finds what VoiceOver, Switch Control and large text trip over:
/// elements with no label, text too faint to read, tap targets too small,
/// text cut off, text that doesn't follow the text size. CI runs these on
/// every push (the "iOS accessibility audit" job), so what the
/// accessibility pass fixed stays fixed.
///
/// An issue fails the test unless `AuditExemption.all` excuses it: each
/// exemption names one kind of issue on one element (or one kind of
/// element in one place), with the reason it isn't Vela's to fix. Run them
/// with an iPhone Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/AccessibilityAuditTests
///
/// They pass on an iPad Simulator too (an iPad Pro 13-inch, in portrait),
/// where the sidebar and the member list are beside every screen and the
/// sheets are cards in the middle of it; CI runs only the iPhone's. (At
/// the largest text size the member list starts hidden there, and the
/// sidebar takes its room; shown, the sidebar steps back to its rail under
/// the conversation: one audit shows it, as someone may.)
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private var app: XCUIApplication!

    /// The largest of the text sizes, for this launch only.
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// With Increase Contrast, as someone who needs the contrast has it:
    /// the high-contrast partner of the theme stands in (Vela Night High
    /// Contrast for the demo's Vela Night). That's where every text is held
    /// to WCAG's contrast, as Apple's audit checks it. The other themes
    /// keep secondary text at 3:1 and dim text (timestamps, placeholders)
    /// at 2.5:1 on purpose, which `ThemeAudit` checks for every built-in
    /// theme in VelaThemeTests. Nothing else the audit checks depends on
    /// the theme.
    private static let increaseContrast = ["--set", "appearance.increaseContrast=always"]

    /// On iPad the member list starts hidden where the window has no room
    /// for it beside the sidebar and a readable conversation, as at the
    /// largest text size, and shows where it has room (`PaneDefaults`).
    /// The audit's Dynamic Type and clipped-text checks change the text
    /// size in place, and at a smaller size the list would come in and the
    /// conversation narrow, so they'd compare one layout with another. So a
    /// largest-text audit has the list hidden as a choice, which looks the
    /// same at that size and holds at the others, unless the test sets the
    /// list itself.
    private static func memberListAsAtTheLargestSize(_ arguments: [String]) -> [String] {
        guard UIDevice.current.userInterfaceIdiom == .pad,
              !arguments.contains(where: { $0.hasPrefix("memberList.visible=") }) else { return [] }
        return ["--set", "memberList.visible=false"]
    }

    private func launch(_ arguments: [String] = [], largestText: Bool = false, waitForComposer: Bool = true) {
        // Every issue an audit finds is reported, not just the first.
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + Self.increaseContrast + arguments
            + (largestText ? Self.largestText + Self.memberListAsAtTheLargestSize(arguments) : [])
        app.launch()
        self.app = app
        // What the Simulator has on, which the audit's findings can depend
        // on (CI's has Reduce Motion and Reduce Transparency on).
        print("Accessibility audit: Reduce Transparency \(UIAccessibility.isReduceTransparencyEnabled ? "on" : "off"), Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "on" : "off")")
        if waitForComposer {
            XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
        }
    }

    private func element(beginningWith prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// A channel's card or row: one button, named for the channel first.
    private func channel(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch
    }

    /// The biggest element named `label`: a panel or the palette, not a
    /// field in it that has the same name.
    private func surface(named label: String) -> XCUIElement? {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
            .allElementsBoundByIndex
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    /// Screens with so much to check (the palette over a conversation,
    /// the longest Settings panes) that CI's runner runs out of the audit's
    /// time with more than one check a pass. Recap too: its spinner keeps
    /// the app busy, so its first pass is the slowest (about 5 s), and a
    /// stalled runner once took it past 15 s three times over.
    private static let heavyScreens: Set<String> = ["palette", "palette, largest text", "settings messages", "settings advanced", "recap"]

    /// Screens whose Dynamic Type pass is left out: Customize Appearance's
    /// pages, which Vela builds again for each text size. The audit changes
    /// the size in place, so every Dynamic Type finding there is excused
    /// (`AuditExemption.all`), and each page's largest-text audit checks its
    /// text grown and whole. On Choose a Layout the pass also ran past the
    /// audit's time on CI's runner, three tries running, finding nothing.
    ///
    /// And the sidebar stepped back for the member list: where a smaller
    /// text size leaves room for a readable conversation beside both lists,
    /// the sidebar comes forward, so the audit, changing the size in place,
    /// compares one layout with another. The same conversation and member
    /// list at the largest size, with the sidebar beside them, have their
    /// own audit ("conversation, member list, largest text").
    private static func checksDynamicType(_ screen: String) -> Bool {
        !screen.hasPrefix("customize") && !screen.contains("sidebar stepped back")
    }

    /// Screens whose clipped-text pass is left out: Customize Appearance's
    /// pages, for the reason their Dynamic Type pass is. The check tries 12
    /// text sizes in place, and Vela builds the guide again for each one, so
    /// a page took about 3 s on a Mac and 9 to 15 s or more on CI's slow
    /// runners, past the audit's 15 s: Choose a Theme ran out of time on
    /// three tries running in runs 50540986628, 50573432647 and 50664030691,
    /// and the other pages now and then, each finding nothing when it got
    /// through. (Not what's behind the guide: over a console in place of the
    /// welcome screen it took as long.) Their text is read whole at the
    /// largest size instead (`LargeTextTests`' `testCustomizeAppearance…`), and
    /// their largest-text audits here run every other check.
    private static func checksClippedText(_ screen: String) -> Bool {
        !screen.hasPrefix("customize")
    }

    /// Audits what's on screen now, with a screenshot to go with what it
    /// finds. Issues `AuditExemption.all` excuses are logged, not failed.
    ///
    /// - Parameter front: A panel, the palette or a popover over the
    ///   conversation, or a sheet over a screen: what's on screen to audit,
    ///   with what's behind it dimmed or covered.
    private func audit(_ name: String, front: XCUIElement? = nil, file: StaticString = #filePath, line: UInt = #line) {
        settle()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let app = app!
        let front = front.flatMap { element in (try? element.snapshot()).map { FrontSurface($0, element: element) } }
        let handler: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            let finding = AuditFinding(issue, screen: name, front: front, in: app)
            if let exemption = AuditExemption.all.first(where: { $0.covers(finding) }) {
                print("Accessibility audit, \(name): excused \(finding.summary): \(exemption.reason)")
                return true
            }
            print("Accessibility audit, \(name): ISSUE \(finding.summary)")
            return false
        }
        // In passes, each naming its issues' elements before the next one
        // starts: the clipped-text, contrast and Dynamic Type checks change
        // how the screen is drawn (the text size, for one, and Vela lays
        // the window out again for a new size), and an element drawn again
        // is a new one, which an issue found before it can no longer name.
        // The first checks in two halves: a long screen (Advanced, the
        // palette) audited for all of them at once ran out of the audit's
        // time on CI's runner, three tries running. (One check a pass took
        // the job past its time, and redrew the screen between passes so
        // often that later issues lost their elements.)
        let firstHalf: XCUIAccessibilityAuditType = [.elementDetection, .hitRegion]
        let secondHalf = XCUIAccessibilityAuditType.all.subtracting([.textClipped, .contrast, .dynamicType]).subtracting(firstHalf)
        let opening: [XCUIAccessibilityAuditType] = Self.heavyScreens.contains(name)
            ? [.elementDetection, .hitRegion, .sufficientElementDescription, secondHalf.subtracting(.sufficientElementDescription)]
            : [firstHalf, secondHalf]
        // Contrast first, on the screen as it opened: the clipped-text and
        // Dynamic Type checks lay it out again at other text sizes, and on
        // CI's slow runner a contrast check after them measured Customize
        // Appearance's preview mid-animation, its rows drawn over each other
        // (run 49028540816).
        let passes: [XCUIAccessibilityAuditType] = opening + [.contrast]
            + (Self.checksClippedText(name) ? [.textClipped] : [])
            + (Self.checksDynamicType(name) ? [.dynamicType] : [])
        // A busy machine (CI's runner has 3 cores) can take longer than the
        // audit allows on a long screen: it then throws "Audit failed to
        // complete in time" (-56) without checking anything, so that pass
        // is tried again. Each pass's time is logged, to see which one
        // runs short on CI.
        for types in passes {
            // A pass can change what's drawn (the clipped-text and Dynamic
            // Type checks try other text sizes, and the screen lays itself
            // out again): the next pass waits for it to settle, or it can
            // measure a sheet mid-redraw (Quick Connect's header, on 26.5).
            if types != passes.first { settle() }
            let checks = AuditFinding.names(of: types)
            // Tries that timed out or whose screenshot stalled: three, and
            // the test fails. The long screens get five: on CI's runner,
            // Settings → Messages' clipped-text pass ran out of time three
            // times running (run 50453980111), and its Dynamic Type pass got
            // through only on the third, in 12.6 s of the audit's 15.
            let attempts = Self.heavyScreens.contains(name) ? 5 : 3
            var attempt = 0
            // A try right after one that timed out can start while the
            // timed-out audit is still changing the text size (run
            // 49948327840: the clipped-text check, tried again, reported
            // Customize Appearance's text page, which the same check at the
            // largest size, and every run before, found whole). What such a
            // try finds is held, and the pass runs once more on a settled
            // screen, where only what's found again fails the test.
            var afterTimeout = false
            while true {
                let start = Date()
                let held = HeldFindings()
                do {
                    let passHandler: (XCUIAccessibilityAuditIssue) -> Bool = afterTimeout ? { issue in
                        let finding = AuditFinding(issue, screen: name, front: front, in: app)
                        guard !AuditExemption.all.contains(where: { $0.covers(finding) }) else { return handler(issue) }
                        held.summaries.append(finding.summary)
                        return true
                    } : handler
                    if try auditPass(types, passHandler) {
                        if held.summaries.isEmpty {
                            print("Accessibility audit, \(name): \(checks) took \(Self.seconds(since: start))")
                            break
                        }
                        print("Accessibility audit, \(name): \(checks), tried again after a timeout, found \(held.summaries.joined(separator: "; ")); checking again on a settled screen")
                        afterTimeout = false
                        waitForTheTimedOutAudit(name)
                        continue
                    }
                    attempt += 1
                    if attempt < attempts {
                        print("Accessibility audit, \(name): \(checks): Xcode's screenshot timed out after \(Self.seconds(since: start)) (attempt \(attempt)), trying again")
                    } else {
                        XCTFail("The audit of \(name) didn't run (\(checks)): Xcode's screenshot timed out \(attempts) times", file: file, line: line)
                        break
                    }
                    afterTimeout = true
                    waitForTheTimedOutAudit(name)
                } catch let error as NSError where error.code == -56 {
                    attempt += 1
                    if attempt < attempts {
                        print("Accessibility audit, \(name): \(checks) timed out after \(Self.seconds(since: start)) (attempt \(attempt)), trying again: \(error)")
                    } else {
                        XCTFail("The audit of \(name) didn't run (\(checks), timed out after \(Self.seconds(since: start)), \(attempts) times): \(error)", file: file, line: line)
                        break
                    }
                    afterTimeout = true
                    waitForTheTimedOutAudit(name)
                } catch {
                    XCTFail("The audit of \(name) didn't run (\(checks), after \(Self.seconds(since: start))): \(error)", file: file, line: line)
                    break
                }
            }
        }
    }

    /// One pass of the audit. On a stalled runner, Xcode's own screenshot
    /// request inside the audit can time out ("Failed to get screenshot:
    /// Timed out while requesting screenshot"). That says nothing about
    /// Vela, and the pass checked nothing, so it's expected here and comes
    /// back as `false`, to be tried again; every other issue, findings
    /// included, fails the test as usual.
    private func auditPass(_ types: XCUIAccessibilityAuditType, _ handler: @escaping (XCUIAccessibilityAuditIssue) -> Bool) throws -> Bool {
        let stalled = StalledScreenshot()
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        options.issueMatcher = { issue in
            guard issue.compactDescription.contains("Failed to get screenshot") else { return false }
            stalled.happened = true
            return true
        }
        // An error the audit throws (-56, out of time) is caught inside and
        // thrown again after: thrown inside XCTExpectFailure's block, XCTest
        // records it as a failure before the caller can try the pass again.
        var thrown: (any Error)?
        XCTExpectFailure("CI's runner stalled Xcode's screenshot, so the pass runs again", options: options) {
            do {
                try app.performAccessibilityAudit(for: types, handler)
            } catch {
                thrown = error
            }
        }
        if let thrown { throw thrown }
        return !stalled.happened
    }

    private static func seconds(since start: Date) -> String {
        String(format: "%.1f s", Date().timeIntervalSince(start))
    }

    /// An audit that times out carries on in Vela: the clipped-text and
    /// Dynamic Type checks go on through every text size, long after the
    /// test gave up on them. A pass started then measures a screen still
    /// changing size (on CI, the contrast check failed the palette's rows,
    /// measured mid-change). Vela answers nothing else until the audit is
    /// done, so a snapshot of it waits for that.
    private func waitForTheTimedOutAudit(_ name: String) {
        let start = Date()
        for _ in 1...4 {
            let asked = Date()
            _ = try? app.snapshot()
            if Date().timeIntervalSince(asked) < 2 { break }
        }
        print("Accessibility audit, \(name): waited \(Self.seconds(since: start)) for the timed-out audit to finish")
        settle()
    }

    /// Waits out an animation (a sheet coming up, a panel sliding in): the
    /// audit reads the screen as it is, and text half-way through a fade
    /// reads as too faint.
    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }

    /// Audits a Settings pane as it opens. The whole pane is checked for
    /// labels, traits and tap targets, below the screen's edge too; what's
    /// on screen is also checked for contrast and clipped text. (Not
    /// scrolled further down and audited again: the audit then reads its
    /// elements where they were before the scroll, measuring the wrong part
    /// of the screen, and reports them again.)
    ///
    /// Over Libera.Chat's console, not #vela: the clipped-text and Dynamic
    /// Type checks lay out the window behind the sheet again at each of the
    /// 12 text sizes they try, and #vela's previews and media made that a
    /// third of Settings → Messages' time, past what CI's runner allows.
    /// Behind the sheet, nothing of it is audited here; the conversation's
    /// own audits check it.
    private func auditSettingsPane(_ id: String, title: String, largestText: Bool = false) {
        launch(["--select", "Libera.Chat/*", "--settings-pane", id], largestText: largestText, waitForComposer: false)
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "Settings → \(title)")
        audit("settings \(id)")
    }

    // MARK: The conversation

    func testTheConversation() {
        launch()
        audit("conversation")
    }

    func testTheConversationAtTheLargestTextSize() {
        launch(largestText: true)
        audit("conversation, largest text")
    }

    // MARK: Tiles

    /// On iPad, three tiles side by side, the middle one active and one
    /// empty; on iPhone, two, #swift active below #vela: each tile a group
    /// named for its conversation, the dividers adjustable.
    func testTiles() throws {
        if UIDevice.current.userInterfaceIdiom == .pad {
            launch(["--tile", "#vela", "--tile", "#swift", "--tile", "empty", "--active-tile", "2"])
        } else {
            launch(["--tile", "#vela", "--tile", "#swift", "--active-tile", "2"])
        }
        audit("tiles")
    }

    /// iPhone: an empty tile, Choose a Conversation, below #vela (the
    /// iPad's is in `testTiles`).
    func testAnEmptyTile() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's is in testTiles")
        launch(["--tile", "#vela", "--tile", "empty", "--active-tile", "1"])
        XCTAssertTrue(app.staticTexts["Choose a Conversation"].waitForExistence(timeout: 10), "the empty tile")
        audit("empty tile")
    }

    /// At the largest text size the tiles don't fit side by side, nor on
    /// iPhone one above the other: they fold to the active one, with "1 of
    /// 2" in its header.
    func testTilesAtTheLargestTextSize() throws {
        launch(["--tile", "#vela", "--tile", "#swift"], largestText: true)
        audit("tiles, largest text")
    }

    /// On iPad the member list starts hidden at the largest text size, where
    /// it has no room beside the sidebar and a readable conversation
    /// (`PaneDefaults`). With Keep Both Open (`navigation.whenNoRoom`), as
    /// someone may have it, both lists are beside the conversation. On
    /// iPhone the member list is a panel, audited on its own
    /// (`testTheMemberPanel`). Both with the window sizes off
    /// (`--window-sizes off`): on, at this size every iPad window is
    /// Narrow, with panels, as on iPhone.
    func testBothListsAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only: on iPhone the member list is a panel")
        launch(["--set", "memberList.visible=true", "--set", "navigation.whenNoRoom=keepBoth", "--window-sizes", "off"], largestText: true)
        XCTAssertTrue(app.sliders["Sidebar width"].waitForExistence(timeout: 10), "the sidebar")
        audit("conversation, member list, largest text")
    }

    /// Making room for the conversation, the iPad's way, a member list shown
    /// at the largest text size steps the sidebar back to its rail under
    /// the conversation, its covered rows out of VoiceOver's reach.
    func testTheSidebarSteppedBackAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only: on iPhone the member list is a panel")
        launch(["--set", "memberList.visible=true", "--window-sizes", "off"], largestText: true)
        XCTAssertTrue(app.buttons["Show Sidebar"].waitForExistence(timeout: 10), "the sidebar stepped back")
        audit("conversation, member list, sidebar stepped back, largest text")
    }

    // MARK: Tabs and Focus

    /// The conversation without a sidebar: tabs at the top, tabs in the
    /// title bar and Focus, each with the header's Settings gear, and the
    /// tab rows' buttons (+, All Conversations, the network row's +).
    func testTheConversationWithTabsOnTop() {
        launch(["--layout", "tabsOnTop"])
        audit("conversation, tabs on top")
    }

    func testTheConversationWithTabsOnTopAtTheLargestTextSize() {
        launch(["--layout", "tabsOnTop"], largestText: true)
        audit("conversation, tabs on top, largest text")
    }

    func testTheConversationWithTabsInTheTitleBar() {
        launch(["--layout", "tabsInTitleBar"])
        audit("conversation, tabs in the title bar")
    }

    func testTheConversationInFocus() {
        launch(["--layout", "focus"])
        audit("conversation, focus")
    }

    func testTheConversationInFocusAtTheLargestTextSize() {
        launch(["--layout", "focus"], largestText: true)
        audit("conversation, focus, largest text")
    }

    // MARK: A network asking for another nickname

    /// The sheet over Libera.Chat's console (`--nick-taken`), at the
    /// largest text size: its words scroll above the form and links, which
    /// stay pinned at its foot. (The card it replaced was checked only by
    /// where things were, as its shadow's halo failed the contrast check.)
    func testTheNicknameSheetAtTheLargestTextSize() {
        launch(["--nick-taken"], largestText: true)
        XCTAssertTrue(app.staticTexts["Choose Another Nickname"].waitForExistence(timeout: 20), "the sheet")
        XCTAssertTrue(app.buttons["Connect"].isHittable, "Connect, in reach")
        audit("nickname sheet, largest text")
    }

    /// The message-history card, in the corner above the message box once
    /// the launch settles (`--history-kept`).
    func testTheHistoryCard() {
        launch(["--history-kept", "--select", "Libera.Chat/#vela"])
        XCTAssertTrue(app.staticTexts["Your Chat History Is Still Saved"].waitForExistence(timeout: 20), "the card")
        audit("history card")
    }

    /// The window size's card: Columns in a Narrow window shows Modern,
    /// and a moment later the card says so, docked above the message box
    /// (the window sizes on, the size forced to Narrow on any device). It
    /// stays for the audit, as it does with VoiceOver on.
    func testTheWindowSizeCard() {
        launch(["--window-sizes", "on", "--window-size", "narrow", "--message-style", "columns", "--size-card-stays", "--select", "Libera.Chat/#vela"])
        XCTAssertTrue(element(beginningWith: "Messages are in Modern here").waitForExistence(timeout: 20), "the card")
        XCTAssertTrue(app.buttons["Keep Columns"].exists, "Keep Columns")
        XCTAssertTrue(app.buttons["Close"].exists, "its ×")
        audit("window size card")
    }

    // MARK: Community Terms

    /// The first thing on a fresh install of an App Store build. Demo runs
    /// skip it; `--community-terms` shows it.
    func testTheCommunityTerms() {
        launch(["--community-terms"], waitForComposer: false)
        XCTAssertTrue(app.buttons["communityTermsAgree"].waitForExistence(timeout: 20), "the Community Terms")
        audit("community terms")
    }

    func testTheCommunityTermsAtTheLargestTextSize() {
        launch(["--community-terms"], largestText: true, waitForComposer: false)
        XCTAssertTrue(app.buttons["communityTermsAgree"].waitForExistence(timeout: 20), "the Community Terms")
        audit("community terms, largest text")
    }

    // MARK: Settings

    func testSettingsPresets() { auditSettingsPane("presets", title: "Presets") }
    func testSettingsAppearance() { auditSettingsPane("appearance", title: "Appearance") }
    func testSettingsLayout() { auditSettingsPane("layout", title: "Layout") }
    func testSettingsMessages() { auditSettingsPane("messages", title: "Messages") }
    func testSettingsMedia() { auditSettingsPane("media", title: "Media") }
    func testSettingsAccessibility() { auditSettingsPane("accessibility", title: "Accessibility") }
    func testSettingsNetworks() { auditSettingsPane("networks", title: "Networks") }
    func testSettingsNotifications() { auditSettingsPane("notifications", title: "Notifications") }
    func testSettingsIntelligence() { auditSettingsPane("intelligence", title: "Intelligence") }
    func testSettingsAIProviders() { auditSettingsPane("aiProviders", title: "AI Providers") }
    func testSettingsAIPrivacy() { auditSettingsPane("aiPrivacy", title: "AI Privacy") }
    func testSettingsSiriAndSpotlight() { auditSettingsPane("integrations", title: "Siri & Spotlight") }
    func testSettingsICloudSync() { auditSettingsPane("sync", title: "iCloud Sync") }
    func testSettingsAdvanced() { auditSettingsPane("advanced", title: "Advanced") }

    func testSettingsAppearanceAtTheLargestTextSize() {
        auditSettingsPane("appearance", title: "Appearance", largestText: true)
    }

    // MARK: The palette, the panels and the sheets

    func testTheCommandPalette() {
        launch(["--palette", "commands"])
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 5), "the palette")
        audit("palette", front: surface(named: "Search or Commands"))
    }

    func testTheCommandPaletteAtTheLargestTextSize() {
        launch(["--palette", "commands"], largestText: true)
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 5), "the palette")
        audit("palette, largest text", front: surface(named: "Search or Commands"))
    }

    /// Search or Commands searching messages: the magnifying glass's
    /// panel, with its field and the messages it found.
    func testSearchOrCommandsSearching() {
        launch(["--command-field", "release"])
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 5), "Search or Commands")
        XCTAssertTrue(element(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10), "a message found")
        audit("palette, searching", front: surface(named: "Search or Commands"))
    }

    func testTheSidebarPanel() {
        launch(["--panel", "sidebar"])
        XCTAssertTrue(app.buttons["Discover"].firstMatch.waitForExistence(timeout: 5), "the sidebar's panel")
        audit("sidebar panel", front: surface(named: "Sidebar"))
    }

    func testTheSidebarPanelAtTheLargestTextSize() {
        launch(["--panel", "sidebar"], largestText: true)
        XCTAssertTrue(app.buttons["Discover"].firstMatch.waitForExistence(timeout: 5), "the sidebar's panel")
        audit("sidebar panel, largest text", front: surface(named: "Sidebar"))
    }

    func testTheMemberPanel() {
        launch(["--panel", "members"])
        XCTAssertTrue(element(beginningWith: "Members of").waitForExistence(timeout: 5), "the members' panel")
        audit("member panel", front: element(beginningWith: "Members of"))
    }

    func testDiscover() {
        launch(["--discover"], waitForComposer: false)
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 20), "Discover")
        XCTAssertTrue(channel("#linux").waitForExistence(timeout: 5), "Largest on IRC")
        // As it opens, as Settings' panes are (`auditSettingsPane`).
        audit("discover")
    }

    // MARK: A first launch: the welcome screen and Quick Connect

    /// With a topic chosen: the scene and the title have slid away, the
    /// search is at the top with the topic in it, and its channels' cards
    /// are under it, on screen.
    func testTheWelcomeScreen() {
        launch(["--no-networks", "--topic", "programming"], waitForComposer: false)
        XCTAssertTrue(channel("##programming").waitForExistence(timeout: 20), "a topic's channels")
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "the search, at the top")
        audit("welcome")
    }

    func testTheWelcomeScreenAtTheLargestTextSize() {
        launch(["--no-networks"], largestText: true, waitForComposer: false)
        XCTAssertTrue(app.staticTexts["Welcome to Vela"].waitForExistence(timeout: 20), "the welcome screen")
        audit("welcome, largest text")
    }

    /// At rest, as a first launch leaves it: the scene, Choose a Nickname
    /// and Customize Appearance, the search and the topics.
    func testTheWelcomeScreenAtRest() {
        launch(["--no-networks"], waitForComposer: false)
        XCTAssertTrue(app.buttons["Customize Appearance"].waitForExistence(timeout: 20), "the welcome screen's buttons")
        audit("welcome at rest")
    }

    // MARK: The setup guide and the empty sidebar's card

    /// The first launch's Choose a Nickname, with Skip, Set Up a Bouncer…
    /// and Add a Network… beside Continue.
    private func auditChooseANickname(largestText: Bool) {
        launch(["--no-networks", "--setup-guide", "nick", "--nick-filled"], largestText: largestText, waitForComposer: false)
        XCTAssertTrue(app.buttons["Set Up a Bouncer…"].waitForExistence(timeout: 20), "Choose a Nickname")
        // In front of the welcome screen, which has its own audits.
        audit(largestText ? "choose a nickname, largest text" : "choose a nickname", front: surface(named: "Set Up Vela"))
    }

    func testChooseANickname() { auditChooseANickname(largestText: false) }
    func testChooseANicknameAtTheLargestTextSize() { auditChooseANickname(largestText: true) }

    /// The first launch's Already Use Vela?, asking, or bringing the
    /// networks from an iCloud that hasn't answered yet (its spinner, and
    /// Sync with iCloud dimmed).
    private func auditAlreadyUseVela(bringing: Bool, largestText: Bool) {
        let arguments = ["--no-networks", "--setup-guide", "sync"] + (bringing ? ["--icloud-slow", "--icloud-sync"] : [])
        launch(arguments, largestText: largestText, waitForComposer: false)
        XCTAssertTrue(app.buttons["Set Up This iPhone"].waitForExistence(timeout: 20), "Already Use Vela?")
        if bringing {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Bringing your networks from iCloud")).firstMatch.waitForExistence(timeout: 10), "bringing")
        }
        let screen = (bringing ? "already use vela, bringing" : "already use vela") + (largestText ? ", largest text" : "")
        audit(screen, front: surface(named: "Set Up Vela"))
    }

    func testAlreadyUseVela() { auditAlreadyUseVela(bringing: false, largestText: false) }
    func testAlreadyUseVelaAtTheLargestTextSize() { auditAlreadyUseVela(bringing: false, largestText: true) }
    func testAlreadyUseVelaBringing() { auditAlreadyUseVela(bringing: true, largestText: false) }

    /// A page of Customize Appearance, opened as it opens from the welcome
    /// screen (`--setup-guide <page>`).
    private func auditAppearancePage(_ page: String, title: String, largestText: Bool) {
        launch(["--no-networks", "--setup-guide", page], largestText: largestText, waitForComposer: false)
        XCTAssertTrue(element(beginningWith: title).waitForExistence(timeout: 20), title)
        audit(largestText ? "customize \(page), largest text" : "customize \(page)", front: surface(named: "Set Up Vela"))
    }

    func testCustomizeAppearanceTheme() { auditAppearancePage("theme", title: "Choose a Theme", largestText: false) }
    func testCustomizeAppearanceLayout() { auditAppearancePage("layout", title: "Choose a Layout", largestText: false) }
    func testCustomizeAppearanceText() { auditAppearancePage("text", title: "Text and Spacing", largestText: false) }
    func testCustomizeAppearanceSidebar() { auditAppearancePage("sidebar", title: "Sidebar and Panels", largestText: false) }
    func testCustomizeAppearanceThemeAtTheLargestTextSize() { auditAppearancePage("theme", title: "Choose a Theme", largestText: true) }
    func testCustomizeAppearanceLayoutAtTheLargestTextSize() { auditAppearancePage("layout", title: "Choose a Layout", largestText: true) }
    func testCustomizeAppearanceTextAtTheLargestTextSize() { auditAppearancePage("text", title: "Text and Spacing", largestText: true) }
    func testCustomizeAppearanceSidebarAtTheLargestTextSize() { auditAppearancePage("sidebar", title: "Sidebar and Panels", largestText: true) }

    /// The sidebar's panel with no networks: No networks yet, Set Up Vela,
    /// Find Channels and Add a Network or Bouncer….
    private func auditEmptySidebarCard(largestText: Bool) {
        launch(["--no-networks", "--panel", "sidebar"], largestText: largestText, waitForComposer: false)
        XCTAssertTrue(app.staticTexts["No networks yet"].waitForExistence(timeout: 20), "the card")
        audit(largestText ? "empty sidebar card, largest text" : "empty sidebar card", front: surface(named: "Sidebar"))
    }

    func testTheEmptySidebarCard() { auditEmptySidebarCard(largestText: false) }
    func testTheEmptySidebarCardAtTheLargestTextSize() { auditEmptySidebarCard(largestText: true) }

    /// With its "I have an account" login open (`--quick-connect-login`):
    /// all of Quick Connect, and the login's fields. In front of the
    /// welcome screen, which has its own audit.
    func testQuickConnect() {
        launch(["--no-networks", "--quick-connect", "##programming", "--quick-connect-login"], waitForComposer: false)
        XCTAssertTrue(element(beginningWith: "Join ##programming on Libera.Chat").waitForExistence(timeout: 20), "Quick Connect")
        XCTAssertTrue(app.secureTextFields["Password"].waitForExistence(timeout: 5), "the login, open")
        audit("quick connect, login open", front: app.otherElements["quickConnect"])
    }

    func testQuickConnectAtTheLargestTextSize() {
        launch(["--no-networks", "--quick-connect", "##programming", "--quick-connect-login"], largestText: true, waitForComposer: false)
        XCTAssertTrue(element(beginningWith: "Join ##programming on Libera.Chat").waitForExistence(timeout: 20), "Quick Connect")
        XCTAssertTrue(app.secureTextFields["Password"].waitForExistence(timeout: 5), "the login, open")
        audit("quick connect, login open, largest text", front: app.otherElements["quickConnect"])
    }

    /// Quick Connect from a channel link to a server Vela doesn't know: it
    /// says so, with the address, a line the other Quick Connects don't
    /// have. Opened the way a link is (`--open-url`).
    func testQuickConnectFromALinkToAnUnknownServer() {
        launch(["--no-networks", "--open-url", "https://velairc.app/join/?server=irc.example.org:7000&channel=%23vela"], waitForComposer: false)
        XCTAssertTrue(element(beginningWith: "Join #vela on irc.example.org").waitForExistence(timeout: 20), "Quick Connect")
        XCTAssertTrue(app.descendants(matching: .any)["quickConnectUnknownServer"].waitForExistence(timeout: 5), "the unknown server, said")
        audit("quick connect, unknown server", front: app.otherElements["quickConnect"])
    }

    func testFindChannels() {
        launch(["--find-channels"], waitForComposer: false)
        XCTAssertTrue(app.staticTexts["Find Channels"].waitForExistence(timeout: 20), "Find Channels")
        XCTAssertTrue(channel("#linux").waitForExistence(timeout: 5), "the busiest on your networks")
        audit("find channels")
    }

    func testARecap() {
        launch(["--recap"], waitForComposer: false)
        XCTAssertTrue(app.staticTexts["Recap of #vela"].firstMatch.waitForExistence(timeout: 20), "the Recap sheet")
        audit("recap")
    }

    func testTheEmojiPicker() {
        launch()
        openTheEmojiPicker()
        audit("emoji picker", front: app.popovers.firstMatch)
    }

    func testTheEmojiPickerAtTheLargestTextSize() {
        launch(largestText: true)
        openTheEmojiPicker()
        audit("emoji picker, largest text", front: app.popovers.firstMatch)
    }

    /// The picker on its Emoji tab: GIFs need the network and an API key.
    private func openTheEmojiPicker() {
        let button = app.buttons["Emoji and GIFs"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the picker's button")
        button.tap()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] 'Search'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "the picker's search field")
    }
}

/// What an audit found: the issue, and its element as it was when found,
/// read once (each read of an element asks the app again).
@MainActor
struct AuditFinding {
    let type: XCUIAccessibilityAuditType
    let compactDescription: String
    let detailedDescription: String
    /// The audit's name for the screen ("settings advanced").
    let screen: String
    /// Nil when the issue names no element the test can reach.
    let element: (any XCUIElementSnapshot)?
    /// The panel, palette or popover in front, if one was.
    let front: FrontSurface?
    /// The app's navigation bars: their titles and where they were (read
    /// only for a text, which an exemption may place in one).
    let navigationBars: [(title: String, frame: CGRect)]
    /// The app's frame: the screen.
    let screenFrame: CGRect
    /// The app's scroll views: where each shows its content, and what's in
    /// it (read only for a text, which may be scrolled out of one).
    let scrollViews: [FrontSurface]

    init(_ issue: XCUIAccessibilityAuditIssue, screen: String, front: FrontSurface?, in app: XCUIApplication) {
        type = issue.auditType
        compactDescription = issue.compactDescription
        detailedDescription = issue.detailedDescription
        self.screen = screen
        self.front = front
        let element = try? issue.element?.snapshot()
        self.element = element
        navigationBars = element?.elementType == .staticText
            ? app.navigationBars.allElementsBoundByIndex.map { ($0.identifier, $0.frame) }
            : []
        screenFrame = app.frame
        scrollViews = element?.elementType == .staticText
            ? app.scrollViews.allElementsBoundByIndex.compactMap { view in (try? view.snapshot()).map { FrontSurface($0, element: view) } }
            : []
    }

    var label: String { element?.label ?? "" }
    var elementType: XCUIElement.ElementType? { element?.elementType }
    var frame: CGRect { element?.frame ?? .null }

    /// The element is a navigation bar's title: UIKit's, not Vela's.
    var isNavigationBarTitle: Bool {
        elementType == .staticText && navigationBars.contains { $0.title == label && $0.frame.contains(frame) }
    }

    /// Something is in front (a panel, the palette, a popover) and the
    /// element isn't in it, or not all of it is on show: behind it, or
    /// scrolled out of its view.
    var isOutsideTheFront: Bool {
        guard let front, element != nil else { return false }
        return !front.frame.contains(frame) || !front.holds(label: label, frame: frame)
    }

    /// A text partly hidden: running off the top or bottom of the screen
    /// (a message scrolled under the status bar), or across the bottom
    /// edge of a navigation bar (scrolled under it). Text wholly inside a
    /// bar, like the conversation's own title, doesn't count.
    var isPartlyHidden: Bool {
        guard element != nil, elementType == .staticText, !frame.isNull else { return false }
        if !screenFrame.isEmpty && (frame.minY < screenFrame.minY || frame.maxY > screenFrame.maxY) { return true }
        return navigationBars.contains { bar in frame.minY < bar.frame.maxY && frame.maxY > bar.frame.maxY }
    }

    /// A text in a scroll view that isn't all in view: scrolled past the
    /// view's edge, where what's beside the view (Find Channels' footer)
    /// is drawn over it.
    var isScrolledOutOfItsView: Bool {
        guard element != nil, elementType == .staticText, !frame.isNull else { return false }
        return scrollViews.contains { view in view.holds(label: label, frame: frame) && !view.frame.contains(frame) }
    }

    /// The label is emoji only: color pictures drawn as text.
    var isEmoji: Bool {
        !label.isEmpty && label.unicodeScalars.allSatisfy { scalar in
            scalar.properties.isEmojiPresentation || scalar.properties.isVariationSelector || scalar.value == 0x200D
                || (0x1F3FB...0x1F3FF).contains(scalar.value)
        }
    }

    var summary: String {
        var text = "[\(Self.name(of: type))] \(compactDescription) (\(detailedDescription))"
        if let element {
            text += " — element type \(element.elementType.rawValue), label \"\(element.label)\", identifier \"\(element.identifier)\", frame \(element.frame)"
        } else {
            text += " — no element"
        }
        return text
    }

    /// The checks in a pass, by name: "contrast", "element detection, hit
    /// region"; "others" for the rest of `.all`.
    static func names(of types: XCUIAccessibilityAuditType) -> String {
        let each: [XCUIAccessibilityAuditType] = [.elementDetection, .hitRegion, .sufficientElementDescription, .trait, .textClipped, .contrast, .dynamicType]
        var names = each.filter { types.contains($0) }.map { name(of: $0) }
        if !types.subtracting(XCUIAccessibilityAuditType(each)).isEmpty { names.append("others") }
        return names.joined(separator: ", ")
    }

    static func name(of type: XCUIAccessibilityAuditType) -> String {
        switch type {
        case .contrast: "contrast"
        case .elementDetection: "element detection"
        case .hitRegion: "hit region"
        case .sufficientElementDescription: "element description"
        case .dynamicType: "Dynamic Type"
        case .textClipped: "text clipped"
        case .trait: "trait"
        default: "type \(type.rawValue)"
        }
    }
}

/// A panel, the palette or a popover in front of the conversation, or a
/// sheet over a screen: where it is and what's in it, read once.
@MainActor
struct FrontSurface {
    let frame: CGRect
    private let elements: [(label: String, frame: CGRect)]
    private let element: XCUIElement

    init(_ snapshot: any XCUIElementSnapshot, element: XCUIElement) {
        self.element = element
        frame = snapshot.frame
        var found: [(label: String, frame: CGRect)] = []
        var queue = [snapshot]
        while let next = queue.popLast() {
            found.append((next.label, next.frame))
            queue.append(contentsOf: next.children)
        }
        elements = found
    }

    /// Whether it's still there (asks the app).
    var isShowing: Bool { element.exists }

    /// Whether an element with this label and frame is in it.
    func holds(label: String, frame: CGRect) -> Bool {
        elements.contains { element in
            element.label == label
                && abs(element.frame.minX - frame.minX) < 1 && abs(element.frame.minY - frame.minY) < 1
                && abs(element.frame.width - frame.width) < 1 && abs(element.frame.height - frame.height) < 1
        }
    }
}

/// An issue the audit finds that isn't Vela's to fix, or isn't an issue:
/// one kind of issue on one element (or one kind of element in one place),
/// with the reason. Never a whole kind of issue everywhere.
@MainActor
struct AuditExemption {
    let type: XCUIAccessibilityAuditType
    let reason: String
    let matches: (AuditFinding) -> Bool

    func covers(_ finding: AuditFinding) -> Bool {
        finding.type == type && matches(finding)
    }

    /// The names of Settings → Presets' choices, on Appearance's cards.
    private static let presetNames: Set<String> = [
        "Sidebar", "Tabs on Top", "Tabs in Title Bar", "Focus",
        "Modern", "Classic IRC", "Columns", "Custom", "Compact", "Standard", "Comfortable",
    ]

    /// The demo's networks, as the sidebar's headers write them.
    private static let networkHeaders: Set<String> = ["LIBERA.CHAT", "OFTC", "ERGO TESTNET"]

    /// An iPad: the sidebar and the member list beside every screen, and
    /// sheets as cards in the middle of it.
    private static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    /// The screens audited over a sheet, which on iPad is a card with the
    /// window around it in view.
    private static func isSheet(_ screen: String) -> Bool {
        screen.hasPrefix("settings ") || screen.hasPrefix("quick connect") || screen.hasPrefix("nickname sheet")
            || ["recap", "find channels"].contains(screen)
    }

    static let all: [AuditExemption] = [
        AuditExemption(
            type: .contrast,
            reason: "A navigation bar's title is UIKit's, drawn on Liquid Glass; the audit reads its color off the glass and fails a title that's white on near-black"
        ) { $0.isNavigationBarTitle },
        AuditExemption(
            type: .contrast,
            reason: "Dimmed because it's switched off (iCloud Sync's choices while sync is off): WCAG doesn't hold inactive controls and their text to contrast"
        ) { $0.element?.isEnabled == false },
        AuditExemption(
            type: .contrast,
            reason: "An emoji (a reaction's): a color picture drawn as text, with no one text color for the audit to measure"
        ) { $0.isEmoji },
        AuditExemption(
            type: .contrast,
            reason: "A direct message's avatar in the sidebar (its panel on iPhone; on iPad the sidebar beside every screen): the nick's initial on the nick's color, decoration hidden from VoiceOver beside the nick, which the row reads"
        ) { finding in
            (finding.screen.hasPrefix("sidebar panel") || (isPad && finding.frame.minX < 40))
                && finding.elementType == .staticText && finding.label.count == 1 && finding.label.first?.isLetter == true
                && finding.frame.width <= 20 && finding.frame.height <= 20
        },
        AuditExemption(
            type: .contrast,
            reason: "A tile on the rail, the strip a sidebar steps back to (a network's initial, a channel's two letters, a conversation's picture, an unread count): rail.foreground on its tile, about 7.9:1 in Vela Night High Contrast (railBadgeForeground on railBadgeBackground for a count), as ThemeAudit checks; the audit takes the tile and the rail around it, about 1.1:1 to each other, for the element's colors. The tiles' contrast is the collapsed rail's, unchanged"
        ) { finding in
            isPad && finding.screen.contains("sidebar stepped back") && finding.elementType == .staticText
                && finding.frame.maxX <= 64 && (1...3).contains(finding.label.count)
        },
        AuditExemption(
            type: .textClipped,
            reason: "The sidebar stepped back for the member list: where a smaller text size leaves room for a readable conversation beside both lists, the sidebar comes forward and the conversation narrows, so the audit, changing the size in place, predicts text clipped in a layout that isn't the one on screen. The same conversation and member list at the largest size have their own audit (\"conversation, member list, largest text\"), and LargeTextTests shows the strip whole"
        ) { $0.screen.contains("sidebar stepped back") },
        AuditExemption(
            type: .contrast,
            reason: "A channel's tile in Find Channels' rows (ChannelTile): its initials on its color, about 5:1, decoration hidden from VoiceOver beside the channel's name, which the row reads; the audit measures the initials' thin edges"
        ) { finding in
            finding.screen == "find channels" && finding.elementType == .staticText
                && (1...2).contains(finding.label.count) && finding.label.allSatisfy(\.isLetter)
                && finding.frame.width <= 50 && abs(finding.frame.width - finding.frame.height) < 1
        },
        AuditExemption(
            type: .contrast,
            reason: "The sidebar's and the member list's width dividers (sliders to VoiceOver): a 2-point line (pane.divider, 5.3:1 or more against both panes in Vela Night High Contrast, past WCAG's 3:1 for a control) between two near-black panes; the audit takes the panes on either side, about 1.1:1 to each other, for the element's colors"
        ) { $0.elementType == .slider && ["Sidebar width", "Member list width"].contains($0.label) },
        AuditExemption(
            type: .contrast,
            reason: "A network's header in the sidebar: the audit takes the whole row (its status dot, its empty space) for the text, and fails a header that's 7.2:1 (sidebar.headerForeground) or 4.7:1 offline (sidebar.disconnectedForeground) on sidebar.background in Vela Night High Contrast, as ThemeAudit checks"
        ) { $0.screen.hasPrefix("sidebar panel") && networkHeaders.contains($0.label) && $0.frame.height >= 40 },
        AuditExemption(
            type: .contrast,
            reason: "A preset's card in Appearance or on Customize Appearance's pages, its picture and name one element: the audit measures the picture's pale bars on its dark ground as the name's colors"
        ) { finding in
            (finding.screen.hasPrefix("settings appearance") || finding.screen.hasPrefix("customize"))
                && presetNames.contains(finding.label) && finding.frame.height >= 40
        },
        AuditExemption(
            type: .dynamicType,
            reason: "Customize Appearance's pages, which take their sizes from the text size as Vela lays the guide out again for a new one (it's built again for each size); the audit, changing the size in place, calls their text unsupported, yet at the largest size (each page's largest-text audit here) every text is grown and whole"
        ) { $0.screen.hasPrefix("customize") },
        AuditExemption(
            type: .textClipped,
            reason: "A preset's name in its card on Choose a Layout, sized for the text size as the page is laid out: the audit predicts it clipped at a size it isn't laid out for; at the largest size (the page's own largest-text audit) the cards are laid out again, and the names are whole"
        ) { $0.screen == "customize layout" && $0.elementType == .staticText },
        AuditExemption(
            type: .textClipped,
            reason: "Customize Appearance's text on iPad (a page's subtitle, the preview's lines), in the window Vela lays out again for a new text size: the audit, changing the size in place, predicts it clipped at a size it isn't laid out for; laid out at the largest size (each page's largest-text audit and its screenshot) it wraps, whole"
        ) { isPad && $0.screen.hasPrefix("customize") && $0.elementType == .staticText },
        // After the ones above, which name what they excuse more closely.
        AuditExemption(
            type: .contrast,
            reason: "A message scrolled partly under the status bar or a navigation bar, or off the screen: the audit measures it against the bar's glass (or nothing) over it; whole on screen, the same text is checked"
        ) { $0.isPartlyHidden },
        AuditExemption(
            type: .contrast,
            reason: "A text scrolled past the edge of its list (a channel's people, under Find Channels' footer): the audit measures it against what's drawn there; scrolled into view, the same text is checked"
        ) { $0.isScrolledOutOfItsView },
        AuditExemption(
            type: .contrast,
            reason: "Behind the panel, palette, popover or sheet in front (the conversation, dimmed and hidden from VoiceOver under a panel; the welcome screen under Quick Connect), or scrolled out of its view: the audit measures it against what covers it; the screen's own audit checks it uncovered"
        ) { $0.isOutsideTheFront },
        AuditExemption(
            type: .dynamicType,
            reason: "The palette's own text field: its font and height come from the text size each time Vela lays the window out, which it does again for a new size (LargeTextTests shows it grown); the audit changes the size in place and reads UIKit's adjustsFontForContentSizeCategory, which is off"
        ) { $0.screen.hasPrefix("palette") && ["Command Palette", "Search or Commands"].contains($0.label) && $0.elementType == .textField },
        AuditExemption(
            type: .textClipped,
            reason: "The palette's own text field, sized for the text size each time Vela lays the window out (as above); the audit predicts it clipped at a size it isn't laid out for"
        ) { $0.screen.hasPrefix("palette") && ["Command Palette", "Search or Commands"].contains($0.label) && $0.elementType == .textField },
        AuditExemption(
            type: .dynamicType,
            reason: "The palette's rows, which take their sizes from the text size as Vela lays the window out again for a new one; the audit, changing the size in place, calls them partly unsupported, yet at the largest size (the largest-text palette audit here, LargeTextTests) every row's text is grown and whole"
        ) { $0.screen.hasPrefix("palette") && $0.compactDescription.contains("partially") && $0.elementType == .staticText },
        AuditExemption(
            type: .textClipped,
            reason: "A message search result's text and its place, one line each at the standard text sizes, as a list of messages found shows them (Mail's, Messages'), ending in …: VoiceOver reads each result whole (its row's label: who, the whole message, where and when), and at the accessibility text sizes they wrap"
        ) { $0.screen == "palette, searching" && $0.elementType == .staticText },
        AuditExemption(
            type: .elementDetection,
            reason: "Text the audit can't name an element for, where text is drawn inside elements that read it: each palette row is one element whose label reads its name, summary, state and spoken shortcut (the keycaps are hidden)"
        ) { $0.screen.hasPrefix("palette") && $0.element == nil },
        AuditExemption(
            type: .textClipped,
            reason: "Text the audit can't name an element for in the palette's rows on iPad (each row is one element, as above), sized for the text size as Vela lays the window out again for a new one: the audit predicts it clipped at a size it isn't laid out for; at the accessibility sizes the rows put their state and keycaps under the summary, and the largest-text palette audit here finds nothing"
        ) { isPad && $0.screen.hasPrefix("palette") && $0.element == nil },
        AuditExemption(
            type: .elementDetection,
            reason: "Text the audit can't name an element for in the emoji picker: the emoji in its grid, drawn as text, are buttons named for what they show (\"thumbs up\"), not for the glyph"
        ) { $0.screen.hasPrefix("emoji picker") && $0.element == nil },
        AuditExemption(
            type: .textClipped,
            reason: "Text the audit can't name an element for in the emoji picker: the grid's last row, cut by the bottom of its scroll view, with more below it"
        ) { $0.screen.hasPrefix("emoji picker") && $0.element == nil },
        AuditExemption(
            type: .elementDetection,
            reason: "Text the audit can't name an element for on the welcome screen's channel cards: each card's tile, the channel's initials on its color (ChannelTile), decoration hidden from VoiceOver beside the channel's name, which the card reads; one finding per card on screen"
        ) { $0.screen.hasPrefix("welcome") && $0.element == nil },
        AuditExemption(
            type: .elementDetection,
            reason: "Text the audit can't name an element for in Appearance, and on Customize Appearance's Layout and Text pages (Set Up Vela), which have the same rows: the presets' pictures, which draw a window's text as bars, hidden from VoiceOver inside cards named for the preset, and on iPad the preview's picture of the window, inside the element named \"Preview of Vela with your choices\""
        ) { finding in
            finding.element == nil
                && ["settings appearance", "customize layout", "customize text"].contains(where: { finding.screen.hasPrefix($0) })
        },
        AuditExemption(
            type: .elementDetection,
            reason: "Text the audit can't name an element for on Customize Appearance's Layout page on iPhone: under Window Layout's pictures, \"Tabs on Top\" and \"Tabs in Title Bar\", a few points apart on one line, which the audit reads as one line across two buttons, each named for its own (hiding either name clears it). While the welcome screen beneath the guide was still in the audit's tree (an `.accessibilityHidden(false)` under the guide's hide put it back there, though VoiceOver never read it), its search field, behind that line, took the finding"
        ) { !isPad && $0.screen == "customize layout" && $0.element == nil },
        AuditExemption(
            type: .textClipped,
            reason: "Text the audit can't name an element for on Customize Appearance's pages on iPad: on Choose a Layout the same pictures, their bars read as text, which keep their size; on every page, now and then, the subtitle and the preview's lines excused above, which the audit reports again without naming them"
        ) { isPad && $0.screen.hasPrefix("customize") && $0.element == nil },
        AuditExemption(
            type: .elementDetection,
            reason: "On iPad a sheet (Settings, a Recap, Find Channels, Quick Connect, Choose Another Nickname) is a card in the middle of the screen, with the window around it in view, as iPadOS draws it; while it's up the window is out of VoiceOver's reach, as a modal sheet's is, and the audit's text recognition reads the window's text there (the sidebar, the conversation's lines, its title) and finds no element for it. The window's own audits check it uncovered, and on iPhone, where these sheets cover the screen, the same audits check their text with nothing behind it"
        ) { isPad && isSheet($0.screen) && $0.element == nil },
        AuditExemption(
            type: .hitRegion,
            reason: "Text you can select (iOS 26 counts a long press to select as a control): a line of text, as tall as its text, which WCAG's target size leaves out; here Settings → Accessibility's \"In place of …\" and a Recap's place and span"
        ) { finding in
            finding.elementType == .staticText
                && ((finding.screen.hasPrefix("settings accessibility") && finding.label.hasPrefix("In place of "))
                    || (finding.screen == "recap" && finding.label.contains(" · ")))
        },
        AuditExemption(
            type: .hitRegion,
            reason: "A link in a sentence, \"erkstats.info\" in Discover's line under its search (on the welcome screen too), which makes the sentence a control: WCAG's target size leaves out a link in a sentence, its height set by the line's; on iPad the sentence is one line, 18 points tall (on iPhone it wraps to three)"
        ) { $0.elementType == .staticText && $0.label.hasPrefix("Channels across IRC, counted by erkstats.info") },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "A network's name as its people write it; the audit takes \"Libera.Chat\" for a file name"
        ) { $0.label == "Libera.Chat" },
    ]
}

/// Whether a pass's screenshot timed out, set from XCTest's issue matcher.
private final class StalledScreenshot: @unchecked Sendable {
    var happened = false
}

/// What a try right after a timed-out one found, held for a second look.
private final class HeldFindings: @unchecked Sendable {
    var summaries: [String] = []
}
