// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// The window sizes' settings (`WindowSizeSettings.swift`): Fit layouts to
/// the window, on by default, and nine choices for each size, all Automatic
/// by default, listed only while the window sizes are on; their names and
/// panes; what syncs (the message choices, with Messages) and what stays on
/// the device (the switch and the layout choices, with Layout); values Vela
/// doesn't know read as Automatic; and a settings.json without them is
/// never written with them.
@MainActor
@Suite("Window size settings")
struct WindowSizeSettingsTests {
    /// Fit layouts to the window: the one switch for all of it.
    private let fitKey = "navigation.fitToWindowSize"
    /// The choices for each size.
    private let keys = [
        "chat.layoutBySize.narrow", "chat.layoutBySize.medium", "chat.layoutBySize.wide", "chat.layoutBySize.short",
        "chat.densityBySize.short",
        "navigation.layoutBySize.narrow", "navigation.layoutBySize.medium", "navigation.layoutBySize.wide", "navigation.layoutBySize.short",
    ]

    // MARK: The catalog

    /// On, as in every build since 2.7 (and in these tests), all ten are
    /// listed, once each, in order, the switch first: Settings, the editor,
    /// the palette and the validator know them. (`--window-sizes off` lists none, as 2.6
    /// had none: `theLaunchArgumentsTurnItOnOrOff` covers the switch.)
    @Test func onTheCatalogListsThemAll() {
        #expect(WindowSizeFeature.isActive)
        #expect(WindowSizeSettingsCatalog.descriptors.map(\.key) == [fitKey] + keys)
        let listed = SettingsCatalog.all.map(\.key)
        for key in [fitKey] + keys {
            #expect(listed.filter { $0 == key }.count == 1, "\(key) listed once")
        }
        #expect(SettingsCatalog.all.count == Set(SettingsCatalog.all.map(\.key)).count, "no key twice")
    }

    @Test func theirKeysAndDefaults() {
        let descriptors = WindowSizeSettingsCatalog.allDescriptors
        #expect(descriptors.map(\.key) == [fitKey] + keys)
        #expect(descriptors.first?.defaultValue == .bool(true), "on by default")
        #expect(descriptors.dropFirst().allSatisfy { $0.defaultValue == .string("automatic") })
        #expect(descriptors.allSatisfy { !$0.summary.isEmpty })
        // Nothing clashes with a key the catalog already has: the catalog
        // without them has none of their keys.
        let others = SettingsCatalog.all.filter { !WindowSizeSettingsCatalog.contains($0.key) }
        #expect(Set(others.map(\.key)).isDisjoint(with: descriptors.map(\.key)))
        #expect(SettingsCatalog.all.count == others.count + descriptors.count)
        let byKey = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.key, $0) })
        #expect(byKey["chat.layoutBySize.narrow"]?.enumValues == ["automatic", "classic", "grouped", "columns", "custom"])
        #expect(byKey["chat.densityBySize.short"]?.enumValues == ["automatic", "compact", "standard", "comfortable"])
        #expect(byKey["navigation.layoutBySize.short"]?.enumValues == ["automatic", "sidebar", "tabsOnTop", "tabsInTitleBar", "focus"])
    }

    /// Each choice names a real style, density or window layout.
    @Test func theirChoicesAreRealOnes() {
        #expect(MessageStyleBySize.automatic.layout == nil)
        #expect(MessageStyleBySize.allCases.dropFirst().map(\.layout) == ChatLayout.allCases.map { Optional($0) })
        #expect(DensityBySize.automatic.choice == nil)
        #expect(DensityBySize.allCases.dropFirst().compactMap(\.choice) == PresetAxis.density.choices)
        #expect(WindowLayoutBySize.automatic.choice == nil)
        #expect(WindowLayoutBySize.allCases.dropFirst().compactMap(\.choice) == PresetAxis.windowLayout.choices)
    }

    // MARK: Metadata

    @Test func theirNamesAndPanes() {
        let byKey = Dictionary(uniqueKeysWithValues: WindowSizeSettingsCatalog.allDescriptors.map { ($0.key, $0) })
        #expect(byKey["chat.layoutBySize.narrow"]?.name == "Message Style in Narrow Windows")
        #expect(byKey["chat.layoutBySize.short"]?.name == "Message Style in Short Windows")
        #expect(byKey["chat.densityBySize.short"]?.name == "Density in Short Windows")
        #expect(byKey["navigation.layoutBySize.medium"]?.name == "Window Layout in Medium Windows")
        #expect(byKey["chat.layoutBySize.wide"]?.title == "Chat: Message Style in Wide Windows")
        #expect(byKey[fitKey]?.name == "Fit Layouts to the Window")
        #expect(byKey[fitKey]?.settingsCategory == .layout)
        #expect(byKey[fitKey]?.settingsCategory?.paneID == "layout")
        for key in keys where key.hasPrefix("chat.") {
            #expect(byKey[key]?.settingsCategory == .chat)
            #expect(byKey[key]?.settingsCategory?.paneID == "messages")
        }
        for key in keys where key.hasPrefix("navigation.") {
            #expect(byKey[key]?.settingsCategory == .layout)
            #expect(byKey[key]?.settingsCategory?.paneID == "layout")
        }
        // Choices read as menus write them.
        #expect(SettingsMetadata.enumLabel("automatic") == "Automatic")
        #expect(SettingsMetadata.enumLabel("tabsOnTop") == "Tabs")
        #expect(SettingsMetadata.enumLabel("tabsInTitleBar") == "Compact Tabs")
    }

    // MARK: Sync

    /// The message choices sync with the rest of Messages; the layout
    /// choices stay on each device, as Layout does, unless it syncs. Sync
    /// settings can keep any one on a device.
    @Test func messageChoicesSyncAndLayoutChoicesStay() {
        let scope = SyncScope()
        for key in keys where key.hasPrefix("chat.") {
            #expect(scope.syncs(key), "\(key)")
            #expect(SyncGroup.group(forKey: key) == .messages)
        }
        for key in [fitKey] + keys where key.hasPrefix("navigation.") {
            #expect(!scope.syncs(key), "\(key)")
            #expect(SyncGroup.group(forKey: key) == .layout)
        }
        let kept = SyncScope(settings: ["sync.deviceOnlyKeys": .array([.string("chat.layoutBySize.narrow")])])
        #expect(!kept.syncs("chat.layoutBySize.narrow"))
        #expect(kept.syncs("chat.layoutBySize.medium"))
        let layoutSynced = SyncScope(settings: ["sync.deviceOnly": .array([])])
        #expect(layoutSynced.syncs("navigation.layoutBySize.narrow"))
        #expect(layoutSynced.syncs(fitKey), "with Layout, when it syncs")
    }

    // MARK: Fit layouts to the window

    /// The layouts fit the window while the run has the window sizes and
    /// the person's switch is on; off, they don't, and the choices for each
    /// size stay as they were, kept for when it's on again.
    @Test func theSwitchTurnsThemOffAndKeepsTheChoices() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        try writeString(#"{"chat.layoutBySize.narrow": "columns", "navigation.layoutBySize.medium": "focus"}"#, to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(store[.navigationFitToWindowSize])
        #expect(WindowSizeFeature.fits(in: store) == WindowSizeFeature.isActive)
        store[.navigationFitToWindowSize] = false
        #expect(!WindowSizeFeature.fits(in: store))
        #expect(store[.chatLayoutBySizeNarrow] == .columns, "kept")
        #expect(store[.navigationLayoutBySizeMedium] == .focus, "kept")
        store.flush()
        let saved = try readString(url)
        #expect(saved.contains("\"chat.layoutBySize.narrow\": \"columns\""))
        #expect(saved.contains("\"navigation.fitToWindowSize\": false"))
        store[.navigationFitToWindowSize] = true
        #expect(WindowSizeFeature.fits(in: store) == WindowSizeFeature.isActive)
    }

    /// A file from before the switch (2.7's betas, or 2.6) reads as on: the
    /// key is new and on by default, so nothing migrates.
    @Test func aFileWithoutTheSwitchFits() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        try writeString(#"{"chat.layout": "columns"}"#, to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(store[.navigationFitToWindowSize])
        #expect(!store.isSet(.navigationFitToWindowSize))
    }

    @Test func aMessageChoiceMergesLikeAnyOther() {
        let base: [String: JSONValue] = ["chat.layout": "columns"]
        let local: [String: JSONValue] = ["chat.layout": "columns", "chat.layoutBySize.narrow": "columns", "navigation.layoutBySize.medium": "focus"]
        let merged = SyncMerge.settings(base: base, local: local, remote: base, conflicts: .remote, scope: SyncScope())
        #expect(merged.remote == ["chat.layout": "columns", "chat.layoutBySize.narrow": "columns"])
        #expect(merged.local == local)
    }

    // MARK: Reading them

    @Test func valuesVelaDoesntKnowReadAsAutomatic() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        try writeString(#"{"chat.layoutBySize.narrow": "huge", "chat.densityBySize.short": 3, "navigation.layoutBySize.wide": "focus", "chat.layoutBySize.short": "classic"}"#, to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(store[.chatLayoutBySizeNarrow] == .automatic)
        #expect(store[.chatDensityBySizeShort] == .automatic)
        #expect(store[.navigationLayoutBySizeWide] == .focus)
        let choices = BySizeChoices(settings: store)
        #expect(choices.messageStyle == SizeChoices(short: .classic))
        #expect(choices.shortDensity == nil)
        #expect(choices.windowLayout == SizeChoices(wide: .focus))
    }

    @Test func theKeysForEachWidth() {
        #expect(WidthClass.allCases.map { SettingKey.chatLayoutBySize($0).key } == ["chat.layoutBySize.narrow", "chat.layoutBySize.medium", "chat.layoutBySize.wide"])
        #expect(WidthClass.allCases.map { SettingKey.navigationLayoutBySize($0).key } == ["navigation.layoutBySize.narrow", "navigation.layoutBySize.medium", "navigation.layoutBySize.wide"])
    }

    /// Reading the choices (as every chat style does) writes nothing: a
    /// settings.json without them stays without them.
    @Test func aFileWithoutThemStaysWithoutThem() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        let text = """
        {
            // Mine.
            "chat.layout": "columns",
            "chat.lineSpacing": 6, "chat.messageSpacing": 18
        }
        """
        try writeString(text, to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(BySizeChoices(settings: store) == BySizeChoices())
        store.flush()
        #expect(try readString(url) == text)
        store[.chatFontSize] = 14
        store.flush()
        let saved = try readString(url)
        #expect(saved.contains("// Mine."))
        for key in [fitKey] + keys { #expect(!saved.contains(key)) }
    }
}
