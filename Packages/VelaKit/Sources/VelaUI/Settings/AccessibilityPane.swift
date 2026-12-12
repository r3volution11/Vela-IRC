// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Settings → Accessibility: what Vela does with the system's
/// accessibility settings, and choices of its own. Reduce Motion and
/// Differentiate Without Color follow the system until changed here, for
/// calm or shapes in Vela without changing every app.
struct AccessibilityPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    /// The system's own settings, shown beside Vela's ("Same as macOS").
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var systemDifferentiatesWithoutColor

    var body: some View {
        @Bindable var settings = app.settings

        SettingsPage(
            "Accessibility",
            subtitle: "Contrast, color, motion, text size and VoiceOver. Vela follows your \(DeviceWords.system) settings until you change them here.",
            pane: .accessibility
        ) {
            HighContrastSection()

            SettingsSection("Color") {
                SystemFollowingToggleRow(
                    "Differentiate without color",
                    detail: "Show what's new, what mentions you and what's connected with shapes and symbols as well as color, and underline links.",
                    value: $settings[.accessibilityDifferentiateWithoutColor],
                    system: systemDifferentiatesWithoutColor,
                    systemPlace: Self.displaySettings
                ) {
                    settings.reset(.accessibilityDifferentiateWithoutColor)
                }
                SettingsToggle(
                    "Underline links",
                    detail: "Underline links in messages, so they don't stand out by color alone. Differentiate without color underlines them too.",
                    isOn: $settings[.accessibilityUnderlineLinks]
                )
                SettingsToggle(
                    "Color-blind-friendly nick colors",
                    detail: "Color nicks from a palette made for color blindness, in place of the theme's. Its colors stay apart with red-green and blue-yellow color blindness, in every theme.",
                    isOn: $settings[.accessibilityColorBlindNickColors]
                )
            }

            SettingsSection("Motion") {
                SystemFollowingToggleRow(
                    "Reduce motion",
                    detail: "Panels, lists and themes change without sliding or fading, and GIFs and What's New's clips wait for you to play them.",
                    value: $settings[.accessibilityReduceMotion],
                    system: systemReducesMotion,
                    systemPlace: Self.motionSettings
                ) {
                    settings.reset(.accessibilityReduceMotion)
                }
            }

            SettingsSection("Text", footer: Self.textFooter) {
                #if os(macOS)
                FontSizeRow(size: $settings[.chatFontSize])
                #endif
            }

            SettingsSection("VoiceOver") {
                SettingsToggle(
                    "Speak new mentions",
                    detail: "While VoiceOver is running, hear each new message that mentions you in the conversation you're reading, as it arrives.",
                    isOn: $settings[.accessibilityAnnounceMentions]
                )
            }
        }
    }

    /// Where Differentiate Without Color is in the system's settings.
    static var displaySettings: String {
        #if os(macOS)
        "System Settings → Accessibility → Display"
        #else
        "Settings → Accessibility → Display & Text Size"
        #endif
    }

    /// Where Reduce Motion is in the system's settings.
    static var motionSettings: String {
        #if os(macOS)
        "System Settings → Accessibility → Display"
        #else
        "Settings → Accessibility → Motion"
        #endif
    }

    static var textFooter: String {
        #if os(macOS)
        "The size of chat text. ⌘+ and ⌘− change it too, and Settings → Layout has the sidebar's."
        #else
        "Vela's text follows your text size, in Settings → Display & Brightness → Text Size, or Settings → Accessibility → Display & Text Size → Larger Text for bigger sizes."
        #endif
    }
}
