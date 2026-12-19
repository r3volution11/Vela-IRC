// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
@testable import VelaCore
@testable import VelaUI

/// What a tile out of sight says about its new lines: an iPhone's tile
/// folded to its header puts "3 new · 1 mention" in its topic's place, and
/// when the tiles fold to one, the "1 of 2" control shows a dot for new
/// lines or an "@" for a mention, and VoiceOver hears which tile has them.
@MainActor
@Suite("Tiles: unread out of sight")
struct TileUnreadTests {
    // MARK: The folded header

    @Test func withNoLinesTheTopicStays() {
        #expect(TileUnread.none.summary == nil)
        #expect(TileUnread.none.spoken == "")
        #expect(TileUnread.none.isEmpty)
    }

    @Test func plainLinesAreNew() {
        #expect(TileUnread(unread: 1, mentions: 0).summary == "1 new")
        #expect(TileUnread(unread: 3, mentions: 0).summary == "3 new")
        #expect(TileUnread(unread: 1, mentions: 0).spoken == "1 unread")
        #expect(TileUnread(unread: 3, mentions: 0).spoken == "3 unread")
    }

    @Test func aMentionFollowsTheNewLines() {
        let unread = TileUnread(unread: 3, mentions: 1)
        #expect(unread.summary == "3 new · 1 mention")
        #expect(unread.spoken == "1 mention, 3 unread", "as VoiceOver always said it")
        #expect(TileUnread(unread: 1, mentions: 1).summary == "1 new · 1 mention")
    }

    @Test func mentionsArePlural() {
        #expect(TileUnread(unread: 5, mentions: 2).summary == "5 new · 2 mentions")
        #expect(TileUnread(unread: 5, mentions: 2).spoken == "2 mentions, 5 unread")
        #expect(TileUnread(unread: 12, mentions: 10).summary == "12 new · 10 mentions")
    }

    /// As in the sidebar, mentions break through muting and plain lines
    /// don't.
    @Test func aMutedConversationCountsOnlyItsMentions() throws {
        let app = AppModel.demo()
        let (_, buffer) = try conversation("#swift", in: app)
        buffer.isMuted = true
        buffer.unreadCount = 4
        #expect(TileUnread(buffer: buffer).summary == nil, "plain lines in a muted conversation: the topic")
        buffer.highlightCount = 1
        #expect(TileUnread(buffer: buffer) == TileUnread(unread: 0, mentions: 1))
        #expect(TileUnread(buffer: buffer).summary == "1 mention")
        buffer.isMuted = false
        #expect(TileUnread(buffer: buffer).summary == "4 new · 1 mention")
    }

    // MARK: The "1 of 2" control

    @Test func theControlsSignIsADotForNewLinesAndAnAtForAMention() {
        #expect(HiddenTilesUnread(tiles: []).sign == .none)
        let quiet = HiddenTilesUnread(tiles: [.init(name: "#swift", unread: .none)])
        #expect(quiet.sign == .none, "a hidden tile with nothing new")
        #expect(quiet.tiles.isEmpty)
        #expect(quiet.spoken == "")
        let plain = HiddenTilesUnread(tiles: [.init(name: "#swift", unread: TileUnread(unread: 3, mentions: 0))])
        #expect(plain.sign == .unread)
        #expect(plain.spoken == "#swift: 3 unread")
        let mention = HiddenTilesUnread(tiles: [
            .init(name: "#swift", unread: TileUnread(unread: 3, mentions: 1)),
            .init(name: "#macdev", unread: .none),
            .init(name: "#rust", unread: TileUnread(unread: 2, mentions: 0)),
        ])
        #expect(mention.sign == .mention, "a mention in any hidden tile")
        #expect(mention.spoken == "#swift: 1 mention, 3 unread; #rust: 2 unread", "the tiles with something new, in order")
    }

    @Test func voiceOverReadsTheHiddenTilesUnreadOnTheControl() {
        let hidden = HiddenTilesUnread(tiles: [.init(name: "#swift", unread: TileUnread(unread: 3, mentions: 1))])
        // The Mac: all in its label.
        #expect(FoldedTilesButton.label(place: "1 of 2", hidden: hidden) == "Tiles, 1 of 2, #swift: 1 mention, 3 unread")
        #expect(FoldedTilesButton.value(hidden: hidden) == "")
        #expect(FoldedTilesButton.label(place: "1 of 2", hidden: HiddenTilesUnread(tiles: [])) == "Tiles, 1 of 2")
    }

    /// The tiles folded to one: the others are off screen, so lines there
    /// count, and the control's sign follows them. Switching to the tile
    /// reads it, and the sign goes.
    @Test func whenTheTilesFoldToOneTheControlsSignFollowsTheHiddenTiles() throws {
        let app = AppModel.demo()
        let (session, vela) = try conversation("#vela", in: app)
        let (_, swift) = try conversation("#swift", in: app)
        app.isWindowActive = true
        app.select(vela)
        #expect(app.split(.trailing, showing: swift) != nil)
        #expect(app.activateTile(number: 1))
        #expect(HiddenTilesUnread(app: app).sign == .none, "both on screen")

        app.setTilesFolded(true)
        #expect(HiddenTilesUnread(app: app).sign == .none, "nothing new yet")
        ScrollBenchmarkContent.deliver("pushed the fix", from: "ada", to: swift, in: session)
        #expect(HiddenTilesUnread(app: app).sign == .unread)
        #expect(HiddenTilesUnread(app: app).spoken == "#swift: 1 unread")
        ScrollBenchmarkContent.deliver("\(session.nick): a look?", from: "wren", to: swift, in: session, isHighlight: true)
        ScrollBenchmarkContent.deliver("nice", from: "kenji", to: swift, in: session)
        let hidden = HiddenTilesUnread(app: app)
        #expect(hidden.sign == .mention)
        #expect(hidden.spoken == "#swift: 1 mention, 3 unread")
        // Lines in the tile shown don't count.
        ScrollBenchmarkContent.deliver("here", from: "ada", to: vela, in: session)
        #expect(HiddenTilesUnread(app: app) == hidden)

        // Switched to, #swift is read; #vela is the hidden one now.
        #expect(app.activateTile(number: 2))
        #expect(HiddenTilesUnread(app: app).sign == .none)
        app.setTilesFolded(false)
        #expect(HiddenTilesUnread(app: app).sign == .none)
    }

    private func conversation(_ name: String, in app: AppModel) throws -> (NetworkSession, BufferModel) {
        let session = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
        return (session, try #require(session.buffer(named: name)))
    }
}
