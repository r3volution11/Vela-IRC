// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Mac-only: Dock icon commands; iPhone and iPad get alternate app icons.
#if os(macOS)

import SwiftUI
import VelaCore
import VelaStore

extension VelaCommandCatalog {
    /// The Dock icon (`appearance.appIcon`), for the palette.
    var appIconCommands: [VelaCommand] { Self.appIconCommands(context.app.settings) }

    /// Static so tests can build them from a bare settings store.
    static func appIconCommands(_ settings: SettingsStore) -> [VelaCommand] {
        let current = settings[.appearanceAppIcon]
        let keywords = ["dock", "dock icon", "app icon", "icon", "colorway", "colourway"]
        let next = VelaCommand(
            id: "appearance.nextAppIcon", category: .appearance, title: "Next App Icon",
            summary: "Switches the Dock icon to its next color style",
            keywords: keywords + ["cycle", "change"]
        ) { settings[.appearanceAppIcon] = DockIcon.next(after: current) }
        return [next] + AppIcon.allCases.map { icon in
            VelaCommand(
                id: "appearance.appIcon.\(icon.rawValue)", category: .appearance, title: "App Icon: \(DockIcon.title(icon))",
                summary: appIconSummary(icon),
                keywords: keywords + (icon == .vela ? ["default", "standard", "reset"] : []),
                isChecked: current == icon
            ) { settings[.appearanceAppIcon] = icon }
        }
    }

    /// What each Dock icon choice looks like, for its palette summary.
    static func appIconSummary(_ icon: AppIcon) -> String {
        switch icon {
        case .vela: "Uses the standard navy Dock icon with a cyan V"
        case .midnight: "Uses a near-black Dock icon with a pale ice V"
        case .graphite: "Uses a charcoal Dock icon with a silver V"
        case .sunrise: "Uses a deep plum Dock icon with a peach-to-coral V"
        case .paper: "Uses a white Dock icon with a deep blue V and star"
        case .vivid: "Uses a bright blue Dock icon with a white V"
        }
    }
}

#endif
