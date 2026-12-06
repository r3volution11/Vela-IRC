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

/// Settings → Updates: whether Vela is up to date, Check for Updates, the
/// last check, the automatic settings (`updates.checkAutomatically`,
/// `updates.installAutomatically`) and the channel (`updates.channel`). In
/// Vela Dev everything is disabled, with the reason.
struct UpdatesPane: View {
    @Environment(AppModel.self) private var app
    @Environment(AppUpdates.self) private var updates
    @Environment(\.openURL) private var openURL

    static let privacyURL = URL(string: "https://velairc.app/help/privacy#updates")!

    var body: some View {
        @Bindable var settings = app.settings
        let available = updates.isAvailable
        let checks = settings[.updatesCheckAutomatically]
        let channel = settings[.updatesChannel]

        SettingsPage("Updates", subtitle: "New versions of Vela when you want them, without interruptions.", pane: .updates) {
            if updates.updater.unavailableReason == .developmentBuild {
                SettingsCallout(
                    .info, UpdateStatusText.developmentBuild,
                    message: "Vela Dev never checks for or installs updates, so it can't replace itself with a release. The release from velairc.app updates itself."
                )
            }

            SettingsSection("Vela \(updates.version.display)") {
                HStack(alignment: .center, spacing: 16) {
                    UpdateStatusLabel(showsLastCheck: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Check for Updates") { updates.checkForUpdates() }
                        .buttonStyle(ThemedButtonStyle())
                        .themedDisabled(!updates.canCheck)
                        .accessibilityHint(available ? "Looks for a new version of Vela now." : updates.statusLine)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(minHeight: 40)
            }

            SettingsSection(
                "Automatic Updates",
                footer: "An update check asks velairc.app for the newest version and sends only Vela's version. Updates download from GitHub. Nothing about you or how you use Vela is sent."
            ) {
                SettingsToggle(
                    "Check for updates automatically",
                    detail: "Once a day. A new version is offered when you open Vela or come back to your Mac after a while, not while you're chatting. Off, Vela checks only when you choose Check for Updates.",
                    isOn: $settings[.updatesCheckAutomatically]
                )
                .themedDisabled(!available)
                SettingsToggle(
                    "Install updates automatically",
                    detail: "Download new versions in the background and install them the next time you quit Vela, without asking.",
                    isOn: $settings[.updatesInstallAutomatically]
                )
                .themedDisabled(!available || !checks)
            }

            SettingsSection("Update Channel", footer: UpdateChannelText.warning) {
                SettingsSegmentedRow(
                    title: "Get updates",
                    detail: UpdateChannelText.choices,
                    selection: Binding(
                        get: { channel },
                        set: { updates.setChannel($0, in: app.settings) }
                    ),
                    options: [(.stable, UpdateChannel.stable.title), (.beta, UpdateChannel.beta.title)]
                )
                .themedDisabled(!available)
            }

            if available, updates.staysOnBeta(channel) {
                SettingsCallout(.info, UpdateChannelText.staysOnBetaTitle, message: UpdateChannelText.staysOnBeta) {
                    Button("Download Stable Version") { openURL(UpdateChannelLinks.stableDownloadURL) }
                        .buttonStyle(ThemedButtonStyle())
                        .help(UpdateChannelLinks.stableDownloadURL.absoluteString)
                        .accessibilityHint("Downloads Vela.dmg, the newest stable version, in your browser.")
                }
            }

            HStack(spacing: 16) {
                SettingsLinkButton("What an Update Check Sends", systemImage: "hand.raised") { openURL(Self.privacyURL) }
                    .help(Self.privacyURL.absoluteString)
                SettingsLinkButton("About Beta Versions", systemImage: "testtube.2") { openURL(UpdateChannelLinks.betaGuideURL) }
                    .help(UpdateChannelLinks.betaGuideURL.absoluteString)
            }
            .padding(.horizontal, 4)
        }
    }
}

/// What Settings → Updates and the palette say about the channel.
enum UpdateChannelText {
    /// The two choices, a line each.
    static let choices = "Stable: finished versions, for everyday use.\nBeta: the next version early, before it's finished. Betas can have bugs."

    /// The risk of a beta, under the choice.
    static let warning = "A beta can change your data, such as your message history, in ways an older stable version can't read. If you go back to an older stable version, it leaves that history untouched and works without it until a stable version catches up."

    static let staysOnBetaTitle = "Vela stays on this beta for now"

    /// Back on Stable from a beta.
    static let staysOnBeta = "Vela never installs an older version, so it keeps this beta until a stable version newer than it comes out, usually the final release of this version. To go back now, download the stable version and replace Vela with it."
}
