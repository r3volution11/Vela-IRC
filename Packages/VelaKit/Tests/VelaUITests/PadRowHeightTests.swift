// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaStore
@testable import VelaUI

/// The sidebar's and member list's rows on iPhone and iPad
/// (`ChatStyle.touchSidebarRowHeight`): their own `sidebar.touchRowHeight`,
/// 32 points unless someone picks taller rows, growing with the larger
/// text sizes, and the network names above the channels
/// (`SidebarMetrics.headerHeight`). The Mac's `sidebar.rowHeight` keeps
/// its own points.
@MainActor
@Suite("iPhone and iPad row height")
struct PadRowHeightTests {
    /// iOS's text scales: 16/13 at the default text size, and about 3.84
    /// at the largest accessibility size (`ChatStyle.touchTextScale`).
    private let defaultScale = 16.0 / 13.0
    private let largestScale = 3.84

    private func rows(_ padRowHeight: Double?, mac: Double = 22, scale: Double) -> Double {
        ChatStyle.touchSidebarRowHeight(rowHeight: mac, padRowHeight: padRowHeight, textScale: scale)
    }

    @Test("A key of its own, 32 points by default, from 32 to 60")
    func theKey() {
        let key = SettingKey<Double>.sidebarTouchRowHeight
        #expect(key.key == "sidebar.touchRowHeight")
        #expect(key.defaultValue == 32)
        #expect(SettingsMetadata.numberRanges[key.key] == ChatStyle.padRowHeightRange)
        #expect(ChatStyle.padRowHeightRange == 32...60)
        #expect(SettingsCatalog.all.contains { $0.key == key.key })
        // The Mac's key is untouched.
        #expect(SettingKey<Double>.sidebarRowHeight.defaultValue == 22)
        #expect(SettingsMetadata.numberRanges["sidebar.rowHeight"] == 18...34)
    }

    @Test("It stays on each device with the rest of the layout")
    func syncsWithTheLayout() {
        #expect(SyncGroup.group(forKey: "sidebar.touchRowHeight") == .layout)
        #expect(SyncGroup.deviceOnlyByDefault.contains(.layout))
    }

    @Test("Rows are 32 points by default, and 44 when no height is given")
    func touchDefault() {
        #expect(rows(SettingKey<Double>.sidebarTouchRowHeight.defaultValue, scale: defaultScale) == 32)
        #expect(rows(nil, scale: defaultScale) == 44)
    }

    @Test("Taller rows, up to 60 points", arguments: [32.0, 36, 40, 44, 52, 60])
    func touchChoices(_ height: Double) {
        #expect(rows(height, scale: defaultScale) == height)
    }

    @Test("A height outside 32 to 60 in settings.json is kept in the range")
    func padOutOfRange() {
        #expect(rows(10, scale: defaultScale) == 32)
        #expect(rows(31.5, scale: defaultScale) == 32)
        #expect(rows(200, scale: defaultScale) == 60)
    }

    @Test("At the default text size the touch height decides, unless the Mac's rows grown by the text are taller")
    func macHeight() {
        #expect(rows(32, mac: 18, scale: defaultScale) == 32)
        #expect(rows(32, mac: 22, scale: defaultScale) == 32)
        #expect(rows(32, mac: 34, scale: defaultScale) == 34 * defaultScale)
    }

    @Test("At the largest text sizes, rows grow with the text whatever the setting")
    func growsWithText() {
        let grown = 22 * largestScale
        #expect(rows(32, scale: largestScale) == grown)
        #expect(rows(44, scale: largestScale) == grown)
        #expect(rows(nil, scale: largestScale) == grown)
        // A tall setting still wins over text that doesn't need it.
        #expect(rows(60, scale: 2) == 60)
    }

    @Test("The palette never offers it on the Mac, and the reference marks it iPhone and iPad")
    func touchOnly() {
        #expect(SettingCommands.touchOnly.contains("sidebar.touchRowHeight"))
        #expect(!SettingCommands.padOnly.contains("sidebar.touchRowHeight"))
        #expect(SettingCommands.touchOnly.isDisjoint(with: SettingCommands.padOnly))
        #expect(SettingCommands.macOnly.isDisjoint(with: SettingCommands.padOnly))
        #expect(!SettingCommands.offers("sidebar.touchRowHeight"))
    }

    #if os(macOS)
    @Test("On the Mac, a network's name is a row tall, with 10 points above")
    func macHeader() {
        #expect(SidebarMetrics.headerHeight(forRowHeight: 22) == 24)
        #expect(SidebarMetrics.groupGap(forRowHeight: 22) == 10)
    }
    #else
    @Test("On iPhone and iPad, a network's name is three quarters of a row, from 24 points")
    func touchHeader() {
        #expect(SidebarMetrics.headerHeight(forRowHeight: 32) == 24)
        #expect(SidebarMetrics.headerHeight(forRowHeight: 44) == 33)
        #expect(SidebarMetrics.headerHeight(forRowHeight: 60) == 45)
        #expect(SidebarMetrics.groupGap(forRowHeight: 32) == 6)
        #expect(SidebarMetrics.groupGap(forRowHeight: 15) == 4)
    }
    #endif
}
