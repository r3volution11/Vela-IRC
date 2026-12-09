// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// CI ONLY. These tests run on GitHub's macOS runner (the "Mac
// accessibility audit" job in .github/workflows/ci.yml), never on a Mac
// someone is working at. A Mac UI test launches Vela and brings it to the
// front, then types and clicks in it: it takes the keyboard and the mouse
// from whatever you're doing for as long as it runs. That's why this
// target has its own scheme, Vela-macOS-UITests, kept out of the Vela
// scheme's tests: `xcodebuild test -scheme Vela` never runs it. Building
// it is fine (`xcodebuild build-for-testing -scheme Vela-macOS-UITests
// -destination 'platform=macOS'`); don't run `xcodebuild test` with it.
// To try a change, push it to a branch and let CI run it, or run it in a
// virtual Mac (`xcodebuild test-without-building -xctestrun …` there).

import XCTest

/// Apple's accessibility audit (`performAccessibilityAudit`) over Vela on
/// the Mac: the main window, every Settings pane, the palette and the
/// emoji picker. The audit finds what VoiceOver, Voice Control and Full
/// Keyboard Access trip over: elements with no label or no role, controls
/// that can't be pressed without a click, text too faint to read.
///
/// An issue fails the test unless `AuditExemption.all` excuses it: each
/// exemption names one kind of issue on one element, with the reason it
/// isn't Vela's to fix. iPhone's audits are in Vela-iOSUITests.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private var app: XCUIApplication!

    /// Settings' panes, by the title of their item in Settings' sidebar.
    private static let settingsPanes = [
        "Presets", "Appearance", "Layout", "Messages", "Media", "Accessibility",
        "Networks", "Notifications", "Intelligence", "AI Providers", "AI Privacy",
        "Integrations", "iCloud Sync", "Updates", "Advanced",
    ]

    /// With Increase Contrast, as someone who needs the contrast has it:
    /// the high-contrast partner of the theme stands in (Vela Night High
    /// Contrast for the demo's Vela Night). That's where every text is held
    /// to WCAG's contrast, as Apple's audit checks it. The other themes
    /// keep secondary text at 3:1 and dim text (timestamps, placeholders)
    /// at 2.5:1 on purpose, which `ThemeAudit` checks for every built-in
    /// theme in VelaThemeTests. Nothing else the audit checks depends on
    /// the theme.
    private static let increaseContrast = ["--set", "appearance.increaseContrast=always"]

    private func launch(_ arguments: [String] = [], waitForComposer: Bool = true) {
        // Every issue an audit finds is reported, not just the first.
        continueAfterFailure = true
        let app = XCUIApplication()
        // Demo mode: its own networks, settings and themes, offline, never
        // the runner's (or anyone's) real ones. No restored windows.
        app.launchArguments = ["--demo", "-ApplePersistenceIgnoreState", "YES"] + Self.increaseContrast + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 30), "the main window")
        if waitForComposer {
            XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 30), "the conversation")
        }
    }

    private func element(beginningWith prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Waits out an animation (a window or popover coming up): the audit
    /// reads the screen as it is, and text half-way through a fade reads as
    /// too faint.
    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }

    /// Audits what's on screen now. Issues `AuditExemption.all` excuses are
    /// logged, not failed.
    private func audit(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        settle()
        let app = app!
        let handler: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            let finding = AuditFinding(issue, screen: name, in: app)
            if let exemption = AuditExemption.all.first(where: { $0.covers(finding) }) {
                print("Accessibility audit, \(name): excused \(finding.summary): \(exemption.reason)")
                return true
            }
            print("Accessibility audit, \(name): ISSUE \(finding.summary)")
            return false
        }
        // Contrast on its own, second: an element drawn again while it's
        // checked is a new one, which an issue found before can no longer
        // name.
        for types in [XCUIAccessibilityAuditType.all.subtracting(.contrast), .contrast] {
            do {
                try app.performAccessibilityAudit(for: types, handler)
            } catch {
                XCTFail("The audit of \(name) didn't run: \(error)", file: file, line: line)
            }
        }
    }

    func testTheMainWindow() {
        launch()
        audit("main window")
    }

    /// Settings (⌘,), a pane at a time from its sidebar, with the main
    /// window closed: the audit takes in every window, and the main
    /// window's own test audits it in front, not inactive behind Settings.
    func testSettings() {
        launch()
        let main = app.windows.firstMatch
        main.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(main.waitForNonExistence(timeout: 10), "the main window closed")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows.matching(NSPredicate(format: "title ENDSWITH 'Vela Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "the Settings window")
        for pane in Self.settingsPanes {
            let item = settings.buttons[pane].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "\(pane) in Settings' sidebar")
            item.click()
            let window = app.windows.matching(NSPredicate(format: "title == %@", "\(pane) — Vela Settings")).firstMatch
            XCTAssertTrue(window.waitForExistence(timeout: 5), "Settings → \(pane)")
            audit("settings \(pane)")
        }
    }

    func testTheCommandPalette() {
        launch(["--palette", "commands"], waitForComposer: false)
        XCTAssertTrue(element(beginningWith: "Command Palette").waitForExistence(timeout: 10), "the palette")
        audit("palette")
    }

    /// The picker on its Emoji tab: GIFs need the network and an API key.
    func testTheEmojiPicker() {
        launch()
        let button = app.buttons.matching(NSPredicate(format: "label == 'Emoji and GIFs' OR label == 'Emoji'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the picker's button")
        button.click()
        XCTAssertTrue(element(beginningWith: "Search emoji").waitForExistence(timeout: 10), "the picker")
        audit("emoji picker")
    }
}

/// What an audit found: the issue, and its element as it was when found,
/// read once (each read of an element asks the app again).
@MainActor
struct AuditFinding {
    let type: XCUIAccessibilityAuditType
    let compactDescription: String
    let detailedDescription: String
    /// The audit's name for the screen ("settings Layout").
    let screen: String
    /// Nil when the issue names no element the test can reach.
    let element: (any XCUIElementSnapshot)?
    /// Where the app's windows and popovers were (read only for an issue
    /// with an element, which an exemption may place).
    let windows: [CGRect]
    let popovers: [CGRect]

    init(_ issue: XCUIAccessibilityAuditIssue, screen: String, in app: XCUIApplication) {
        type = issue.auditType
        compactDescription = issue.compactDescription
        detailedDescription = issue.detailedDescription
        self.screen = screen
        let element = try? issue.element?.snapshot()
        self.element = element
        windows = element == nil ? [] : app.windows.allElementsBoundByIndex.map(\.frame)
        popovers = element == nil ? [] : app.popovers.allElementsBoundByIndex.map(\.frame)
    }

    var label: String { element?.label ?? "" }
    var elementType: XCUIElement.ElementType? { element?.elementType }
    var frame: CGRect { element?.frame ?? .null }

    /// The unlabeled group SwiftUI puts a window's (or a popover's) content
    /// in: as wide as the window and down to its bottom edge.
    var isWindowContent: Bool {
        elementType == .group && label.isEmpty
            && (windows + popovers).contains { abs($0.width - frame.width) < 1 && abs($0.maxY - frame.maxY) < 1 }
    }

    /// The element is outside every popover on screen, behind one.
    var isBehindAPopover: Bool {
        !popovers.isEmpty && !popovers.contains { $0.contains(frame) }
    }

    /// Part of the element is past the edge of every window: scrolled out
    /// of a window's view, cut off by it.
    var reachesPastItsWindow: Bool {
        !windows.isEmpty && !windows.contains { $0.contains(frame) }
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

    static func name(of type: XCUIAccessibilityAuditType) -> String {
        switch type {
        case .contrast: "contrast"
        case .elementDetection: "element detection"
        case .hitRegion: "hit region"
        case .sufficientElementDescription: "element description"
        case .action: "action"
        case .parentChild: "parent/child"
        default: "type \(type.rawValue)"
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

    static let all: [AuditExemption] = [
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "SwiftUI's own group around a window's or a popover's content; VoiceOver goes into it without reading it, and the window or popover is what's named"
        ) { $0.isWindowContent },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "AppKit's popover around the emoji picker; what's inside is named (its tabs, its search field)"
        ) { $0.elementType == .popover && $0.label.isEmpty },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "AppKit's help tag (a tooltip) where the pointer rests; it's the tooltip of the control under it, which is named"
        ) { $0.elementType == .helpTag },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "AppKit's knob in a slider (the tabs' roundness); the slider is named and reads its value"
        ) { $0.elementType == .valueIndicator && $0.label.isEmpty },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "A network's name as its people write it; the audit takes \"Libera.Chat\" for a file name"
        ) { $0.label == "Libera.Chat" },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "\"Link preview\" names what the card is, apart from the link in the message's text (MediaDescriptionTests); the audit hears \"link\" again in its role"
        ) { $0.elementType == .link && $0.label.hasPrefix("Link preview, ") },
        AuditExemption(
            type: .contrast,
            reason: "The conversation behind the emoji picker's popover, partly under it: the audit measures its text against the popover; the main window's own audit checks it uncovered"
        ) { $0.screen == "emoji picker" && $0.isBehindAPopover },
        AuditExemption(
            type: .contrast,
            reason: "Text scrolled partly out of its window: the audit measures it against what's past the window's edge (the desktop)"
        ) { $0.reachesPastItsWindow },
        AuditExemption(
            type: .action,
            reason: "A menu that's off (Catch Me Up's, with Apple Intelligence unavailable): there's nothing to press until it's on"
        ) { $0.element?.isEnabled == false },
    ]
}
