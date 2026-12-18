// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The sidebar on iPad: Rail and Channels (`sidebar.wideStyle`), the
/// collapsed rail floating its tree for a swipe, with no pointer to hover,
/// the width dividers taking a finger beside their lines, and the member
/// list's room going to the sidebar at the largest text sizes.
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

    private func launch(_ settings: [String], largestText: Bool = false) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"] + settings.flatMap { ["--set", $0] } + (largestText ? Self.largestText : [])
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

    // MARK: The largest text sizes

    /// The title bar's Member List button: a toggle to VoiceOver, so not
    /// always a button to the query.
    private var memberListButton: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Member List'")).firstMatch
    }

    /// Whether a toggle says it's on: selected, or with a value of 1.
    private func isOn(_ toggle: XCUIElement) -> Bool {
        toggle.isSelected || (toggle.value as? String) == "1"
    }

    /// At the largest text sizes the member list starts hidden and the
    /// sidebar takes its room, so names show whole rather than a few
    /// letters. The title bar's Member List button says so; a tap shows
    /// the list (the sidebar gives the room back), which stays as it was
    /// left from conversation to conversation, and another hides it.
    func testAtTheLargestTextSizeTheMemberListStartsHidden() throws {
        try launch([], largestText: true)
        let sidebar = app.sliders["Sidebar width"]
        let members = app.sliders["Member list width"]
        let button = memberListButton
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "the sidebar")
        XCTAssertFalse(members.exists, "no member list")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the title bar's Member List button")
        XCTAssertFalse(isOn(button), "which says the list is hidden: \(button.debugDescription)")
        let wide = points(sidebar)
        XCTAssertGreaterThan(wide, 270, "the sidebar takes the member list's room")
        shot("largest text, member list hidden")

        button.tap()
        XCTAssertTrue(members.waitForExistence(timeout: 5), "shown for a tap")
        XCTAssertTrue(isOn(button), "the button says so: \(button.debugDescription)")
        waitForPoints(sidebar, "the room given back") { $0 == 200 }
        shot("largest text, member list shown")

        // In other channels: as it was left.
        for channel in ["#swift", "#macdev"] {
            try XCTUnwrap(treeRow(channel), channel).tap()
            XCTAssertTrue(app.staticTexts[channel].waitForExistence(timeout: 5), "\(channel) open")
            XCTAssertTrue(members.waitForExistence(timeout: 5), "still shown in \(channel)")
        }

        button.tap()
        XCTAssertTrue(members.waitForNonExistence(timeout: 5), "hidden for another tap")
        XCTAssertFalse(isOn(button), "the button says so")
        waitForPoints(sidebar, "the room taken again") { $0 == wide }
    }

    /// What someone chose wins at the largest text sizes too: a member
    /// list they showed, and a width they dragged. At the default size the
    /// member list shows, as ever.
    func testAtTheLargestTextSizeAChoiceAndADraggedWidthWin() throws {
        try launch([])
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "the member list, at the default size")
        XCTAssertEqual(points(app.sliders["Sidebar width"]), 200, "the sidebar's own width")

        try launch(["memberList.visible=true"], largestText: true)
        XCTAssertTrue(app.sliders["Member list width"].waitForExistence(timeout: 5), "shown, as chosen")
        XCTAssertEqual(points(app.sliders["Sidebar width"]), 200, "no room to take")

        try launch(["sidebar.width=150"], largestText: true)
        let sidebar = app.sliders["Sidebar width"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["Member list width"].exists, "hidden, with no choice made")
        XCTAssertEqual(points(sidebar), 150, "the dragged width")
    }
}
