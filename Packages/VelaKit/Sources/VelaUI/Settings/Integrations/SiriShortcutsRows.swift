// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

#if !os(macOS)
/// Settings → Siri & Spotlight on iPhone and iPad: what to ask Siri,
/// Vela's actions in Shortcuts, and what Spotlight shows. The Mac has the
/// same in Settings → Integrations, beside Alfred, Raycast and AppleScript.
struct SiriSpotlightPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    static let subtitle = "Ask Siri, use Vela's actions in Shortcuts, and find your channels and messages in Spotlight."

    var body: some View {
        @Bindable var settings = app.settings
        SettingsPage("Siri & Spotlight", subtitle: Self.subtitle, pane: .integrations) {
            SettingsSection(
                "Siri and Shortcuts",
                footer: "There's nothing to set up. On \(DeviceWords.system) 27 or later, Siri can also send and draft messages, and knows which channel is open, so “reply to this” works."
            ) {
                SiriPhrasesRow(phrases: ShortcutsIntegration.phrases)
                ShortcutsActionsRow(titles: ShortcutsIntegration.actionTitles)
            }
            HStack(spacing: 16) {
                SettingsLinkButton("Open Shortcuts", systemImage: "square.on.square") { openURL(ShortcutsIntegration.appURL) }
                SettingsLinkButton("About Siri and Shortcuts", systemImage: "waveform") { openURL(ShortcutsIntegration.guideURL) }
            }
            .padding(.horizontal, 4)

            SettingsSection(
                "Spotlight",
                footer: "Find your channels and the people you talk to, run Vela's actions such as Send Message or Catch Me Up, or choose Search in Vela to search your messages."
            ) {
                SettingsToggle(
                    "Show channels in Spotlight",
                    detail: "Channel names, and the people you talk to in private, in Spotlight's results. Siri still finds them by name when this is off.",
                    isOn: $settings[.intelligenceSpotlightChannels]
                )
                SettingsToggle(
                    "Search messages in Spotlight",
                    detail: SpotlightIntegration.messagesDetail(saves: settings[.historySave]),
                    isOn: Binding(
                        get: { settings[.historySave] && settings[.intelligenceSpotlightMessages] },
                        set: { settings[.intelligenceSpotlightMessages] = $0 }
                    )
                )
                .themedDisabled(!settings[.historySave])
            }
            HStack(spacing: 16) {
                SettingsLinkButton("About Spotlight", systemImage: "magnifyingglass") { openURL(SpotlightIntegration.guideURL) }
            }
            .padding(.horizontal, 4)
        }
    }
}
#endif

/// "Ask Siri" and a few example phrases.
struct SiriPhrasesRow: View {
    @Environment(\.theme) private var theme
    let phrases: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ask Siri")
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
            VStack(alignment: .leading, spacing: 3) {
                ForEach(phrases, id: \.self) { phrase in
                    Label("“\(phrase)”", systemImage: "waveform")
                        .labelStyle(SiriPhraseLabelStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

struct SiriPhraseLabelStyle: LabelStyle {
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
                .font(.ui(size: 10, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
            configuration.title
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .textSelection(.enabled)
        }
    }
}

/// Vela's actions in the Shortcuts app, by name.
struct ShortcutsActionsRow: View {
    @Environment(\.theme) private var theme
    let titles: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Actions in Shortcuts")
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
            Text(titles.joined(separator: ", "))
                .font(.ui(size: 11.5))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

