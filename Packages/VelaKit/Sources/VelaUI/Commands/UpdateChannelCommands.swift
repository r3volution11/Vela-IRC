// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

extension VelaCommandCatalog {
    /// "Updates: Switch to Beta" or "Updates: Switch to Stable" for the
    /// palette: whichever isn't the channel now (`updates.channel`), in a
    /// build that updates itself. Switching to Beta asks first, with its
    /// warning, in the main window; so does going back to Stable on a beta.
    var updateChannelCommands: [VelaCommand] {
        guard let updates = context.updates else { return [] }
        let settings = context.app.settings
        let uiState = context.uiState
        let isPrerelease = updates.version.isPrerelease
        return Self.updateChannelCommands(channel: settings[.updatesChannel], isAvailable: updates.isAvailable) { target in
            if UpdateChannelSwitch.asks(switchingTo: target, isPrerelease: isPrerelease) {
                uiState.updateChannelSwitch = target
            } else {
                updates.setChannel(target, in: settings)
            }
        }
    }

    /// Static so tests can build them without an app.
    static func updateChannelCommands(
        channel: UpdateChannel,
        isAvailable: Bool,
        switchTo: @escaping (UpdateChannel) -> Void
    ) -> [VelaCommand] {
        guard isAvailable else { return [] }
        let target: UpdateChannel = channel == .beta ? .stable : .beta
        let keywords = target == .beta
            ? ["beta", "channel", "prerelease", "pre-release", "early", "preview", "test", "update", "version"]
            : ["stable", "channel", "release", "leave beta", "update", "version"]
        return [
            VelaCommand(
                id: "updates.switchTo\(target.title)", category: .updates,
                title: "Switch to \(target.title)",
                summary: target == .beta
                    ? "Gets early versions of the next release, which can have bugs"
                    : "Goes back to finished versions meant for everyday use",
                keywords: keywords
            ) { switchTo(target) },
        ]
    }
}
