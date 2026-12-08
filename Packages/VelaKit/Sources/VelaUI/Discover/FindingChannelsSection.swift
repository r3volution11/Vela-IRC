// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Settings → Networks → Finding Channels: what Discover and Find Channels
/// search, and what they leave out (`discover.*`).
struct FindingChannelsSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL

    static let erkstatsPrivacy = URL(string: "https://erkstats.info/privacy")!

    var body: some View {
        @Bindable var settings = app.settings
        SettingsSection(
            "Finding Channels",
            footer: "Discover and Find Channels use only public information: your networks' own channel lists and erkstats.info. Vela keeps no list of its own and promotes no channel. Networks don't label channels for adults, so the filter goes by names and topics; Report and Hide cover what it misses."
        ) {
            SettingsToggle(
                "Search other networks through erkstats.info",
                detail: "Channels across IRC, counted by erkstats.info. It gets only what you type, never your nick, your networks or your messages, and keeps searches without your IP address.",
                isOn: $settings[.discoverOtherNetworks]
            )
            #if os(macOS)
            SettingsToggle(
                "Show channels for adults",
                detail: "Off, channels whose names or topics are for adults are hidden on every device that syncs. Only a Mac can turn this on.",
                isOn: $settings[.discoverShowAdultChannels]
            )
            #else
            SettingsRow(
                "Channels for adults",
                detail: settings[.discoverShowAdultChannels]
                    ? "Shown, because it was turned on on a Mac."
                    : "Hidden. Only a Mac can show them: Settings → Networks there."
            ) {
                EmptyView()
            }
            #endif
            SettingsMenuRow(
                title: "Leave out small channels",
                detail: "Channels with fewer people than this don't show.",
                selection: $settings[.discoverMinimumPeople],
                options: Self.minimumOptions(including: settings[.discoverMinimumPeople])
            )
            hiddenChannels
        }
        HStack(spacing: 16) {
            SettingsLinkButton("erkstats.info's Privacy Policy", systemImage: "hand.raised") { openURL(Self.erkstatsPrivacy) }
        }
        .padding(.horizontal, 4)
    }

    static func minimumOptions(including current: Int) -> [(value: Int, label: String)] {
        var values = [0, 2, 3, 5, 10, 25, 50]
        if !values.contains(current) {
            values.append(current)
            values.sort()
        }
        return values.map { ($0, $0 == 0 ? "Show them all" : "Fewer than \($0)") }
    }

    @ViewBuilder
    private var hiddenChannels: some View {
        let hidden = app.settings[.discoverHiddenChannels]
        SettingsRow(
            "Hidden channels",
            detail: hidden.isEmpty ? "Channels you hide from Discover and Find Channels show here." : "\(hidden.count) hidden on every device that syncs."
        ) {
            EmptyView()
        }
        ForEach(hidden, id: \.self) { id in
            HStack {
                Text(Self.label(for: id))
                    .font(.ui(size: 12.5))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                Spacer()
                Button("Show Again") { app.discovery.unhide(id) }
                    .buttonStyle(ThemedButtonStyle())
                    .accessibilityLabel("Show \(Self.label(for: id)) again")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
    }

    /// "irc.libera.chat/#python" → "#python on irc.libera.chat".
    static func label(for id: String) -> String {
        guard let slash = id.firstIndex(of: "/") else { return id }
        return "\(id[id.index(after: slash)...]) on \(id[..<slash])"
    }
}
