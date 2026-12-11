// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Testing
@testable import VelaUI

/// How far a tab row scrolls to show its selected tab clear of the fades.
@Suite("Revealing a tab in its row")
struct TabRevealTests {
    private func delta(_ minX: CGFloat, _ maxX: CGFloat, width: CGFloat = 300) -> CGFloat {
        TabReveal.delta(minX: minX, maxX: maxX, containerWidth: width, fadeLength: 18)
    }

    @Test func alreadyClear() {
        #expect(delta(40, 120) == 0)
        #expect(delta(18, 282) == 0)
    }

    @Test func scrollsTheLeastDistance() {
        #expect(delta(-30, 50) == -48, "back, to clear the leading fade")
        #expect(delta(250, 330) == 48, "forward, to clear the trailing fade")
    }

    @Test func aTabWiderThanTheRowKeepsItsLeadingEdge() {
        #expect(delta(100, 500) == 82)
    }

    /// The crash: a row narrower than its two fades (36 points), as during
    /// a first layout, made a backwards range and trapped.
    @Test func aRowNarrowerThanItsFadesDoesNothing() {
        for width: CGFloat in [0, 10, 35.9, 36] {
            #expect(delta(-30, 500, width: width) == 0, "\(width)")
        }
    }
}
