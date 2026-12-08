// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore

// Vela's accessibility preferences as views apply them: the system's
// settings, unless Settings → Accessibility says otherwise. Views read
// these, never the system's `accessibilityReduceMotion` or
// `accessibilityDifferentiateWithoutColor`, so one choice in Vela reaches
// every animation and every badge. `VelaEnvironmentModifier` sets them for
// each window; `Platform` has the same answers for code outside a view.

extension EnvironmentValues {
    /// Reduce Motion: the system's, or `accessibility.reduceMotion`.
    /// Panels and lists change without sliding, themes without fading, and
    /// GIFs wait to be played.
    @Entry var reducesMotion = false

    /// Differentiate Without Color: the system's, or
    /// `accessibility.differentiateWithoutColor`. Unread and mention
    /// badges, connection dots and links show their state with a shape or
    /// symbol as well as a color.
    @Entry var differentiatesWithoutColor = false

    /// Whether links in messages are underlined: with
    /// `accessibility.underlineLinks`, or with `differentiatesWithoutColor`.
    @Entry var underlinesLinks = false
}

/// What the accessibility settings come to, given what the system says.
nonisolated struct AccessibilityPreferences: Equatable, Sendable {
    var reducesMotion = false
    var differentiatesWithoutColor = false
    var underlinesLinks = false

    init(reducesMotion: Bool = false, differentiatesWithoutColor: Bool = false, underlinesLinks: Bool = false) {
        self.reducesMotion = reducesMotion
        self.differentiatesWithoutColor = differentiatesWithoutColor
        self.underlinesLinks = underlinesLinks
    }

    /// `settings` over the system's Reduce Motion and Differentiate
    /// Without Color.
    @MainActor
    init(settings: SettingsStore, systemReducesMotion: Bool, systemDifferentiatesWithoutColor: Bool) {
        reducesMotion = settings[.accessibilityReduceMotion].resolved(system: systemReducesMotion)
        differentiatesWithoutColor = settings[.accessibilityDifferentiateWithoutColor].resolved(system: systemDifferentiatesWithoutColor)
        underlinesLinks = settings[.accessibilityUnderlineLinks] || differentiatesWithoutColor
    }
}

extension View {
    /// Sets `reducesMotion`, `differentiatesWithoutColor` and
    /// `underlinesLinks` for a window that doesn't get
    /// `VelaEnvironmentModifier` (the image viewer's), from the answers
    /// `Platform` keeps.
    func accessibilityPreferences(_ preferences: AccessibilityPreferences = Platform.accessibility) -> some View {
        environment(\.reducesMotion, preferences.reducesMotion)
            .environment(\.differentiatesWithoutColor, preferences.differentiatesWithoutColor)
            .environment(\.underlinesLinks, preferences.underlinesLinks)
    }
}
