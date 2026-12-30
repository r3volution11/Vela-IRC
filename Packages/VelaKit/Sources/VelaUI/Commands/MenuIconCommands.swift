// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import VelaCore
import VelaStore

extension VelaCommandCatalog {
    /// Which menu items show an icon, for the palette.
    var menuIconCommands: [VelaCommand] { Self.menuIconCommands(context.app.settings) }

    /// Static so tests can build them from a bare settings store.
    static func menuIconCommands(_ settings: SettingsStore) -> [VelaCommand] {
        let current = settings[.appearanceMenuIcons]
        func command(_ icons: MenuIcons, _ title: String, summary: String) -> VelaCommand {
            VelaCommand(
                id: "appearance.menuIcons.\(icons.rawValue)", category: .appearance, title: "Menu Icons: \(title)",
                summary: summary,
                keywords: ["icons", "symbols", "context menu", "right-click", "touch and hold"],
                isChecked: current == icons
            ) { settings[.appearanceMenuIcons] = icons }
        }
        return [
            command(.none, "None", summary: "Shows only words in the menus of channels, networks, messages and people"),
            command(.main, "Main Actions", summary: "Shows icons on the most used menu items, and the ones to be sure of"),
            command(.all, "All", summary: "Shows an icon on every menu item that has one"),
        ]
    }
}
