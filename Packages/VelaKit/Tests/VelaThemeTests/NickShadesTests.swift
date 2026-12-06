// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaTheme

/// Shades of a theme's nick colors, for people in a channel who land on the
/// same color (`chat.nickColorSource` set to `themeAndShades`).
@Suite("Nick shades")
struct NickShadesTests {
    static let themes = ThemeLoader.themeFiles(in: ThemeLoader.builtInThemesDirectory).map(ThemeLoader.themeID(for:)).sorted()

    private func theme(_ id: String) throws -> ResolvedTheme {
        let url = ThemeLoader.builtInThemesDirectory.appendingPathComponent("\(id).json")
        return try ThemeResolver.resolve(ThemeLoader.load(contentsOf: url), id: id, includeLoader: { _ in nil }, overrides: .none)
    }

    /// Readable, apart from the text, and clearly unlike every palette
    /// color, your own nick's color and each other, in every built-in theme.
    @Test(arguments: themes)
    func shadesAreReadableAndClearlyDifferent(_ id: String) throws {
        let theme = try theme(id)
        #expect(theme.nickShades.count == theme.nickPalette.count)
        let shades = theme.nickShades.flatMap { $0 }
        let background = theme.color(ThemeKey.chatBackground)
        let text = theme.color(ThemeKey.chatForeground)
        let others = theme.nickPalette + [theme.color(ThemeKey.chatSelfNick)]
        for (i, shade) in shades.enumerated() {
            #expect(ResolvedTheme.isDistinctNickColor(shade, text: text, background: background), "\(id) \(shade)")
            #expect(others.allSatisfy { shade.distance(to: $0) >= NickPaletteGeometry.oklabSimilar }, "\(id) \(shade)")
            for other in shades[(i + 1)...] {
                #expect(shade.distance(to: other) >= NickPaletteGeometry.oklabSimilar, "\(id) \(shade) \(other)")
            }
        }
        #expect(theme.nickShades.allSatisfy { $0.count <= NickShades.perColor })
    }

    /// Every built-in theme has shades for a good share of its colors. (A
    /// palette of soft colors close together, like Nord's, leaves less
    /// room; two people on a color with no shade share it.)
    @Test(arguments: themes)
    func manyColorsHaveAShade(_ id: String) throws {
        let theme = try theme(id)
        let withShades = theme.nickShades.filter { !$0.isEmpty }.count
        #expect(withShades * 5 >= theme.nickPalette.count * 2, "\(id): \(withShades) of \(theme.nickPalette.count)")
    }

    @Test func theSameThemeMakesTheSameShades() throws {
        #expect(try theme("palenight").nickShades == theme("palenight").nickShades)
    }

    /// The first to land on a color has it; the next ones its shades, then
    /// round again. Off, everyone has the theme's color.
    @Test func clashRanksPickShadesOnlyWhenUsed() throws {
        var theme = try theme("lighter")
        let index = try #require(theme.nickShades.firstIndex { $0.count >= 2 })
        let base = theme.nickColor(at: index)
        let shades = theme.nickShades[index]
        #expect(theme.nickColor(at: index, clashRank: 2) == base)
        theme.usesNickShades = true
        #expect(theme.nickColor(at: index, clashRank: 0) == base)
        #expect(theme.nickColor(at: index, clashRank: 1) == shades[0])
        #expect(theme.nickColor(at: index, clashRank: 2) == shades[1])
        #expect(theme.nickColor(at: index, clashRank: shades.count + 1) == base)
    }
}
