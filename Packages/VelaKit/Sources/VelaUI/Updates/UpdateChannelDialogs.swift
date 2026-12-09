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

extension View {
    /// The main window's questions about updates: switching channel from
    /// the command palette (``UIState/updateChannelSwitch``), and, at
    /// launch, message history a beta changed
    /// (`AppModel.historyIsFromNewerVersion`).
    func updateChannelDialogs() -> some View {
        modifier(UpdateChannelDialogs())
    }
}

private struct UpdateChannelDialogs: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(AppUpdates.self) private var updates
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Get beta updates?", isPresented: asking(.beta), titleVisibility: .visible) {
                Button("Switch to Beta") { updates.setChannel(.beta, in: app.settings) }
                Button("About Beta Versions") { openURL(UpdateChannelLinks.betaGuideURL) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(UpdateChannelText.betaQuestion)
            }
            .confirmationDialog("Get stable updates?", isPresented: asking(.stable), titleVisibility: .visible) {
                Button("Switch to Stable") { updates.setChannel(.stable, in: app.settings) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(UpdateChannelText.stableQuestion)
            }
            // App Store builds have no Beta channel: the App Store's next
            // update is the way out.
            .alert(NewerHistoryText.title(offersBeta: updates.isOffered), isPresented: newerHistory) {
                if updates.isOffered {
                    Button("Switch to Beta") {
                        Task { await updates.switchToBetaAndCheck(in: app.settings) }
                    }
                } else {
                    Button("OK", role: .cancel) {}
                }
                #if os(macOS)
                Button("Quit") { NSApplication.shared.terminate(nil) }
                #endif
            } message: {
                Text(NewerHistoryText.message(offersBeta: updates.isOffered))
            }
    }

    private func asking(_ channel: UpdateChannel) -> Binding<Bool> {
        Binding(
            get: { uiState.updateChannelSwitch == channel },
            set: { if !$0, uiState.updateChannelSwitch == channel { uiState.updateChannelSwitch = nil } }
        )
    }

    /// Asked once per run, while the history is left alone.
    private var newerHistory: Binding<Bool> {
        Binding(
            get: { app.historyIsFromNewerVersion && !uiState.newerHistoryAnswered },
            set: { if !$0 { uiState.newerHistoryAnswered = true } }
        )
    }
}

/// Switching channel: asked first, or straight away.
enum UpdateChannelSwitch {
    /// Whether switching to `channel` asks first: Beta always (its
    /// warning), Stable only on a beta, which stays for now.
    static func asks(switchingTo channel: UpdateChannel, isPrerelease: Bool) -> Bool {
        channel == .beta || isPrerelease
    }
}

/// What the main window says when a beta changed the message history and
/// this version left it alone.
enum NewerHistoryText {
    static let title = "A beta changed your message history"
    static let message = "A beta version of Vela changed your message history in a way this version can't read. To keep it safe, Vela leaves it untouched: until you use a version that can read it, saved messages don't show and new ones aren't saved.\n\nSwitch to Beta to get the newest beta, which can read it, or quit Vela."

    /// App Store builds (no Beta channel): a newer version, such as a beta
    /// of the direct download on the same Mac, changed it.
    static let appStoreTitle = "A newer Vela changed your message history"
    static let appStoreMessage = "A newer version of Vela changed your message history in a way this version can't read. To keep it safe, Vela leaves it untouched: until you use a version that can read it, saved messages don't show and new ones aren't saved.\n\nUpdate Vela from the App Store when a newer version is out."

    static func title(offersBeta: Bool) -> String { offersBeta ? title : appStoreTitle }
    static func message(offersBeta: Bool) -> String { offersBeta ? message : appStoreMessage }
}

extension UpdateChannelText {
    /// "Get beta updates?" from the palette.
    static let betaQuestion = "Vela will offer betas of the next version too, before they're finished. Betas can have bugs. \(warning)"

    /// "Get stable updates?" on a beta, from the palette.
    static let stableQuestion = "\(staysOnBeta) Settings → Updates has the link."
}
