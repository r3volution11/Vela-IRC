// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore

extension VelaCommandCatalog {
    /// "Chat: Timestamps on the Left" and so on, for the current layout:
    /// the one the active tile shows, which its size can change
    /// (`WindowSizes`).
    var timestampPositionCommands: [VelaCommand] {
        let app = context.app
        return Self.timestampPositionCommands(
            app.settings, shownLayout: context.uiState.windowSizes.shownLayout(in: app.activeTileID, settings: app.settings)
        )
    }

    /// Static so tests can build them from a bare settings store. Each
    /// layout keeps its own position, so these set the current one's:
    /// `shownLayout`'s, when a tile's size has Vela show another than
    /// `chat.layout`. Choosing one also turns timestamps on.
    /// None in the custom layout, whose format says where the time goes.
    static func timestampPositionCommands(_ settings: SettingsStore, shownLayout: ChatLayout? = nil) -> [VelaCommand] {
        let layout = shownLayout ?? settings[.chatLayout]
        guard let key = SettingKey<TimestampPosition>.chatTimestampPosition(for: layout) else { return [] }
        let current = settings[.chatShowTimestamps] ? settings[key] : nil
        let layoutWords: [String] = switch layout {
        case .classic: ["classic"]
        case .grouped: ["modern", "grouped"]
        case .columns: ["compact", "columns"]
        case .custom: ["custom"]
        }
        func command(_ position: TimestampPosition, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "chat.timestampPosition.\(position.rawValue)", category: .chat, title: title, summary: summary,
                keywords: ["time", "timestamps", "clock", "position", "move", "layout"] + layoutWords + keywords,
                isChecked: current == position
            ) {
                settings[key] = position
                if !settings[.chatShowTimestamps] { settings[.chatShowTimestamps] = true }
            }
        }
        return [
            command(
                .left, "Timestamps on the Left",
                summary: "Shows each message's time before it, in the current layout",
                keywords: ["left", "before", "margin", "gutter"]),
            command(
                .right, "Timestamps on the Right",
                summary: "Shows each message's time at the right edge, in the current layout",
                keywords: ["right", "after", "end", "edge"]),
            command(
                .top, "Timestamps at the Top",
                summary: "Shows each message's time above it, in the current layout",
                keywords: ["top", "above", "header", "name"]),
            command(
                .bottom, "Timestamps at the Bottom",
                summary: "Shows each message's time below it, in the current layout",
                keywords: ["bottom", "below", "under"]),
        ]
    }
}
