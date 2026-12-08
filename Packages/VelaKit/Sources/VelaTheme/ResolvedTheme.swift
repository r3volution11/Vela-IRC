// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if canImport(AppKit)
import AppKit
#endif
import Foundation
import SwiftUI
import VelaFoundation

/// A theme with every registry token resolved to a concrete color. This is
/// what views read from; it's immutable and cheap to pass around.
public struct ResolvedTheme: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let kind: ThemeKind
    public let vibrancy: ThemeVibrancy
    /// Every registry token, plus any extra keys the theme defined.
    public let colors: [String: ThemeColor]
    /// A high-contrast theme (its file's `highContrast`), for people with
    /// low vision: its nick colors (and their shades) keep 7:1 on the chat
    /// background, and `ThemeAudit` holds it to its high-contrast level.
    public let isHighContrast: Bool
    /// Palette for nickname colors, as the theme defines it (never empty).
    public let nickColors: [ThemeColor]
    /// The nick colors handed out: `nickColors` minus any that would read
    /// as plain text (see `isDistinctNickColor`), with look-alikes moved a
    /// little apart (`NickPaletteSpread`); or, with
    /// `usesColorBlindNickPalette`, the color-blind-friendly palette tuned
    /// to this theme (`ColorBlindNickPalette`). Never empty.
    public private(set) var nickPalette: [ThemeColor]
    /// How different each pair of `nickPalette` colors looks, and which
    /// look like your own nick's color (`NickColors`).
    public private(set) var nickPaletteGeometry: NickPaletteGeometry
    /// Lighter and darker shades of each `nickPalette` color, for people in
    /// one channel whose names land on the same color (`NickShades`). Used
    /// only with `usesNickShades`.
    public private(set) var nickShades: [[ThemeColor]]
    /// Whether `nickPalette` is the color-blind-friendly palette in place of
    /// the theme's own (`accessibility.colorBlindNickColors`; see
    /// `withColorBlindNickPalette(_:)`).
    public private(set) var usesColorBlindNickPalette = false
    /// Whether people sharing a nick color in a channel are told apart with
    /// `nickShades` (`chat.nickColorSource`). Off, a nick always has the
    /// theme's own color. The app sets it from the setting.
    public var usesNickShades = false
    /// mIRC colors 0–98 (always 99 entries).
    public let ircColors: [ThemeColor]

    public init(
        id: String,
        name: String,
        kind: ThemeKind,
        vibrancy: ThemeVibrancy,
        colors: [String: ThemeColor],
        nickColors: [ThemeColor],
        ircColors: [ThemeColor],
        isHighContrast: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.vibrancy = vibrancy
        self.colors = colors
        self.isHighContrast = isHighContrast
        self.nickColors = nickColors.isEmpty ? NickPalette.defaultPalette(for: kind) : nickColors
        let minimum = ThemeAudit.nickMinimum(highContrast: isHighContrast)
        let palette = NickPaletteSpread.spread(
            Self.usableNickPalette(self.nickColors, colors: colors, minimum: minimum),
            colors: colors,
            minimum: minimum
        )
        self.nickPalette = palette
        self.nickPaletteGeometry = NickPaletteGeometry(
            distances: palette.map { a in palette.map { a.distance(to: $0) } },
            reserved: Self.selfLikeNickColors(palette, selfNick: colors[ThemeKey.chatSelfNick])
        )
        self.nickShades = NickShades.make(for: palette, colors: colors, minimum: minimum)
        var irc = Array(ircColors.prefix(IRCPalette.count))
        if irc.count < IRCPalette.count {
            irc += IRCPalette.standard[irc.count...]
        }
        self.ircColors = irc
    }

    /// The resolved color for `key`. Unknown keys return `window.foreground`
    /// so a typo is visible but never crashes; prefer `ThemeKey` constants.
    public func color(_ key: String) -> ThemeColor {
        colors[key] ?? colors[ThemeKey.windowForeground] ?? (kind == .dark ? .white : .black)
    }

    public subscript(_ key: String) -> SwiftUI.Color {
        color(key).color
    }

    /// A nickname's color, the same everywhere: every conversation, the
    /// member list, Activity, every device with this theme (see
    /// `NickColors.index(for:palette:)`). Never one that looks like
    /// `chat.selfNick`, your own nick's color.
    public func nickColor(for nick: String) -> ThemeColor {
        nickPalette[NickColors.index(for: nick, palette: nickPaletteGeometry)]
    }

    /// The color of a nick whose name lands on palette color `index`, the
    /// `clashRank`th in its channel to land there (see
    /// `BufferModel.nickClashRank(for:palette:)`): the theme's color for
    /// the first, then its shades, when `usesNickShades`. Past the last
    /// shade, the colors come round again.
    public func nickColor(at index: Int, clashRank: Int) -> ThemeColor {
        let base = nickColor(at: index)
        guard usesNickShades, clashRank > 0, !nickPalette.isEmpty else { return base }
        let shades = nickShades[((index % nickPalette.count) + nickPalette.count) % nickPalette.count]
        guard !shades.isEmpty else { return base }
        let choice = clashRank % (shades.count + 1)
        return choice == 0 ? base : shades[choice - 1]
    }

    /// The `nickPalette` color at `index` (wrapping, so any index is safe).
    public func nickColor(at index: Int) -> ThemeColor {
        nickPalette[((index % nickPalette.count) + nickPalette.count) % nickPalette.count]
    }

    /// mIRC color `index` (0–98), or `nil` for 99 ("default") and anything
    /// out of range.
    public func ircColor(_ index: Int) -> ThemeColor? {
        ircColors.indices.contains(index) ? ircColors[index] : nil
    }

    /// `.dark` or `.light`, for `.preferredColorScheme(_:)`.
    public var colorScheme: ColorScheme { kind == .dark ? .dark : .light }

    #if canImport(AppKit)
    /// The matching system appearance, for `NSApp.appearance` so menus,
    /// context menus and alerts follow the theme's light/dark kind.
    public var appearanceName: NSAppearance.Name { kind == .dark ? .darkAqua : .aqua }
    #endif

    static func nickColorIndex(for nick: String, paletteSize: Int) -> Int {
        NickColors.preferredIndex(for: nick, paletteSize: paletteSize)
    }

    // MARK: Nick palette

    /// The contrast nick colors keep on the chat background: the audit's
    /// 3:1, or 7:1 in a high-contrast theme.
    public var nickMinimum: Double { ThemeAudit.nickMinimum(highContrast: isHighContrast) }

    /// This theme with the color-blind-friendly nick palette in place of
    /// its own when `on` (`accessibility.colorBlindNickColors`): Okabe and
    /// Ito's seven hues, tuned to this theme's chat background so each
    /// reads at `nickMinimum` and every pair stays apart with each kind of
    /// color blindness (`ColorBlindNickPalette`). `nickColors`, the
    /// theme's own palette, is kept for the theme editor and the audit.
    ///
    /// The palette is a different size from the theme's, so a nick lands
    /// on a different color: turning the option on gives everyone new
    /// colors (the same ones on every device with the option on).
    /// `nickShades` are made for the new palette. A color that, for some
    /// vision, comes closer to your own nick's color than the palette
    /// aims to keep (it couldn't, on this theme) is kept for you. How alike
    /// two colors are (the geometry) is judged for whichever vision tells
    /// them apart least.
    public func withColorBlindNickPalette(_ on: Bool = true) -> ResolvedTheme {
        guard on != usesColorBlindNickPalette else { return self }
        guard on else {
            // Back to the theme's own palette, as resolved.
            var theme = ResolvedTheme(id: id, name: name, kind: kind, vibrancy: vibrancy, colors: colors,
                                      nickColors: nickColors, ircColors: ircColors, isHighContrast: isHighContrast)
            theme.usesNickShades = usesNickShades
            return theme
        }
        var theme = self
        let selfNick = colors[ThemeKey.chatSelfNick]
        let palette = ColorBlindNickPalette.make(
            background: ThemeAudit.surface(ThemeKey.chatBackground, in: self),
            text: colors[ThemeKey.chatForeground],
            selfNick: selfNick,
            minimum: nickMinimum
        )
        theme.nickPalette = palette
        theme.nickPaletteGeometry = NickPaletteGeometry(
            distances: palette.map { a in palette.map { ColorVision.leastDistance(a, $0) } },
            reserved: Self.selfLikeNickColors(
                palette,
                selfNick: selfNick,
                within: ColorBlindNickPalette.goal(minimum: nickMinimum).you,
                distance: ColorVision.leastDistance,
                keeping: palette.count - 1
            )
        )
        theme.nickShades = NickShades.make(for: palette, colors: colors, minimum: nickMinimum)
        theme.usesColorBlindNickPalette = true
        return theme
    }

    /// Whether `color` can be a nick color on this theme: it must stand out
    /// from the message text, or a colored nick reads as an uncolored one
    /// (a pale grey-blue beside pale grey-blue text), and it must be
    /// readable on the chat background (`minimum`: the audit's 3:1, or 7:1
    /// in a high-contrast theme).
    static func isDistinctNickColor(
        _ color: ThemeColor,
        text: ThemeColor?,
        background: ThemeColor?,
        minimum: Double = ThemeAudit.nickMinimum
    ) -> Bool {
        if let background, color.contrastRatio(against: background) < minimum { return false }
        guard let text else { return true }
        return readsApartFromText(distance: color.distance(to: text), chroma: color.chroma)
    }

    /// The text half of `isDistinctNickColor`, from a color's OKLab
    /// distance to the text and its chroma.
    static func readsApartFromText(distance: Double, chroma: Double) -> Bool {
        // Not nearly the text color, nor a greyish color close to it.
        !(distance < 0.04 || (chroma < 0.045 && distance < 0.12))
    }

    /// `palette` minus the colors that aren't distinct. Keeps the theme's
    /// palette when too few would be left to tell people apart.
    static func usableNickPalette(
        _ palette: [ThemeColor],
        colors: [String: ThemeColor],
        minimum: Double = ThemeAudit.nickMinimum
    ) -> [ThemeColor] {
        let text = colors[ThemeKey.chatForeground]
        let background = colors[ThemeKey.chatBackground]
        let usable = palette.filter { isDistinctNickColor($0, text: text, background: background, minimum: minimum) }
        return usable.count >= min(4, palette.count) ? usable : palette
    }

    /// The entries of `palette` nobody else is given because they look like
    /// your own nick (`chat.selfNick`): closer to it than
    /// `NickPaletteGeometry.oklabSimilar`, the distance under which the
    /// assigner already treats two people's colors as alike. Your nick is in
    /// every conversation, so its color is held the way a current
    /// speaker's is. Many themes put their self color in the palette too
    /// (Palenight's #C792EA, Dracula's #BD93F9), and a blue next to a
    /// purple self color reads as the same person at a glance. Closest
    /// first, and never so many that fewer than four colors (or the whole
    /// palette, when it's smaller) are left to hand out.
    ///
    /// The color-blind-friendly palette passes its own measure: the least
    /// difference over every vision (`ColorVision.leastDistance`), under
    /// the distance that palette keeps from your color
    /// (`ColorBlindNickPalette.Goal.you`), and keeps six of its seven
    /// colors to hand out: with so few, every one counts more.
    static func selfLikeNickColors(
        _ palette: [ThemeColor],
        selfNick: ThemeColor?,
        within threshold: Double = NickPaletteGeometry.oklabSimilar,
        distance: (ThemeColor, ThemeColor) -> Double = { $0.distance(to: $1) },
        keeping kept: Int = 4
    ) -> Set<Int> {
        guard let selfNick else { return [] }
        let alike = palette.indices
            .map { (index: $0, distance: distance(palette[$0], selfNick)) }
            .filter { $0.distance < threshold }
            .sorted { $0.distance < $1.distance }
        let room = max(0, palette.count - min(kept, palette.count))
        return Set(alike.prefix(room).map(\.index))
    }

    // MARK: Fallbacks

    /// Used when nothing else can be loaded. Palenight, the default dark
    /// theme, if the bundled file loads; registry defaults otherwise.
    public static let fallbackDark: ResolvedTheme = builtIn(id: "vela-night") ?? registryDefaults(.dark)

    /// Lighter, the default light theme, or registry defaults.
    public static let fallbackLight: ResolvedTheme = builtIn(id: "lighter") ?? registryDefaults(.light)

    public static func fallback(for kind: ThemeKind) -> ResolvedTheme {
        kind == .dark ? fallbackDark : fallbackLight
    }

    /// A theme made only of registry defaults.
    public static func registryDefaults(_ kind: ThemeKind) -> ResolvedTheme {
        let definition = ThemeDefinition(
            schema: nil,
            name: kind == .dark ? "Default Dark" : "Default Light",
            type: kind
        )
        // Registry defaults contain no includes or literals that can fail.
        return (try? ThemeResolver.resolve(definition, id: "default-\(kind.rawValue)", includeLoader: { _ in nil }, overrides: [:]))
            ?? ResolvedTheme(id: "default-\(kind.rawValue)", name: definition.name, kind: kind, vibrancy: .none,
                             colors: [:], nickColors: [], ircColors: IRCPalette.standard)
    }

    private static func builtIn(id: String) -> ResolvedTheme? {
        let url = ThemeLoader.builtInThemesDirectory.appendingPathComponent("\(id).json")
        guard let definition = try? ThemeLoader.load(contentsOf: url) else { return nil }
        return try? ThemeResolver.resolve(definition, id: id, includeLoader: { reference in
            try ThemeLoader.builtInDefinition(named: reference)
        }, overrides: [:])
    }
}
