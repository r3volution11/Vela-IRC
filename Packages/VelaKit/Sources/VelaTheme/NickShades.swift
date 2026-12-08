// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import VelaFoundation

/// Shades of a theme's own nick colors, for telling apart people in one
/// channel whose names land on the same color (`chat.nickColorSource` set
/// to `themeAndShades`).
///
/// A shade is one of the theme's nick colors made lighter or darker, with
/// at most a small turn of hue (24°) or change of chroma, so it still
/// reads as that color, and as the theme. It's kept only when it's
/// readable (the 3:1 nick colors need against the background, 7:1 in a
/// high-contrast theme), stands out
/// from the message text, and is clearly different (an OKLab distance of
/// at least `NickPaletteGeometry.oklabSimilar`) from every palette color,
/// from your own nick's color and from the other shades. Each color takes
/// the nearest such shade in turn, first shades for all before any
/// second, so the first colors don't use up the room. The same theme
/// always makes the same shades.
enum NickShades {
    /// How many shades of one color are made, at most.
    static let perColor = 3

    /// Shades of each of `palette`'s colors. `minimum` is the contrast they
    /// keep on the chat background (`ResolvedTheme.nickMinimum`: 7:1 in a
    /// high-contrast theme).
    static func make(
        for palette: [ThemeColor],
        colors: [String: ThemeColor],
        minimum: Double = ThemeAudit.nickMinimum
    ) -> [[ThemeColor]] {
        let key = Key(
            palette: palette,
            text: colors[ThemeKey.chatForeground],
            background: colors[ThemeKey.chatBackground],
            selfNick: colors[ThemeKey.chatSelfNick],
            minimum: minimum
        )
        if let known = memory.withLock({ $0[key] }) { return known }
        let result = make(key)
        memory.withLock { known in
            // A handful of themes in use; start over past that.
            if known.count >= 64 { known.removeAll() }
            known[key] = result
        }
        return result
    }

    private struct Key: Hashable {
        var palette: [ThemeColor]
        var text: ThemeColor?
        var background: ThemeColor?
        var selfNick: ThemeColor?
        var minimum: Double
    }

    private static let memory = Mutex<[Key: [[ThemeColor]]]>([:])

    /// A move from a palette color, and what it costs: lightness first,
    /// then hue, then chroma.
    private struct Move {
        var lightness: Double
        var hue: Double
        var chroma: Double
        var cost: Double { abs(lightness) + abs(hue) * 0.004 + abs(chroma - 1) * 0.2 }
    }

    /// Every move tried, nearest first.
    private static let moves: [Move] = {
        var moves: [Move] = []
        for lightness in [0.1, -0.1, 0.15, -0.15, 0.2, -0.2, 0.26, -0.26, 0.32, -0.32, 0.38, -0.38] {
            for hue in [0.0, 12, -12, 24, -24] {
                for chroma in [1.0, 0.8, 1.25, 0.6, 1.5] {
                    moves.append(Move(lightness: lightness, hue: hue, chroma: chroma))
                }
            }
        }
        return moves.sorted { $0.cost < $1.cost }
    }()

    private static func make(_ key: Key) -> [[ThemeColor]] {
        // Kept apart from: the palette, your color, and shades as they're made.
        var taken = (key.palette + [key.selfNick].compactMap { $0 }).map(Lab.init)
        let bases = key.palette.map { color in (color: color, lch: color.oklch) }
        var shades = Array(repeating: [ThemeColor](), count: key.palette.count)
        // Each color's candidates, nearest first, made once.
        var candidates: [ArraySlice<ThemeColor>] = bases.map { base in
            ArraySlice(moves.lazy.map { move in
                ThemeColor(
                    oklchL: min(0.97, max(0.08, base.lch.l + move.lightness)),
                    c: max(0, base.lch.c * move.chroma),
                    h: base.lch.h + move.hue
                ).storableShade(alpha: base.color.alpha)
            })
        }
        for _ in 0..<perColor {
            for index in key.palette.indices {
                while let shade = candidates[index].popFirst() {
                    let lab = Lab(shade)
                    guard ResolvedTheme.isDistinctNickColor(shade, text: key.text, background: key.background, minimum: key.minimum),
                          taken.allSatisfy({ lab.distance(to: $0) >= NickPaletteGeometry.oklabSimilar })
                    else { continue }
                    shades[index].append(shade)
                    taken.append(lab)
                    break
                }
            }
        }
        return shades
    }
}

/// OKLab coordinates, worked out once per color.
private struct Lab {
    var l: Double
    var a: Double
    var b: Double

    init(_ color: ThemeColor) {
        (l, a, b) = color.oklab
    }

    func distance(to other: Lab) -> Double {
        let dl = l - other.l, da = a - other.a, db = b - other.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
}

private extension ThemeColor {
    /// As a theme file would write it (8 bits per channel), so what's
    /// measured is what's drawn.
    func storableShade(alpha: Double) -> ThemeColor {
        func byte(_ value: Double) -> Double { (min(max(value, 0), 1) * 255).rounded() / 255 }
        return ThemeColor(red: byte(red), green: byte(green), blue: byte(blue), alpha: alpha)
    }
}
