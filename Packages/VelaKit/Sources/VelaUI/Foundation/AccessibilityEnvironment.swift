// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore
import VelaTheme

// Vela's accessibility preferences as views apply them: the system's
// settings, unless Settings → Accessibility says otherwise. Views read
// these, never the system's `accessibilityReduceMotion`,
// `accessibilityDifferentiateWithoutColor` or `colorSchemeContrast`, so one
// choice in Vela reaches every animation and every badge.
// `VelaEnvironmentModifier` sets them for each window; `Platform` has the
// same answers for code outside a view.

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

    /// Increase Contrast, for the interface as well as the theme: on while
    /// a high-contrast theme is in use (picked, or standing in through
    /// `appearance.increaseContrast`) or while the system's Increase
    /// Contrast is on. Text and states dimmed to a fixed opacity dim less,
    /// and borders, the focus ring and pane dividers draw stronger
    /// (`ContrastStrength`). Read this rather than `colorSchemeContrast`,
    /// which Vela's forced window appearance keeps at `.standard`.
    @Entry var increasesContrast = false
}

/// What the accessibility settings come to, given what the system says.
nonisolated struct AccessibilityPreferences: Equatable, Sendable {
    var reducesMotion = false
    var differentiatesWithoutColor = false
    var underlinesLinks = false
    var increasesContrast = false

    init(reducesMotion: Bool = false, differentiatesWithoutColor: Bool = false, underlinesLinks: Bool = false, increasesContrast: Bool = false) {
        self.reducesMotion = reducesMotion
        self.differentiatesWithoutColor = differentiatesWithoutColor
        self.underlinesLinks = underlinesLinks
        self.increasesContrast = increasesContrast
    }

    /// `settings` over the system's Reduce Motion and Differentiate
    /// Without Color; Increase Contrast as `increasesContrast(themeStore:)`
    /// works it out.
    @MainActor
    init(settings: SettingsStore, systemReducesMotion: Bool, systemDifferentiatesWithoutColor: Bool, increasesContrast: Bool = false) {
        reducesMotion = settings[.accessibilityReduceMotion].resolved(system: systemReducesMotion)
        differentiatesWithoutColor = settings[.accessibilityDifferentiateWithoutColor].resolved(system: systemDifferentiatesWithoutColor)
        underlinesLinks = settings[.accessibilityUnderlineLinks] || differentiatesWithoutColor
        self.increasesContrast = increasesContrast
    }

    /// Whether the interface draws with more contrast: while the theme in
    /// use is a high-contrast one (picked, standing in for the chosen one,
    /// or a high-contrast draft in the theme editor), or while the system's
    /// Increase Contrast is on, whatever `appearance.increaseContrast` says
    /// about swapping themes.
    @MainActor
    static func increasesContrast(themeStore: ThemeStore) -> Bool {
        let themeIsHighContrast = if let draft = themeStore.draft {
            draft.highContrast == true
        } else {
            themeStore.currentInfo?.isHighContrast ?? false
        }
        return themeIsHighContrast || themeStore.systemIncreasesContrast
    }
}

/// How Increase Contrast (`\.increasesContrast`) strengthens what Vela
/// otherwise draws faintly, in one place so every view follows the same
/// rule:
///
/// - Text and states dimmed to a fixed opacity (placeholders, secondary
///   lines, an away person's avatar, an offline tab) are dimmed half as
///   much: 0.6 becomes 0.8, 0.5 becomes 0.75. They still read as dimmer
///   than what's beside them, but stand out from the background by more.
/// - Borders and strokes softened with opacity draw at full strength.
/// - Lines that show focus or divide panes are a point thicker.
///
/// Views read `\.increasesContrast` once and pass it in; these are plain
/// arithmetic, cheap enough for every row.
nonisolated enum ContrastStrength {
    /// The opacity for text or a state dimmed to `base`: `base` normally,
    /// and with Increase Contrast halfway from `base` to fully opaque.
    static func secondaryOpacity(_ base: Double, increasesContrast: Bool) -> Double {
        increasesContrast ? base + (1 - base) / 2 : base
    }

    /// The opacity for a border or stroke softened to `base`: `base`
    /// normally, fully opaque with Increase Contrast.
    static func borderOpacity(_ base: Double, increasesContrast: Bool) -> Double {
        increasesContrast ? 1 : base
    }

    /// The width of a focus ring or a pane divider drawn `base` wide: a
    /// point wider with Increase Contrast.
    static func lineWidth(_ base: CGFloat, increasesContrast: Bool) -> CGFloat {
        increasesContrast ? base + 1 : base
    }
}

extension Color {
    /// This color at `base` opacity, for secondary text and dimmed states:
    /// dimmed half as much with Increase Contrast
    /// (`ContrastStrength.secondaryOpacity`).
    func dimmed(_ base: Double, increasesContrast: Bool) -> Color {
        opacity(ContrastStrength.secondaryOpacity(base, increasesContrast: increasesContrast))
    }
}

extension View {
    /// Sets `reducesMotion`, `differentiatesWithoutColor`,
    /// `underlinesLinks` and `increasesContrast` for a window that doesn't
    /// get `VelaEnvironmentModifier` (the image viewer's), from the answers
    /// `Platform` keeps.
    func accessibilityPreferences(_ preferences: AccessibilityPreferences = Platform.accessibility) -> some View {
        environment(\.reducesMotion, preferences.reducesMotion)
            .environment(\.differentiatesWithoutColor, preferences.differentiatesWithoutColor)
            .environment(\.underlinesLinks, preferences.underlinesLinks)
            .environment(\.increasesContrast, preferences.increasesContrast)
    }

    /// Names a lazy stack or grid (a `LazyVStack`, a `LazyVGrid`) for
    /// VoiceOver on the Mac, where SwiftUI makes it a group of its own
    /// that VoiceOver enters ("Messages, group"). Unnamed, it was a group
    /// with nothing to say what it held. Applied to the stack itself, the
    /// name goes on that group, with nothing added to its rows. A plain
    /// stack is no such group: make it one first (`macListGroup()`). iPhone
    /// and iPad make no such group (a name here would go to every row), so
    /// there it does nothing.
    func macListName(_ name: String) -> some View {
        #if os(macOS)
        accessibilityLabel(name)
        #else
        self
        #endif
    }

    /// Makes a plain stack (a `VStack`) the group on the Mac that a lazy
    /// one is already, holding its rows, so `macListName` names that group
    /// rather than every row (which then all read as the name). Nothing per
    /// row, and nothing on iPhone and iPad, which make no such group.
    func macListGroup() -> some View {
        #if os(macOS)
        accessibilityElement(children: .contain)
        #else
        self
        #endif
    }
}
