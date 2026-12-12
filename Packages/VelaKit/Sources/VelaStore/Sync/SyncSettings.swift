// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

// What iCloud sync shares between a person's Macs, iPhones and iPads, which
// each device chooses for itself: sync on or off, networks, passwords and
// themes, and which groups of settings (or single keys) stay on this
// device. The defaults keep what usually differs per device local: the
// layout, the Dock or app icon badge, typing, the app icon, and history.
// Themes sync by default, and a device that wants its own (an iPhone with a
// different theme from the Mac and iPad, say) keeps the Themes group.

/// A group of settings that syncs, or stays on this device, as a whole
/// (`sync.deviceOnly`).
public enum SyncGroup: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// The theme, the day and night themes, how Vela switches between
    /// them, and color customizations (`appearance.*`, except the app icon
    /// and the message box border).
    case themes
    /// How messages look and behave (`chat.*`).
    case messages
    /// Link previews, images, video and GIFs.
    case media
    /// Notifications, highlight words and Activity.
    case notifications
    /// Your identity (nickname and backups), reconnecting, channels and
    /// moderation.
    case connections
    /// Apple Intelligence, AI providers and translation.
    case intelligence
    /// Navigation, the sidebar, tabs and the member list.
    case layout
    /// The Dock's badge, bounce and offline mark; the app icon's badge.
    case badge
    /// Autocorrect, spelling, the send button and typing indicators.
    case typing
    /// The app icon in the Dock or on the Home Screen.
    case appIcon
    /// Saving message history and chat logs.
    case history
    /// Settings → Accessibility: motion, color, links, nick colors and
    /// VoiceOver.
    case accessibility

    public var title: String {
        switch self {
        case .themes: "Themes"
        case .messages: "Messages"
        case .media: "Media and GIFs"
        case .notifications: "Notifications and Activity"
        case .connections: "Connections and Channels"
        case .intelligence: "Intelligence and Translation"
        case .layout: "Layout"
        case .badge: "Dock and Badge"
        case .typing: "Typing"
        case .appIcon: "App Icon"
        case .history: "History and Chat Logs"
        case .accessibility: "Accessibility"
        }
    }

    /// The groups that stay on each device unless a person chooses
    /// otherwise: what usually differs between a Mac, an iPhone and an iPad.
    public static let deviceOnlyByDefault: [SyncGroup] = [.layout, .badge, .typing, .appIcon, .history]

    /// Whole keys, ahead of the prefixes below.
    private var keys: [String] {
        switch self {
        case .appIcon: ["appearance.appIcon"]
        case .messages: ["appearance.messageBoxBorder"]
        default: []
        }
    }

    /// Key prefixes (the part before the first dot).
    private var prefixes: [String] {
        switch self {
        case .themes: ["appearance"]
        case .messages: ["chat"]
        case .media: ["media", "gifs"]
        case .notifications: ["notifications", "highlight", "activity"]
        case .connections: ["identity", "connection", "channels", "moderation", "discover"]
        case .intelligence: ["intelligence", "translation"]
        case .layout: ["navigation", "sidebar", "tabs", "memberList"]
        case .badge: ["dock"]
        case .typing: ["input"]
        case .appIcon: []
        case .history: ["history", "logging"]
        case .accessibility: ["accessibility"]
        }
    }

    /// The group a settings.json key belongs to, or nil for one in none
    /// (an unknown key, which syncs).
    public static func group(forKey key: String) -> SyncGroup? {
        if let group = allCases.first(where: { $0.keys.contains(key) }) { return group }
        let prefix = key.split(separator: ".", maxSplits: 1).first.map(String.init) ?? key
        return allCases.first { $0.prefixes.contains(prefix) }
    }
}

extension SettingKey where Value == Bool {
    public static var syncEnabled: SettingKey<Bool> {
        .init("sync.enabled", default: false,
              summary: "Sync with iCloud: share the networks, passwords, themes and settings chosen below with your other Macs, iPhones and iPads signed in to the same Apple Account. Off until you turn it on, on each device.")
    }
    public static var syncNetworks: SettingKey<Bool> {
        .init("sync.networks", default: true,
              summary: "With sync on, share your networks (their servers, identities, channels and order) through iCloud. Client certificates stay on each device.")
    }
    public static var syncPasswords: SettingKey<Bool> {
        .init("sync.passwords", default: true,
              summary: "With sync on, share passwords, SASL secrets and AI keys through iCloud Keychain, end-to-end encrypted.")
    }
    public static var syncThemes: SettingKey<Bool> {
        .init("sync.themes", default: true,
              summary: "With sync on, share the themes in your Themes folder through iCloud Drive.")
    }
}

extension SettingKey where Value == [SyncGroup] {
    public static var syncDeviceOnly: SettingKey<[SyncGroup]> {
        .init("sync.deviceOnly", default: SyncGroup.deviceOnlyByDefault,
              summary: "With sync on, the groups of settings that stay on this device instead of syncing: themes, messages, media, notifications, connections, intelligence, layout, badge, typing, appIcon, history or accessibility. Everything else in settings.json syncs.")
    }
}

extension SettingKey where Value == [String] {
    public static var syncDeviceOnlyKeys: SettingKey<[String]> {
        .init("sync.deviceOnlyKeys", default: [],
              summary: "With sync on, single settings.json keys that stay on this device even when their group syncs. List them by their full names.")
    }
}

/// Keys for iCloud sync, for `SettingsCatalog`.
enum SyncSettingsCatalog {
    static var descriptors: [SettingDescriptor] {
        [
            SettingKey.syncEnabled.descriptor,
            SettingKey.syncNetworks.descriptor,
            SettingKey.syncPasswords.descriptor,
            SettingKey.syncThemes.descriptor,
            SettingKey.syncDeviceOnly.descriptor,
            SettingKey.syncDeviceOnlyKeys.descriptor,
        ]
    }
}

/// Which settings.json keys this device shares through iCloud, from its own
/// settings: never `sync.*` (each device chooses for itself) or `updates.*`
/// (the Mac's direct download only), nor the groups and keys it keeps.
public struct SyncScope: Sendable, Equatable {
    public var deviceOnlyGroups: Set<SyncGroup>
    public var deviceOnlyKeys: Set<String>

    public init(deviceOnlyGroups: Set<SyncGroup> = Set(SyncGroup.deviceOnlyByDefault), deviceOnlyKeys: Set<String> = []) {
        self.deviceOnlyGroups = deviceOnlyGroups
        self.deviceOnlyKeys = deviceOnlyKeys
    }

    /// The scope a settings.json's values set (defaults for what's unset).
    public init(settings values: [String: JSONValue]) {
        let groups = SettingKey<[SyncGroup]>.syncDeviceOnly.value(from: values[SettingKey<[SyncGroup]>.syncDeviceOnly.key])
        let keys = SettingKey<[String]>.syncDeviceOnlyKeys.value(from: values[SettingKey<[String]>.syncDeviceOnlyKeys.key])
        self.init(deviceOnlyGroups: Set(groups), deviceOnlyKeys: Set(keys))
    }

    /// Whether `key` syncs from and to this device.
    public func syncs(_ key: String) -> Bool {
        if key.hasPrefix("sync.") || key.hasPrefix("updates.") { return false }
        if deviceOnlyKeys.contains(key) { return false }
        if let group = SyncGroup.group(forKey: key), deviceOnlyGroups.contains(group) { return false }
        return true
    }
}
