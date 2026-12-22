// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

/// Classic writes its times in square brackets, `[14:47]`, unless the
/// timestamp format already has its own: `[HH:mm:ss]` reads `[14:47:09]`,
/// never `[[14:47:09]]`, in its messages, its events, its time column's
/// width and the Messages pane's preview alike.
@MainActor
@Suite("Classic's timestamps")
struct ClassicTimestampTests {
    private static let time = Date(timeIntervalSince1970: 1_800_000_007)

    private func style(_ pattern: String) -> ChatStyle {
        var style = ChatStyle()
        style.layout = .classic
        style.timestampPattern = pattern
        style.timestampLocaleIdentifier = "en_US_POSIX"
        return style
    }

    private func written(_ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = pattern
        return formatter.string(from: Self.time)
    }

    @Test func bracketsATimeOnlyOnce() {
        #expect(style("HH:mm").bracketedTimestamp(Self.time) == "[\(written("HH:mm"))]")
        #expect(style("[HH:mm:ss]").bracketedTimestamp(Self.time) == written("[HH:mm:ss]"))
        #expect(!style("[HH:mm:ss]").bracketedTimestamp(Self.time).hasPrefix("[["))
        // Quoted in the pattern, as Unicode patterns quote text: the same.
        #expect(style("'['h:mm a']'").bracketedTimestamp(Self.time) == written("'['h:mm a']'"))
        // Brackets only on one side, or other brackets, get Classic's.
        #expect(style("[HH:mm").bracketedTimestamp(Self.time) == "[\(written("[HH:mm"))]")
        #expect(style("(HH:mm)").bracketedTimestamp(Self.time) == "[\(written("(HH:mm)"))]")
    }

    /// The time column is as wide as what it draws: no room kept for a
    /// second pair of brackets.
    @Test func theTimeColumnFitsWhatItDraws() {
        let own = style("[HH:mm:ss]")
        #expect(TimestampMetrics.columnWidth(style: own, bracketed: true) == TimestampMetrics.columnWidth(style: own, bracketed: false))
        let plain = style("HH:mm:ss")
        #expect(TimestampMetrics.columnWidth(style: plain, bracketed: true) > TimestampMetrics.columnWidth(style: plain, bracketed: false))
    }
}
