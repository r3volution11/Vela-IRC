// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization

/// Nick colors for people with color blindness
/// (`accessibility.colorBlindNickColors`): one palette, the same seven hues
/// with every theme, tuned to each theme's chat background.
///
/// The hues are Okabe and Ito's ("Color Universal Design", 2002), the
/// palette made to stay apart with red-green and blue-yellow color
/// blindness: orange, sky blue, bluish green, yellow, blue, vermillion and
/// reddish purple (their black is left out: it's the text color). Their
/// own values are made for white paper, so on a theme they're tuned:
///
/// 1. Each hue keeps its OKLCh hue. Its lightness starts where Okabe and
///    Ito put it relative to the others (yellow lightest, blue darkest),
///    squeezed into the band of lightness that reads on the background:
///    the nick colors' 3:1 (7:1 in a high-contrast theme), up to a near
///    white on a dark theme, down to a mid-dark tone on a light one.
/// 2. Then each color's lightness (in steps across its band) and chroma
///    (70–115% of Okabe and Ito's, and on a dark theme never under 60%
///    once sRGB has clipped it, so it doesn't fade to a white-ish tint)
///    are searched, one color at a time,
///    until every pair is at least `Goal.deficient` apart for each kind of
///    color blindness (`ColorVision`, simulated) and `Goal.typical` apart
///    with typical vision, and every color is `Goal.text` from the message
///    text and `Goal.you` from your own nick's color, for every vision.
///    Where a theme leaves too little room for that, the colors are spread
///    as far apart as the room allows (the smallest differences first).
/// 3. Last, each color moves back toward where step 1 put it for as long
///    as that keeps what step 2 reached, so a theme with room to spare gets
///    colors close to Okabe and Ito's.
///
/// Seven colors, where a theme's own palette usually has twelve: more
/// people share a color, which `chat.nickColorSource`'s shades help with.
/// Deterministic, and remembered per background, text and own color: a
/// few milliseconds the first time a theme is resolved with it.
enum ColorBlindNickPalette {
    /// Okabe and Ito's colors, without black, in their order.
    static let baseHex = ["#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00", "#CC79A7"]

    static let names = ["Orange", "Sky Blue", "Bluish Green", "Yellow", "Blue", "Vermillion", "Reddish Purple"]

    static let base: [ThemeColor] = baseHex.map { ThemeColor(hex: $0)! }

    /// How far apart the colors are meant to be (OKLab ΔE).
    struct Goal: Sendable, Hashable {
        /// Every pair, for each kind of color blindness.
        var deficient: Double
        /// Every pair, with typical vision.
        var typical: Double
        /// Every color from the message text, for every vision: a nick
        /// that looks like the text reads as uncolored.
        var text: Double
        /// Every color from your own nick's color, for every vision.
        /// (One that comes closer is kept for you: see
        /// `ResolvedTheme.withColorBlindNickPalette(_:)`.)
        var you: Double
    }

    /// For a theme with the usual 3:1 nick colors. Okabe and Ito's own
    /// colors, on white, are 0.076 apart at the closest for deuteranopia.
    static let goal = Goal(deficient: 0.08, typical: 0.12, text: 0.08, you: 0.06)
    /// For a high-contrast theme, whose 7:1 leaves a narrow band of
    /// lightness to tell seven colors apart in.
    static let highContrastGoal = Goal(deficient: 0.06, typical: 0.09, text: 0.08, you: 0.06)

    static func goal(minimum: Double) -> Goal {
        minimum > ThemeAudit.nickMinimum ? highContrastGoal : goal
    }

    /// The palette for a theme whose chat is drawn on `background` (opaque)
    /// with `text`, where your own nick is `selfNick`, for nick colors at
    /// `minimum` contrast.
    static func make(background: ThemeColor, text: ThemeColor?, selfNick: ThemeColor?, minimum: Double) -> [ThemeColor] {
        let key = Key(background: background, text: text, selfNick: selfNick, minimum: minimum)
        if let known = memory.withLock({ $0[key] }) { return known }
        var search = Search(background: background, text: text, selfNick: selfNick, minimum: minimum, goal: goal(minimum: minimum))
        let result = search.run()
        memory.withLock { known in
            // A handful of themes in use; start over past that.
            if known.count >= 64 { known.removeAll() }
            known[key] = result
        }
        return result
    }

    private struct Key: Hashable {
        var background: ThemeColor
        var text: ThemeColor?
        var selfNick: ThemeColor?
        var minimum: Double
    }

    private static let memory = Mutex<[Key: [ThemeColor]]>([:])
}

// MARK: - The search

/// The places each color could be, and the choice among them.
private struct Search {
    /// Lightness steps across a color's band.
    static let steps = 32
    /// Chroma, as a share of Okabe and Ito's, cheapest first.
    static let chromaScales = [1.0, 0.85, 1.15, 0.7]
    /// The least share of Okabe and Ito's chroma a color keeps once sRGB
    /// has clipped it, so it still reads as its hue.
    static let minimumChroma = 0.6
    /// The lightest a color goes on a dark theme: past this it reads as
    /// white with a tint.
    static let ceiling = 0.92
    /// The darkest a color goes on a light theme (or 0.2 below its
    /// lightest, when its band is that low): past this it reads as black.
    static let floor = 0.35
    /// How many of the smallest differences are compared when spreading,
    /// so a tie at the closest pair is broken by the next.
    static let compared = 8
    /// Sweeps over the seven colors, at most (it settles in two or three).
    static let sweeps = 8
    /// OKLab numbers per option: l, a, b for each `ColorVision`.
    static let stride = 12

    /// Per color, its options: the color, how it looks to each vision
    /// (`stride` numbers each, flattened), how far it keeps from the text
    /// and your color (the smaller share of its goal), and how far from
    /// where step 1 put it.
    let colors: [[ThemeColor]]
    let labs: [[Double]]
    let apart: [[Double]]
    let deviation: [[Double]]
    /// 1 / goal, per vision: typical, then the three deficiencies.
    let scale: [Double]
    /// The option each color has.
    var choice: [Int]

    init(background: ThemeColor, text: ThemeColor?, selfNick: ThemeColor?, minimum: Double, goal: ColorBlindNickPalette.Goal) {
        let visions = ColorVision.allCases
        scale = visions.map { 1 / ($0 == .typical ? goal.typical : goal.deficient) }
        let dark = background.isDark
        let bases = ColorBlindNickPalette.base.map(\.oklch)
        let limits = bases.map { Self.limit(hue: $0.h, chroma: $0.c, background: background, minimum: minimum, dark: dark) }
        let bands: [ClosedRange<Double>] = limits.map { limit in
            dark ? limit...max(limit, Self.ceiling) : min(limit, max(0.15, min(Self.floor, limit - 0.2)))...limit
        }
        // Okabe and Ito's lightness order, squeezed into the band every
        // hue can reach.
        let lightness = bases.map(\.l)
        let lowest = lightness.min() ?? 0, highest = lightness.max() ?? 1
        let common = (bands.map(\.lowerBound).max() ?? 0, bands.map(\.upperBound).min() ?? 1)
        let natural = zip(lightness, bands).map { l, band in
            let mapped = common.0 + (l - lowest) / max(highest - lowest, 1e-9) * max(common.1 - common.0, 0)
            return min(max(mapped, band.lowerBound), band.upperBound)
        }
        let avoided: [(labs: [Double], goal: Double)] = [(text, goal.text), (selfNick, goal.you)].compactMap { color, goal in
            color.map { (Self.labs(of: $0.withAlpha(1)), goal) }
        }

        var colors: [[ThemeColor]] = [], labs: [[Double]] = [], apart: [[Double]] = [], deviation: [[Double]] = []
        for (index, base) in bases.enumerated() {
            let band = bands[index]
            var levels = (0...Self.steps).map { band.lowerBound + (band.upperBound - band.lowerBound) * Double($0) / Double(Self.steps) }
            levels.append(natural[index])
            var optionColors: [ThemeColor] = [], optionLabs: [Double] = [], optionApart: [Double] = [], optionDeviation: [Double] = []
            var seen: Set<ThemeColor> = []
            func add(_ color: ThemeColor, deviation: Double) {
                let lab = Self.labs(of: color)
                var share = Double.infinity
                for other in avoided {
                    share = min(share, Self.leastDistance(lab, 0, other.labs, 0) / other.goal)
                }
                optionColors.append(color)
                optionLabs += lab
                optionApart.append(share)
                optionDeviation.append(deviation)
            }
            // Near white, sRGB holds little chroma: on a dark theme a sky
            // blue that light is a pale tint that reads as bold text.
            // Options that keep less than `minimumChroma` of Okabe and
            // Ito's are left out there while any others read. (A light
            // theme's dark colors keep enough of theirs.)
            for keepsTheHue in (dark ? [true, false] : [false]) where optionColors.isEmpty {
                for l in levels {
                    for scale in Self.chromaScales {
                        let color = ThemeColor(oklchL: l, c: base.c * scale, h: base.h).storable
                        guard color.contrastRatio(against: background) >= minimum,
                              !keepsTheHue || color.chroma >= base.c * Self.minimumChroma,
                              seen.insert(color).inserted else { continue }
                        add(color, deviation: (l - natural[index]) * (l - natural[index]) + 0.02 * (scale - 1) * (scale - 1))
                    }
                }
                seen.removeAll()
            }
            if optionColors.isEmpty {
                // Nothing in the band reads (a mid-tone background): the
                // hue, as light or dark as it takes.
                add(ColorBlindNickPalette.base[index].adjustingLightness(toReach: minimum, against: [background]).storable, deviation: 1)
            }
            colors.append(optionColors)
            labs.append(optionLabs)
            apart.append(optionApart)
            deviation.append(optionDeviation)
        }
        self.colors = colors
        self.labs = labs
        self.apart = apart
        self.deviation = deviation
        choice = deviation.map { list in list.indices.min { list[$0] < list[$1] } ?? 0 }
    }

    mutating func run() -> [ThemeColor] {
        if reach() < 1 {
            sweep { new, rest in
                // The smallest differences first (each capped at its goal,
                // and rounded so a difference too small to see doesn't
                // outweigh the deviation), then the least change.
                var smallest = rest.smallest + new.values.map { (min($0, 1) * 1e6).rounded() / 1e6 }
                smallest.sort()
                return Score(smallest: Array(smallest.prefix(Self.compared)), deviation: rest.deviation + new.deviation)
            }
        }
        let held = min(1, reach())
        sweep { new, rest in
            // The least change that holds what was reached.
            let holds = min(rest.minimum, new.values.min() ?? .infinity) >= held - 1e-9
            return Score(smallest: [holds ? 1 : 0], deviation: rest.deviation + new.deviation)
        }
        return choice.indices.map { colors[$0][choice[$0]] }
    }

    // MARK: Differences

    /// Every difference involving color `index` with option `option`, as a
    /// share of its goal: from the text and your color, then from each
    /// other color for each vision.
    private func values(_ index: Int, _ option: Int) -> (values: [Double], deviation: Double) {
        var values = [apart[index][option]]
        values.reserveCapacity(1 + (choice.count - 1) * scale.count)
        for other in choice.indices where other != index {
            appendPair(index, option, other, choice[other], into: &values)
        }
        return (values, deviation[index][option])
    }

    /// The differences not involving `index`: the smallest few (capped),
    /// the smallest (not capped), and the other colors' deviation.
    private func rest(without index: Int) -> (smallest: [Double], minimum: Double, deviation: Double) {
        var values: [Double] = []
        var deviation = 0.0
        for i in choice.indices where i != index {
            values.append(apart[i][choice[i]])
            deviation += self.deviation[i][choice[i]]
            for j in (i + 1)..<choice.count where j != index {
                appendPair(i, choice[i], j, choice[j], into: &values)
            }
        }
        let minimum = values.min() ?? .infinity
        let smallest = values.map { (min($0, 1) * 1e6).rounded() / 1e6 }.sorted().prefix(Self.compared)
        return (Array(smallest), minimum, deviation)
    }

    private func appendPair(_ i: Int, _ a: Int, _ j: Int, _ b: Int, into values: inout [Double]) {
        let p = labs[i], q = labs[j]
        let pBase = a * Self.stride, qBase = b * Self.stride
        for vision in 0..<scale.count {
            let pi = pBase + vision * 3, qi = qBase + vision * 3
            let dl = p[pi] - q[qi], da = p[pi + 1] - q[qi + 1], db = p[pi + 2] - q[qi + 2]
            values.append((dl * dl + da * da + db * db).squareRoot() * scale[vision])
        }
    }

    /// The smallest difference, as a share of its goal (1 or more: every
    /// goal is met).
    private func reach() -> Double {
        let rest = rest(without: -1)
        return rest.minimum
    }

    /// Tries every option for each color in turn, keeping the best, until a
    /// sweep changes nothing.
    private mutating func sweep(
        _ score: (_ new: (values: [Double], deviation: Double), _ rest: (smallest: [Double], minimum: Double, deviation: Double)) -> Score
    ) {
        for _ in 0..<Self.sweeps {
            var changed = false
            for index in choice.indices {
                let rest = rest(without: index)
                var best = score(values(index, choice[index]), rest)
                for option in colors[index].indices where option != choice[index] {
                    let trial = score(values(index, option), rest)
                    if trial > best {
                        best = trial
                        choice[index] = option
                        changed = true
                    }
                }
            }
            if !changed { return }
        }
    }

    // MARK: Colors

    /// `color` as each vision sees it, flattened (`stride` numbers).
    static func labs(of color: ThemeColor) -> [Double] {
        ColorVision.allCases.flatMap { vision -> [Double] in
            let lab = vision.oklab(of: color)
            return [lab.l, lab.a, lab.b]
        }
    }

    /// The smallest difference between two flattened colors, over every
    /// vision.
    static func leastDistance(_ p: [Double], _ pBase: Int, _ q: [Double], _ qBase: Int) -> Double {
        var least = Double.infinity
        for vision in 0..<(stride / 3) {
            let pi = pBase + vision * 3, qi = qBase + vision * 3
            let dl = p[pi] - q[qi], da = p[pi + 1] - q[qi + 1], db = p[pi + 2] - q[qi + 2]
            least = min(least, (dl * dl + da * da + db * db).squareRoot())
        }
        return least
    }

    /// The lightest (light background) or darkest (dark background) OKLab
    /// lightness at which this hue and chroma reach `minimum` contrast.
    static func limit(hue: Double, chroma: Double, background: ThemeColor, minimum: Double, dark: Bool) -> Double {
        func passes(_ l: Double) -> Bool {
            ThemeColor(oklchL: l, c: chroma, h: hue).storable.contrastRatio(against: background) >= minimum
        }
        var low = 0.0, high = 1.0
        if dark {
            guard passes(high) else { return high }
            for _ in 0..<24 {
                let mid = (low + high) / 2
                if passes(mid) { high = mid } else { low = mid }
            }
            return high
        }
        guard passes(low) else { return low }
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if passes(mid) { low = mid } else { high = mid }
        }
        return low
    }
}

/// Smallest values first, compared in order, then the smaller deviation.
private struct Score: Comparable {
    var smallest: [Double]
    var deviation: Double

    static func < (lhs: Score, rhs: Score) -> Bool {
        for (a, b) in zip(lhs.smallest, rhs.smallest) where a != b { return a < b }
        if lhs.smallest.count != rhs.smallest.count { return lhs.smallest.count < rhs.smallest.count }
        // Less deviation is better, so it scores higher.
        return lhs.deviation > rhs.deviation
    }
}

private extension ThemeColor {
    /// As written to a theme file (8 bits per channel), so what's measured
    /// is what's drawn.
    var storable: ThemeColor {
        func byte(_ value: Double) -> Double { (min(max(value, 0), 1) * 255).rounded() / 255 }
        return ThemeColor(red: byte(red), green: byte(green), blue: byte(blue), alpha: 1)
    }
}
