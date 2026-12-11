// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaFoundation

/// Settings → Intelligence → Recap: whether it's offered
/// (`intelligence.recap`), and its model where there's a choice. Not
/// dimmed while Apple Intelligence is off: a Recap's log doesn't need it.
struct IntelligenceRecapSection: View {
    @Environment(AppModel.self) private var app
    @Environment(IntelligenceServices.self) private var intelligence

    var body: some View {
        @Bindable var settings = app.settings
        SettingsSection("Recap", footer: Self.footer) {
            SettingsToggle("Offer Recap", detail: Self.detail, isOn: $settings[.intelligenceRecap])
            if intelligence.models.hasChoices || settings.isSet(.intelligenceRecapModel) {
                AIModelSettingRow(
                    title: "Model",
                    detail: "Which model writes a Recap's summary. A Recap's Change Model menu tries another.",
                    key: .intelligenceRecapModel,
                    followsDefault: true
                )
                .disabled(!settings[.intelligenceRecap])
                .opacity(settings[.intelligenceRecap] ? 1 : 0.5)
            }
        }
    }

    /// Where Recap is: the Mac's Go menu; on iPhone and iPad the
    /// channel's menu and the palette (an iPad's menu bar has Go → Recap…
    /// too, with a keyboard).
    static let detail = Platform.isMac
        ? "Go → Recap… (⇧⌘R), the \(DeviceWords.contextMenu)s, the command palette, the Catch Me Up card and Siri."
        : "The menus of channels, conversations and networks, the command palette, the Catch Me Up card and Siri\(DeviceWords.device == "iPad" ? "; with a keyboard, Go → Recap… (⇧⌘R)" : "")."

    /// A Recap is a window on the Mac, a sheet on iPhone and iPad.
    static let footer = "A report of what was said in a channel, on a network or everywhere, by anyone or one person, since your first unread message or over a span you pick. Summaries are made on this \(DeviceWords.device), or by the model you chose; a log needs no model. Nothing is saved: a Recap lasts as long as its \(Platform.isMac ? "window" : "sheet"), and Done forgets it."
}
