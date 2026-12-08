// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaTheme

/// The color-blind-friendly nick palette (`accessibility.colorBlindNickColors`)
/// on every built-in theme: readable, apart for each kind of color
/// blindness, apart from the text and your own color, and still Okabe and
/// Ito's hues.
@Suite("Color-blind-friendly nick palette")
struct ColorBlindNickPaletteTests {
    static let themes = ThemeLoader.themeFiles(in: ThemeLoader.builtInThemesDirectory).map(ThemeLoader.themeID(for:)).sorted()

    /// What every built-in theme's palette reaches at least, with each
    /// vision (OKLab ΔE). The search aims higher (`ColorBlindNickPalette.goal`);
    /// these are the floors it must never fall under. High-contrast themes
    /// have a narrow band of lightness at 7:1, so their pairs sit closer.
    struct Floor {
        var typical: Double
        var deficient: Double
        var text: Double
        var you: Double
    }

    static let floor = Floor(typical: 0.09, deficient: 0.06, text: 0.06, you: 0.05)
    static let highContrastFloor = Floor(typical: 0.08, deficient: 0.05, text: 0.06, you: 0.05)

    private func theme(_ id: String) throws -> ResolvedTheme {
        let url = ThemeLoader.builtInThemesDirectory.appendingPathComponent("\(id).json")
        return try ThemeResolver.resolve(ThemeLoader.load(contentsOf: url), id: id, includeLoader: { _ in nil }, overrides: .none)
    }

    @Test("Seven readable colors, apart from the text", arguments: themes)
    func readable(_ id: String) throws {
        let theme = try theme(id).withColorBlindNickPalette()
        #expect(theme.usesColorBlindNickPalette)
        #expect(theme.nickPalette.count == ColorBlindNickPalette.baseHex.count)
        let background = ThemeAudit.surface(ThemeKey.chatBackground, in: theme)
        let text = theme.color(ThemeKey.chatForeground)
        for color in theme.nickPalette {
            #expect(color.contrastRatio(against: background) >= theme.nickMinimum, "\(id) \(color.hex)")
            #expect(ResolvedTheme.isDistinctNickColor(color, text: text, background: background, minimum: theme.nickMinimum), "\(id) \(color.hex)")
        }
    }

    /// Every pair stays apart with typical vision and with protanopia,
    /// deuteranopia and tritanopia (simulated), and every color stays apart
    /// from the message text for every vision.
    @Test("Apart for every kind of color blindness", arguments: themes)
    func apartForEveryVision(_ id: String) throws {
        let theme = try theme(id).withColorBlindNickPalette()
        let floor = theme.isHighContrast ? Self.highContrastFloor : Self.floor
        let palette = theme.nickPalette
        let text = theme.color(ThemeKey.chatForeground)
        for (i, a) in palette.enumerated() {
            for b in palette[(i + 1)...] {
                #expect(ColorVision.typical.distance(a, b) >= floor.typical, "\(id) \(a.hex) \(b.hex)")
                for vision in ColorVision.deficiencies {
                    #expect(vision.distance(a, b) >= floor.deficient, "\(id) \(a.hex) \(b.hex) \(vision)")
                }
            }
            for vision in ColorVision.allCases {
                #expect(vision.distance(a, text) >= floor.text, "\(id) \(a.hex) vs text \(vision)")
            }
        }
    }

    /// Colors handed out stay apart from your own nick's color for every
    /// vision; at most one, the closest, is kept for you, so six are always
    /// handed out.
    @Test("Apart from your own color", arguments: themes)
    func apartFromYou(_ id: String) throws {
        let theme = try theme(id).withColorBlindNickPalette()
        let floor = theme.isHighContrast ? Self.highContrastFloor : Self.floor
        let me = theme.color(ThemeKey.chatSelfNick)
        let geometry = theme.nickPaletteGeometry
        #expect(geometry.reserved.count <= 1, "\(id)")
        for index in geometry.available {
            #expect(ColorVision.leastDistance(theme.nickPalette[index], me) >= floor.you, "\(id) \(theme.nickPalette[index].hex)")
        }
    }

    /// Still Okabe and Ito's hues: only lightness and chroma are tuned.
    @Test("Okabe and Ito's hues", arguments: themes)
    func keepsTheHues(_ id: String) throws {
        let theme = try theme(id).withColorBlindNickPalette()
        for (color, base) in zip(theme.nickPalette, ColorBlindNickPalette.base) {
            let turn = abs(color.hue - base.hue).truncatingRemainder(dividingBy: 360)
            #expect(min(turn, 360 - turn) <= 8, "\(id) \(color.hex) from \(base.hex)")
        }
    }

    /// Shades of the palette for people sharing a color in a channel
    /// (`chat.nickColorSource` = `themeAndShades`), readable at the theme's
    /// nick contrast.
    @Test("Shades for people sharing a color", arguments: themes)
    func shades(_ id: String) throws {
        var theme = try theme(id).withColorBlindNickPalette()
        #expect(theme.nickShades.count == theme.nickPalette.count)
        #expect(theme.nickShades.filter { !$0.isEmpty }.count >= 3, "\(id): \(theme.nickShades.map(\.count))")
        let background = ThemeAudit.surface(ThemeKey.chatBackground, in: theme)
        for shade in theme.nickShades.flatMap({ $0 }) {
            #expect(shade.contrastRatio(against: background) >= theme.nickMinimum, "\(id) \(shade.hex)")
        }
        let index = try #require(theme.nickShades.firstIndex { !$0.isEmpty })
        theme.usesNickShades = true
        #expect(theme.nickColor(at: index, clashRank: 1) == theme.nickShades[index][0])
        #expect(theme.nickColor(at: index, clashRank: 0) == theme.nickPalette[index])
    }

    @Test func theSameThemeMakesTheSamePalette() throws {
        let first = try theme("vela-night").withColorBlindNickPalette()
        let second = try theme("vela-night").withColorBlindNickPalette()
        #expect(first.nickPalette == second.nickPalette)
        #expect(first.nickPaletteGeometry == second.nickPaletteGeometry)
    }

    /// On, the palette changes and nothing else; off again, the theme's
    /// own palette, geometry and shades come back exactly.
    @Test func turnsOnAndOff() throws {
        var base = try theme("palenight")
        base.usesNickShades = true
        let on = base.withColorBlindNickPalette()
        #expect(on.nickColors == base.nickColors, "the theme's own palette is kept for the editor and audit")
        #expect(on.colors == base.colors)
        #expect(on.nickPalette != base.nickPalette)
        #expect(on.usesNickShades)
        #expect(on.withColorBlindNickPalette(true) == on)
        let off = on.withColorBlindNickPalette(false)
        #expect(off == base)
        #expect(base.withColorBlindNickPalette(false) == base)
    }

    /// How alike two colors are is judged for the vision that tells them
    /// apart least, so the fallback for a color kept for you is the one
    /// least like it for everyone.
    @Test func geometryUsesTheLeastDistance() throws {
        let theme = try theme("lighter").withColorBlindNickPalette()
        let palette = theme.nickPalette
        for i in palette.indices {
            for j in palette.indices {
                #expect(abs(theme.nickPaletteGeometry.distances[i][j] - ColorVision.leastDistance(palette[i], palette[j])) < 1e-12)
            }
        }
    }

    /// A nick keeps its color from launch to launch and device to device
    /// with the option on, but not across turning it on: the palette has a
    /// different size, so most people's colors change.
    @Test func nicksHashIntoTheNewPalette() throws {
        let base = try theme("vela-night")
        let on = base.withColorBlindNickPalette()
        let nicks = ["alice", "bob", "carol", "dave", "erin", "frank", "grace", "heidi"]
        for nick in nicks {
            #expect(on.nickPalette.contains(on.nickColor(for: nick)))
            #expect(on.nickColor(for: nick) == base.withColorBlindNickPalette().nickColor(for: nick))
        }
    }

    /// Any background works, even a mid-grey one that leaves little room:
    /// seven colors, each as readable as the band allows.
    @Test func midToneBackgroundStillGivesAPalette() {
        let grey = ThemeColor(hex: "#777777")!
        let palette = ColorBlindNickPalette.make(background: grey, text: .white, selfNick: nil, minimum: ThemeAudit.nickMinimum)
        #expect(palette.count == 7)
        #expect(Set(palette).count == 7)
    }
}
