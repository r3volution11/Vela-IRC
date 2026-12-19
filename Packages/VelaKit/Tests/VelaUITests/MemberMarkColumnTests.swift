// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
@testable import VelaUI

/// The member list's marks column: 10 points wherever a mark fits in it
/// (every size on the Mac, the default sizes on iPhone and iPad), and wide
/// enough for a mark's ink at the larger text sizes, where 10 points cut
/// "@" to "(".
@MainActor
@Suite("Member mark column")
struct MemberMarkColumnTests {
    private let marks = ["~", "&", "@", "%", "+", ""]

    /// The rows' mark size: a point under the sidebar's font size, on the
    /// Mac from `sidebar.fontSize` (10–17), on iPhone and iPad grown by the
    /// text size (12 points × 16/13 at the default size).
    @Test(arguments: [9.0, 11, 16, 13.77])
    func tenPointsWhereEveryMarkFits(size: Double) {
        #expect(MemberMarkColumn.width(for: marks, size: size) == MemberMarkColumn.least)
    }

    /// The largest size short of the accessibility sizes on iPhone and iPad
    /// (about 19 points): owners, operators and voiced people's marks still
    /// fit, so their names don't move.
    @Test func tenPointsBelowTheAccessibilitySizes() {
        #expect(MemberMarkColumn.width(for: ["~", "@", "+", ""], size: 18.98) == MemberMarkColumn.least)
    }

    /// At the largest text size on iPhone and iPad (about 45 points), each
    /// mark's ink fits the column, drawn centered on it.
    @Test func wideEnoughForEachMarkAtTheLargestSize() {
        let size: CGFloat = 45
        let font = NSFont.monospacedSystemFont(ofSize: size, weight: .semibold)
        for mark in marks.dropLast() {
            let column = MemberMarkColumn.width(for: [mark], size: size)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: mark, attributes: [.font: font]))
            let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            // The column's edges, with the glyph's advance centered on it,
            // give or take its rounding to the half point.
            let left = advance / 2 - column / 2
            let right = advance / 2 + column / 2
            #expect(ink.minX >= left - 0.125 && ink.maxX <= right + 0.125, "\(mark): ink \(ink), column \(left)…\(right)")
            // Its ink, not its advance: the names keep the rest.
            #expect(column > 20 && column <= advance + 0.5, "\(mark): \(column)")
        }
        // The widest mark shown sets the column for every row.
        #expect(MemberMarkColumn.width(for: ["@", "+", ""], size: size) == MemberMarkColumn.width(for: ["@"], size: size))
        #expect(MemberMarkColumn.width(for: [""], size: size) == MemberMarkColumn.least)
    }
}
