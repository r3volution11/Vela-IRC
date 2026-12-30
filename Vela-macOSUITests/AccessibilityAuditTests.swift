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
// virtual Mac (a Tart VM, which never takes the focus of the Mac it runs
// on): enable Automation Mode there, turn on Reduce Motion and Reduce
// Transparency as CI's runner has them, and run the same `xcodebuild
// test` as the CI job. CI's runner draws its screen at 1x; a VM's Retina
// screen draws text sharper, which the contrast check reads differently.

import AppKit
import ApplicationServices
import XCTest

/// Apple's accessibility audit (`performAccessibilityAudit`) over Vela on
/// the Mac: the main window, every Settings pane, the palette and the
/// emoji picker. The audit finds what VoiceOver, Voice Control and Full
/// Keyboard Access trip over: elements with no label or no role, controls
/// that can't be pressed without a click, text too faint to read.
///
/// An issue fails the test unless `AuditExemption.all` excuses it: each
/// exemption names one kind of issue on one element (or one kind of
/// element in one place), with the reason it isn't Vela's to fix.
/// iPhone's audits are in Vela-iOSUITests.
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
        // What the Mac has on, which the audit's findings can depend on
        // (CI's runner has Reduce Motion and Reduce Transparency on, and a
        // 1x screen).
        let workspace = NSWorkspace.shared
        print("Accessibility audit: Reduce Transparency \(workspace.accessibilityDisplayShouldReduceTransparency ? "on" : "off"), Reduce Motion \(workspace.accessibilityDisplayShouldReduceMotion ? "on" : "off"), Increase Contrast \(workspace.accessibilityDisplayShouldIncreaseContrast ? "on" : "off"), screen at \(NSScreen.main.map { "\(Int($0.backingScaleFactor))x" } ?? "?")")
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

    /// Audits what's on screen now, with a screenshot to go with what it
    /// finds. Issues `AuditExemption.all` excuses are logged, not failed.
    private func audit(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        settle()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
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
        let passes = [XCUIAccessibilityAuditType.all.subtracting(.contrast), .contrast]
        // A busy machine (CI's runner has 3 cores) can take longer than the
        // audit allows on a long screen: it then throws "Audit failed to
        // complete in time" (-56) without checking anything, so that pass
        // is tried again. Each pass's time is logged, to see which one runs
        // short on CI.
        for types in passes {
            if types != passes.first { settle() }
            let checks = types == .contrast ? "contrast" : "all but contrast"
            for attempt in 1...3 {
                let start = Date()
                do {
                    if try auditPass(types, handler) {
                        print("Accessibility audit, \(name): \(checks) took \(Self.seconds(since: start))")
                        break
                    }
                    if attempt < 3 {
                        print("Accessibility audit, \(name): \(checks): Xcode's screenshot timed out after \(Self.seconds(since: start)) (attempt \(attempt)), trying again")
                    } else {
                        XCTFail("The audit of \(name) didn't run (\(checks)): Xcode's screenshot timed out three times", file: file, line: line)
                    }
                    waitForTheTimedOutAudit(name)
                } catch let error as NSError where error.code == -56 {
                    if attempt < 3 {
                        print("Accessibility audit, \(name): \(checks) timed out after \(Self.seconds(since: start)) (attempt \(attempt)), trying again: \(error)")
                    } else {
                        XCTFail("The audit of \(name) didn't run (\(checks), timed out after \(Self.seconds(since: start)), three times): \(error)", file: file, line: line)
                    }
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

    /// An audit that times out carries on in Vela, long after the test gave
    /// up on it, and a pass started then measures a screen still being
    /// read. Vela answers nothing else until the audit is done, so a
    /// snapshot of it waits for that.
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
        XCTAssertTrue(element(beginningWith: "Search or Commands").waitForExistence(timeout: 10), "the palette")
        audit("palette")
    }

    /// Search or Commands searching messages: ⇧⌘F, through the menu bar's
    /// Edit → Search Messages…, puts the keys in the title bar's field;
    /// typing finds messages under it.
    func testSearchOrCommandsSearching() {
        launch()
        app.typeKey("f", modifierFlags: [.command, .shift])
        let field = app.textFields["Search or Commands"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "⇧⌘F opens Search or Commands")
        app.typeText("release")
        XCTAssertTrue(element(beginningWith: "nadia, reads the release notes").waitForExistence(timeout: 10), "a message found")
        audit("palette, searching")
    }

    /// A first launch: the welcome screen, with Choose a Nickname and
    /// Customize Appearance, and the empty sidebar's card.
    func testTheWelcomeScreenAndTheEmptySidebarCard() {
        launch(["--no-networks"], waitForComposer: false)
        XCTAssertTrue(app.buttons["Customize Appearance"].waitForExistence(timeout: 20), "the welcome screen's buttons")
        XCTAssertTrue(app.staticTexts["No networks yet"].waitForExistence(timeout: 5), "the card")
        audit("welcome and card")
    }

    /// The first launch's Choose a Nickname, with Skip, Set Up a Bouncer…
    /// and Add a Network… beside Continue.
    func testChooseANickname() {
        launch(["--no-networks", "--setup-guide", "nick", "--nick-filled"], waitForComposer: false)
        XCTAssertTrue(app.buttons["Set Up a Bouncer…"].waitForExistence(timeout: 20), "Choose a Nickname")
        audit("choose a nickname")
    }

    /// The first launch's Already Use Vela?, asking, then bringing the
    /// networks from an iCloud that hasn't answered yet.
    func testAlreadyUseVela() {
        launch(["--no-networks", "--setup-guide", "sync", "--icloud-slow"], waitForComposer: false)
        XCTAssertTrue(app.buttons["Set Up This Mac"].waitForExistence(timeout: 20), "Already Use Vela?")
        audit("already use vela")
        app.buttons["Sync with iCloud"].click()
        // By its words, as the empty sidebar's card is found above: a
        // Mac's static text has them as its value, not its label.
        XCTAssertTrue(app.staticTexts["Bringing your networks from iCloud…"].waitForExistence(timeout: 10), "bringing")
        audit("already use vela, bringing")
    }

    /// Customize Appearance, a page at a time, from its first with Next.
    func testCustomizeAppearance() {
        launch(["--no-networks", "--setup-guide", "theme"], waitForComposer: false)
        for (index, title) in ["Choose a Theme", "Choose a Layout", "Text and Spacing", "Sidebar and Panels"].enumerated() {
            XCTAssertTrue(element(beginningWith: title).waitForExistence(timeout: 10), title)
            audit("customize \(title.lowercased())")
            if index < 3 { app.buttons["Next"].click() }
        }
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
    /// For an issue that names no element: the element as the
    /// accessibility API describes it (`UnlistedElement`).
    let unlisted: UnlistedElement?
    /// Where the app's windows and popovers were (read only for an issue
    /// with an element, which an exemption may place).
    let windows: [CGRect]
    let popovers: [CGRect]
    /// Where the windows' green buttons (zoom, full screen) and the Touch
    /// Bar are (read only for an element small or high enough to be in
    /// them).
    let zoomButtons: [CGRect]
    let touchBars: [CGRect]
    /// For a contrast issue on a 1x screen: the contrast of its text's
    /// colors as drawn (`DrawnContrast`).
    let drawnContrast: Double?

    init(_ issue: XCUIAccessibilityAuditIssue, screen: String, in app: XCUIApplication) {
        type = issue.auditType
        compactDescription = issue.compactDescription
        detailedDescription = issue.detailedDescription
        self.screen = screen
        let element = try? issue.element?.snapshot()
        self.element = element
        unlisted = element == nil ? UnlistedElement(issue) : nil
        windows = element == nil ? [] : app.windows.allElementsBoundByIndex.map(\.frame)
        popovers = element == nil ? [] : app.popovers.allElementsBoundByIndex.map(\.frame)
        let frame = element?.frame ?? .null
        let small = !frame.isNull && frame.width <= 16 && frame.height <= 16
        zoomButtons = small
            ? (app.buttons.matching(identifier: XCUIIdentifierZoomWindow).allElementsBoundByIndex
                + app.buttons.matching(identifier: XCUIIdentifierFullScreenWindow).allElementsBoundByIndex).map(\.frame)
            : []
        touchBars = !frame.isNull && frame.minY < 40 ? app.touchBars.allElementsBoundByIndex.map(\.frame) : []
        drawnContrast = issue.auditType == .contrast && DrawnContrast.isOneX
            ? issue.element.flatMap { DrawnContrast.lowestTextContrast(in: $0.screenshot().image) }
            : nil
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

    /// The element is in a window's green button.
    var isInAZoomButton: Bool {
        zoomButtons.contains { $0.insetBy(dx: -1, dy: -1).contains(frame) }
    }

    /// The element is in the Touch Bar (CI's runner has one, drawn by
    /// macOS; a Mac without one shows nothing there).
    var isInTheTouchBar: Bool {
        touchBars.contains { $0.insetBy(dx: -2, dy: -2).contains(frame) }
    }

    var summary: String {
        var text = "[\(Self.name(of: type))] \(compactDescription) (\(detailedDescription))"
        if let element {
            text += " — element type \(element.elementType.rawValue), label \"\(element.label)\", identifier \"\(element.identifier)\", frame \(element.frame)"
        } else if let unlisted {
            text += " — no element; as the accessibility API has it, \(unlisted.summary)"
        } else {
            text += " — no element"
        }
        if let drawnContrast {
            text += String(format: "; its text as drawn, at least %.1f:1", drawnContrast)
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

/// An issue's element that isn't in the tree XCTest builds, so the issue
/// names no element (`issue.element` is nil): what the parent/child check
/// finds, an element whose accessibility parent doesn't list it as a child.
///
/// Read through XCTest's own accessibility interface: the issue's
/// `axElement`, and `XCUIDevice.accessibilityInterface`'s
/// `attributesForElement:attributes:error:`. Neither is public API, which
/// is why it's here, in this test target and nowhere near the app: nothing
/// public reads an element outside XCTest's tree, and without it these
/// issues (SwiftUI's own, about a hundred on CI) could only be excused by
/// counting them. It fails closed: if XCTest ever changes, this is nil, no
/// exemption covers the issue, and the test fails; nothing is excused
/// without being read.
struct UnlistedElement {
    /// Its role and subrole ("AXButton", "AXSwitch"; "" for none).
    let role: String
    let subrole: String
    /// Its value: a text's text.
    let value: String
    /// The role of the parent it names, which doesn't list it.
    let parentRole: String
    /// Where it is on the screen, when the accessibility API says: what
    /// tells one unlisted group from another in the log.
    let frame: CGRect?
    /// Its accessibility identifier, if it has one.
    let identifier: String

    @MainActor
    init?(_ issue: XCUIAccessibilityAuditIssue) {
        let issue = issue as NSObject
        let elementSelector = NSSelectorFromString("axElement")
        guard issue.responds(to: elementSelector),
              let element = issue.perform(elementSelector)?.takeUnretainedValue(),
              let attributes = Self.attributes(of: element, ["AXRole", "AXSubrole", "AXValue", "AXParent", "AXFrame", "AXPosition", "AXSize", "AXIdentifier"]),
              let role = attributes["AXRole"] as? String
        else { return nil }
        self.role = role
        subrole = attributes["AXSubrole"] as? String ?? ""
        value = attributes["AXValue"] as? String ?? ""
        let parent = attributes["AXParent"].flatMap { Self.attributes(of: $0 as AnyObject, ["AXRole"]) }
        parentRole = parent?["AXRole"] as? String ?? ""
        if let rect = Self.rect(attributes["AXFrame"]) {
            frame = rect
        } else if let origin = Self.point(attributes["AXPosition"]), let size = Self.size(attributes["AXSize"]) {
            frame = CGRect(origin: origin, size: size)
        } else {
            frame = nil
        }
        identifier = attributes["AXIdentifier"] as? String ?? ""
    }

    var summary: String {
        let place = frame.map { " at (\(Int($0.minX)), \(Int($0.minY)), \(Int($0.width))×\(Int($0.height)))" } ?? ""
        let named = identifier.isEmpty ? "" : " [\(identifier)]"
        return "\(role)\(subrole.isEmpty ? "" : "/\(subrole)")\(named) \"\(value.prefix(60))\" under \(parentRole.isEmpty ? "nothing" : parentRole)\(place)"
    }

    /// A frame, position or size as the accessibility interface gives it:
    /// an `NSValue`, or an `AXValue`.
    private static func rect(_ value: Any?) -> CGRect? {
        if let value = value as? NSValue { return value.rectValue }
        guard let value, CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    private static func point(_ value: Any?) -> CGPoint? {
        if let value = value as? NSValue { return value.pointValue }
        guard let value, CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func size(_ value: Any?) -> CGSize? {
        if let value = value as? NSValue { return value.sizeValue }
        guard let value, CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    @MainActor
    private static func attributes(of element: AnyObject, _ names: [String]) -> [String: Any]? {
        let device = XCUIDevice.shared as NSObject
        let interfaceSelector = NSSelectorFromString("accessibilityInterface")
        let selector = NSSelectorFromString("attributesForElement:attributes:error:")
        guard device.responds(to: interfaceSelector),
              let interface = device.perform(interfaceSelector)?.takeUnretainedValue() as? NSObject,
              interface.responds(to: selector)
        else { return nil }
        typealias Attributes = @convention(c) (AnyObject, Selector, AnyObject, NSArray, UnsafeMutablePointer<NSError?>?) -> NSDictionary?
        let read = unsafeBitCast(interface.method(for: selector), to: Attributes.self)
        var error: NSError?
        return read(interface, selector, element, names as NSArray, &error) as? [String: Any]
    }
}

/// The contrast of a text as it's drawn, read from a screenshot of its
/// element. On a 1x screen (CI's runner draws at 1x) the audit's contrast
/// check fails small text whose colors are well past WCAG's 4.5:1, at
/// 8:1 and 11:1 in Vela Night High Contrast, while the same style passes
/// beside it on another pane: its strokes are a pixel or less wide, and
/// anti-aliasing blends most of them into the background. This reads what
/// the text is actually drawn in: the element's most common color, and any
/// other covering a sixth of it, is its background; each text color is
/// held to the background it stands out from least; the colors its text
/// is drawn in cover many pixels each
/// (a third as many as the most common of them, or more); and of those, a
/// blend of the background with another of them (a stem's edge, repeated
/// down a line of text) isn't one of the text's colors. Anything else
/// drawn that often (a second text color, a picture behind the text)
/// counts, so a text that's faint, or partly over something, isn't
/// excused.
enum DrawnContrast {
    @MainActor
    static var isOneX: Bool { (NSScreen.main?.backingScaleFactor ?? 2) < 1.5 }

    /// The lowest contrast against the background of the colors the text
    /// is drawn in; nil for an image with nothing but its background.
    static func lowestTextContrast(in image: NSImage) -> Double? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let width = cgImage.width, height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var counts: [UInt32: Int] = [:]
        for index in stride(from: 0, to: pixels.count, by: 4) {
            counts[UInt32(pixels[index]) << 16 | UInt32(pixels[index + 1]) << 8 | UInt32(pixels[index + 2]), default: 0] += 1
        }
        // The backgrounds: the most common color, and any other that covers
        // a sixth of the element or more, which no text does (a highlighted
        // message's band over part of its row).
        let total = width * height
        let backgrounds = counts.filter { $0.value * 6 >= total }.map(\.key)
            + [counts.max(by: { $0.value < $1.value })?.key].compactMap { $0 }
        guard !backgrounds.isEmpty else { return nil }
        /// Its contrast against the background it stands out from least.
        func lowest(_ color: UInt32) -> Double { backgrounds.map { contrast(color, $0) }.min() ?? 1 }
        // Not a background, nor one of its own shades (a fill's dithering).
        let drawn = counts.filter { color in !backgrounds.contains { isShade(color.key, of: $0) } }
        guard let most = drawn.values.max() else { return nil }
        let common = drawn.filter { $0.value * 3 >= most }.map(\.key)
        let text = common.filter { color in
            !common.contains { other in
                lowest(other) > lowest(color) && backgrounds.contains { isBlend(color, of: $0, and: other) }
            }
        }
        return text.map(lowest).min()
    }

    private static func channels(_ color: UInt32) -> [Int] {
        [Int(color >> 16 & 0xFF), Int(color >> 8 & 0xFF), Int(color & 0xFF)]
    }

    /// Within a few levels of the background in every channel.
    private static func isShade(_ color: UInt32, of background: UInt32) -> Bool {
        zip(channels(color), channels(background)).allSatisfy { abs($0 - $1) <= 4 }
    }

    /// `color` lies on the way from `background` to `other`, the same part
    /// of the way in every channel: what anti-aliasing draws at a stroke's
    /// edge.
    private static func isBlend(_ color: UInt32, of background: UInt32, and other: UInt32) -> Bool {
        var parts: [Double] = []
        for (c, (b, o)) in zip(channels(color), zip(channels(background), channels(other))) {
            if abs(o - b) < 24 {
                guard abs(c - b) <= 8 else { return false }
            } else {
                parts.append(Double(c - b) / Double(o - b))
            }
        }
        guard let low = parts.min(), let high = parts.max() else { return false }
        return low > 0 && high <= 1.02 && high - low <= 0.08
    }

    /// WCAG's contrast ratio of two sRGB colors (0xRRGGBB).
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ color: UInt32) -> Double {
            func channel(_ value: UInt32) -> Double {
                let c = Double(value & 0xFF) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(color >> 16) + 0.7152 * channel(color >> 8) + 0.0722 * channel(color)
        }
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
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
            reason: "erkstats.info's name, as the site writes it, on the link to it under Find Your People's search (VoiceOver reads \"erkstats dot info, link\"); the audit takes it for an address"
        ) { $0.elementType == .link && $0.label == "erkstats.info" },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "\"Link preview\" names what the card is, apart from the link in the message's text (MediaDescriptionTests); the audit hears \"link\" again in its role"
        ) { $0.elementType == .link && $0.label.hasPrefix("Link preview, ") },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "The Touch Bar itself, which macOS draws (CI's runner has one); what's in it is named"
        ) { $0.elementType == .touchBar && $0.label.isEmpty },
        AuditExemption(
            type: .sufficientElementDescription,
            reason: "AppKit's Emoji & Symbols button in the Touch Bar, which macOS adds for a text view (the message box); its name is AppKit's"
        ) { $0.elementType == .popUpButton && $0.label == "emoji & symbols" && $0.isInTheTouchBar },
        AuditExemption(
            type: .action,
            reason: "AppKit's Emoji & Symbols button in the Touch Bar, which macOS adds for a text view (the message box); what it does is AppKit's"
        ) { $0.elementType == .popUpButton && $0.label == "emoji & symbols" && $0.isInTheTouchBar },
        AuditExemption(
            type: .parentChild,
            reason: "AppKit's glyph inside a window's green (zoom, full screen) button, which names the button as its parent; the window lists the button, not the glyph"
        ) { $0.elementType == .group && $0.label.isEmpty && $0.isInAZoomButton },
        AuditExemption(
            type: .parentChild,
            reason: "SwiftUI's AppKit switch inside a Toggle (Settings' switches): SwiftUI lists its own element for the Toggle, named and pressable, which VoiceOver reads; the switch behind it names the scroll view as its parent without being one of its children"
        ) { $0.unlisted.map { $0.role == "AXButton" && $0.subrole == "AXSwitch" } ?? false },
        AuditExemption(
            type: .parentChild,
            reason: "SwiftUI's AppKit text behind selectable text (.textSelection, a message's text, a link preview's): SwiftUI lists its own element for the text, which VoiceOver reads (a message's row reads it whole); the AppKit text names the scroll view as its parent without being one of its children"
        ) { $0.unlisted.map { $0.role == "AXStaticText" && $0.subrole.isEmpty && !$0.value.isEmpty && $0.parentRole == "AXScrollArea" } ?? false },
        AuditExemption(
            type: .parentChild,
            reason: "SwiftUI's AppKit spinner (a ProgressView) beside Already Use Vela?'s \"Bringing your networks from iCloud…\": hidden from VoiceOver, since the line beside it, which VoiceOver reads, says it, so SwiftUI lists no element for it; the AppKit spinner behind it still names the page's scroll view as its parent without being one of its children. (Combined with the line into one element, it named it all the same.)"
        ) { finding in
            finding.screen.hasPrefix("already use vela")
                && (finding.unlisted.map { $0.role == "AXBusyIndicator" && $0.parentRole == "AXScrollArea" } ?? false)
        },
        AuditExemption(
            type: .parentChild,
            reason: "AppKit's field editor behind Choose a Nickname's nickname field, which has the focus when the page opens: SwiftUI lists its own element for the field, named Nickname, which VoiceOver reads and types into; the field editor behind it names the page's scroll view as its parent without being one of its children"
        ) { finding in
            finding.screen == "choose a nickname"
                && (finding.unlisted.map { $0.role == "AXTextArea" && $0.parentRole == "AXScrollArea" } ?? false)
        },
        AuditExemption(
            type: .parentChild,
            reason: "The main window behind the palette: the palette's isModal trait leaves it out of the tree (the window's content lists only the palette, so VoiceOver stays in it; PaletteModalityHostedTests), but AppKit's own views in it (the message list's and member list's scroll views, the message box) still name that content as their parent"
        ) { finding in
            finding.screen.hasPrefix("palette")
                && (finding.unlisted.map { ["AXScrollArea", "AXTextArea"].contains($0.role) && $0.parentRole == "AXGroup" } ?? false)
        },
        AuditExemption(
            type: .parentChild,
            reason: "The main window behind the palette, as above: an AppKit view SwiftUI hosts in a message's row (an animated GIF's frames, drawn on a layer of their own, as #vela's has since demo mode's media is bundled) still names the message list as its parent. Without the palette the list lists it, and the main window's own audit checks it; VoiceOver reads the GIF's own element, \"Animated image\""
        ) { finding in
            finding.screen.hasPrefix("palette")
                && (finding.unlisted.map { $0.role == "AXGroup" && $0.parentRole == "AXOpaqueProviderGroup" } ?? false)
        },
        AuditExemption(
            type: .contrast,
            reason: "The conversation behind the emoji picker's popover, partly under it: the audit measures its text against the popover; the main window's own audit checks it uncovered"
        ) { $0.screen == "emoji picker" && $0.isBehindAPopover },
        AuditExemption(
            type: .contrast,
            reason: "Text scrolled partly out of its window: the audit measures it against what's past the window's edge (the desktop)"
        ) { $0.reachesPastItsWindow },
        AuditExemption(
            type: .contrast,
            reason: "Small text on a 1x screen (CI's runner), whose colors as drawn, read from its screenshot, are all at WCAG's 4.5:1 or more against its background (the summary says how much): the audit measures its anti-aliased strokes, a pixel or less wide, blended into the background (DrawnContrast). On a Retina screen the audit checks it as it is"
        ) { $0.drawnContrast.map { $0 >= 4.5 } ?? false },
        AuditExemption(
            type: .action,
            reason: "A menu that's off (Catch Me Up's, with Apple Intelligence unavailable): there's nothing to press until it's on"
        ) { $0.element?.isEnabled == false },
        AuditExemption(
            type: .action,
            reason: "A Settings menu (SwiftUI's Picker with the menu style): it has the Press action, and pressing it opens its menu (pressed through the accessibility API while the audit flagged it, macOS 27.0), as VoiceOver's VO-Space and Voice Control do. Whether the audit calls its action missing depends on the pane shown before it, not on the menu: Advanced, then Accessibility passes; Presets, then Accessibility fails, the same menu with the same actions"
        ) { finding in
            finding.screen.hasPrefix("settings ") && finding.elementType == .popUpButton
                && !finding.label.isEmpty && finding.element?.isEnabled == true
        },
    ]
}

/// Whether a pass's screenshot timed out, set from XCTest's issue matcher.
private final class StalledScreenshot: @unchecked Sendable {
    var happened = false
}
