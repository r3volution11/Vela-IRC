// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// Hide the # when a name doesn't fit (`navigation.hidePrefixWhenCut`):
/// when a sidebar row or tab drops a channel's # or a private chat's
/// picture (`ConversationGlyph`), and how a tab's title takes its room
/// (`TabLabelLayout`).
@MainActor
@Suite("Hide the # when a name doesn't fit")
struct HidePrefixTests {
    // MARK: The decision

    @Test func onlyANameThatDoesntFitLosesItsGlyph() {
        #expect(!ConversationGlyph.drops(nameFits: true, isEnabled: true, keepsGlyph: false))
        #expect(ConversationGlyph.drops(nameFits: false, isEnabled: true, keepsGlyph: false))
        // The setting off, or a channel with a prefix twin: always kept.
        #expect(!ConversationGlyph.drops(nameFits: false, isEnabled: false, keepsGlyph: false))
        #expect(!ConversationGlyph.drops(nameFits: false, isEnabled: true, keepsGlyph: true))
    }

    @Test func itsOnByDefault() {
        #expect(SettingKey.navigationHidePrefixWhenCut.defaultValue)
        #expect(ChatStyle().hidesPrefixWhenCut)
        #expect(SyncGroup.group(forKey: SettingKey.navigationHidePrefixWhenCut.key) == .layout)
    }

    // MARK: Prefix twins

    @Test func channelsThatDifferOnlyInTheirPrefixKeepTheirGlyphs() {
        let types: Set<Character> = ["#", "&"]
        #expect(ConversationGlyph.bareName("##Linux", channelTypes: types) == "linux")
        #expect(ConversationGlyph.bareName("&local", channelTypes: types) == "local")
        let twins = ConversationGlyph.prefixTwins(["#linux", "##linux", "#swift", "#Swift-Lang", "&local"], channelTypes: types)
        #expect(twins == ["#linux", "##linux"])
        // Any number of #s, and case doesn't matter.
        #expect(ConversationGlyph.prefixTwins(["#Vela", "###vela"], channelTypes: types) == ["#Vela", "###vela"])
        // A prefix that isn't one of the network's channel types is part of the name.
        #expect(ConversationGlyph.prefixTwins(["#local", "&local"], channelTypes: ["#"]).isEmpty)
        #expect(ConversationGlyph.prefixTwins(["#local", "&local"], channelTypes: types) == ["#local", "&local"])
    }

    @Test func aPrivateChatIsNeverATwin() throws {
        let app = AppModel.demo()
        let session = try #require(app.sessions.first)
        let linux = session.ensureBuffer(name: "#linux", kind: .channel, persist: false)
        let query = session.ensureBuffer(name: "linux", kind: .query, persist: false)
        let swift = session.ensureBuffer(name: "#swift", kind: .channel, persist: false)
        // A conversation named like a channel doesn't keep the channel's #.
        #expect(session.prefixTwins(among: [linux, query, swift]).isEmpty)

        let twin = session.ensureBuffer(name: "##linux", kind: .channel, persist: false)
        let twins = session.prefixTwins(among: [linux, query, swift, twin])
        #expect(twins == [linux.id, twin.id])
    }

    // MARK: A tab's title takes the room

    /// A channel tab at the default size: the slot and its insets lead (5 +
    /// 17 + 2), 10 trails, and a badge 18 wide follows the title. Given
    /// way, the glyph leaves the title 14 points more (24 - 10).
    private let layout = TabLabelLayout(leading: 24, trailing: 10, spacing: 5, minWidth: 58)

    @Test func aTabThatFitsKeepsItsGlyph() {
        let span = layout.span(parts: [18], title: 120)
        let whole = span.titlePlacement(in: span.natural, reclaim: 14)
        #expect(whole == .init(shift: 0, width: 120, dropsGlyph: false))
        // Wider than it needs: the same.
        #expect(span.titlePlacement(in: span.natural + 40, reclaim: 14) == whole)
    }

    @Test func aTrimmedTabGivesItsTitleTheGlyphsRoom() {
        let span = layout.span(parts: [18], title: 120)
        // 100 wide: 43 for the title with the glyph, 57 without it.
        #expect(span.titlePlacement(in: 100, reclaim: 14) == .init(shift: 14, width: 57, dropsGlyph: true))
        // A point short of whole: the glyph goes, and the title fits.
        #expect(span.titlePlacement(in: span.natural - 1, reclaim: 14) == .init(shift: 14, width: 120, dropsGlyph: true))
        // Half a point short is rounding: it fits.
        #expect(!span.titlePlacement(in: span.natural - 0.4, reclaim: 14).dropsGlyph)
    }

    @Test func aGlyphThatCantGiveWayStays() {
        let span = layout.span(parts: [18], title: 120)
        // A prefix twin, the setting off, or the console: nothing to reclaim.
        #expect(span.titlePlacement(in: 100, reclaim: 0) == .init(shift: 0, width: 43, dropsGlyph: false))
    }

    @Test func theTabsNaturalWidthCountsTheGlyphEitherWay() {
        // So the strip sizes a tab the same whether its glyph shows, and
        // gives it back its whole width (and its glyph) once there's room.
        let span = layout.span(parts: [18], title: 120)
        #expect(span.natural == 177)
        #expect(span.narrowest == 58)
        #expect(!span.titlePlacement(in: 177, reclaim: 14).dropsGlyph)
        #expect(span.titlePlacement(in: 176, reclaim: 14).dropsGlyph)
    }

    @Test func aShortNameAtTheMinimumWidthFits() {
        // `#dn` is padded out to the minimum after its title: nothing is cut.
        let span = layout.span(parts: [], title: 15)
        #expect(!span.titlePlacement(in: span.natural, reclaim: 14).dropsGlyph)
    }
}
