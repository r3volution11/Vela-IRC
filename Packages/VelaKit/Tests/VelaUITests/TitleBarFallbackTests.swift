// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

private func makeSettings(_ fallback: TabTitleBarFallback = .top) -> SettingsStore {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "VelaTitleBarFallback-\(UUID().uuidString)", directoryHint: .isDirectory)
        .appending(path: "settings.json")
    let settings = SettingsStore(fileURL: url, watchForChanges: false)
    settings[.navigationStyle] = .tabs
    settings[.tabsPlacement] = .titleBar
    settings[.tabsTitleBarFallback] = fallback
    return settings
}

/// Tabs in the title bar give way to another layout where fewer than three
/// channel tabs fit, and come back once four do (`tabs.titleBarFallback`).
@MainActor
@Suite("Tabs in the title bar giving way")
struct TitleBarFallbackTests {
    @Test func tabsThatFitCountsWholeTabs() {
        #expect(TitleBarFallback.tabsThatFit(room: 179, slot: 60) == 2)
        #expect(TitleBarFallback.tabsThatFit(room: 180, slot: 60) == 3)
        #expect(TitleBarFallback.tabsThatFit(room: 0, slot: 60) == 0)
        #expect(TitleBarFallback.tabsThatFit(room: -40, slot: 60) == 0)
        #expect(TitleBarFallback.tabsThatFit(room: 300, slot: 0) == 0)
    }

    @Test func fewerThanThreeGivesWayAndFourComeBack() {
        #expect(TitleBarFallback.isActive(wasActive: false, tabsThatFit: 0))
        #expect(TitleBarFallback.isActive(wasActive: false, tabsThatFit: 2))
        #expect(!TitleBarFallback.isActive(wasActive: false, tabsThatFit: 3))
        // Between the two, it stays as it was: a window on the edge
        // doesn't flip back and forth.
        #expect(TitleBarFallback.isActive(wasActive: true, tabsThatFit: 3))
        #expect(!TitleBarFallback.isActive(wasActive: true, tabsThatFit: 4))
    }

    @Test func aWindowTooNarrowGivesWayUntilItWidens() {
        var fit = TitleBarFit()
        fit.windowResized(to: 700, isCompact: false)
        // Room for two tabs of 50: the rest of the title bar takes 600.
        fit.measured(tabRoom: 100, slot: 50)
        #expect(fit.isActive)
        #expect(fit.fixedWidth == 600)
        fit.windowResized(to: 780, isCompact: false)
        #expect(fit.isActive, "room for three: not yet")
        fit.windowResized(to: 800, isCompact: false)
        #expect(!fit.isActive, "room for four: back in the title bar")
    }

    @Test func aWideWindowKeepsItsTabs() {
        var fit = TitleBarFit()
        fit.windowResized(to: 1200, isCompact: false)
        fit.measured(tabRoom: 500, slot: 50)
        #expect(!fit.isActive)
    }

    @Test func compactStartsGivenWayAndARegularWidthTriesAgain() {
        // On iPhone it starts given way, never measured.
        var fit = TitleBarFit()
        fit.isActive = true
        fit.windowResized(to: 402, isCompact: true)
        #expect(fit.isActive, "an iPhone held upright")
        fit.windowResized(to: 956, isCompact: false)
        #expect(!fit.isActive, "a regular width tries the title bar, which measures")
    }

    @Test func theFallbackIsTheLayoutThatShows() throws {
        let settings = makeSettings()
        let style = ChatStyle(settings: settings)
        #expect(style.applyingTitleBarFallback(.top, isActive: true).tabPlacement == .top)
        #expect(style.applyingTitleBarFallback(.bottom, isActive: true).tabPlacement == .bottom)
        #expect(style.applyingTitleBarFallback(.sidebar, isActive: true).navigationStyle == .sidebar)
        #expect(style.applyingTitleBarFallback(.focus, isActive: true).navigationStyle == .focus)
        let kept = style.applyingTitleBarFallback(.none, isActive: true)
        #expect(kept.navigationStyle == .tabs && kept.tabPlacement == .titleBar)
        let fits = style.applyingTitleBarFallback(.top, isActive: false)
        #expect(fits.tabPlacement == .titleBar, "tabs that fit stay in the title bar")
        settings[.tabsPlacement] = .bottom
        let bottom = ChatStyle(settings: settings).applyingTitleBarFallback(.top, isActive: true)
        #expect(bottom.tabPlacement == .bottom, "only tabs in the title bar give way")
    }

    @Test func theChannelTitleBarIsShownWhileTheTabsHaveGivenWay() {
        let settings = makeSettings()
        let uiState = UIState()
        #expect(!ChannelTitleBar.isShown(settings, uiState: uiState))
        #expect(ChannelTitleBar.canShow(settings, uiState: uiState))
        uiState.titleBarFit.isActive = true
        #expect(ChannelTitleBar.isShown(settings, uiState: uiState), "tabs on top, under the title bar")
        #expect(!ChannelTitleBar.canShow(settings, uiState: uiState), "nothing to show")
        settings[.tabsTitleBarFallback] = .none
        #expect(!ChannelTitleBar.isShown(settings, uiState: uiState), "kept in the title bar")
    }

    @Test func everyChoiceIsACardWithAPicture() {
        let values = PresetChoice.titleBarFallbacks.compactMap(\.titleBarFallback)
        #expect(values == TabTitleBarFallback.allCases)
        for choice in PresetChoice.titleBarFallbacks {
            #expect(!PresetPixelArt.runs(for: choice).isEmpty, "\(choice.name)'s picture")
        }
        for value in TabTitleBarFallback.allCases {
            #expect(TitleBarFallbackPicker.detail(for: value).isEmpty == false)
        }
        #expect(SettingKey<TabTitleBarFallback>.tabsTitleBarFallback.defaultValue == .top)
    }
}
