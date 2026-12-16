// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

extension PresetChoice {
    /// When Tabs Don't Fit's choices (`tabs.titleBarFallback`), drawn as the
    /// layouts they show, with Presets' cards (`TitleBarFallbackPicker`).
    /// Not a Presets row: their axis is only for the cards.
    static let fallbackTop = fallback(.top, name: "Tabs on Top", summary: "Under the channel title bar.", systemImage: "rectangle.topthird.inset.filled")
    static let fallbackBottom = fallback(.bottom, name: "Tabs at the Bottom", summary: "Above the message box.", systemImage: "rectangle.bottomthird.inset.filled")
    static let fallbackSidebar = fallback(.sidebar, name: "Sidebar", summary: "Networks and channels in a list on the left.", systemImage: "sidebar.left")
    static let fallbackFocus = fallback(.focus, name: "Focus", summary: "Just the conversation.", systemImage: "rectangle.center.inset.filled")
    static let fallbackNone = fallback(.none, name: "Keep Tabs in Title Bar", summary: "The rest are in the » menu.", systemImage: "menubar.rectangle")

    static let titleBarFallbacks: [PresetChoice] = [fallbackTop, fallbackBottom, fallbackSidebar, fallbackFocus, fallbackNone]

    private static func fallback(_ value: TabTitleBarFallback, name: String, summary: String, systemImage: String) -> PresetChoice {
        PresetChoice(
            axis: .windowLayout, id: "titleBarFallback.\(value.rawValue)", name: name, summary: summary,
            systemImage: systemImage, values: [SettingKey<TabTitleBarFallback>.tabsTitleBarFallback.key: .string(value.rawValue)]
        )
    }

    /// The setting's value a When Tabs Don't Fit choice sets.
    var titleBarFallback: TabTitleBarFallback? {
        guard id.hasPrefix("titleBarFallback.") else { return nil }
        return TabTitleBarFallback(rawValue: String(id.dropFirst("titleBarFallback.".count)))
    }
}

/// Settings → Layout → Tabs: what shows where tabs in the title bar don't
/// fit (`tabs.titleBarFallback`, `TitleBarFallback`), as Presets' pictured
/// cards, with what the chosen one does under them, naming where the tabs
/// go.
struct TitleBarFallbackPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText

    static let title = "When Tabs Don't Fit"

    var body: some View {
        let settings = app.settings
        let chosen = settings[.tabsTitleBarFallback]
        let current = PresetChoice.titleBarFallbacks.first { $0.titleBarFallback == chosen }
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.title)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .accessibilityAddTraits(.isHeader)
            PresetChoicePicker(
                axis: .windowLayout,
                current: current,
                arrangement: PresetCardGrid(minimumItemWidth: isLargeText ? 280 : 112, spacing: 10),
                choices: PresetChoice.titleBarFallbacks,
                title: Self.title
            ) { choice in
                if let value = choice.titleBarFallback { settings[.tabsTitleBarFallback] = value }
            } item: { choice, state in
                PresetChoiceCard(choice: choice, state: state) {
                    PresetPixelPicture(choice: choice)
                }
            }
            Text(Self.detail(for: chosen))
                .font(.ui(size: 11.5))
                .settingsNoteForeground()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    /// What `fallback` does, naming where the tabs go.
    static func detail(for fallback: TabTitleBarFallback) -> String {
        let room = Platform.isMac
            ? "With tabs in the title bar, where fewer than three channel tabs fit beside the networks (a narrow window, several networks)"
            : "With tabs in the title bar, where fewer than three channel tabs fit beside the networks (an iPhone held upright, a narrow window)"
        switch fallback {
        case .top:
            return "\(room), the tabs move to the top, under the channel title bar. They go back into the title bar when there's room."
        case .bottom:
            return "\(room), the tabs move to the bottom, above the message box. They go back into the title bar when there's room."
        case .sidebar:
            return "\(room), the sidebar takes the tabs' place. The tabs come back to the title bar when there's room."
        case .focus:
            let switching = Platform.isMac ? "⌘P goes to another conversation" : "tap the conversation's name to go to another"
            return "\(room), Vela switches to Focus: \(switching). The tabs come back to the title bar when there's room."
        case .none:
            return Platform.isMac
                ? "The tabs stay in the title bar at every width, and the ones that don't fit are in its » menu."
                : "The tabs stay in the title bar at every width, and the ones that don't fit are in its » menu (All Conversations on iPhone)."
        }
    }
}
