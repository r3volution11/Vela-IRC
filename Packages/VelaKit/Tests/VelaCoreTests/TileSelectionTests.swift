// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// Tiles in the app: what's selected and what's on screen. Every tile on
/// screen is being read, so its lines aren't unread, don't go to Activity
/// and don't notify, and its read marker keeps up; switching tiles changes
/// none of that. Closing, hiding and removing take tiles away, and undo
/// puts them back.
@MainActor
@Suite("Tiles: selection and what's on screen")
struct TileSelectionTests {
    private final class RecordingNotifier: Notifier {
        var titles: [String] = []
        func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
            titles.append(title)
        }
    }

    @MainActor
    private struct Fixture {
        let app: AppModel
        let sessions: [NetworkSession]
        let notifier: RecordingNotifier
        var session: NetworkSession { sessions[0] }

        func buffer(_ name: String, in session: NetworkSession? = nil) throws -> BufferModel {
            try #require((session ?? self.session).buffer(named: name))
        }

        /// The tiles' conversations, in reading order ("-" for an empty one).
        var tiles: [String] {
            (app.tileGroup?.layout.tiles ?? []).map { tile in
                tile.bufferID.flatMap { id in app.session(for: id.networkID)?.buffer(id: id)?.name } ?? "-"
            }
        }
    }

    /// An app with networks named `networks` (each "connected", with no
    /// server), in #vela, #swift and #rust on the first, tiling up to six,
    /// with nothing selected. Notifications are recorded.
    private func makeApp(networks: [String] = ["Libera.Chat"], bouncer: BouncerKind = .none) -> Fixture {
        let folder = TemporaryFolder()
        let notifier = RecordingNotifier()
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.url.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.url.appending(path: "networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: notifier,
            isDemo: true
        )
        app.tileLimit = 6
        let sessions = networks.map { name in
            var config = NetworkConfig(name: name, host: "irc.test", nick: "doug")
            config.bouncerKind = bouncer
            let session = NetworkSession(config: config, database: nil)
            configure(session)
            return session
        }
        app.installDemoSessions(sessions, selectsChannel: false)
        feed(sessions[0], ":doug!d@host JOIN #vela", ":doug!d@host JOIN #swift", ":doug!d@host JOIN #rust")
        return Fixture(app: app, sessions: sessions, notifier: notifier)
    }

    private func configure(_ session: NetworkSession) {
        session.nick = "doug"
        session.connectionState = .connected
        var support = ISupport()
        support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
        session.isupport = support
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    private func say(_ text: String, in channel: String, on session: NetworkSession, from nick: String = "ada") {
        feed(session, ":\(nick)!a@host PRIVMSG \(channel) :\(text)")
    }

    /// #vela and #swift side by side, #swift active.
    private func tiled(_ fixture: Fixture) throws {
        fixture.app.select(try fixture.buffer("#vela"))
        #expect(fixture.app.openInNewTile(try fixture.buffer("#swift")) != nil)
        #expect(fixture.tiles == ["#vela", "#swift"])
    }

    private func undoManager(for app: AppModel) -> UndoManager {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        app.undoManager = undoManager
        return undoManager
    }

    private func event(_ undoManager: UndoManager, _ body: () throws -> Void) rethrows {
        undoManager.beginUndoGrouping()
        defer { undoManager.endUndoGrouping() }
        try body()
    }

    // MARK: Splitting

    @Test func theFirstSplitKeepsTheTileOnScreenAndActivatesTheNewOne() throws {
        let fixture = makeApp()
        let app = fixture.app
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")
        app.select(vela)
        let solo = app.activeTileID
        #expect(app.screenTiles == [Tile(id: solo, bufferID: vela.id)])

        let new = try #require(app.openInNewTile(swift))
        #expect(app.tileGroup?.layout.tiles.map(\.id) == [solo, new], "the one tile on screen is the first")
        #expect(app.activeTileID == new)
        #expect(app.selectedBufferID == swift.id, "the selection is the active tile's")
        #expect(app.shownBufferIDs == [vela.id, swift.id])
        #expect(app.tiledBufferIDs == [vela.id, swift.id])
        #expect(app.soloTileID != solo, "the window's own tile is another now")
        #expect(app.isShown(vela.id) && app.isShown(swift.id))
        #expect(app.isBufferVisible(vela.id) && app.isBufferVisible(swift.id))

        // Opening a tiled conversation again goes to its tile.
        #expect(app.openInNewTile(vela) == nil)
        #expect(app.activeTileID == solo)
        #expect(fixture.tiles == ["#vela", "#swift"])
    }

    @Test func withTilingOffNothingTiles() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.tileLimit = 1
        app.select(try fixture.buffer("#vela"))
        #expect(app.openInNewTile(try fixture.buffer("#swift")) == nil)
        #expect(app.split(.bottom) == nil)
        #expect(app.tileGroup == nil)
        #expect(app.shownBufferIDs == [try fixture.buffer("#vela").id])
    }

    @Test func anEmptyTileWaitsForAConversation() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.select(try fixture.buffer("#vela"))
        let new = try #require(app.split(.bottom))
        #expect(fixture.tiles == ["#vela", "-"])
        #expect(app.selectedBufferID == nil, "the empty tile is active")
        #expect(app.shownBufferIDs == [try fixture.buffer("#vela").id])
        // Choosing a conversation fills it.
        app.select(try fixture.buffer("#rust"))
        #expect(fixture.tiles == ["#vela", "#rust"])
        #expect(app.activeTileID == new)
    }

    // MARK: On screen is read

    @Test func aLineInAShownTileThatIsntActiveIsntUnreadOrInActivity() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        let vela = try fixture.buffer("#vela")
        let rust = try fixture.buffer("#rust")

        say("doug: are you there?", in: "#vela", on: session)
        #expect(vela.unreadCount == 0)
        #expect(vela.highlightCount == 0)
        #expect(app.activity.entries.isEmpty, "shown counts as seen")

        // Off screen, the same counts.
        say("doug: and here?", in: "#rust", on: session)
        #expect(rust.unreadCount == 1)
        #expect(rust.highlightCount == 1)
        #expect(app.activity.entries.map(\.bufferID) == [rust.id])
    }

    @Test func notificationsAreSuppressedForShownTiles() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        app.isAppActive = { true }
        try tiled(fixture)

        say("doug: in the tile that isn't active", in: "#vela", on: session)
        #expect(fixture.notifier.titles.isEmpty, "nothing for a tile on screen")
        say("doug: off screen", in: "#rust", on: session)
        #expect(fixture.notifier.titles == ["ada in #rust"])

        // In the background, a tile on screen notifies like anything else.
        app.isAppActive = { false }
        say("doug: now?", in: "#vela", on: session)
        #expect(fixture.notifier.titles.last == "ada in #vela")
    }

    @Test func anInactiveWindowCountsNothingAsShown() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")

        app.isWindowActive = false
        #expect(!app.isBufferVisible(vela.id) && !app.isBufferVisible(swift.id))
        #expect(app.isShown(vela.id), "still on screen")
        say("one", in: "#vela", on: session)
        say("two", in: "#swift", on: session)
        #expect(vela.unreadCount == 1)
        #expect(swift.unreadCount == 1)
        #expect(vela.unreadMarkerAfter != nil, "the New line, waiting for focus")

        // Focus reads every tile on screen, keeping their New lines.
        app.isWindowActive = true
        #expect(vela.unreadCount == 0)
        #expect(swift.unreadCount == 0)
        #expect(vela.unreadMarkerAfter != nil)
        #expect(swift.unreadMarkerAfter != nil)
    }

    @Test func switchingTilesKeepsTheNewMarker() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")
        app.select(vela)
        say("missed one", in: "#swift", on: session)
        say("missed two", in: "#swift", on: session)
        #expect(swift.unreadCount == 2)

        // Arriving on screen: the New line goes above what was missed.
        let swiftTile = try #require(app.openInNewTile(swift))
        let marker = try #require(swift.unreadMarkerAfter)
        #expect(swift.unreadCount == 0)
        let velaTile = try #require(app.tileGroup?.layout.tiles.first?.id)

        // Going between tiles on screen changes neither.
        app.activateTile(velaTile)
        #expect(app.selectedBufferID == vela.id)
        #expect(swift.unreadMarkerAfter == marker)
        app.activateTile(swiftTile)
        #expect(swift.unreadMarkerAfter == marker)
        app.selectAdjacentTile(forward: true)
        #expect(app.activeTileID == velaTile)
        #expect(swift.unreadMarkerAfter == marker)
    }

    /// The server hears what's read in a tile that isn't active: a line
    /// there is read as it arrives, and its MARKREAD follows within
    /// `readMarkerInterval` (left as it is: it's shared, and
    /// `ReadMarkerTests` change it).
    @Test func readMarkersAreSentForATileThatIsntActive() async throws {
        let (app, session, transport, _) = try await connectedTiles()
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        let swift = try #require(session.buffer(named: "#swift"))
        #expect(app.selectedBufferID == swift.id)

        // A line in #vela, on screen but not active: read as it arrives,
        // its MARKREAD on the way. (Stamped on a whole second: a stamp with
        // milliseconds can come back from parsing and formatting one off.)
        let stamp = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 5).rounded(.down))
        let marker = "MARKREAD #vela timestamp=\(IRCTime.format(stamp))"
        transport.receive(lines: ["@time=\(IRCTime.format(stamp)) :ada!a@host PRIVMSG #vela :hello"])
        try await waitUntil(timeout: .seconds(30)) { vela.lines.last?.text == "hello" }
        #expect(vela.unreadCount == 0)
        #expect(vela.lines.last?.time == stamp)
        // Waiting for its turn, or (another suite's shorter interval) read.
        #expect(session.pendingReadMarkers.contains(vela.id.foldedName) || vela.lastReadAt == stamp)
        let sent = await RunningDeadline.wait(timeout: .seconds(45), every: .milliseconds(20)) {
            transport.sentLines.contains(marker)
        }
        #expect(sent, "sent \(transport.sentLines); read to \(vela.lastReadAt.map(IRCTime.format) ?? "-")")
        #expect(app.isShown(vela.id), "still on screen")
        #expect(vela.unreadCount == 0)
    }

    // MARK: Changing what tiles show

    @Test func selectingReplacesTheActiveTilesConversation() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        let swift = try fixture.buffer("#swift")
        let rust = try fixture.buffer("#rust")
        let activeTile = app.activeTileID
        let later = Date().addingTimeInterval(60)
        feed(session, "@time=\(IRCTime.format(later)) :ada!a@host PRIVMSG #swift :while on screen")
        let newest = try #require(swift.lines.last?.time)
        #expect(swift.lastReadAt != newest)

        app.select(rust)
        #expect(fixture.tiles == ["#vela", "#rust"])
        #expect(app.activeTileID == activeTile, "the same tile")
        #expect(app.selectedBufferID == rust.id)
        #expect(!app.isTiled(swift.id) && !app.isShown(swift.id))
        #expect(swift.lastReadAt == newest, "left the screen read to its newest line")

        // A tiled conversation activates its tile rather than moving.
        app.select(try fixture.buffer("#vela"))
        #expect(fixture.tiles == ["#vela", "#rust"])
        #expect(app.activeTileID != activeTile)
    }

    @Test func parkingAndShowingTheTilesAgain() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        let vela = try fixture.buffer("#vela")
        let activeTile = app.activeTileID

        // A network's tab: the tiles park, its console shows.
        app.parkTiles(selecting: app.lastUntiledBuffer(in: session))
        #expect(!app.areTilesShown)
        #expect(app.selectedBufferID == session.serverBuffer.id)
        #expect(app.shownBufferIDs == [session.serverBuffer.id])
        #expect(app.tiledBufferIDs == [vela.id, try fixture.buffer("#swift").id], "still in their tiles")
        #expect(app.activeTileID == app.soloTileID)
        say("doug: parked", in: "#vela", on: session)
        #expect(vela.unreadCount == 1, "a parked tile isn't on screen")

        app.showTiles()
        #expect(app.areTilesShown)
        #expect(app.activeTileID == activeTile)
        #expect(vela.unreadCount == 0, "back on screen: read")
        #expect(vela.unreadMarkerAfter != nil, "with its New line")

        // Discover parks them too; choosing a tiled conversation brings
        // them back with its tile active.
        app.clearSelection()
        #expect(!app.areTilesShown)
        #expect(app.selectedBufferID == nil)
        #expect(app.shownBufferIDs.isEmpty)
        app.select(vela)
        #expect(app.areTilesShown)
        #expect(app.selectedBufferID == vela.id)

        // Choosing an untiled conversation while parked shows it alone.
        app.parkTiles()
        app.select(try fixture.buffer("#rust"))
        #expect(!app.areTilesShown)
        #expect(app.shownBufferIDs == [try fixture.buffer("#rust").id])
    }

    @Test func closingATileKeepsItsConversation() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        let swift = try fixture.buffer("#swift")
        let rust = try fixture.buffer("#rust")
        app.openInNewTile(rust)
        let rustTile = app.activeTileID
        say("while on screen", in: "#rust", on: session)

        let reinsertion = try #require(app.closeTile(rustTile))
        #expect(fixture.tiles == ["#vela", "#swift"])
        #expect(app.selectedBufferID == swift.id, "the tile active before it")
        #expect(session.buffer(named: "#rust") === rust, "still open")
        #expect(rust.unreadCount == 0)

        #expect(app.reinsertTile(reinsertion))
        #expect(fixture.tiles == ["#vela", "#swift", "#rust"])
        #expect(app.activeTileID == rustTile)

        // Down to one tile, the window untiles, the tile staying on.
        let velaTile = try #require(app.tileGroup?.layout.tiles.first?.id)
        app.closeTile(rustTile)
        app.closeTile(app.activeTileID)
        #expect(app.tileGroup == nil)
        #expect(app.soloTileID == velaTile)
        #expect(app.selectedBufferID == (try fixture.buffer("#vela")).id)
        #expect(app.shownBufferIDs == [(try fixture.buffer("#vela")).id])
    }

    @Test func closingATileBesideAnEmptyOneKeepsItsConversationOnScreen() throws {
        // #vela and an empty tile (Split Right), #vela's active, then
        // with the empty one active, and the empty one closed: each time
        // the window untiles to #vela, never to nothing.
        for (activatesVela, closesVela) in [(true, true), (false, true), (false, false)] {
            let fixture = makeApp()
            let app = fixture.app
            let vela = try fixture.buffer("#vela")
            app.select(vela)
            let empty = try #require(app.split(.trailing))
            let velaTile = try #require(app.tileGroup?.layout.tile(showing: vela.id)?.id)
            if activatesVela { app.activateTile(velaTile) }

            let reinsertion = try #require(app.closeTile(closesVela ? velaTile : empty))
            #expect(app.tileGroup == nil)
            #expect(app.selectedBufferID == vela.id, "#vela, on its own")
            #expect(app.shownBufferIDs == [vela.id])
            #expect(app.soloTileID == velaTile, "in its own tile")

            // Undo: the empty tile back beside it, as it was.
            #expect(app.reinsertTile(reinsertion))
            #expect(fixture.tiles == ["#vela", "-"])
            #expect(app.activeTileID == (activatesVela ? velaTile : empty))
        }
    }

    @Test func untilingKeepsTheActiveTile() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        let active = app.activeTileID
        app.untile()
        #expect(app.tileGroup == nil)
        #expect(app.soloTileID == active)
        #expect(app.selectedBufferID == (try fixture.buffer("#swift")).id)
        #expect(app.tiledBufferIDs.isEmpty)
    }

    @Test func arrangingAndDividersLeaveTheScreenAlone() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        app.split(.bottom, showing: try fixture.buffer("#rust"))
        let shown = app.shownBufferIDs
        let selected = app.selectedBufferID
        app.arrangeTiles(.grid)
        app.setTileFractions([3, 1], at: [], minimum: 0.1)
        #expect(app.shownBufferIDs == shown)
        #expect(app.selectedBufferID == selected)
        #expect(fixture.tiles == ["#vela", "#swift", "#rust"])
    }

    // MARK: Replies with no conversation of their own

    @Test func activeBufferFallsBackToTheLastActiveTileOnTheNetwork() throws {
        let fixture = makeApp(networks: ["Libera.Chat", "OFTC"])
        let app = fixture.app
        let (libera, oftc) = (fixture.sessions[0], fixture.sessions[1])
        feed(oftc, ":doug!d@host JOIN #debian")
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")
        let debian = try fixture.buffer("#debian", in: oftc)
        app.select(vela)
        app.openInNewTile(swift)
        app.openInNewTile(debian)
        #expect(app.activeBuffer(in: oftc) === debian, "the active tile's")
        #expect(app.activeBuffer(in: libera) === swift, "the most recently active on Libera.Chat")
        app.select(vela)
        #expect(app.activeBuffer(in: libera) === vela)
        #expect(app.activeBuffer(in: oftc) === debian)

        // An INVITE lands there.
        app.select(debian)
        feed(libera, ":ada!a@host INVITE doug #elsewhere")
        #expect(vela.lines.last?.text.contains("invited") == true)

        // Parked, only the conversation on screen counts.
        app.parkTiles(selecting: oftc.serverBuffer)
        #expect(app.activeBuffer(in: libera) == nil)
    }

    // MARK: Conversations going away

    @Test func closingATiledConversationTakesItsTileAndUndoPutsItBack() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        let swift = try fixture.buffer("#swift")
        let rust = try fixture.buffer("#rust")
        app.openInNewTile(rust)
        let rustTile = app.activeTileID
        app.activateTile(try #require(app.tileGroup?.layout.tile(showing: swift.id)?.id))
        app.activateTile(rustTile)

        event(undoManager) { app.close(rust) }
        #expect(session.buffer(named: "#rust") == nil)
        #expect(fixture.tiles == ["#vela", "#swift"])
        #expect(app.selectedBufferID == swift.id, "the tile active before it")
        let closed = try #require(app.recentlyClosed.first)
        #expect(closed.tileSlot != nil)
        #expect(closed.wasSelected)

        undoManager.undo()
        #expect(fixture.tiles == ["#vela", "#swift", "#rust"])
        #expect(app.activeTileID == rustTile, "back where it was, active as it was")
        #expect(app.selectedBufferID == (try fixture.buffer("#rust")).id)

        // Closing one that isn't active leaves the active one alone.
        let vela = try fixture.buffer("#vela")
        event(undoManager) { app.close(vela) }
        #expect(fixture.tiles == ["#swift", "#rust"])
        #expect(app.activeTileID == rustTile)
        undoManager.undo()
        #expect(fixture.tiles == ["#vela", "#swift", "#rust"])
        #expect(app.activeTileID == rustTile)
        #expect(app.isShown((try fixture.buffer("#vela")).id))
    }

    @Test func closingDownToOneTileUntilesAndUndoTilesAgain() throws {
        let fixture = makeApp()
        let app = fixture.app
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        let velaTile = try #require(app.tileGroup?.layout.tiles.first?.id)
        let swift = try fixture.buffer("#swift")
        event(undoManager) { app.close(swift) }
        #expect(app.tileGroup == nil)
        #expect(app.soloTileID == velaTile, "the tile left keeps its id")
        #expect(app.selectedBufferID == (try fixture.buffer("#vela")).id)

        undoManager.undo()
        #expect(fixture.tiles == ["#vela", "#swift"])
        #expect(app.selectedBufferID == (try fixture.buffer("#swift")).id)
    }

    @Test func reopeningFromRecentlyClosedSelectsWithoutATile() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        app.openInNewTile(try fixture.buffer("#rust"))
        app.close(try fixture.buffer("#rust"))
        app.reopenLastClosed()
        #expect(fixture.tiles == ["#vela", "#rust"], "into the active tile, like any selection")
    }

    @Test func hidingATiledChannelTakesItsTile() throws {
        let fixture = makeApp(bouncer: .znc)
        let (app, session) = (fixture.app, fixture.session)
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        let swift = try fixture.buffer("#swift")
        event(undoManager) { app.detach(swift) }
        feed(session, ":doug!d@host PART #swift")
        #expect(swift.isDetached)

        event(undoManager) { app.hide(swift) }
        #expect(session.buffer(named: "#swift") == nil)
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == (try fixture.buffer("#vela")).id)
        undoManager.undo()
        #expect(fixture.tiles == ["#vela", "#swift"])
    }

    @Test func undoingACloseThatUntiledParkedTilesBringsItBackUntiled() throws {
        let fixture = makeApp()
        let app = fixture.app
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        let rust = try fixture.buffer("#rust")
        // A network's tab: the tiles park, and #rust shows on its own.
        app.parkTiles(selecting: rust)
        // Remove Channel on #vela, from the sidebar: the parked tiles are
        // down to one, and untile.
        try event(undoManager) { app.close(try fixture.buffer("#vela")) }
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == rust.id)

        undoManager.undo()
        let vela = try fixture.buffer("#vela")
        #expect(app.tileGroup == nil, "no tiles of #rust and #vela, which you never had")
        #expect(fixture.tiles.isEmpty)
        #expect(app.selectedBufferID == rust.id, "#vela wasn't selected")
        #expect(app.shownBufferIDs == [rust.id])
        #expect(!app.isTiled(vela.id))
    }

    @Test func undoingACloseAfterUntilingBringsItBackUntiled() throws {
        let fixture = makeApp()
        let app = fixture.app
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        let swift = try fixture.buffer("#swift")
        app.openInNewTile(try fixture.buffer("#rust"))
        try event(undoManager) { app.close(try fixture.buffer("#rust")) }
        #expect(fixture.tiles == ["#vela", "#swift"])
        app.untile()
        #expect(app.selectedBufferID == swift.id)

        undoManager.undo()
        let rust = try fixture.buffer("#rust")
        #expect(app.tileGroup == nil, "you untiled: no tiles again")
        #expect(app.selectedBufferID == rust.id, "selected, as it was")
        #expect(app.shownBufferIDs == [rust.id])
    }

    @Test func undoingACloseNeverPutsItInTilesMadeSince() throws {
        let fixture = makeApp()
        let app = fixture.app
        let undoManager = undoManager(for: app)
        try tiled(fixture)
        app.openInNewTile(try fixture.buffer("#rust"))
        try event(undoManager) { app.close(try fixture.buffer("#rust")) }
        app.untile()
        // New tiles, with #swift's tile (the one left on screen) in them.
        app.openInNewTile(try fixture.buffer("#vela"))
        #expect(fixture.tiles == ["#swift", "#vela"])

        undoManager.undo()
        #expect(fixture.tiles == ["#swift", "#rust"], "selected in the active tile, like any selection, not in a tile of its own")
        #expect(app.selectedBufferID == (try fixture.buffer("#rust")).id)
    }

    @Test func reopeningFromRecentlyClosedAfterTheTilesWentMakesNoTiles() throws {
        // The parked tiles untiled as #vela went.
        let parked = makeApp()
        try tiled(parked)
        parked.app.parkTiles(selecting: try parked.buffer("#rust"))
        parked.app.close(try parked.buffer("#vela"))
        parked.app.reopenLastClosed()
        #expect(parked.app.tileGroup == nil)
        #expect(parked.app.selectedBufferID == (try parked.buffer("#vela")).id)

        // Untiled since #rust went.
        let untiled = makeApp()
        try tiled(untiled)
        untiled.app.openInNewTile(try untiled.buffer("#rust"))
        untiled.app.close(try untiled.buffer("#rust"))
        untiled.app.untile()
        untiled.app.reopenLastClosed()
        #expect(untiled.app.tileGroup == nil)
        #expect(untiled.app.selectedBufferID == (try untiled.buffer("#rust")).id)
    }

    @Test func closingBesideAnEmptyTileSelectsTheNeighbor() throws {
        let fixture = makeApp()
        let app = fixture.app
        let undoManager = undoManager(for: app)
        let vela = try fixture.buffer("#vela")
        app.select(vela)
        let empty = try #require(app.split(.trailing))
        // Back in #vela's tile, ⌘W.
        app.activateTile(try #require(app.tileGroup?.layout.tile(showing: vela.id)?.id))
        try event(undoManager) { app.close(vela) }
        let swift = try fixture.buffer("#swift")
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == swift.id, "its neighbor, as without tiles")
        #expect(app.shownBufferIDs == [swift.id])
        #expect(app.soloTileID == empty, "in the tile that was left")

        // Undo: the tile left shows #swift now, so no tiles are made of it.
        undoManager.undo()
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == (try fixture.buffer("#vela")).id)

        // With more tiles, the empty one stays active, choosing.
        let three = makeApp()
        let rust = try three.buffer("#rust")
        three.app.select(try three.buffer("#vela"))
        three.app.openInNewTile(rust)
        let waiting = try #require(three.app.split(.trailing))
        three.app.activateTile(try #require(three.app.tileGroup?.layout.tile(showing: (try three.buffer("#vela")).id)?.id))
        three.app.close(try three.buffer("#vela"))
        #expect(three.tiles == ["#rust", "-"])
        #expect(three.app.activeTileID == waiting)
        #expect(three.app.selectedBufferID == nil)
    }

    @Test func hidingBesideAnEmptyTileSelectsTheNeighbor() throws {
        let fixture = makeApp(bouncer: .znc)
        let (app, session) = (fixture.app, fixture.session)
        let swift = try fixture.buffer("#swift")
        app.detach(swift)
        feed(session, ":doug!d@host PART #swift")
        app.select(swift)
        app.split(.trailing)
        app.activateTile(try #require(app.tileGroup?.layout.tile(showing: swift.id)?.id))

        app.hide(swift)
        let rust = try fixture.buffer("#rust")
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == rust.id, "its neighbor, as without tiles")
        #expect(app.shownBufferIDs == [rust.id])
    }

    @Test func removingANetworkPrunesItsTiles() throws {
        let fixture = makeApp(networks: ["Libera.Chat", "OFTC"])
        let app = fixture.app
        let (libera, oftc) = (fixture.sessions[0], fixture.sessions[1])
        feed(oftc, ":doug!d@host JOIN #debian")
        let debian = try fixture.buffer("#debian", in: oftc)
        app.select(try fixture.buffer("#vela"))
        app.openInNewTile(debian)
        app.openInNewTile(try fixture.buffer("#rust"))
        #expect(fixture.tiles == ["#vela", "#debian", "#rust"])

        app.removeNetwork(id: libera.id)
        #expect(app.tileGroup == nil, "one tile left: untiled")
        #expect(app.selectedBufferID == debian.id)
        #expect(app.shownBufferIDs == [debian.id])
    }

    @Test func aConversationClosedAnotherWayLosesItsTile() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        try tiled(fixture)
        app.openInNewTile(try fixture.buffer("#rust"))
        session.close(try fixture.buffer("#vela"))
        #expect(fixture.tiles == ["#swift", "#rust"])
        #expect(!app.isTiled(BufferID(networkID: session.id, foldedName: "#vela")))
    }

    @Test func aConversationClosedAnotherWayBesideAnEmptyTileSelectsTheNeighbor() throws {
        let fixture = makeApp()
        let (app, session) = (fixture.app, fixture.session)
        let vela = try fixture.buffer("#vela")
        app.select(vela)
        let empty = try #require(app.split(.trailing))
        app.activateTile(try #require(app.tileGroup?.layout.tile(showing: vela.id)?.id))

        session.close(vela)
        let swift = try fixture.buffer("#swift")
        #expect(app.tileGroup == nil)
        #expect(app.selectedBufferID == swift.id, "its neighbor, as closing it does")
        #expect(app.shownBufferIDs == [swift.id])
        #expect(app.soloTileID == empty)

        // With more tiles, the empty one stays active, choosing.
        let three = makeApp()
        let rust = try three.buffer("#rust")
        three.app.select(try three.buffer("#vela"))
        three.app.openInNewTile(rust)
        let waiting = try #require(three.app.split(.trailing))
        three.app.activateTile(try #require(three.app.tileGroup?.layout.tile(showing: (try three.buffer("#vela")).id)?.id))
        three.session.close(try three.buffer("#vela"))
        #expect(three.tiles == ["#rust", "-"])
        #expect(three.app.activeTileID == waiting)
        #expect(three.app.selectedBufferID == nil)
    }

    // MARK: Saving

    @Test func everyChangeIsSavedAndUntilingForgetsIt() throws {
        let fixture = makeApp()
        let app = fixture.app
        #expect(app.launchRecord.tiles == nil)
        try tiled(fixture)
        let saved = try #require(app.launchRecord.tiles.flatMap(TileRecord.decode))
        #expect(saved.group == app.tileGroup)

        app.setTileFractions([2, 1], at: [])
        #expect(app.launchRecord.tiles.flatMap(TileRecord.decode)?.group == app.tileGroup)
        app.parkTiles()
        #expect(app.launchRecord.tiles.flatMap(TileRecord.decode)?.group.isShown == false)
        app.untile()
        #expect(app.launchRecord.tiles == nil)
    }

    @Test func withTilingOffTheRecordIsNeverTouched() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.tileLimit = 1
        app.launchRecord.tiles = "left by another build"
        app.select(try fixture.buffer("#vela"))
        app.select(try fixture.buffer("#swift"))
        app.clearSelection()
        #expect(app.launchRecord.tiles == "left by another build")
    }

    // MARK: Phase 2: marks, folding, drops and the tab stack

    @Test func marksSayEachTiledConversationsPlaceAndChangeOnlyWithTheTiles() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")
        #expect(app.tileMarks == [vela.id: TileMark(number: 1, isShown: true), swift.id: TileMark(number: 2, isShown: true)])
        #expect(app.tilesOnScreen && app.tileCount == 2)
        // A divider or another active tile changes no mark.
        app.setTileFractions([0.3, 0.7], at: [])
        app.activateTile(number: 1)
        #expect(app.tileMarks[swift.id] == TileMark(number: 2, isShown: true))
        // Swapped, the numbers follow; parked, they're not on screen.
        app.swapTiles(app.screenTiles[0].id, app.screenTiles[1].id)
        #expect(app.tileMarks[swift.id]?.number == 1)
        app.clearSelection()
        #expect(app.tileMarks[swift.id] == TileMark(number: 1, isShown: false))
        #expect(!app.tilesOnScreen && app.tileCount == 2)
        app.untile()
        #expect(app.tileMarks.isEmpty && app.tileCount == 0)
    }

    @Test func foldedOnlyTheActiveTileIsOnScreen() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.isWindowActive = true
        try tiled(fixture)
        let vela = try fixture.buffer("#vela")
        let swift = try fixture.buffer("#swift")
        app.setTilesFolded(true)
        #expect(app.shownBufferIDs == [swift.id])
        #expect(!app.isBufferVisible(vela.id), "a folded-away tile isn't being read")
        say("while it was folded away", in: "#vela", on: fixture.session)
        #expect(vela.unreadCount == 1)
        // Switching to it while folded brings it on screen, read.
        app.activateTile(number: 1)
        #expect(app.shownBufferIDs == [vela.id])
        #expect(vela.unreadCount == 0)
        app.setTilesFolded(false)
        #expect(app.shownBufferIDs == [vela.id, swift.id])
    }

    /// An app connected through a mock server with read markers, in #vela
    /// and #swift side by side (#swift active), its window and the app
    /// active. Notifications are recorded.
    private func connectedTiles() async throws -> (app: AppModel, session: NetworkSession, transport: MockTransport, notifier: RecordingNotifier) {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time message-tags draft/read-marker"] }
                if line.hasPrefix("CAP REQ :") { return [":irc.test CAP * ACK :\(line.dropFirst("CAP REQ :".count))"] }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# :are supported"] }
                if line.hasPrefix("JOIN ") {
                    return line.dropFirst("JOIN ".count).split(separator: " ")[0].split(separator: ",").flatMap { channel in
                        [":doug!d@host JOIN \(channel)", ":irc.test MARKREAD \(channel) timestamp=*"]
                    }
                }
                return []
            }
        }
        let folder = TemporaryFolder()
        let notifier = RecordingNotifier()
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.url.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.url.appending(path: "networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: notifier,
            isDemo: true
        )
        app.tileLimit = 6
        app.isWindowActive = true
        app.isAppActive = { true }
        var config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug")
        config.autoJoin = [AutoJoinChannel(name: "#vela"), AutoJoinChannel(name: "#swift")]
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        app.installDemoSessions([session], selectsChannel: false)
        session.connect()
        try await waitUntil(timeout: .seconds(30)) {
            factory.latest != nil && session.buffer(named: "#swift") != nil && session.buffer(named: "#vela") != nil
        }
        let transport = try #require(factory.latest)
        app.select(try #require(session.buffer(named: "#vela")))
        app.openInNewTile(try #require(session.buffer(named: "#swift")))
        return (app, session, transport, notifier)
    }

    /// A tile folded away (to its header while the iPhone's keyboard is
    /// up, or behind the active one in a window too small for both) isn't
    /// on screen: a line there is unread, a mention goes to Activity and
    /// notifies, and the server isn't told it's read, as for any
    /// conversation you aren't looking at.
    @Test func aLineInAFoldedTileIsUnread() async throws {
        let (app, session, transport, notifier) = try await connectedTiles()
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        let swift = try #require(session.buffer(named: "#swift"))
        app.setTilesFolded(true)
        #expect(!app.isBufferVisible(vela.id))
        #expect(app.isBufferVisible(swift.id), "the tile you're typing in")

        let stamp = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 5).rounded(.down))
        transport.receive(lines: ["@time=\(IRCTime.format(stamp)) :ada!a@host PRIVMSG #vela :doug: are you there?"])
        try await waitUntil(timeout: .seconds(30)) { vela.lines.last?.text == "doug: are you there?" }
        #expect(vela.unreadCount == 1)
        #expect(vela.highlightCount == 1)
        #expect(app.activity.entries.map(\.bufferID) == [vela.id])
        #expect(notifier.titles == ["ada in #vela"])
        #expect(!transport.sentLines.contains("MARKREAD #vela timestamp=\(IRCTime.format(stamp))"))

        // The tile you're typing in is read as ever.
        transport.receive(lines: [":ada!a@host PRIVMSG #swift :doug: and here?"])
        try await waitUntil(timeout: .seconds(30)) { swift.lines.last?.text == "doug: and here?" }
        #expect(swift.unreadCount == 0)
        #expect(notifier.titles == ["ada in #vela"])
    }

    /// Unfolded (the keyboard going down), the tile is back on screen
    /// through the same path as switching to it: its New marker goes above
    /// what arrived while it was folded, and it's read, here and on the
    /// server.
    @Test func unfoldingMarksWhatsNewAndReadsIt() async throws {
        let (app, session, transport, _) = try await connectedTiles()
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        let seen = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 5).rounded(.down))
        transport.receive(lines: ["@time=\(IRCTime.format(seen)) :ada!a@host PRIVMSG #vela :seen on screen"])
        try await waitUntil(timeout: .seconds(30)) { vela.lines.last?.text == "seen on screen" }
        #expect(vela.unreadCount == 0)

        // Folding reads it to its newest line: it was on screen till now.
        app.setTilesFolded(true)
        #expect(vela.lastReadAt == seen)
        let missed = seen.addingTimeInterval(10)
        transport.receive(lines: ["@time=\(IRCTime.format(missed)) :ada!a@host PRIVMSG #vela :while it was folded"])
        try await waitUntil(timeout: .seconds(30)) { vela.lines.last?.text == "while it was folded" }
        #expect(vela.unreadCount == 1)

        app.setTilesFolded(false)
        #expect(app.isBufferVisible(vela.id))
        #expect(vela.unreadCount == 0)
        #expect(vela.unreadMarkerAfter == seen, "the New marker, above the line it missed")
        #expect(vela.lastReadAt == missed)
        let marker = "MARKREAD #vela timestamp=\(IRCTime.format(missed))"
        let sent = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(20)) {
            transport.sentLines.contains(marker)
        }
        #expect(sent, "sent \(transport.sentLines)")
    }

    @Test func aDropOnAnEdgeSplitsAndOnTheMiddleSwapsOrReplaces() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        let rust = try fixture.buffer("#rust")
        let vela = try fixture.buffer("#vela")
        let velaTile = app.screenTiles[0].id
        // An untiled conversation on #vela's bottom edge: a new tile there.
        app.drop(rust, on: velaTile, at: .edge(.bottom))
        #expect(fixture.tiles == ["#vela", "#rust", "#swift"])
        #expect(app.selectedBufferID == rust.id)
        // A tiled one on another's middle: they swap.
        app.drop(vela, on: app.screenTiles[2].id, at: .middle)
        #expect(fixture.tiles == ["#swift", "#rust", "#vela"])
        #expect(app.selectedBufferID == vela.id)
        // Its own tile: nothing.
        app.drop(vela, on: app.screenTiles[2].id, at: .edge(.leading))
        #expect(fixture.tiles == ["#swift", "#rust", "#vela"])
    }

    @Test func aDropOnTheMiddleOfATileReplacesWhatItShows() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        let rust = try fixture.buffer("#rust")
        app.drop(rust, on: app.screenTiles[0].id, at: .middle)
        #expect(fixture.tiles == ["#rust", "#swift"])
        #expect(app.selectedBufferID == rust.id)
        #expect(!app.isTiled(try fixture.buffer("#vela").id))
    }

    /// While the tiles are parked, a split brings them back first, so a drop
    /// on the edge of the conversation on its own does what Split Right
    /// does from there (and the tiles' drop zones offer no edge then).
    @Test func aDropWhileTheTilesAreParkedDoesWhatSplitRightDoes() throws {
        /// #vela and #swift parked, #rust on its own, and #offtopic open.
        func parked() throws -> Fixture {
            let fixture = makeApp()
            feed(fixture.session, ":doug!d@host JOIN #offtopic")
            try tiled(fixture)
            fixture.app.parkTiles(selecting: try fixture.buffer("#rust"))
            #expect(!fixture.app.areTilesShown)
            return fixture
        }
        // Split Right (⌘D), and #offtopic chosen in the new tile.
        let split = try parked()
        let new = try #require(split.app.split(.trailing))
        split.app.show(try split.buffer("#offtopic"), inTile: new)
        // #offtopic dropped on #rust's right edge.
        let dropped = try parked()
        dropped.app.drop(try dropped.buffer("#offtopic"), on: dropped.app.soloTileID, at: .edge(.trailing))
        for fixture in [split, dropped] {
            #expect(fixture.tiles == ["#vela", "#swift", "#offtopic"], "the parked tiles, back, with a new one beside their active tile")
            #expect(fixture.app.areTilesShown)
            #expect(fixture.app.selectedBufferID == (try fixture.buffer("#offtopic")).id)
            #expect(!fixture.app.isShown((try fixture.buffer("#rust")).id))
        }

        // With the tiles full, neither does anything.
        let full = try parked()
        full.app.tileLimit = 2
        #expect(!full.app.canAddTile, "Split Right is dimmed")
        #expect(full.app.split(.trailing) == nil)
        full.app.drop(try full.buffer("#offtopic"), on: full.app.soloTileID, at: .edge(.trailing))
        #expect(full.tiles == ["#vela", "#swift"])
        #expect(!full.app.areTilesShown)
        #expect(full.app.selectedBufferID == (try full.buffer("#rust")).id)
    }

    @Test func commandNumbersGoToTilesInReadingOrder() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        #expect(app.activateTile(number: 1))
        #expect(app.selectedBufferID == (try fixture.buffer("#vela")).id)
        #expect(!app.activateTile(number: 3))
        app.clearSelection()
        #expect(!app.activateTile(number: 1), "parked tiles aren't on screen")
    }

    @Test func tileTabStackTilesANetworksConversationsUpToTheLimit() throws {
        let fixture = makeApp()
        let app = fixture.app
        let swift = try fixture.buffer("#swift")
        app.select(swift)
        #expect(app.tileTabStack(fixture.session))
        #expect(fixture.tiles == ["#vela", "#swift", "#rust", "Libera.Chat"], "channels in order, the console last")
        #expect(app.selectedBufferID == swift.id, "the one on screen stays active")
        guard case .split(let root)? = app.tileGroup?.layout.root else { Issue.record("no split"); return }
        #expect(root.axis == .vertical && root.children.count == 2, "four make a grid")
        app.tileLimit = 2
        #expect(app.tileTabStack(fixture.session))
        #expect(fixture.tiles == ["#vela", "#swift"])
    }

    @Test func showingAConversationInATileMakesThatTileActive() throws {
        let fixture = makeApp()
        let app = fixture.app
        try tiled(fixture)
        let rust = try fixture.buffer("#rust")
        let first = app.screenTiles[0].id
        app.show(rust, inTile: first)
        #expect(fixture.tiles == ["#rust", "#swift"])
        #expect(app.activeTileID == first)
        // Already in another tile: that tile, nothing moved.
        app.show(try fixture.buffer("#swift"), inTile: first)
        #expect(fixture.tiles == ["#rust", "#swift"])
        #expect(app.selectedBufferID == (try fixture.buffer("#swift")).id)
    }

    @Test func theLimitStopsSplits() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.tileLimit = 2
        try tiled(fixture)
        #expect(!app.canAddTile)
        #expect(app.split(.trailing) == nil)
        app.tileLimit = 6
        #expect(app.canAddTile)
    }
}
