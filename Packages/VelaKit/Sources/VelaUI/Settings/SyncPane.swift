// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Settings → iCloud Sync: sync on or off for this device (`sync.enabled`),
/// its status, and what syncs: networks, passwords and themes, and which
/// groups of settings (`sync.deviceOnly`) stay on this device.
struct SyncPane: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.openURL) private var openURL

    static let guideURL = URL(string: "https://velairc.app/guide/icloud-sync")!

    var body: some View {
        @Bindable var settings = app.settings
        let sync = app.cloudSync
        let enabled = settings[.syncEnabled]
        let available = sync.map { $0.state != .notInThisBuild } ?? false

        SettingsPage("iCloud Sync", subtitle: "Your networks, passwords, themes and settings on your Macs, iPhones and iPads.", pane: .sync) {
            if !available {
                SettingsCallout(
                    .info, "iCloud sync isn't available in this build",
                    message: "It needs Vela's iCloud container, which only builds signed by Vela's team (or your own, with a provisioning profile) have."
                )
            }

            SettingsSection(
                "This \(DeviceWords.device)",
                footer: "The first time this \(DeviceWords.device) syncs, iCloud's settings win where the two differ, and the networks and themes in iCloud are added to this \(DeviceWords.device)'s. After that, each change goes everywhere, and where two devices change the same thing, the newer change wins."
            ) {
                SettingsToggle(
                    "Sync with iCloud",
                    detail: "With the Apple Account this \(DeviceWords.device) uses for iCloud. Each device you want to share with needs it turned on too.",
                    isOn: $settings[.syncEnabled]
                )
                .themedDisabled(!available)
                if enabled, let sync {
                    SyncStatusRow(sync: sync)
                }
            }

            if let sync, enabled, !sync.problems.isEmpty {
                SettingsCallout(.warning, "Some things didn't sync", message: sync.problems.joined(separator: "\n"))
            }

            SettingsSection("What Syncs", footer: Self.privacyNote) {
                SettingsToggle(
                    "Networks",
                    detail: "Servers, identities, channels to join, and the order of your networks and their channels and conversations. Client certificates stay on each device.",
                    isOn: $settings[.syncNetworks]
                )
                SettingsToggle(
                    "Passwords",
                    detail: sync?.canSyncPasswords == false
                        ? "Server passwords, SASL and NickServ passwords, channel keys, and AI and GIF keys, through iCloud Keychain. Not available in this build."
                        : "Server passwords, SASL and NickServ passwords, channel keys, and AI and GIF keys, through iCloud Keychain.",
                    isOn: $settings[.syncPasswords]
                )
                .themedDisabled(sync?.canSyncPasswords == false)
                SettingsToggle(
                    "Themes",
                    detail: "The themes in your Themes folder.",
                    isOn: $settings[.syncThemes]
                )
            }
            .themedDisabled(!enabled)

            SettingsSection(
                "Settings That Sync",
                footer: "Turned off, a group stays on this \(DeviceWords.device): what you choose here doesn't change the others. Single settings can stay too: list them in sync.deviceOnlyKeys."
            ) {
                ForEach(SyncGroup.allCases, id: \.self) { group in
                    SettingsToggle(group.title, detail: group.detail, isOn: syncs(group, in: settings))
                }
            }
            .themedDisabled(!enabled)

            HStack(spacing: 16) {
                SettingsLinkButton("About iCloud Sync", systemImage: "icloud") { openURL(Self.guideURL) }
                    .help(Self.guideURL.absoluteString)
                SettingsLinkButton("Settings That Stay Here", systemImage: "curlybraces") {
                    uiState.settingsEditor.showInEditor("sync.deviceOnlyKeys")
                }
            }
            .padding(.horizontal, 4)
        }
    }

    /// Whether `group` syncs: it's not in `sync.deviceOnly`.
    private func syncs(_ group: SyncGroup, in settings: SettingsStore) -> Binding<Bool> {
        Binding(
            get: { !settings[.syncDeviceOnly].contains(group) },
            set: { on in
                var kept = settings[.syncDeviceOnly].filter { $0 != group }
                if !on { kept.append(group) }
                // In the catalog's order, so the file reads the same way.
                settings[.syncDeviceOnly] = SyncGroup.allCases.filter(kept.contains)
            }
        )
    }

    static let privacyNote = "Settings, networks and themes are files in Vela's folder in your iCloud Drive, which you can edit in any app. Passwords are in iCloud Keychain, end-to-end encrypted. Nothing goes anywhere but your iCloud; Vela has no server of its own for this."
}

/// Up to date, syncing, or why not, with Sync Now and the iCloud Drive
/// folder.
private struct SyncStatusRow: View {
    @Environment(\.theme) private var theme
    let sync: CloudSyncController

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: systemImage)
                    .font(.ui(size: 13, weight: .medium))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                if let detail {
                    Text(detail)
                        .font(.ui(size: 11))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(macOS)
            if let folder = sync.folder {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .buttonStyle(ThemedButtonStyle())
            }
            #endif
            Button("Sync Now") { sync.syncNow() }
                .buttonStyle(ThemedButtonStyle())
                .themedDisabled(sync.state == .syncing || sync.state == .iCloudUnavailable || sync.state == .notInThisBuild)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch sync.state {
        case .off: "Off"
        case .notInThisBuild: "Not available in this build"
        case .iCloudUnavailable: "iCloud Drive is off"
        case .syncing: "Syncing…"
        case .downloading: "Downloading from iCloud…"
        case .upToDate: sync.problems.isEmpty ? "Up to date" : "Synced, with problems"
        }
    }

    private var detail: String? {
        switch sync.state {
        case .iCloudUnavailable:
            Self.iCloudOffAdvice
        case .upToDate, .downloading:
            sync.lastSynced.map { "Last synced \($0.formatted(.relative(presentation: .named)))" }
        default:
            nil
        }
    }

    /// Where to turn iCloud Drive on, in this device's words.
    static var iCloudOffAdvice: String {
        #if os(macOS)
        "Sign in to iCloud and turn on iCloud Drive in System Settings, then Vela syncs."
        #else
        "Sign in to iCloud and turn on iCloud Drive in Settings, then Vela syncs."
        #endif
    }

    private var systemImage: String {
        switch sync.state {
        case .off, .notInThisBuild: "icloud.slash"
        case .iCloudUnavailable: "exclamationmark.icloud"
        case .syncing, .downloading: "arrow.triangle.2.circlepath.icloud"
        case .upToDate: sync.problems.isEmpty ? "checkmark.icloud" : "exclamationmark.icloud"
        }
    }
}

extension SyncGroup {
    /// What's in the group, under its switch.
    var detail: String {
        switch self {
        case .themes: "The theme, the day and night themes, when Vela switches between them, and color customizations. Turn it off to give this device a look of its own."
        case .messages: "How messages look and behave: text size, layout, spacing, timestamps, nick colors, the message box."
        case .media: "Link previews, images, video and GIFs."
        case .notifications: "Notifications, highlight words and Activity."
        case .connections: "Reconnecting, channels and moderation."
        case .intelligence: "Apple Intelligence, AI providers and translation."
        case .layout: "Navigation, the sidebar, tabs and the member list. Usually different on each device."
        case .badge: "The Dock or Home Screen badge, bounces and the offline mark."
        case .typing: "Autocorrect, spelling, the send button and typing indicators."
        case .appIcon: "The app icon in the Dock or on the Home Screen."
        case .history: "Saving message history and chat logs."
        case .accessibility: "Reduce Motion, Differentiate Without Color, underlined links, nick colors and spoken mentions."
        }
    }
}
