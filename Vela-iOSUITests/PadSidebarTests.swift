// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The sidebar on iPad: Rail and Channels (`sidebar.wideStyle`), the
/// collapsed rail floating its tree for a swipe, with no pointer to hover,
/// the width dividers taking a finger beside their lines, the rows'
/// height (`sidebar.touchRowHeight`), and the sidebar stepping back where
/// the member list has no room beside it and a readable conversation
/// (`navigation.whenNoRoom`), in a narrow window or at the largest text
/// sizes.
///
/// The narrow windows need iPadOS's Windowed Apps (a new Simulator's
/// setting): the tests drag the window's corner.
///
/// iPad only; on iPhone they're skipped. Run them with an iPad Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
///       -only-testing:Vela-iOSUITests/PadSidebarTests
@MainActor
final class PadSidebarTests: XCTestCase {
    private var app: XCUIApplication!

    /// The largest of the text sizes, for this launch only.
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// A test narrowed the window, which the next app launch, in this
    /// class or another, would start in.
    private var narrowed = false

    override func tearDown() async throws {
        if narrowed, let app, app.state == .runningForeground {
            narrowed = false
            try resizeWindow(to: nil)
        }
        try await super.tearDown()
    }

    /// With the window sizes off (`--window-sizes off`): these are the
    /// sidebar's own ways, as 2.6 lays them out. On, an iPad held upright
    /// is Medium, whose sidebar steps back whenever the member list shows,
    /// and at the largest text size every iPad window is Narrow, with
    /// panels
    /// (`PadWindowSizeTests.testUprightAndAtTheLargestTextTheLayoutFollowsTheSize`).
    private func launch(_ settings: [String], largestText: Bool = false) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--window-sizes", "off"] + settings.flatMap { ["--set", $0] } + (largestText ? Self.largestText : [])
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func elementStarting(_ prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Every element whose label starts with `prefix`, for a failure's
    /// message.
    private func labels(starting prefix: String) -> [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
            .allElementsBoundByIndex.map { "\($0.elementType.rawValue) \($0.label) \($0.frame) hittable: \($0.isHittable)" }
    }

    func testRailAndChannelsShowsOneNetworkAtATime() throws {
        try launch(["sidebar.wideStyle=railAndChannels"])
        XCTAssertTrue(element("Networks").waitForExistence(timeout: 5), "the rail of networks")
        // The conversation's network, #vela's, beside the rail.
        XCTAssertTrue(elementStarting("#swift").exists, "Libera.Chat's channels")
        XCTAssertFalse(elementStarting("#debian").exists, "not OFTC's")
        shot("rail and channels")

        elementStarting("OFTC").tap()
        let debian = elementStarting("#debian")
        XCTAssertTrue(debian.waitForExistence(timeout: 3), "OFTC's channels, for the tap")
        XCTAssertFalse(elementStarting("#swift").exists)
        debian.tap()
        XCTAssertTrue(app.staticTexts["#debian"].waitForExistence(timeout: 3), "#debian open")
        shot("another network")
    }

    /// A tree row for `prefix` that's on screen: wider than a rail tile.
    private func treeRow(_ prefix: String) -> XCUIElement? {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
            .allElementsBoundByIndex
            .first { $0.exists && $0.isHittable && $0.frame.width > 120 }
    }

    private func waitForTree(_ shown: Bool, row prefix: String = "#swift", file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if (treeRow(prefix) != nil) == shown { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", String(prefix.dropFirst())))
            .allElementsBoundByIndex.map { "\($0.label) \($0.frame) hittable: \($0.isHittable)" }
        XCTFail("the tree \(shown ? "showing" : "gone"); found: \(found)", file: file, line: line)
    }

    /// From the middle of the rail: a drag from the screen's very edge
    /// doesn't reach the app in the Simulator.
    private func swipeRightOnTheRail() {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)))
    }

    func testASwipeFloatsTheCollapsedRailsTree() throws {
        try launch(["sidebar.collapsed=true"])
        XCTAssertNil(treeRow("#swift"), "only tiles in the rail")
        swipeRightOnTheRail()
        waitForTree(true)
        XCTAssertTrue(element("Close Sidebar").waitForExistence(timeout: 3), "floated by the swipe, with a tap beside it to close")
        shot("floating tree")

        // A tap beside it puts it away.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        waitForTree(false)

        // So does a pick.
        swipeRightOnTheRail()
        waitForTree(true)
        treeRow("#swift")?.tap()
        XCTAssertTrue(app.staticTexts["#swift"].waitForExistence(timeout: 3), "#swift open")
        waitForTree(false, row: "#macdev")
    }

    /// The Tree style's buttons: collapsed, the rail keeps the toggle at the
    /// top with Discover under it, and Settings at the bottom with +, so
    /// Settings is one tap away without opening the sidebar. Open, Discover
    /// sits beside the toggle rather than in a row of its own.
    func testTheRailAndTheTreeKeepTheirButtonsInPlace() throws {
        try launch(["sidebar.collapsed=true"])
        let window = app.windows.firstMatch.frame
        let expand = app.buttons["Expand Sidebar"]
        let discover = app.buttons["Discover"]
        let settings = app.buttons["Settings"]
        let add = app.buttons["Add"]
        XCTAssertTrue(expand.waitForExistence(timeout: 5), "the rail's toggle")
        for button in [discover, settings, add] {
            XCTAssertTrue(button.exists, "\(button)")
            XCTAssertLessThan(button.frame.maxX, 100, "in the rail: \(button.frame)")
        }
        XCTAssertLessThan(expand.frame.minY, window.height * 0.2, "the toggle at the top: \(expand.frame)")
        XCTAssertLessThanOrEqual(expand.frame.maxY, discover.frame.minY + 1, "Discover under it: \(expand.frame), \(discover.frame)")
        XCTAssertGreaterThan(settings.frame.minY, window.height * 0.8, "Settings at the bottom: \(settings.frame)")
        XCTAssertLessThanOrEqual(add.frame.maxY, settings.frame.minY + 1, "+ over it: \(add.frame), \(settings.frame)")
        shot("collapsed rail")

        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Settings, from the rail")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForNonExistence(timeout: 5), "closed")

        expand.tap()
        let collapse = app.buttons["Collapse Sidebar"]
        XCTAssertTrue(collapse.waitForExistence(timeout: 5), "the tree's toggle")
        waitForTree(true)
        let discoverButtons = app.buttons.matching(NSPredicate(format: "label == 'Discover'")).allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(discoverButtons.count, 1, "one Discover, and no row for it")
        let besideIt = try XCTUnwrap(discoverButtons.first).frame
        XCTAssertEqual(besideIt.midY, collapse.frame.midY, accuracy: 1, "beside the toggle: \(besideIt), \(collapse.frame)")
        XCTAssertGreaterThanOrEqual(besideIt.minX, collapse.frame.maxX - 1, "after it: \(besideIt), \(collapse.frame)")
        XCTAssertLessThan(besideIt.width, 80, "a button, not a row: \(besideIt)")
        XCTAssertGreaterThan(app.buttons["Settings"].frame.minY, window.height * 0.8, "Settings still at the bottom")
        shot("tree")
    }

    /// With floating panels the rail's panel is rounded, but the tree a
    /// swipe floats out of it isn't cut to the rail's shape.
    func testFloatingPanelsLeaveTheSwipedTreeWhole() throws {
        try launch(["sidebar.collapsed=true", "navigation.panes=floating"])
        swipeRightOnTheRail()
        waitForTree(true)
        XCTAssertTrue(element("Close Sidebar").waitForExistence(timeout: 3))
        shot("floating panels, tree floated")
        // Rows past the rail's width answer taps: the tree isn't clipped.
        let swift = try XCTUnwrap(treeRow("#swift"))
        XCTAssertGreaterThan(swift.frame.maxX, 150)
        swift.tap()
        XCTAssertTrue(app.staticTexts["#swift"].waitForExistence(timeout: 3), "#swift open")
    }

    // MARK: Width dividers

    /// The sidebar's and the member list's dividers take a finger 20
    /// points across their line, not only the pointer's 8: a drag starting
    /// 8 points beside the line, over the conversation, moves each one.
    func testTheWidthDividersTakeAFingerBesideTheirLines() throws {
        try launch([])
        for (name, toward) in [("Sidebar width", 1.0), ("Member list width", -1.0)] {
            let divider = app.sliders[name]
            XCTAssertTrue(divider.waitForExistence(timeout: 5), name)
            XCTAssertGreaterThanOrEqual(divider.frame.width, 19.5, "a finger's width across: \(divider.frame)")
            let before = points(divider)
            // Beside the line, on the conversation's side of it.
            let start = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 8 * toward, dy: 0))
            start.press(forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: 60 * toward, dy: 0)))
            let deadline = Date().addingTimeInterval(10)
            while points(divider) < before + 30 && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
            XCTAssertGreaterThanOrEqual(points(divider), before + 30, "\(name) wider: \(divider.value ?? "") from \(before) points")
        }
        shot("dividers moved")
    }

    /// A divider's width, from VoiceOver's "240 points".
    private func points(_ divider: XCUIElement) -> Int {
        (divider.value as? String).flatMap { Int($0.prefix { $0.isNumber }) } ?? -1
    }

    /// Waits for a divider's width to pass `condition`.
    private func waitForPoints(
        _ divider: XCUIElement, _ description: String,
        file: StaticString = #filePath, line: UInt = #line, _ condition: (Int) -> Bool
    ) {
        let deadline = Date().addingTimeInterval(10)
        while !condition(points(divider)) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue(condition(points(divider)), "\(description): \(divider.value ?? "")", file: file, line: line)
    }

    // MARK: Stepping back

    /// The title bar's Member List button: a toggle to VoiceOver, so not
    /// always a button to the query.
    private var memberListButton: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Member List'")).firstMatch
    }

    /// The rail's sidebar button while the sidebar is stepped back.
    private var showSidebar: XCUIElement { app.buttons[Self.showSidebarLabel] }
    private static let showSidebarLabel = "Show Sidebar"

    /// Whether a toggle says it's on: selected, or with a value of 1.
    private func isOn(_ toggle: XCUIElement) -> Bool {
        toggle.isSelected || (toggle.value as? String) == "1"
    }

    /// Waits until the window's frame and the panes' edges stop moving: a
    /// resize or an animation done.
    private func waitForStill(timeout: TimeInterval = 5) {
        var last = ""
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            let now = [app.windows.firstMatch, app.sliders["Sidebar width"], app.sliders["Member list width"], showSidebar]
                .map { $0.exists ? "\($0.frame)" : "-" }.joined(separator: " ")
            if now == last { return }
            last = now
        }
    }

    /// Drags the window's corner until it's about `wanted` points wide, or
    /// without a width, out until it fills the screen. It needs iPadOS's
    /// Windowed Apps (Settings → Multitasking & Gestures), a new
    /// Simulator's setting; with Full Screen Apps a narrow window is
    /// skipped, and full screen is as it is.
    private func resizeWindow(to wanted: Double?) throws {
        // iPadOS keeps an app's window size from launch to launch: a
        // narrowed one is made whole again after the test (`tearDown`).
        if wanted != nil { narrowed = true }
        let window = app.windows.firstMatch
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width
        let inset = 12.0
        guard let wanted else {
            for _ in 0..<3 where window.frame.width < screen - 1 {
                let frame = window.frame
                let origin = app.coordinate(withNormalizedOffset: .zero)
                origin.withOffset(CGVector(dx: frame.maxX - inset, dy: frame.maxY - inset))
                    .press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: screen - 2, dy: frame.maxY - inset)))
                waitForStill()
            }
            XCTAssertGreaterThanOrEqual(window.frame.width, screen - 1, "the window fills the screen")
            return
        }
        // A window filling the screen shrinks about its middle as its
        // corner is dragged in, by twice the drag; a smaller one follows
        // the corner. So one drag from the full size, measured, and another
        // from wherever it ended up if it missed.
        let full = window.frame.width
        var extra = 13.0
        for _ in 0..<6 where abs(window.frame.width - wanted) > 16 {
            let frame = window.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let corner = origin.withOffset(CGVector(dx: frame.maxX - inset, dy: frame.maxY - inset))
            let isFull = frame.width >= full - 1
            let drag = isFull ? (frame.width + extra - wanted) / 2 : (frame.width - wanted)
            corner.press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: frame.maxX - inset - drag, dy: frame.maxY - inset)))
            waitForStill()
            if isFull, window.frame.width < full - 1 { extra = window.frame.width - frame.width + 2 * drag }
        }
        try XCTSkipIf(window.frame.width >= screen - 1, "a narrow window needs Windowed Apps in the iPad's Multitasking settings")
        XCTAssertLessThan(abs(window.frame.width - wanted), 40, "a window \(wanted) points wide, not \(window.frame.width)")
    }

    /// Where the sidebar, a readable conversation and the member list don't
    /// all fit: the list starts hidden, and the button says so. Shown, the
    /// sidebar steps back to its rail, with the conversation over the rest
    /// of it. The rail's sidebar button brings it back and hides the list.
    private func checkTheSidebarStepsBack(_ name: String) {
        let sidebar = app.sliders["Sidebar width"]
        let members = app.sliders["Member list width"]
        let button = memberListButton
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "the sidebar")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the title bar's Member List button")
        XCTAssertFalse(members.exists, "no member list where it has no room")
        XCTAssertFalse(isOn(button), "the button says it's hidden: \(button.debugDescription)")
        XCTAssertFalse(showSidebar.exists, "the sidebar forward")
        shot("\(name): member list hidden")

        button.tap()
        XCTAssertTrue(members.waitForExistence(timeout: 5), "shown for a tap")
        XCTAssertTrue(showSidebar.waitForExistence(timeout: 5), "the sidebar stepped back, its rail's button the way back")
        waitForStill()
        XCTAssertTrue(isOn(button), "the button says so")
        XCTAssertFalse(sidebar.exists, "the tree and its edge under the conversation")
        // From the window's left edge: a narrow window isn't at the
        // screen's.
        let left = app.windows.firstMatch.frame.minX
        XCTAssertLessThan(showSidebar.frame.maxX - left, 100, "in the strip: \(showSidebar.frame)")
        let composer = app.textViews["composer"]
        XCTAssertLessThan(composer.frame.minX - left, 140, "the conversation over the sidebar: \(composer.frame)")
        XCTAssertEqual(showSidebar.label, Self.showSidebarLabel)
        // The rail's channels, a tap from switching.
        let swift = app.buttons.matching(NSPredicate(format: "label == '#swift'")).firstMatch
        XCTAssertTrue(swift.exists && swift.isHittable && swift.frame.maxX - left < 100, "#swift in the strip: \(swift.debugDescription)")
        shot("\(name): stepped back")

        showSidebar.tap()
        XCTAssertTrue(members.waitForNonExistence(timeout: 5), "the member list hidden")
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "the sidebar forward")
        XCTAssertTrue(showSidebar.waitForNonExistence(timeout: 5), "no strip")
        XCTAssertFalse(isOn(button), "the button says the list is hidden")
        shot("\(name): sidebar forward")
    }

    /// A window a little too narrow at the default text size (741 points
    /// would fit: a 200-point sidebar, 369 for the conversation, a
    /// 170-point member list and their edges).
    func testInANarrowWindowTheSidebarStepsBack() throws {
        try launch([])
        try resizeWindow(to: 700)
        checkTheSidebarStepsBack("narrow window")
    }

    /// At the largest text size no iPad has room for a readable
    /// conversation beside both lists. With the list hidden, the sidebar
    /// takes its room, so names show whole.
    func testAtTheLargestTextSizeTheSidebarStepsBack() throws {
        try launch([], largestText: true)
        try resizeWindow(to: nil)
        XCTAssertGreaterThan(points(app.sliders["Sidebar width"]), 270, "the sidebar takes the member list's room")
        checkTheSidebarStepsBack("largest text")
        waitForPoints(app.sliders["Sidebar width"], "the room taken again") { $0 > 270 }
        // The list stays hidden from channel to channel, as left.
        try XCTUnwrap(treeRow("#swift"), "#swift").tap()
        XCTAssertTrue(app.staticTexts["#swift"].waitForExistence(timeout: 5), "#swift open")
        XCTAssertFalse(app.sliders["Member list width"].exists)
    }

    /// Touch and hold the strip, and Keep Both Lists Open: both lists stay,
    /// and the conversation gets narrower (`navigation.whenNoRoom`).
    ///
    /// At the largest text sizes, touching and holding a tile shows its name
    /// large (the Large Content Viewer), so the menu is the sidebar
    /// button's, which shows its name large as its first item.
    private func checkKeepBothListsOpen(_ name: String, from pressed: XCUIElement) {
        memberListButton.tap()
        XCTAssertTrue(showSidebar.waitForExistence(timeout: 5), "stepped back")
        waitForStill()
        XCTAssertTrue(pressed.isHittable, "in the strip: \(pressed.debugDescription)")
        pressed.press(forDuration: 1.2)
        let keep = app.buttons["Keep Both Lists Open"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5), "in the strip's menu")
        shot("\(name): the strip's menu")
        keep.tap()
        XCTAssertTrue(showSidebar.waitForNonExistence(timeout: 5), "the sidebar forward")
        XCTAssertTrue(app.sliders["Sidebar width"].waitForExistence(timeout: 5), "the sidebar")
        XCTAssertTrue(app.sliders["Member list width"].exists, "and the member list")
        XCTAssertTrue(isOn(memberListButton))
        shot("\(name): both lists open")
    }

    func testInANarrowWindowTheStripKeepsBothListsOpen() throws {
        try launch([])
        try resizeWindow(to: 700)
        checkKeepBothListsOpen("narrow window", from: app.buttons.matching(NSPredicate(format: "label == '#swift'")).firstMatch)
    }

    func testAtTheLargestTextSizeTheStripKeepsBothListsOpen() throws {
        try launch([], largestText: true)
        try resizeWindow(to: nil)
        checkKeepBothListsOpen("largest text", from: showSidebar)
    }

    /// What someone chose wins: a member list they showed steps the sidebar
    /// back from the start, and a width they dragged stays. Keeping both
    /// open, both show. Where there's room, nothing changes.
    func testChoicesWin() throws {
        try launch([])
        try resizeWindow(to: nil)
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "the member list, with room")
        XCTAssertEqual(points(app.sliders["Sidebar width"]), 200, "the sidebar's own width")
        XCTAssertFalse(showSidebar.exists, "nothing steps back")

        try launch(["memberList.visible=true"], largestText: true)
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "shown, as chosen")
        XCTAssertTrue(showSidebar.waitForExistence(timeout: 5), "the sidebar stepped back")

        try launch(["sidebar.width=150"], largestText: true)
        let sidebar = app.sliders["Sidebar width"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["Member list width"].exists, "hidden, with no choice made")
        XCTAssertEqual(points(sidebar), 150, "the dragged width")

        try launch(["navigation.whenNoRoom=keepBoth"], largestText: true)
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "shown, keeping both")
        XCTAssertTrue(app.sliders["Sidebar width"].exists)
        XCTAssertEqual(points(app.sliders["Sidebar width"]), 200, "no room to take")
        XCTAssertFalse(showSidebar.exists, "nothing steps back")
    }

    /// Rail and Channels: the channels step back and the rail of networks
    /// stays; a tap on a network brings them forward and hides the list.
    func testRailAndChannelsStepsItsChannelsBack() throws {
        try launch(["sidebar.wideStyle=railAndChannels", "memberList.visible=true"], largestText: true)
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "the member list, as chosen")
        XCTAssertTrue(element("Networks").waitForExistence(timeout: 5), "the rail of networks")
        XCTAssertFalse(app.sliders["Sidebar width"].exists, "the channels' edge under the conversation, out of reach")
        XCTAssertFalse(elementStarting("#swift").exists, "and the channels: \(labels(starting: "#swift"))")
        let libera = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Libera.Chat'")).firstMatch
        XCTAssertTrue(libera.waitForExistence(timeout: 5) && libera.isHittable, "Libera.Chat in the rail: \(labels(starting: "Libera.Chat"))")
        XCTAssertLessThan(libera.frame.maxX - app.windows.firstMatch.frame.minX, 100, "in the strip: \(libera.frame)")
        shot("rail and channels: stepped back")

        libera.tap()
        XCTAssertTrue(app.sliders["Member list width"].waitForNonExistence(timeout: 5), "the member list hidden")
        XCTAssertTrue(elementStarting("#swift").waitForExistence(timeout: 5), "Libera.Chat's channels, forward")
        shot("rail and channels: forward")
    }

    // MARK: Row height

    /// iPad's rows (`sidebar.touchRowHeight`): 32 points, unless someone
    /// picks taller ones, such as 44, Apple's guideline for touch.
    func testRowsAre32PointsOrTheHeightChosen() throws {
        for height in [32, 44] {
            try launch(height == 32 ? [] : ["sidebar.touchRowHeight=\(height)"])
            waitForTree(true)
            let row = try XCTUnwrap(treeRow("#swift"), "#swift's row")
            XCTAssertEqual(row.frame.height, CGFloat(height), accuracy: 0.5, "#swift's row: \(row.frame)")
            shot("rows at \(height) points")
        }
    }
}
