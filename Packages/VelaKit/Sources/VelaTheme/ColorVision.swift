// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// How a color looks with typical color vision and with each of the three
/// kinds of dichromacy, for checking that colors meant to be told apart
/// stay apart for people with color blindness.
///
/// The simulations are Machado, Oliveira and Fernandes's (2009, "A
/// Physiologically-based Model for Simulation of Color Vision
/// Deficiency") at full severity: one matrix per kind, applied to linear
/// sRGB. Full severity is the hardest case: someone with a milder
/// anomalous trichromacy (the common kind) sees at least as much
/// difference. The result is measured in OKLab, the same space the rest of
/// the theme engine measures differences in.
public enum ColorVision: String, Sendable, CaseIterable {
    /// No color vision deficiency.
    case typical
    /// No long-wavelength (red) cones: about 1% of men.
    case protanopia
    /// No medium-wavelength (green) cones: about 1% of men, and the most
    /// common kind (deuteranomaly) is a milder form of it.
    case deuteranopia
    /// No short-wavelength (blue) cones: rare, but the one that confuses
    /// blue with green and yellow with pink, which the others don't.
    case tritanopia

    /// The three kinds of color blindness, without typical vision.
    public static let deficiencies: [ColorVision] = [.protanopia, .deuteranopia, .tritanopia]

    /// Machado et al.'s matrices (severity 1.0), rows for R, G and B.
    private var matrix: [[Double]]? {
        switch self {
        case .typical:
            nil
        case .protanopia:
            [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
        case .deuteranopia:
            [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
        case .tritanopia:
            [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
        }
    }

    /// `color` as this vision sees it, in OKLab. Alpha is ignored.
    public func oklab(of color: ThemeColor) -> (l: Double, a: Double, b: Double) {
        let linear = [color.red, color.green, color.blue].map(Self.linear)
        guard let matrix else { return Self.oklab(linear: linear) }
        let simulated = matrix.map { row in
            min(max(row[0] * linear[0] + row[1] * linear[1] + row[2] * linear[2], 0), 1)
        }
        return Self.oklab(linear: simulated)
    }

    /// How different `first` and `second` look to this vision (OKLab ΔE).
    public func distance(_ first: ThemeColor, _ second: ThemeColor) -> Double {
        Self.distance(oklab(of: first), oklab(of: second))
    }

    /// The smallest difference between `first` and `second` across typical
    /// vision and every kind of color blindness: how alike they look to
    /// whoever has the most trouble telling them apart.
    public static func leastDistance(_ first: ThemeColor, _ second: ThemeColor) -> Double {
        allCases.map { $0.distance(first, second) }.min() ?? 0
    }

    static func distance(_ p: (l: Double, a: Double, b: Double), _ q: (l: Double, a: Double, b: Double)) -> Double {
        let dl = p.l - q.l, da = p.a - q.a, db = p.b - q.b
        return (dl * dl + da * da + db * db).squareRoot()
    }

    private static func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func oklab(linear rgb: [Double]) -> (l: Double, a: Double, b: Double) {
        let l = cbrt(0.4122214708 * rgb[0] + 0.5363325363 * rgb[1] + 0.0514459929 * rgb[2])
        let m = cbrt(0.2119034982 * rgb[0] + 0.6806995451 * rgb[1] + 0.1073969566 * rgb[2])
        let s = cbrt(0.0883024619 * rgb[0] + 0.2817188376 * rgb[1] + 0.6299787005 * rgb[2])
        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }
}
