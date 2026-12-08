// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTheme
@testable import VelaUI

/// State that colors alone used to tell: with Differentiate Without Color
/// it gets a shape or symbol too, and with Underline Links (or
/// Differentiate Without Color) links in messages are underlined.
@MainActor
@Suite("Color-independent state")
struct ColorIndependenceTests {
    // MARK: Unread and mention badges

    @Test func aMentionBadgeStartsWithAnAtOnlyWithDifferentiateWithoutColor() {
        #expect(UnreadBadge.text(count: 3, isHighlight: true, differentiatesWithoutColor: true) == "@3")
        #expect(UnreadBadge.text(count: 3, isHighlight: true, differentiatesWithoutColor: false) == "3")
        // Unread counts stay plain: the "@" is what tells them apart.
        #expect(UnreadBadge.text(count: 3, isHighlight: false, differentiatesWithoutColor: true) == "3")
        #expect(UnreadBadge.text(count: 1_200, isHighlight: true, differentiatesWithoutColor: true) == "@999+")
        #expect(UnreadBadge.text(count: 1_200, isHighlight: false, differentiatesWithoutColor: false) == "999+")
    }

    @Test func aBadgeIsSpokenWithoutItsAt() {
        #expect(UnreadBadge.accessibilityLabel(count: 1, isHighlight: true) == "1 mention")
        #expect(UnreadBadge.accessibilityLabel(count: 4, isHighlight: true) == "4 mentions")
        #expect(UnreadBadge.accessibilityLabel(count: 2, isHighlight: false) == "2 unread")
    }

    // MARK: The sidebar's activity indicator

    private func activity(unread: Int = 0, highlights: Int = 0, isMuted: Bool = false) -> BufferActivity {
        BufferActivity(unread: unread, highlights: highlights, isMuted: isMuted, isInactive: false)
    }

    @Test func withCountsHiddenAMentionIsAnAtRatherThanADot() {
        typealias Indicator = SidebarActivityIndicator
        let mention = activity(unread: 5, highlights: 1)
        #expect(Indicator.mark(for: mention, showsCounts: false, differentiatesWithoutColor: false, showsMutedGlyph: true) == .mentionDot)
        #expect(Indicator.mark(for: mention, showsCounts: false, differentiatesWithoutColor: true, showsMutedGlyph: true) == .mentionSymbol)
        // Unread stays a dot, so the two differ by shape.
        let unread = activity(unread: 5)
        #expect(Indicator.mark(for: unread, showsCounts: false, differentiatesWithoutColor: true, showsMutedGlyph: true) == .unreadDot)
        // With counts, the badges (and the mention badge's "@") do it.
        #expect(Indicator.mark(for: mention, showsCounts: true, differentiatesWithoutColor: true, showsMutedGlyph: true) == .mentionBadge)
        #expect(Indicator.mark(for: unread, showsCounts: true, differentiatesWithoutColor: true, showsMutedGlyph: true) == .unreadBadge)
    }

    @Test func mutedAndQuietRowsAreUnchanged() {
        typealias Indicator = SidebarActivityIndicator
        let muted = activity(unread: 5, isMuted: true)
        #expect(Indicator.mark(for: muted, showsCounts: false, differentiatesWithoutColor: true, showsMutedGlyph: true) == .muted)
        #expect(Indicator.mark(for: muted, showsCounts: false, differentiatesWithoutColor: true, showsMutedGlyph: false) == .none)
        // Mentions break through muting.
        let mutedMention = activity(highlights: 2, isMuted: true)
        #expect(Indicator.mark(for: mutedMention, showsCounts: false, differentiatesWithoutColor: true, showsMutedGlyph: true) == .mentionSymbol)
        #expect(Indicator.mark(for: activity(), showsCounts: true, differentiatesWithoutColor: true, showsMutedGlyph: true) == .none)
    }

    @Test func tabsShowAnAtForMentionsOnlyWithoutBadges() {
        #expect(TabMentionMark.isShown(highlights: 2, showsBadges: false, differentiatesWithoutColor: true))
        #expect(!TabMentionMark.isShown(highlights: 2, showsBadges: true, differentiatesWithoutColor: true))
        #expect(!TabMentionMark.isShown(highlights: 2, showsBadges: false, differentiatesWithoutColor: false))
        #expect(!TabMentionMark.isShown(highlights: 0, showsBadges: false, differentiatesWithoutColor: true))
    }

    // MARK: Connection dots

    @Test func connectingIsHalfADotWithoutThePulseOrTheColor() {
        // Connected and offline differ by shape already.
        #expect(ConnectionMark(.connected, reducesMotion: true, differentiatesWithoutColor: true) == ConnectionMark(shape: .dot))
        #expect(ConnectionMark(.disconnected, reducesMotion: false, differentiatesWithoutColor: false) == ConnectionMark(shape: .ring))
        // Connecting: a pulsing dot by default…
        #expect(ConnectionMark(.connecting, reducesMotion: false, differentiatesWithoutColor: false) == ConnectionMark(shape: .dot, pulses: true))
        // …half a dot when the pulse is off or the color isn't enough.
        #expect(ConnectionMark(.connecting, reducesMotion: true, differentiatesWithoutColor: false) == ConnectionMark(shape: .halfDot))
        #expect(ConnectionMark(.registering, reducesMotion: false, differentiatesWithoutColor: true) == ConnectionMark(shape: .halfDot, pulses: true))
        #expect(ConnectionMark(.registering, reducesMotion: true, differentiatesWithoutColor: true) == ConnectionMark(shape: .halfDot))
    }

    @Test func halfADotIsTheLeadingHalf() {
        let bounds = HalfDisc().path(in: CGRect(x: 0, y: 0, width: 10, height: 10)).boundingRect
        #expect(abs(bounds.minX - 0) < 0.01)
        #expect(abs(bounds.maxX - 5) < 0.01)
        #expect(abs(bounds.height - 10) < 0.01)
    }

    // MARK: Settings → Networks

    @Test func disconnectedWithAnErrorHasASymbolAndSaysTheError() {
        let plain = NetworkRowStatus(state: .disconnected, lastError: nil)
        let failed = NetworkRowStatus(state: .disconnected, lastError: "Connection refused")
        #expect(plain.text == failed.text)
        #expect(!plain.isError)
        #expect(failed.isError)
        #expect(failed.colorKey == ThemeKey.statusError)
        #expect(plain.spoken == "Disconnected")
        #expect(failed.spoken == "Disconnected, error: Connection refused")
        #expect(NetworkRowStatus(state: nil, lastError: nil).text == "Not connected")
        #expect(!NetworkRowStatus(state: .connecting, lastError: "old").isError)
    }

    // MARK: Theme editor

    @Test func themeEditorMarksAreInTheColorWellsNames() {
        #expect(NickPaletteEditor.wellTitle(index: 2, contrast: nil) == "Nick color 3")
        #expect(NickPaletteEditor.wellTitle(index: 2, contrast: (2.14, 4.5)) == "Nick color 3, low contrast: 2.1 to 1, needs 4.5 to 1")
        #expect(IRCColorEditor.wellTitle(index: 4, isSet: false) == "mIRC color 4, \(IRCPalette.name(of: 4))")
        #expect(IRCColorEditor.wellTitle(index: 4, isSet: true) == "mIRC color 4, \(IRCPalette.name(of: 4)), set by this theme")
    }

    // MARK: Links in messages

    private let palette = MessageTextPalette(
        foreground: .white, background: .black, link: .blue, mention: .purple,
        codeForeground: .green, codeBackground: .gray,
        irc: (0..<99).map { Color(white: Double($0) / 99) },
        monospaceFont: .system(size: 13, design: .monospaced)
    )

    private func underlines(_ substring: String, in rendered: RenderedText) -> Bool? {
        guard let range = rendered.attributed.range(of: substring) else { return nil }
        return rendered.attributed[range].runs.allSatisfy { $0.underlineStyle == .single }
    }

    @Test func linksAndChannelsUnderlineWithTheOptionOnly() {
        let text = "see https://example.com/a and #vela, doug"
        let plain = MessageTextRenderer.render(text, palette: palette, options: MessageTextOptions(selfNick: "doug"))
        #expect(underlines("https://example.com/a", in: plain) == false)
        #expect(underlines("#vela", in: plain) == false)

        let underlined = MessageTextRenderer.render(text, palette: palette, options: MessageTextOptions(selfNick: "doug", underlinesLinks: true))
        #expect(underlines("https://example.com/a", in: underlined) == true)
        #expect(underlines("#vela", in: underlined) == true)
        // Only links: the rest of the text, the mention included, isn't.
        #expect(underlines("see ", in: underlined) == false)
        #expect(underlines("doug", in: underlined) == false)
        // Still links, in the link color.
        #expect(underlined.links.map(\.absoluteString) == ["https://example.com/a"])
        #expect(underlined.linkRuns.count == 2)
    }

    @Test func turningUnderlinesOnRendersTheListAgain() {
        let session = NetworkSession(config: NetworkConfig(name: "Libera", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        let controller = MessageListController(buffer: buffer, session: session)
        let line = ChatLine(kind: .message, nick: "wren", text: "docs at https://vela.example")

        let off = controller.prepareText(palette: palette, options: MessageTextOptions(selfNick: "doug"))
        #expect(underlines("https://vela.example", in: controller.textCache.rendered(line)) == false)

        let on = controller.prepareText(palette: palette, options: MessageTextOptions(selfNick: "doug", underlinesLinks: true))
        #expect(on != off)
        #expect(underlines("https://vela.example", in: controller.textCache.rendered(line)) == true)
    }
}
