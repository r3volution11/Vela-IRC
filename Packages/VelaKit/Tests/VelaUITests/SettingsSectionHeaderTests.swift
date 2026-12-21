// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaUI

/// A settings section's title and its accessory on iPhone and iPad
/// (`SettingsSectionHeaderLayout`), measured here on the Mac (the layout
/// is the same code): side by side where both fit, the accessory under the
/// title where they don't, and never wider than the screen. On a 375-point
/// iPhone (a 12 mini, an SE), Appearance's theme filter, beside "Theme",
/// ran most of its High Contrast segment off the screen, and the title off
/// the other side.
@MainActor
@Suite("Settings: a section's title and accessory")
struct SettingsSectionHeaderTests {
    /// The size `view` takes when offered `width` and any height.
    private func size(of view: some View, width: CGFloat) -> CGSize {
        NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    /// The room a section's header has on a 375-point iPhone: the page's
    /// 16-point margins and the header's own 4.
    private static let narrowPhone: CGFloat = 375 - 2 * 16 - 2 * 4

    private func title() -> some View {
        Text("Theme").font(.system(size: 16, weight: .semibold))
    }

    /// A stand-in for a segmented picker: it would like `ideal` points,
    /// and fills whatever it's offered.
    private func picker(ideal: CGFloat) -> some View {
        Color.red.frame(minWidth: 0, idealWidth: ideal, maxWidth: .infinity).frame(height: 20)
    }

    @Test("Side by side where the title, the gap and the accessory fit")
    func besideWhereTheyFit() {
        #expect(SettingsSectionHeaderLayout.arrangement(titleWidth: 50, accessoryWidth: 200, in: 300, gap: 24, stacks: false) == .beside)
        #expect(SettingsSectionHeaderLayout.arrangement(titleWidth: 50, accessoryWidth: 226, in: 300, gap: 24, stacks: false) == .beside)
        #expect(SettingsSectionHeaderLayout.arrangement(titleWidth: 50, accessoryWidth: 227, in: 300, gap: 24, stacks: false) == .stacked)
        // Offered no width (measuring for an ideal size): side by side.
        #expect(SettingsSectionHeaderLayout.arrangement(titleWidth: 50, accessoryWidth: 400, in: nil, gap: 24, stacks: false) == .beside)
        // At the accessibility text sizes, always one under the other.
        #expect(SettingsSectionHeaderLayout.arrangement(titleWidth: 50, accessoryWidth: 10, in: 300, gap: 24, stacks: true) == .stacked)
    }

    @Test("An accessory that fits stays beside the title, on one line")
    func fittingAccessoryStaysBeside() {
        let header = SettingsSectionHeaderLayout(hasTitle: true) {
            title()
            picker(ideal: 120)
        }
        let measured = size(of: header, width: Self.narrowPhone)
        #expect(measured.width == Self.narrowPhone)
        // One line: as tall as the taller of the two, not both stacked.
        #expect(measured.height < size(of: title(), width: Self.narrowPhone).height + 20 + 6)
    }

    @Test("An accessory too wide to go beside the title goes under it, as wide as the screen")
    func wideAccessoryGoesUnder() {
        let header = SettingsSectionHeaderLayout(hasTitle: true) {
            title()
            picker(ideal: 410)
        }
        let measured = size(of: header, width: Self.narrowPhone)
        #expect(measured.width == Self.narrowPhone)
        let titleHeight = size(of: title(), width: Self.narrowPhone).height
        #expect(abs(measured.height - (titleHeight + 6 + 20)) < 1)

        // What it's for: the header as it was, an HStack with the picker at
        // its own width, ran past the screen's edge.
        let before = HStack(alignment: .firstTextBaseline, spacing: 8) {
            title()
            Spacer(minLength: 8)
            picker(ideal: 410).fixedSize(horizontal: true, vertical: false)
        }
        #expect(size(of: before, width: Self.narrowPhone).width > Self.narrowPhone)
    }

    @Test("Appearance's theme filter, beside Theme or under it, is never wider than a 375-point iPhone")
    func themeFilterFitsANarrowPhone() {
        let header = SettingsSectionHeaderLayout(hasTitle: true) {
            title()
            Picker("Show", selection: .constant(AppearancePane.KindFilter.all)) {
                ForEach(AppearancePane.KindFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        for width: CGFloat in [Self.narrowPhone, 280, 200] {
            #expect(size(of: header, width: width).width == width)
        }
    }

    @Test("At the accessibility text sizes the accessory goes under the title even where it would fit")
    func stacksWhenAsked() {
        let header = SettingsSectionHeaderLayout(hasTitle: true, stacks: true) {
            title()
            picker(ideal: 40)
        }
        let titleHeight = size(of: title(), width: Self.narrowPhone).height
        #expect(abs(size(of: header, width: Self.narrowPhone).height - (titleHeight + 6 + 20)) < 1)
    }

    @Test("A section with an accessory and no title, or a title and no accessory, is one line")
    func oneSubview() {
        let accessoryOnly = SettingsSectionHeaderLayout(hasTitle: false) { picker(ideal: 410) }
        #expect(size(of: accessoryOnly, width: Self.narrowPhone) == CGSize(width: Self.narrowPhone, height: 20))
        let titleOnly = SettingsSectionHeaderLayout(hasTitle: true) { title() }
        #expect(size(of: titleOnly, width: Self.narrowPhone).height == size(of: title(), width: Self.narrowPhone).height)
    }
}
