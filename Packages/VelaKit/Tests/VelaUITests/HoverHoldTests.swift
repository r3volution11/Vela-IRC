// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

/// Hover held while a divider between tiles is dragged (`HoverHold`): rows
/// the pointer passes show nothing, a row showing its hover puts it out,
/// and what the pointer is over shows once the hold ends (when the pointer
/// moves after letting go). Each test runs without a suspension, so the
/// shared hold can't interleave with another test's drag.
@MainActor
@Suite struct HoverHoldTests {
    @Test func rowsThePointerPassesDuringADragWaitUntilItEnds() {
        let hold = HoverHold.shared
        hold.end()
        var shown: [String: Bool] = [:]
        func hover(_ row: String, _ hovering: Bool) {
            if !hold.hovered(hovering, id: row, apply: { shown[row] = $0 }) { shown[row] = hovering }
        }

        // Before: a row shows its hover at once.
        hover("before", true)
        #expect(shown["before"] == true)

        // The drag starts: it puts it out, and rows passed show nothing.
        hold.dragStarted()
        #expect(hold.isHolding)
        #expect(shown["before"] == false)
        hover("passed", true)
        hover("passed", false)
        hover("under", true)
        #expect(shown["passed"] == false)
        #expect(shown["under"] == nil, "held")

        // Let go and the pointer moves: what it's over shows; what it left
        // doesn't.
        hold.end()
        #expect(!hold.isHolding)
        #expect(shown["under"] == true)
        #expect(shown["passed"] == false)
        #expect(shown["before"] == true, "still under the pointer, as hover goes")
        hover("under", false)
        hover("before", false)
    }

    @Test func leavingARowDuringTheHoldForgetsIt() {
        let hold = HoverHold.shared
        hold.end()
        var shown = false
        hold.dragStarted()
        if !hold.hovered(true, id: "row", apply: { shown = $0 }) { shown = true }
        _ = hold.hovered(false, id: "row", apply: { shown = $0 })
        hold.end()
        #expect(!shown)
    }
}
