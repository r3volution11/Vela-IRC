// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme
import VelaFoundation

/// What notifies you, the Dock icon's badge, offline mark and bouncing,
/// app-wide highlight words (and whether replies count), and the Activity
/// bell.
struct NotificationsPane: View {
    #if os(macOS)
    private static let systemName = "macOS"
    #else
    private static let systemName = DeviceWords.system
    #endif

    @Environment(AppModel.self) private var app

    /// How long Activity keeps a mention (`activity.keepRead`, `activity.keepUnread`).
    static let lifetimes: [(value: ActivityLifetime, label: String)] = [
        (.hour, "1 hour"), (.day, "1 day"), (.threeDays, "3 days"), (.week, "1 week"), (.month, "30 days"), (.forever, "Forever"),
    ]

    /// Where the list opens without the bell: the Mac's Go menu; on iPhone
    /// and iPad the command palette (and the iPad menu bar's Go menu, with a
    /// keyboard).
    static var activityButtonDetail: String {
        let shortcut = ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.activity)
        return Platform.isMac
            ? "A bell beside the channel buttons, with a count of unread mentions. Go → Activity (\(shortcut)) opens the list either way."
            : "A bell beside the channel buttons, with a count of unread mentions. Activity in the command palette (or \(shortcut) with a keyboard) opens the list either way."
    }

    var body: some View {
        @Bindable var settings = app.settings

        SettingsPage("Notifications", subtitle: "Decide what deserves your attention while Vela is in the background.", pane: .notifications) {
            SettingsSection("Notify Me About") {
                SettingsToggle(
                    "Highlights",
                    detail: "When someone mentions your nick or a highlight word.",
                    isOn: $settings[.notifyHighlights]
                )
                SettingsToggle(
                    "Private messages",
                    detail: "Every message in a one-to-one conversation.",
                    isOn: $settings[.notifyPrivateMessages]
                )
                SettingsToggle("Play a sound", isOn: $settings[.notifySound])
            }

            #if os(macOS)
            DockSettingsSection()
            #else
            AppIconBadgeSection()
            #endif

            SettingsSection(
                "Highlight Words",
                footer: "Your nick always counts as a highlight. Words here apply on every network; add network-specific words in that network's settings."
            ) {
                StringListEditor(
                    items: $settings[.highlightWords],
                    placeholder: "Add a word or phrase",
                    itemName: "highlight word",
                    emptyMessage: "No extra highlight words.",
                    monospaced: false
                )
                SettingsToggle(
                    "Count replies to you as mentions",
                    detail: "A reply to one of your messages notifies you and shows in Activity, even when it doesn't say your nick. Needs a server that supports IRCv3 replies.",
                    isOn: $settings[.highlightReplies]
                )
            }

            SettingsSection(
                "Activity",
                footer: "Activity lists the mentions of your nick, your highlight words and replies to you in channels, newest first. \(Platform.isMac ? "Clicking" : "Tapping") one shows its message. Mentions leave on their own after the times above."
            ) {
                SettingsToggle(
                    "Show Activity button",
                    detail: Self.activityButtonDetail,
                    isOn: $settings[.activityShowButton]
                )
                SettingsMenuRow(
                    title: "Keep read mentions",
                    detail: "Counted from when you read them: open one, read its channel or mark it read.",
                    selection: $settings[.activityKeepRead],
                    options: Self.lifetimes
                )
                SettingsMenuRow(
                    title: "Keep unread mentions",
                    detail: "Counted from when they were said, so nothing stays forever.",
                    selection: $settings[.activityKeepUnread],
                    options: Self.lifetimes
                )
            }

            SettingsSection(footer: "Banners, alerts, badges and Focus filters are managed by \(Self.systemName).") {
                SettingsRow("System notification settings", detail: "Choose banner style, lock screen previews and more.") {
                    Button("Open Notification Settings…") {
                        // Vela's own page in Settings on iPhone and iPad.
                        #if os(macOS)
                        let link = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                        #else
                        let link = UIApplication.openNotificationSettingsURLString
                        #endif
                        if let url = URL(string: link) {
                            Platform.open(url)
                        }
                    }
                    .buttonStyle(ThemedButtonStyle())
                }
            }
        }
    }
}

/// The Dock icon: its badge (`dock.showBadge`, `dock.badgeCounts`,
/// `dock.badgeStyle`), the offline mark (`dock.showOffline`) and bouncing
/// (`dock.bounce`, `dock.bounceFor`).
private struct DockSettingsSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var settings = app.settings
        let showsBadge = settings[.dockShowBadge]
        let bounces = settings[.dockBounce] != .off

        SettingsSection(
            "Dock",
            footer: "Muted channels and conversations never count toward the badge or bounce the icon. Each message counts once, so a mention isn't counted twice with All channel messages on."
        ) {
            SettingsToggle(
                "Show a badge on the Dock icon",
                detail: "Counts the unread messages you choose below.",
                isOn: $settings[.dockShowBadge]
            )
            SettingsRow("Count", detail: "Messages you haven't read yet. Joins, parts and other events never count.") {
                DockChoiceList(
                    title: "Count",
                    options: [
                        (.mentions, "Mentions and highlight words"),
                        (.privateMessages, "Private messages"),
                        (.channels, "All channel messages"),
                    ],
                    selection: $settings[.dockBadgeCounts]
                )
            }
            .themedDisabled(!showsBadge)
            SettingsSegmentedRow(
                title: "Style",
                detail: "99+ stops counting at 99. Dot shows that something's new, without a number.",
                selection: $settings[.dockBadgeStyle],
                options: [(.capped, "99+"), (.exact, "Exact"), (.dot, "Dot")]
            )
            .themedDisabled(!showsBadge)
            SettingsRow(
                "Show when a network is offline",
                detail: "A small amber mark on the Dock icon when a network drops and isn't back within about 10 seconds. Networks you disconnect don't count.",
                labelsControl: true
            ) {
                HStack(spacing: 12) {
                    #if os(macOS)
                    OfflineMarkPreview(icon: settings[.appearanceAppIcon])
                    #endif
                    Toggle("Show when a network is offline", isOn: $settings[.dockShowOffline])
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .accessibilityHint("A small amber mark on the Dock icon when a network drops and isn't back within about 10 seconds.")
                }
            }
            SettingsMenuRow(
                title: "Bounce the Dock icon",
                detail: "For new messages while Vela is in the background.",
                selection: $settings[.dockBounce],
                options: [(.off, "Off"), (.once, "Once"), (.untilActive, "Until you switch to Vela")]
            )
            SettingsRow("Bounce for", detail: "Which messages bounce the icon.") {
                DockChoiceList(
                    title: "Bounce for",
                    options: [
                        (.mentions, "Mentions and highlight words"),
                        (.privateMessages, "Private messages"),
                    ],
                    selection: $settings[.dockBounceFor]
                )
            }
            .themedDisabled(!bounces)
        }
    }
}

#if !os(macOS)
/// iPhone and iPad: the badge on Vela's app icon, from the Dock's settings
/// (`dock.showBadge`, `dock.badgeCounts`). An app icon's badge is always a
/// number, so there's no style, and nothing bounces.
private struct AppIconBadgeSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var settings = app.settings
        let showsBadge = settings[.dockShowBadge]
        SettingsSection(
            "App Icon Badge",
            footer: "Muted channels and conversations never count. Each message counts once, so a mention isn't counted twice with All channel messages on. The badge needs notifications allowed for Vela in \(DeviceWords.settingsApp)."
        ) {
            SettingsToggle(
                "Show a badge on the app icon",
                detail: "Counts the unread messages you choose below, on the Home Screen and in the App Library.",
                isOn: $settings[.dockShowBadge]
            )
            Group {
                SettingsToggle("Mentions and highlight words", isOn: count(.mentions, in: $settings[.dockBadgeCounts]))
                SettingsToggle("Private messages", isOn: count(.privateMessages, in: $settings[.dockBadgeCounts]))
                SettingsToggle("All channel messages", isOn: count(.channels, in: $settings[.dockBadgeCounts]))
            }
            .themedDisabled(!showsBadge)
        }
    }

    /// Whether `value` is counted, kept in the settings' order.
    private func count(_ value: DockBadgeCount, in selection: Binding<[DockBadgeCount]>) -> Binding<Bool> {
        Binding(
            get: { selection.wrappedValue.contains(value) },
            set: { isOn in
                var chosen = Set(selection.wrappedValue)
                if isOn { chosen.insert(value) } else { chosen.remove(value) }
                selection.wrappedValue = DockBadgeCount.allCases.filter(chosen.contains)
            }
        )
    }
}
#endif

/// Checkboxes for a list setting with a fixed set of values, kept in the
/// order of `options`.
private struct DockChoiceList<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    @Binding var selection: [Value]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(options, id: \.value) { option in
                Toggle(option.label, isOn: binding(for: option.value))
                    #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
                    .controlSize(.small)
                    .accessibilityLabel("\(title): \(option.label)")
            }
        }
        .fixedSize()
    }

    private func binding(for value: Value) -> Binding<Bool> {
        Binding(
            get: { selection.contains(value) },
            set: { isOn in
                var chosen = Set(selection)
                if isOn { chosen.insert(value) } else { chosen.remove(value) }
                selection = options.map(\.value).filter(chosen.contains)
            }
        )
    }
}

#if os(macOS)
/// The current Dock icon with the offline mark, small, beside its switch.
private struct OfflineMarkPreview: View {
    let icon: AppIcon

    var body: some View {
        if let image = DockIcon.offlineMarkPreview(for: icon) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 46, height: 46)
                .help("The offline mark on the Dock icon")
                .accessibilityHidden(true)
        }
    }
}
#endif
