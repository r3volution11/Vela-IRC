// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaUI

/// What keeps text whole at the largest text sizes on iPhone and iPad,
/// measured here on the Mac (the layouts are the same code): a settings
/// page's column stays as wide as the screen whatever one row needs, and a
/// Discover topic too long for a line wraps instead of running off it.
/// Also that the Mac's sizes are untouched.
@MainActor
@Suite("Large text: layouts")
struct LargeTextLayoutTests {
    /// The size `view` takes when offered `width` and any height.
    private func size(of view: some View, width: CGFloat) -> CGSize {
        NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    @Test("A settings page's column is as wide as it's offered, however wide a row is")
    func columnKeepsItsWidth() {
        let column = SettingsColumnLayout(spacing: 0) {
            Color.red.frame(width: 400, height: 10)
            Text("A few words")
        }
        #expect(size(of: column, width: 200).width == 200)

        // What it's for: a VStack takes the widest row's width, and the
        // page's text then wraps at that width, off the screen.
        let stack = VStack(alignment: .leading, spacing: 0) {
            Color.red.frame(width: 400, height: 10)
            Text("A few words")
        }
        #expect(size(of: stack, width: 200).width == 400)
    }

    @Test("Text in the column wraps at the width it's offered")
    func columnWrapsTextAtItsWidth() {
        let words = String(repeating: "Every surface in Vela is drawn from a theme. ", count: 4)
        let wide = SettingsColumnLayout(spacing: 0) {
            Color.red.frame(width: 400, height: 10)
            Text(words)
        }
        let plain = SettingsColumnLayout(spacing: 0) {
            Text(words)
        }
        // As tall as the text wrapped at 200 points, plus the 10-point row:
        // not wrapped at the 400-point row's width.
        #expect(size(of: wide, width: 200).height == size(of: plain, width: 200).height + 10)
    }

    @Test("Rows are spaced as a stack's would be")
    func columnSpacing() {
        let column = SettingsColumnLayout(spacing: 26) {
            Color.red.frame(height: 10)
            Color.red.frame(height: 20)
            Color.red.frame(height: 30)
        }
        // To the pixel: the host rounds to the screen's.
        #expect(abs(size(of: column, width: 300).height - (10 + 20 + 30 + 26 * 2)) < 1)
    }

    @Test("A topic too wide for a line wraps instead of running off it")
    func chipWiderThanALineWraps() {
        let chip = ChipFlowLayout(spacing: 8, lineSpacing: 8) {
            Text("Science and Mathematics and Electronics")
        }
        let oneLine = size(of: chip, width: 2_000).height
        let narrow = size(of: chip, width: 80).height
        #expect(narrow > oneLine * 2)
    }

    @Test("Chips that fit stay on a line, as before")
    func chipsThatFit() {
        let chips = ChipFlowLayout(spacing: 8, lineSpacing: 8) {
            Text("Apple")
            Text("Security")
        }
        let single = size(of: ChipFlowLayout(spacing: 8, lineSpacing: 8) { Text("Apple") }, width: 2_000).height
        #expect(size(of: chips, width: 2_000).height == single)
    }

    @Test("The Mac's sizes are the Mac's")
    func macSizesUnchanged() {
        #expect(Platform.uiSize(13) == 13)
        #expect(Platform.uiSize(10.5) == 10.5)
        #expect(Font.ui(size: 13, upTo: 24, weight: .medium) == Font.ui(size: 13, weight: .medium))
        #expect(PlatformFont.ui(size: 14).pointSize == 14)
    }
}
