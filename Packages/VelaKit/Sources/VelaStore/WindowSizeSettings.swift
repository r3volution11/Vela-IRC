// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

// Vela 2.7's responsive layouts (WindowSize.swift): the switch they're
// built behind, the person's own switch for them
// (`navigation.fitToWindowSize`), and their choices for each window size.
//
// They're kept apart from SettingKeys.swift, as tiling's were, so they can
// follow ``WindowSizeFeature``: the catalog lists them only while it's on
// (`SettingsCatalog.all`). website/scripts/generate.mjs reads this file for
// velairc.app's settings reference, but documents its settings only while
// it says `isEnabled = true`: the enums, and
// `WindowSizeSettingsCatalog.descriptors` in order. Keep those shapes, or
// update the generator with them.

/// Fitting the layouts to the window: on in every build since Vela 2.7.
/// `--window-sizes off` turns it off for a run, so Vela lays out exactly
/// as 2.6 does (the website's screenshots and clips, which show each
/// layout as it's named), and `--window-sizes on` turns it on again.
nonisolated public enum WindowSizeFeature {
    public static let isEnabled = true

    /// Whether this run fits its layouts to the window: ``isEnabled``,
    /// unless the launch arguments say otherwise.
    public static let isActive: Bool = isActive(arguments: ProcessInfo.processInfo.arguments)

    /// `--window-sizes on|off` in `arguments`, or ``isEnabled``. The last
    /// one wins, so a screenshot can turn on what its script pins off.
    /// Whether the layouts fit the window now: this run fits them
    /// (``isActive``), and the person hasn't turned that off
    /// (`navigation.fitToWindowSize`, Fit layouts to the window). Off, Vela
    /// lays out as 2.6 does at every size, and the choices for each size
    /// wait, kept, for it to come back on.
    @MainActor
    public static func fits(in settings: SettingsStore) -> Bool {
        isActive && settings[.navigationFitToWindowSize]
    }

    public static func isActive(arguments: [String]) -> Bool {
        guard let index = arguments.lastIndex(of: "--window-sizes"), arguments.indices.contains(index + 1) else { return isEnabled }
        switch arguments[index + 1] {
        case "on": return true
        case "off": return false
        default: return isEnabled
        }
    }
}

// MARK: Choices

/// The message style for one window size (`chat.layoutBySize.*`):
/// Automatic, which is Vela's pick, or one of `chat.layout`'s.
public enum MessageStyleBySize: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case automatic
    case classic
    case grouped
    case columns
    case custom

    /// The style chosen; nil for Automatic.
    public var layout: ChatLayout? {
        self == .automatic ? nil : ChatLayout(rawValue: rawValue)
    }
}

/// The density in a short window (`chat.densityBySize.short`): Automatic,
/// which is Vela's pick, or one of Settings → Presets' densities.
public enum DensityBySize: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case automatic
    case compact
    case standard
    case comfortable

    /// The density chosen; nil for Automatic.
    public var choice: PresetChoice? {
        self == .automatic ? nil : PresetChoice.named(rawValue, on: .density)
    }
}

/// The window layout for one window size (`navigation.layoutBySize.*`):
/// Automatic, which is Vela's pick, or one of Settings → Presets' window
/// layouts.
public enum WindowLayoutBySize: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case automatic
    case sidebar
    case tabsOnTop
    case tabsInTitleBar
    case focus

    /// The window layout chosen; nil for Automatic.
    public var choice: PresetChoice? {
        self == .automatic ? nil : PresetChoice.named(rawValue, on: .windowLayout)
    }
}

// MARK: Keys

extension SettingKey where Value == Bool {
    /// The one switch for all of it: Settings → Layout and Settings →
    /// Messages, the first row of By Window Size. A device's own unless
    /// Layout syncs (`SyncGroup.layout`).
    public static var navigationFitToWindowSize: SettingKey<Bool> {
        .init("navigation.fitToWindowSize", default: true,
              summary: "Fit the layouts to each window's size: in narrow and medium windows and tiles, columns shows as grouped (Modern) where it doesn't fit and, with the sidebar layout, the sidebar steps back to its rail; in short ones, comfortable density becomes standard. Off, Vela lays out as you set it at every size, as Vela 2.6 did, and your choices for each size (chat.layoutBySize.*, chat.densityBySize.short, navigation.layoutBySize.*) are kept for when it's on again.")
    }
}

extension SettingKey where Value == MessageStyleBySize {
    public static var chatLayoutBySizeNarrow: SettingKey<MessageStyleBySize> {
        .init("chat.layoutBySize.narrow", default: .automatic,
              summary: "The message style in a narrow window or tile, under 40 em wide (an em is the chat text's size: 13 points on a Mac, 16 on iPhone and iPad). automatic is Vela's pick: grouped (Modern) in place of columns, which needs more room. Or classic, grouped, columns or custom there, whatever chat.layout is.")
    }
    public static var chatLayoutBySizeMedium: SettingKey<MessageStyleBySize> {
        .init("chat.layoutBySize.medium", default: .automatic,
              summary: "The message style in a window or tile 40 to 70 em wide. automatic is Vela's pick: grouped (Modern) in place of columns where columns would leave the messages' text under 25 em. Or classic, grouped, columns or custom there, whatever chat.layout is.")
    }
    public static var chatLayoutBySizeWide: SettingKey<MessageStyleBySize> {
        .init("chat.layoutBySize.wide", default: .automatic,
              summary: "The message style in a window or tile 70 em wide and wider. automatic keeps chat.layout. Or classic, grouped, columns or custom there.")
    }
    public static var chatLayoutBySizeShort: SettingKey<MessageStyleBySize> {
        .init("chat.layoutBySize.short", default: .automatic,
              summary: "The message style in a short window or tile, under 30 em tall, whatever its width. automatic goes by the width. Or classic, grouped, columns or custom in every short window.")
    }

    /// The key for a width.
    public static func chatLayoutBySize(_ width: WidthClass) -> SettingKey<MessageStyleBySize> {
        switch width {
        case .narrow: .chatLayoutBySizeNarrow
        case .medium: .chatLayoutBySizeMedium
        case .wide: .chatLayoutBySizeWide
        }
    }
}

extension SettingKey where Value == DensityBySize {
    public static var chatDensityBySizeShort: SettingKey<DensityBySize> {
        .init("chat.densityBySize.short", default: .automatic,
              summary: "The density in a short window or tile, under 30 em tall. automatic is Vela's pick: standard in place of comfortable (spacing set by hand stays as it is). Or compact, standard or comfortable there.")
    }
}

extension SettingKey where Value == WindowLayoutBySize {
    public static var navigationLayoutBySizeNarrow: SettingKey<WindowLayoutBySize> {
        .init("navigation.layoutBySize.narrow", default: .automatic,
              summary: "The window layout in a narrow window, under 40 em wide. automatic is Vela's pick: with the sidebar layout, the sidebar and the member list make room for the conversation. Or sidebar, tabsOnTop, tabsInTitleBar or focus there, laid out as you set them.")
    }
    public static var navigationLayoutBySizeMedium: SettingKey<WindowLayoutBySize> {
        .init("navigation.layoutBySize.medium", default: .automatic,
              summary: "The window layout in a window 40 to 70 em wide. automatic is Vela's pick: with the sidebar layout, the sidebar steps back to its rail while the member list shows. Or sidebar, tabsOnTop, tabsInTitleBar or focus there, laid out as you set them.")
    }
    public static var navigationLayoutBySizeWide: SettingKey<WindowLayoutBySize> {
        .init("navigation.layoutBySize.wide", default: .automatic,
              summary: "The window layout in a window 70 em wide and wider. automatic keeps navigation.style and tabs.placement. Or sidebar, tabsOnTop, tabsInTitleBar or focus there.")
    }
    public static var navigationLayoutBySizeShort: SettingKey<WindowLayoutBySize> {
        .init("navigation.layoutBySize.short", default: .automatic,
              summary: "The window layout in a short window, under 30 em tall, whatever its width. automatic goes by the width. Or sidebar, tabsOnTop, tabsInTitleBar or focus in every short window.")
    }

    /// The key for a width.
    public static func navigationLayoutBySize(_ width: WidthClass) -> SettingKey<WindowLayoutBySize> {
        switch width {
        case .narrow: .navigationLayoutBySizeNarrow
        case .medium: .navigationLayoutBySizeMedium
        case .wide: .navigationLayoutBySizeWide
        }
    }
}

// MARK: What they choose

/// The person's own choices for each window size, read from settings at
/// once (`ChatStyle`): nil for each that's Automatic.
public struct BySizeChoices: Hashable, Sendable {
    /// `chat.layoutBySize.*`.
    public var messageStyle = SizeChoices<ChatLayout>()
    /// `chat.densityBySize.short`.
    public var shortDensity: PresetChoice?
    /// `navigation.layoutBySize.*`.
    public var windowLayout = SizeChoices<PresetChoice>()

    public init() {}

    @MainActor
    public init(settings: SettingsStore) {
        messageStyle = SizeChoices(
            narrow: settings[.chatLayoutBySizeNarrow].layout,
            medium: settings[.chatLayoutBySizeMedium].layout,
            wide: settings[.chatLayoutBySizeWide].layout,
            short: settings[.chatLayoutBySizeShort].layout
        )
        shortDensity = settings[.chatDensityBySizeShort].choice
        windowLayout = SizeChoices(
            narrow: settings[.navigationLayoutBySizeNarrow].choice,
            medium: settings[.navigationLayoutBySizeMedium].choice,
            wide: settings[.navigationLayoutBySizeWide].choice,
            short: settings[.navigationLayoutBySizeShort].choice
        )
    }
}

// MARK: Catalog

/// The window sizes' settings, for `SettingsCatalog` (only while this run
/// fits its layouts to the window, `WindowSizeFeature.isActive`).
public enum WindowSizeSettingsCatalog {
    public static var descriptors: [SettingDescriptor] {
        guard WindowSizeFeature.isActive else { return [] }
        return [
            SettingKey.navigationFitToWindowSize.descriptor,
            SettingKey.chatLayoutBySizeNarrow.descriptor,
            SettingKey.chatLayoutBySizeMedium.descriptor,
            SettingKey.chatLayoutBySizeWide.descriptor,
            SettingKey.chatLayoutBySizeShort.descriptor,
            SettingKey.chatDensityBySizeShort.descriptor,
            SettingKey.navigationLayoutBySizeNarrow.descriptor,
            SettingKey.navigationLayoutBySizeMedium.descriptor,
            SettingKey.navigationLayoutBySizeWide.descriptor,
            SettingKey.navigationLayoutBySizeShort.descriptor,
        ]
    }

    /// Every one of them, on or off, in the catalog's order: for tests.
    static var allDescriptors: [SettingDescriptor] {
        [
            SettingKey.navigationFitToWindowSize.descriptor,
            SettingKey.chatLayoutBySizeNarrow.descriptor,
            SettingKey.chatLayoutBySizeMedium.descriptor,
            SettingKey.chatLayoutBySizeWide.descriptor,
            SettingKey.chatLayoutBySizeShort.descriptor,
            SettingKey.chatDensityBySizeShort.descriptor,
            SettingKey.navigationLayoutBySizeNarrow.descriptor,
            SettingKey.navigationLayoutBySizeMedium.descriptor,
            SettingKey.navigationLayoutBySizeWide.descriptor,
            SettingKey.navigationLayoutBySizeShort.descriptor,
        ]
    }

    /// Their names in the settings editor and the palette.
    static let names: [String: String] = [
        "navigation.fitToWindowSize": "Fit Layouts to the Window",
        "chat.layoutBySize.narrow": "Message Style in Narrow Windows",
        "chat.layoutBySize.medium": "Message Style in Medium Windows",
        "chat.layoutBySize.wide": "Message Style in Wide Windows",
        "chat.layoutBySize.short": "Message Style in Short Windows",
        "chat.densityBySize.short": "Density in Short Windows",
        "navigation.layoutBySize.narrow": "Window Layout in Narrow Windows",
        "navigation.layoutBySize.medium": "Window Layout in Medium Windows",
        "navigation.layoutBySize.wide": "Window Layout in Wide Windows",
        "navigation.layoutBySize.short": "Window Layout in Short Windows",
    ]

    /// Whether `key` is one of them.
    static func contains(_ key: String) -> Bool {
        names[key] != nil
    }
}
