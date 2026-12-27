// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

private func makeSettings() -> SettingsStore {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "VelaBySize-\(UUID().uuidString)", directoryHint: .isDirectory)
        .appending(path: "settings.json")
    return SettingsStore(fileURL: url, watchForChanges: false)
}

/// Settings → Layout and Messages → By Window Size: what each size's row
/// says, what Automatic picks for the person's own choice, and the window
/// layout chosen for a size, which the window and its commands go by.
@MainActor
@Suite("By Window Size")
struct BySizeSectionTests {
    // MARK: The words

    /// The switch's words: a toggle's label in sentence case, and what it
    /// does in two short sentences. The palette and the editor call it by
    /// its name in Capital Case.
    @Test func theSwitchSaysWhatItDoes() {
        #expect(BySizeWords.fitTitle == "Fit layouts to the window")
        #expect(BySizeWords.fitDetail == "In smaller windows, Columns becomes Modern and the sidebar steps back. Off, your layout stays as you set it at every size.")
        #expect(SettingKey<Bool>.navigationFitToWindowSize.descriptor.name == "Fit Layouts to the Window")
    }

    /// The sizes in points at the chat text's size: 13 points on the Mac,
    /// 16 on iPhone and iPad.
    @Test func eachSizeSaysWhereItStartsAndEnds() {
        var mac = BySizeWords(ownStyle: .columns, ownWindowLayout: .sidebar, ownDensity: .standard, fontSize: 13)
        mac.isPhone = false
        #expect(mac.range(.narrow) == "Under 520 pt wide, like an iPhone upright.")
        #expect(mac.range(.medium) == "520 to 910 pt wide, like an iPad upright or half a Mac's screen.")
        #expect(mac.range(.wide) == "910 pt wide and more, like an iPad sideways or a whole Mac screen.")
        #expect(mac.range(.short) == "Under 390 pt tall, like an iPhone sideways.")
        var phone = BySizeWords(ownStyle: .columns, ownWindowLayout: .sidebar, ownDensity: .standard, fontSize: 16)
        phone.isPhone = true
        #expect(phone.range(.narrow) == "Under 640 pt wide, like this iPhone upright.")
        #expect(phone.range(.short) == "Under 480 pt tall, like this iPhone sideways.")
        #expect(phone.range(.medium) == "640 to 1120 pt wide, like an iPad upright or half a Mac's screen.")
    }

    @Test func eachRowSaysWhatAutomaticDoes() {
        var words = BySizeWords(ownStyle: .columns, ownWindowLayout: .sidebar, ownDensity: .standard, fontSize: 13)
        words.isPhone = false
        #expect(words.detail(.narrow, axis: .messageStyle) == "Under 520 pt wide, like an iPhone upright. Columns becomes Modern.")
        #expect(words.detail(.medium, axis: .messageStyle).hasSuffix("Columns stays while its text has 25 em; otherwise Modern."))
        #expect(words.detail(.wide, axis: .messageStyle).hasSuffix("As you chose."))
        #expect(words.detail(.short, axis: .messageStyle).hasSuffix("The window's width decides."))
        #expect(words.densityDetail == "Under 390 pt tall, like an iPhone sideways. Comfortable becomes Standard.")
        // The Mac has no panels: Narrow has the rail, as Medium does.
        words.hasPanels = false
        #expect(words.explanation(.narrow, axis: .windowLayout) == "The sidebar steps back to its rail while the member list shows.")
        words.hasPanels = true
        #expect(words.explanation(.narrow, axis: .windowLayout) == "The sidebar and the member list become panels, so the conversation has the width.")
        #expect(words.explanation(.medium, axis: .windowLayout) == "The sidebar steps back to its rail while the member list shows.")
        #expect(words.explanation(.short, axis: .windowLayout) == "The window's width decides.")
    }

    /// Automatic names Vela's pick for what the person chose.
    @Test func automaticNamesVelasPick() {
        var columns = BySizeWords(ownStyle: .columns, ownWindowLayout: .sidebar, ownDensity: .comfortable, fontSize: 13)
        columns.hasPanels = true
        #expect(columns.automaticMessageStyle(.narrow).title == "Automatic (Modern)")
        #expect(columns.automaticMessageStyle(.medium).title == "Automatic (Columns If It Fits)")
        #expect(columns.automaticMessageStyle(.wide).title == "Automatic (Columns)")
        #expect(columns.automaticMessageStyle(.short).title == "Automatic (By Width)")
        #expect(columns.automaticWindowLayout(.narrow).title == "Automatic (Sidebar as a Panel)")
        #expect(columns.automaticWindowLayout(.medium).title == "Automatic (Sidebar, Rail with Members)")
        #expect(columns.automaticWindowLayout(.wide).title == "Automatic (Sidebar)")
        #expect(columns.automaticWindowLayout(.short).title == "Automatic (By Width)")
        #expect(columns.automaticDensity.title == "Automatic (Standard)")
        columns.hasPanels = false
        #expect(columns.automaticWindowLayout(.narrow).title == "Automatic (Sidebar, Rail with Members)")

        // Modern and Tabs on Top: Vela changes neither.
        let modern = BySizeWords(ownStyle: .grouped, ownWindowLayout: .tabsOnTop, ownDensity: .compact, fontSize: 13)
        #expect(modern.automaticMessageStyle(.narrow).title == "Automatic (Modern)")
        #expect(modern.automaticMessageStyle(.medium).title == "Automatic (Modern)")
        #expect(modern.automaticWindowLayout(.narrow).title == "Automatic (Tabs on Top)")
        #expect(modern.automaticWindowLayout(.medium).title == "Automatic (Tabs on Top)")
        #expect(modern.automaticDensity.title == "Automatic (Compact)")
        // Set by hand: no choice of Presets' matches.
        let customized = BySizeWords(ownStyle: .classic, ownWindowLayout: nil, ownDensity: nil, fontSize: 13)
        #expect(customized.automaticWindowLayout(.wide).title == "Automatic (Customized)")
        #expect(customized.automaticDensity.title == "Automatic (Customized)")
    }

    @Test func eachMenuIsNamedForVoiceOver() {
        #expect(BySizeWords.spokenTitle(axis: "Message Style", size: .narrow) == "Message Style in Narrow Windows")
        #expect(BySizeWords.spokenTitle(axis: "Window Layout", size: .short) == "Window Layout in Short Windows")
        #expect(BySizeWords.densityRow == "Density in Short Windows")
        #expect(BySizeWords.Size.short.messageStyleKey.key == "chat.layoutBySize.short")
        #expect(BySizeWords.Size.medium.windowLayoutKey.key == "navigation.layoutBySize.medium")
    }

    // MARK: A window layout for a size

    /// The person's own, until a size has its own; Short's before the
    /// width's.
    @Test func theWindowShowsTheLayoutChosenForItsSize() {
        let settings = makeSettings()
        settings[.navigationStyle] = .sidebar
        let medium = WindowSize(width: .medium)
        #expect(ShownWindowLayout(settings: settings, window: medium) == ShownWindowLayout(navigation: .sidebar, tabPlacement: .top))
        settings[.navigationLayoutBySizeMedium] = .tabsInTitleBar
        let shown = ShownWindowLayout(settings: settings, window: medium)
        #expect(shown.navigation == .tabs && shown.tabPlacement == .titleBar && shown.chosenFor == medium)
        #expect(ShownWindowLayout(settings: settings, window: WindowSize(width: .wide)).navigation == .sidebar)
        #expect(ShownWindowLayout(settings: settings, window: nil).navigation == .sidebar, "off, or not measured yet")
        settings[.navigationLayoutBySizeShort] = .focus
        #expect(ShownWindowLayout(settings: settings, window: WindowSize(width: .medium, isShort: true)).navigation == .focus)
        #expect(ShownWindowLayout(settings: settings, window: WindowSize(width: .wide, isShort: true)).navigation == .focus)

        // The window's style, as its views get it (the choices for each
        // size are in it while the window sizes are on).
        var style = ChatStyle(settings: settings)
        style.bySize = BySizeChoices(settings: settings)
        #expect(style.applyingWindowLayout(medium).navigationStyle == .tabs)
        #expect(style.applyingWindowLayout(medium).tabPlacement == .titleBar)
        #expect(style.applyingWindowLayout(WindowSize(width: .wide)) == style)
        style.bySize = BySizeChoices()
        #expect(style.applyingWindowLayout(medium) == style, "nothing chosen for any size")
    }

    /// Hiding the channel title bar where the size has its own layout
    /// changes that size's: Tabs on Top becomes Tabs in Title Bar.
    @Test func theTitleBarChangesTheSizesOwnLayout() {
        let app = AppModel.demo()
        let settings = app.settings
        settings[.navigationStyle] = .sidebar
        settings[.navigationLayoutBySizeMedium] = .tabsOnTop
        let uiState = UIState(windowSizes: WindowSizes(isActive: true, forced: WindowSize(width: .medium)))
        uiState.windowSizes.measure(window: CGSize(width: 740, height: 600), em: 13)
        uiState.windowSizes.commit()
        #expect(uiState.shownWindowLayout(settings: settings).navigation == .tabs)
        #expect(ChannelTitleBar.canHide(settings, uiState: uiState))
        ChannelTitleBar.hide(settings: settings, uiState: uiState)
        #expect(settings[.navigationLayoutBySizeMedium] == .tabsInTitleBar)
        #expect(settings[.navigationStyle] == .sidebar, "the person's own stays")
        #expect(settings[.tabsPlacement] == .top)
        #expect(ChannelTitleBar.canShow(settings, uiState: uiState))
        ChannelTitleBar.show(settings: settings, uiState: uiState)
        #expect(settings[.navigationLayoutBySizeMedium] == .tabsOnTop)
    }
}

extension LinkSelectionTests {
    /// By Window Size in a hosted window. Nested in the serialized
    /// `LinkSelectionTests` with the other suites that use offscreen
    /// windows.
    @MainActor
    @Suite("By Window Size, hosted", .serialized)
    struct BySizeSectionHostedTests {
        /// Closed until it's opened; the card's Layout Settings… opens it.
        @Test func theCardsLayoutSettingsOpensIt() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 680, height: 700), configure: { app in
                app.settings[.chatLayout] = .columns
            }) {
                AnyView(ScrollView { BySizeSection(axis: .messageStyle).padding(20) })
            }
            defer { hosted.close() }
            let frames = hosted.accessibilityFrames()
            #expect(frames["By Window Size"] != nil)
            #expect(frames["Message Style in Narrow Windows"] == nil, "closed: \(frames.keys.sorted())")
            hosted.uiState.settingsSectionReveal = .messagesBySize
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                hosted.accessibilityFrames()["Message Style in Narrow Windows"] != nil
            }, "open")
            let open = hosted.accessibilityFrames()
            for title in ["Message Style in Medium Windows", "Message Style in Wide Windows", "Message Style in Short Windows", "Density in Short Windows"] {
                #expect(open[title] != nil, "\(title): \(open.keys.sorted())")
            }
        }

        /// Whether the element VoiceOver reads as `label` can be used, or
        /// nil if there's none.
        private func isEnabled(_ label: String, in hosted: KeyboardHostedWindow) -> Bool? {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func visit(_ object: AnyObject, depth: Int) -> Bool? {
                guard depth < 60 else { return nil }
                if (object.accessibilityLabel?() ?? nil) == label, let enabled = object.isAccessibilityEnabled?() {
                    return enabled
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = visit(child as AnyObject, depth: depth + 1) { return found }
                }
                return nil
            }
            return visit(hosted.window, depth: 0)
        }

        /// Fit layouts to the window is the first row in both panes, open or
        /// closed. Off, each size's menu is still there, with its choice,
        /// but can't be used, so VoiceOver says it's dimmed; on, it can.
        @Test(arguments: [BySizeSection.Axis.messageStyle, .windowLayout])
        func theSwitchIsItsFirstRowAndPausesTheMenus(axis: BySizeSection.Axis) async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 680, height: 900), configure: { app in
                app.settings[.chatLayout] = .columns
                app.settings[.chatLayoutBySizeNarrow] = .classic
            }) {
                AnyView(ScrollView { BySizeSection(axis: axis).padding(20) })
            }
            defer { hosted.close() }
            let settings = hosted.app.settings
            let closed = hosted.accessibilityFrames()
            let toggle = try #require(closed[BySizeWords.fitTitle], "the switch, closed: \(closed.keys.sorted())")
            let header = try #require(closed["By Window Size"])
            // AppKit's frames: y goes up the window.
            #expect(toggle.maxY <= header.minY + 1, "under the section's name: \(toggle), \(header)")
            hosted.uiState.settingsSectionReveal = SettingsReveal(pane: axis.pane, section: BySizeSection.revealID)
            let menu = axis == .messageStyle ? "Message Style in Narrow Windows" : "Window Layout in Narrow Windows"
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.accessibilityFrames()[menu] != nil }, "open")
            let open = hosted.accessibilityFrames()
            let menuFrame = try #require(open[menu])
            let toggleOpen = try #require(open[BySizeWords.fitTitle])
            #expect(toggleOpen.minY > menuFrame.maxY - 1, "the switch comes first: \(toggleOpen), \(menuFrame)")
            #expect(isEnabled(menu, in: hosted) == true)

            settings[.navigationFitToWindowSize] = false
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { isEnabled(menu, in: hosted) == false }, "dimmed")
            #expect(hosted.accessibilityFrames()[menu] != nil, "still there")
            #expect(settings[.chatLayoutBySizeNarrow] == .classic, "its choice kept")
            settings[.navigationFitToWindowSize] = true
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { isEnabled(menu, in: hosted) == true })
        }
    }
}
