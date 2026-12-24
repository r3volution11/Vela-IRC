// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// The window layout the main window shows: the person's own
/// (`navigation.style`, `tabs.placement`), or, while the window sizes are
/// on, the one they chose for its committed size in Settings → Layout → By
/// Window Size (`navigation.layoutBySize.*`). Vela's own picks for a size
/// (the rail, the panels) change the panes, not the layout, so they aren't
/// here (`PaneDefaults.pick(at:…)`).
///
/// The views get it in `ChatStyle` (`applyingWindowLayout(_:)`); what isn't
/// a view (the commands and their menus, the title bar's) reads it here.
/// Neither reads `settings[.navigationStyle]` for what's on screen; only
/// Settings, which shows the person's own, and what writes it, do.
struct ShownWindowLayout: Equatable {
    var navigation: NavigationStyle
    var tabPlacement: TabStackPlacement
    /// The size whose own layout this is, when it's one chosen for the
    /// size: what changes it changes that size's choice.
    var chosenFor: WindowSize?

    init(navigation: NavigationStyle, tabPlacement: TabStackPlacement, chosenFor: WindowSize? = nil) {
        self.navigation = navigation
        self.tabPlacement = tabPlacement
        self.chosenFor = chosenFor
    }

    /// At `window` (nil while the window sizes are off, or before the
    /// window is measured: the person's own).
    @MainActor
    init(settings: SettingsStore, window: WindowSize?) {
        self.init(navigation: settings[.navigationStyle], tabPlacement: settings[.tabsPlacement])
        guard let window, let choice = BySizeChoices(settings: settings).windowLayout.choice(at: window) else { return }
        apply(choice)
        chosenFor = window
    }

    /// `choice`'s navigation and tab placement over these.
    mutating func apply(_ choice: PresetChoice) {
        if let raw = choice.values[SettingKey<NavigationStyle>.navigationStyle.key]?.stringValue,
           let navigation = NavigationStyle(rawValue: raw) {
            self.navigation = navigation
        }
        if let raw = choice.values[SettingKey<TabStackPlacement>.tabsPlacement.key]?.stringValue,
           let placement = TabStackPlacement(rawValue: raw) {
            tabPlacement = placement
        }
    }

    /// The size's own choice for this navigation and tab placement, if
    /// there's one (tabs at the bottom has none).
    var bySizeChoice: WindowLayoutBySize? {
        switch navigation {
        case .sidebar: .sidebar
        case .focus: .focus
        case .tabs:
            switch tabPlacement {
            case .top: .tabsOnTop
            case .titleBar: .tabsInTitleBar
            case .bottom: nil
            }
        }
    }
}

extension UIState {
    /// The main window's layout now (`ShownWindowLayout`).
    func shownWindowLayout(settings: SettingsStore) -> ShownWindowLayout {
        ShownWindowLayout(settings: settings, window: windowSizes.isActive ? windowSizes.window : nil)
    }
}

extension ChatStyle {
    /// The window layout chosen for the window's committed size `window`
    /// (`bySize.windowLayout`), in place of the person's own: the main
    /// window's, before the title bar's fallback. Nothing while nothing's
    /// chosen for any size, so the window's size isn't even read then.
    func applyingWindowLayout(_ window: @autoclosure () -> WindowSize?) -> ChatStyle {
        guard !bySize.windowLayout.isEmpty, let window = window(),
              let choice = bySize.windowLayout.choice(at: window) else { return self }
        var shown = ShownWindowLayout(navigation: navigationStyle, tabPlacement: tabPlacement)
        shown.apply(choice)
        var style = self
        style.navigationStyle = shown.navigation
        style.tabPlacement = shown.tabPlacement
        return style
    }
}
