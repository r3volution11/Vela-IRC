// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaTheme

/// The color blindness simulations the color-blind-friendly nick palette
/// is checked with (Machado et al. 2009, full severity): they leave greys
/// alone and collapse the pairs each kind of color blindness is known to
/// confuse, and only those.
@Suite("Color vision")
struct ColorVisionTests {
    private func hex(_ value: String) -> ThemeColor { ThemeColor(hex: value)! }

    @Test func greysLookTheSameToEveryVision() {
        for grey in ["#000000", "#FFFFFF", "#808080", "#3A3A3A"].map(hex) {
            for vision in ColorVision.allCases {
                #expect(ColorVision.distance(vision.oklab(of: grey), ColorVision.typical.oklab(of: grey)) < 0.002, "\(grey) \(vision)")
            }
        }
    }

    @Test func typicalVisionIsPlainOKLab() {
        let color = hex("#56B4E9")
        let lab = ColorVision.typical.oklab(of: color)
        #expect(abs(lab.l - color.oklab.l) < 1e-9 && abs(lab.a - color.oklab.a) < 1e-9 && abs(lab.b - color.oklab.b) < 1e-9)
    }

    /// Red and green fall together with deuteranopia (and nearly with
    /// protanopia), not with tritanopia; blue and green with tritanopia;
    /// blue and purple with protanopia and deuteranopia.
    @Test func knownConfusionsCollapse() {
        let red = hex("#D03030"), green = hex("#5A9A20")
        #expect(ColorVision.deuteranopia.distance(red, green) < 0.06)
        #expect(ColorVision.protanopia.distance(red, green) < ColorVision.typical.distance(red, green) * 0.7)
        #expect(ColorVision.tritanopia.distance(red, green) > 0.25)

        let blue = hex("#3A6FD8"), teal = hex("#2EA58A")
        #expect(ColorVision.tritanopia.distance(blue, teal) < 0.1)
        #expect(ColorVision.deuteranopia.distance(blue, teal) > 0.2)

        let purple = hex("#8844BB"), royal = hex("#3366CC")
        #expect(ColorVision.protanopia.distance(purple, royal) < 0.06)
        #expect(ColorVision.deuteranopia.distance(purple, royal) < 0.06)
        #expect(ColorVision.typical.distance(purple, royal) > 0.12)
    }

    /// Okabe and Ito's palette, as published (for white paper), stays apart
    /// for every vision: the closest pair is about 0.076 apart, with
    /// deuteranopia. A rainbow palette doesn't.
    @Test func okabeItoStaysApartWhereARainbowDoesNot() {
        func closest(_ palette: [ThemeColor], _ vision: ColorVision) -> Double {
            var least = Double.infinity
            for (i, a) in palette.enumerated() {
                for b in palette[(i + 1)...] { least = min(least, vision.distance(a, b)) }
            }
            return least
        }
        for vision in ColorVision.allCases {
            #expect(closest(ColorBlindNickPalette.base, vision) > 0.07, "\(vision)")
        }
        let rainbow = ["#E53935", "#FB8C00", "#FDD835", "#43A047", "#1E88E5", "#8E24AA"].map(hex)
        #expect(closest(rainbow, .deuteranopia) < 0.06)
    }

    @Test func leastDistanceIsTheWorstVision() {
        let red = hex("#D03030"), green = hex("#5A9A20")
        let each = ColorVision.allCases.map { $0.distance(red, green) }
        #expect(ColorVision.leastDistance(red, green) == each.min())
    }
}
