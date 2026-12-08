// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// A theme available to pick: a built-in or a file in the user's Themes folder.
public struct ThemeInfo: Sendable, Identifiable, Hashable {
    /// The file name without extension, e.g. `palenight`.
    public let id: String
    public let name: String
    public let kind: ThemeKind
    public let source: Source
    public let url: URL
    /// Who made the theme, from its file's `author`.
    public let author: String?
    /// One sentence about the theme, from its file's `description`.
    public let description: String?
    /// A high-contrast theme (its file's `highContrast`).
    public let isHighContrast: Bool

    public enum Source: Sendable, Hashable {
        case builtIn
        case user
    }

    public init(
        id: String,
        name: String,
        kind: ThemeKind,
        source: Source,
        url: URL,
        author: String? = nil,
        description: String? = nil,
        isHighContrast: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.source = source
        self.url = url
        self.author = author.flatMap(Self.trimmed)
        self.description = description.flatMap(Self.trimmed)
        self.isHighContrast = isHighContrast
    }

    /// "Dark", "Light", "Dark · High contrast": what Settings shows under
    /// the theme's name.
    public var kindLabel: String {
        let kind = kind == .dark ? "Dark" : "Light"
        return isHighContrast ? "\(kind) · High contrast" : kind
    }

    /// The `ThemeInfo` of a loaded theme file. `author` and `description`
    /// come from the file itself, never from a theme it includes.
    public init(id: String, definition: ThemeDefinition, source: Source, url: URL) {
        self.init(
            id: id,
            name: definition.name,
            kind: definition.type,
            source: source,
            url: url,
            author: definition.author,
            description: definition.description,
            isHighContrast: definition.highContrast == true
        )
    }

    /// `nil` for empty or whitespace-only text.
    private static func trimmed(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Whether `reference` names this theme by id or name (case-insensitive).
    public func matches(_ reference: String) -> Bool {
        id.caseInsensitiveCompare(reference) == .orderedSame
            || name.caseInsensitiveCompare(reference) == .orderedSame
    }
}

/// The theme-related part of settings.json. Themes are referenced by name
/// (case-insensitive) or id.
public struct ThemeSettings: Sendable, Equatable {
    /// How the theme changes over the day.
    public enum Switching: Sendable, Equatable {
        /// Always `themeName`.
        case fixed
        /// The day theme in Light Mode, the night theme in Dark Mode.
        case system
        /// The day theme while ``ThemeStore/isDaytime``, the night theme
        /// otherwise: sunrise and sunset, or set times, worked out by the app.
        case clock
    }

    /// When a high-contrast theme stands in for the chosen one.
    public enum HighContrast: Sendable, Equatable {
        /// While Increase Contrast is on in the system's settings.
        case system
        case always
        case never
    }

    /// The theme when `switching` is `.fixed`.
    public var themeName: String
    /// By day, or in Light Mode.
    public var dayTheme: String
    /// At night, or in Dark Mode.
    public var nightTheme: String
    public var switching: Switching
    public var highContrast: HighContrast
    /// VS Code-style overrides:
    /// `{"chat.background": "#000", "[Palenight]": {"accent": "#FF0"}}`.
    public var colorCustomizations: [String: JSONValue]
    /// Nicks are colored from the color-blind-friendly palette in place of
    /// the theme's own (`accessibility.colorBlindNickColors`; see
    /// `ResolvedTheme.withColorBlindNickPalette(_:)`), with every theme.
    public var colorBlindNickColors: Bool

    /// Vela's own default dark theme since 2.0 (Palenight before).
    public static let defaultDarkTheme = "Vela Night"
    /// Vela Night's light partner.
    public static let defaultLightTheme = "Vela Day"

    public init(
        themeName: String = ThemeSettings.defaultDarkTheme,
        dayTheme: String = ThemeSettings.defaultLightTheme,
        nightTheme: String = ThemeSettings.defaultDarkTheme,
        switching: Switching = .fixed,
        highContrast: HighContrast = .system,
        colorCustomizations: [String: JSONValue] = [:],
        colorBlindNickColors: Bool = false
    ) {
        self.themeName = themeName
        self.dayTheme = dayTheme
        self.nightTheme = nightTheme
        self.switching = switching
        self.highContrast = highContrast
        self.colorCustomizations = colorCustomizations
        self.colorBlindNickColors = colorBlindNickColors
    }

    public static let `default` = ThemeSettings()

    /// The theme reference to use for the system's appearance and the time
    /// of day.
    public func themeReference(systemAppearance: ThemeKind, isDaytime: Bool) -> String {
        switch switching {
        case .fixed: themeName
        case .system: systemAppearance == .dark ? nightTheme : dayTheme
        case .clock: isDaytime ? dayTheme : nightTheme
        }
    }

    /// Whether the theme in use is a day or a night one, for picking a
    /// fallback when it's missing.
    public func expectedKind(systemAppearance: ThemeKind, isDaytime: Bool) -> ThemeKind {
        switch switching {
        case .fixed: .dark
        case .system: systemAppearance
        case .clock: isDaytime ? .light : .dark
        }
    }
}
