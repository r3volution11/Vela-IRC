// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaStore

/// Vela 2.7's window sizes (`WindowSizeRules`): where Narrow, Medium, Wide
/// and Short begin and end at the Mac's 13-point text and iOS's 16, the give
/// at each line, the first measure, what Vela picks at each size and in
/// which order the person's own choices win, and what real devices come out
/// as.
@Suite("Window size rules")
struct WindowSizeRulesTests {
    private typealias Rules = WindowSizeRules

    // MARK: The lines, at the Mac's 13 points

    @Test func macWidthsWithoutHistory() {
        #expect(Rules.width(519, em: 13, was: nil) == .narrow)
        #expect(Rules.width(520, em: 13, was: nil) == .medium)
        #expect(Rules.width(909, em: 13, was: nil) == .medium)
        #expect(Rules.width(910, em: 13, was: nil) == .wide)
    }

    @Test func macWidthsKeepTheirClassForTwoEms() {
        // Narrow until 546 points (42 em).
        #expect(Rules.width(545, em: 13, was: .narrow) == .narrow)
        #expect(Rules.width(546, em: 13, was: .narrow) == .medium)
        // Medium goes Narrow at the plain line, not the give.
        #expect(Rules.width(520, em: 13, was: .medium) == .medium)
        #expect(Rules.width(519, em: 13, was: .medium) == .narrow)
        // Wide until under 884 points (68 em).
        #expect(Rules.width(884, em: 13, was: .wide) == .wide)
        #expect(Rules.width(883, em: 13, was: .wide) == .medium)
        #expect(Rules.width(909, em: 13, was: .medium) == .medium)
        #expect(Rules.width(910, em: 13, was: .medium) == .wide)
    }

    /// A window that jumps across a whole size (tiled, zoomed) lands where
    /// its width says.
    @Test func aJumpAcrossASizeLandsWhereTheWidthSays() {
        #expect(Rules.width(1200, em: 13, was: .narrow) == .wide)
        #expect(Rules.width(400, em: 13, was: .wide) == .narrow)
        #expect(Rules.width(700, em: 13, was: .narrow) == .medium)
        #expect(Rules.width(700, em: 13, was: .wide) == .medium)
    }

    @Test func macShortWithItsGive() {
        #expect(Rules.isShort(389, em: 13, was: nil))
        #expect(!Rules.isShort(390, em: 13, was: nil))
        #expect(Rules.isShort(415, em: 13, was: true))
        #expect(!Rules.isShort(416, em: 13, was: true))
        #expect(!Rules.isShort(390, em: 13, was: false))
    }

    @Test func macColumnsTextWithItsGive() {
        #expect(!Rules.columnsFit(textWidth: 324, em: 13, did: nil))
        #expect(Rules.columnsFit(textWidth: 325, em: 13, did: nil))
        #expect(Rules.columnsFit(textWidth: 325, em: 13, did: true))
        // Once it didn't fit: 26.5 em, 344.5 points.
        #expect(!Rules.columnsFit(textWidth: 344, em: 13, did: false))
        #expect(Rules.columnsFit(textWidth: 345, em: 13, did: false))
    }

    // MARK: The lines, at iOS's 16 points

    @Test func touchWidthsAndHeights() {
        #expect(Rules.width(639, em: 16, was: nil) == .narrow)
        #expect(Rules.width(640, em: 16, was: nil) == .medium)
        #expect(Rules.width(671, em: 16, was: .narrow) == .narrow)
        #expect(Rules.width(672, em: 16, was: .narrow) == .medium)
        #expect(Rules.width(1119, em: 16, was: nil) == .medium)
        #expect(Rules.width(1120, em: 16, was: nil) == .wide)
        #expect(Rules.width(1088, em: 16, was: .wide) == .wide)
        #expect(Rules.width(1087, em: 16, was: .wide) == .medium)
        #expect(Rules.isShort(479, em: 16, was: nil))
        #expect(!Rules.isShort(480, em: 16, was: nil))
        #expect(Rules.isShort(511, em: 16, was: true))
        #expect(!Rules.isShort(512, em: 16, was: true))
    }

    /// The text size moves the lines: at 18 points the Mac's smallest
    /// window is Narrow.
    @Test func biggerTextMakesTheSameWindowSmaller() {
        #expect(Rules.width(640, em: 13, was: nil) == .medium)
        #expect(Rules.width(640, em: 18, was: nil) == .narrow)
        #expect(Rules.width(1180, em: 13, was: nil) == .wide)
        #expect(Rules.width(1180, em: 18, was: nil) == .medium)
        #expect(Rules.width(1180, em: 30, was: nil) == .narrow)
    }

    // MARK: Devices, at their default text sizes

    private func size(_ width: Double, _ height: Double, em: Double) -> WindowSize {
        WindowSize(width: Rules.width(width, em: em, was: nil), isShort: Rules.isShort(height, em: em, was: nil))
    }

    /// Mac windows: the default 1180 × 740, the renders' 740 and 680, and
    /// the smallest at 18-point text. Measured by the window.
    @Test func macWindows() {
        #expect(size(1180, 740, em: 13) == WindowSize(width: .wide))
        #expect(size(740, 640, em: 13) == WindowSize(width: .medium))
        #expect(size(680, 640, em: 13) == WindowSize(width: .medium))
        #expect(size(640, 420, em: 13) == WindowSize(width: .medium))
        #expect(size(640, 420, em: 18) == WindowSize(width: .narrow, isShort: true))
        // The default window's conversation, beside the sidebar and the
        // member list (808 points), is Medium, with room for Columns.
        #expect(Rules.width(808, em: 13, was: nil) == .medium)
        #expect(Rules.columnsFit(textWidth: 808 - 219, em: 13, did: nil))
    }

    /// iPhones by their safe areas: upright Narrow; sideways Medium and
    /// Short, the Pro Max included.
    @Test func iPhones() {
        // iPhone 17 Pro, 402 × 874.
        #expect(size(402, 874 - 62 - 34, em: 16) == WindowSize(width: .narrow))
        #expect(size(874 - 2 * 62, 402 - 21, em: 16) == WindowSize(width: .medium, isShort: true))
        // iPhone 17 Pro Max, 440 × 956.
        #expect(size(440, 956 - 62 - 34, em: 16) == WindowSize(width: .narrow))
        #expect(size(956 - 2 * 62, 440 - 21, em: 16) == WindowSize(width: .medium, isShort: true))
        // iPhone 12 mini, 375 × 812.
        #expect(size(375, 812 - 50 - 34, em: 16) == WindowSize(width: .narrow))
        #expect(size(812 - 2 * 50, 375 - 21, em: 16) == WindowSize(width: .medium, isShort: true))
    }

    /// iPads: upright Medium, sideways Wide (an 11-inch's half of a split
    /// is Narrow).
    @Test func iPads() {
        // iPad Air 11-inch, 820 × 1180.
        #expect(size(820, 1180 - 44, em: 16) == WindowSize(width: .medium))
        #expect(size(1180, 820 - 44, em: 16) == WindowSize(width: .wide))
        #expect(size(590, 820 - 44, em: 16) == WindowSize(width: .narrow))
        // iPad Pro 13-inch, 1032 × 1376.
        #expect(size(1032, 1376 - 44, em: 16) == WindowSize(width: .medium))
        #expect(size(1376, 1032 - 44, em: 16) == WindowSize(width: .wide))
    }

    // MARK: The message style

    private func tile(_ width: WidthClass, short: Bool = false, columnsFit: Bool = true) -> TileSize {
        TileSize(size: WindowSize(width: width, isShort: short), columnsFit: columnsFit)
    }

    @Test func columnsBecomesModernWhereItDoesntFit() {
        let none = SizeChoices<ChatLayout>()
        #expect(Rules.messageStyle(own: .columns, at: tile(.narrow), chosen: none) == .grouped)
        #expect(Rules.messageStyle(own: .columns, at: tile(.medium), chosen: none) == .columns)
        #expect(Rules.messageStyle(own: .columns, at: tile(.medium, columnsFit: false), chosen: none) == .grouped)
        #expect(Rules.messageStyle(own: .columns, at: tile(.wide), chosen: none) == .columns)
        #expect(Rules.messageStyle(own: .columns, at: tile(.medium, short: true), chosen: none) == .columns)
    }

    @Test func otherStylesStayAtEverySize() {
        let none = SizeChoices<ChatLayout>()
        for own in [ChatLayout.grouped, .classic, .custom] {
            for width in WidthClass.allCases {
                #expect(Rules.messageStyle(own: own, at: tile(width, short: true, columnsFit: false), chosen: none) == own)
            }
        }
    }

    /// Short's choice, then the width's, then Vela's pick, then the
    /// person's own.
    @Test func theirChoicesWinInOrder() {
        let narrowColumns = SizeChoices<ChatLayout>(narrow: .columns)
        #expect(Rules.messageStyle(own: .columns, at: tile(.narrow), chosen: narrowColumns) == .columns)
        #expect(Rules.messageStyle(own: .grouped, at: tile(.narrow), chosen: narrowColumns) == .columns)
        #expect(Rules.messageStyle(own: .columns, at: tile(.medium, columnsFit: false), chosen: narrowColumns) == .grouped)

        let shortClassic = SizeChoices<ChatLayout>(narrow: .columns, short: .classic)
        #expect(Rules.messageStyle(own: .columns, at: tile(.narrow, short: true), chosen: shortClassic) == .classic)
        #expect(Rules.messageStyle(own: .columns, at: tile(.narrow), chosen: shortClassic) == .columns)
        #expect(Rules.messageStyle(own: .grouped, at: tile(.wide, short: true), chosen: shortClassic) == .classic)

        let wideModern = SizeChoices<ChatLayout>(wide: .grouped)
        #expect(Rules.messageStyle(own: .columns, at: tile(.wide), chosen: wideModern) == .grouped)
    }

    // MARK: The density

    @Test func comfortableBecomesStandardInAShortWindow() {
        let short = WindowSize(width: .medium, isShort: true)
        let tall = WindowSize(width: .medium)
        #expect(Rules.density(own: .comfortable, at: short, chosen: nil) == .standard)
        #expect(Rules.density(own: .comfortable, at: tall, chosen: nil) == .comfortable)
        #expect(Rules.density(own: .standard, at: short, chosen: nil) == .standard)
        #expect(Rules.density(own: .compact, at: short, chosen: nil) == .compact)
        // Spacing set by hand stays.
        #expect(Rules.density(own: nil, at: short, chosen: nil) == nil)
        // Their choice for Short wins there, and only there.
        #expect(Rules.density(own: .comfortable, at: short, chosen: .compact) == .compact)
        #expect(Rules.density(own: .comfortable, at: tall, chosen: .compact) == .comfortable)
        #expect(Rules.density(own: nil, at: short, chosen: .comfortable) == .comfortable)
    }

    // MARK: The panes

    @Test func panesInTheSidebarLayout() {
        let none = SizeChoices<PresetChoice>()
        func pick(_ width: WidthClass, short: Bool = false, panels: Bool) -> PanePick {
            Rules.panes(ownWindowLayout: .sidebar, at: WindowSize(width: width, isShort: short), chosen: none, hasPanels: panels)
        }
        #expect(pick(.narrow, panels: true) == .panels)
        #expect(pick(.narrow, panels: false) == .railByMembers)
        #expect(pick(.medium, panels: true) == .railByMembers)
        #expect(pick(.medium, short: true, panels: true) == .railByMembers)
        #expect(pick(.wide, panels: true) == .own)
        #expect(pick(.wide, short: true, panels: false) == .own)
    }

    @Test func panesStayInOtherLayoutsAndWhereTheyChose() {
        let none = SizeChoices<PresetChoice>()
        for layout in [NavigationStyle.tabs, .focus] {
            for width in WidthClass.allCases {
                #expect(Rules.panes(ownWindowLayout: layout, at: WindowSize(width: width), chosen: none, hasPanels: true) == .own)
            }
        }
        let mediumSidebar = SizeChoices<PresetChoice>(medium: .sidebar)
        #expect(Rules.panes(ownWindowLayout: .sidebar, at: WindowSize(width: .medium), chosen: mediumSidebar, hasPanels: true) == .own)
        #expect(Rules.panes(ownWindowLayout: .sidebar, at: WindowSize(width: .narrow), chosen: mediumSidebar, hasPanels: true) == .panels)
        let shortTabs = SizeChoices<PresetChoice>(short: .tabsOnTop)
        #expect(Rules.panes(ownWindowLayout: .sidebar, at: WindowSize(width: .narrow, isShort: true), chosen: shortTabs, hasPanels: true) == .own)
    }

    // MARK: The switch

    @Test func theLaunchArgumentsTurnItOnOrOff() {
        #expect(WindowSizeFeature.isActive(arguments: ["Vela", "--demo", "--window-sizes", "on"]))
        #expect(!WindowSizeFeature.isActive(arguments: ["Vela", "--window-sizes", "off"]))
        // The last one wins: a shot turns on what its script pins off.
        #expect(WindowSizeFeature.isActive(arguments: ["Vela", "--window-sizes", "off", "--set", "x=1", "--window-sizes", "on"]))
        #expect(!WindowSizeFeature.isActive(arguments: ["Vela", "--window-sizes", "on", "--window-sizes", "off"]))
        #expect(WindowSizeFeature.isActive(arguments: ["Vela"]) == WindowSizeFeature.isEnabled)
        #expect(WindowSizeFeature.isActive(arguments: ["Vela", "--window-sizes"]) == WindowSizeFeature.isEnabled)
        #expect(WindowSizeFeature.isActive(arguments: ["Vela", "--window-sizes", "maybe"]) == WindowSizeFeature.isEnabled)
        #expect(!WindowSizeFeature.isEnabled, "on before 2.7 ships")
    }
}
