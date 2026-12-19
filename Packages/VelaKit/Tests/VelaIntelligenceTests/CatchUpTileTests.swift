// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
@testable import VelaIntelligence
import VelaStore
import VelaTestKit

/// Catch Me Up with tiles: a conversation on screen in any tile counts as
/// on screen, so its card stays, its New marker is what's unread, and
/// opening its card doesn't switch tiles.
@MainActor
@Suite("Catch Me Up with tiles")
struct CatchUpTileTests {
    private let swiftID = BufferID(networkID: CatchUpFixtures.bufferID.networkID, foldedName: "#swift")
    private typealias F = CatchUpFixtures

    @Test func aNothingNewCardStaysWhileItsConversationIsOnScreen() async throws {
        let store = CatchUpStore(summarizer: ManualSummarizer())
        let end = Date(timeIntervalSince1970: 1_900_000_000)
        store.open(F.request([]), marker: end)
        #expect(store.card(for: F.bufferID)?.isNothingNew == true)

        // Another tile became active: #vela is still on screen.
        store.screenChanged(shown: [F.bufferID, swiftID]) { _ in true }
        #expect(store.card(for: F.bufferID) != nil)

        // #vela left the screen: its answer for the moment goes.
        store.screenChanged(shown: [swiftID]) { _ in true }
        #expect(store.card(for: F.bufferID) == nil)
    }

    @Test func cardsOfClosedConversationsGoEvenOnScreen() async {
        let summarizer = ManualSummarizer()
        let store = CatchUpStore(summarizer: summarizer)
        store.open(F.request(F.chatter(30), bufferID: swiftID, name: "#swift"), reveal: false)
        #expect(await eventually { summarizer.callCount == 1 })
        store.screenChanged(shown: [F.bufferID]) { $0 != swiftID }
        #expect(store.card(for: swiftID) == nil)
    }

    /// #vela and #swift side by side, #vela active, #swift with two lines
    /// under its New marker (opened into its tile after they arrived).
    private func tiledApp() throws -> (AppModel, NetworkSession, BufferModel, BufferModel) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaCatchUpTiles-\(UUID().uuidString)")
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: SilentNotifier(),
            isDemo: true
        )
        app.tileLimit = 6
        let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: "doug"), database: nil)
        session.nick = "doug"
        session.connectionState = .connected
        app.installDemoSessions([session], selectsChannel: false)
        for line in [":doug!d@host JOIN #vela", ":doug!d@host JOIN #swift", ":ada!a@host PRIVMSG #swift :one", ":bob!b@host PRIVMSG #swift :two"] {
            session.handle(.message(IRCMessage(line: line)!, batch: nil))
        }
        let vela = try #require(session.buffer(named: "#vela"))
        let swift = try #require(session.buffer(named: "#swift"))
        app.select(vela)
        app.openInNewTile(swift)
        app.select(vela)
        #expect(app.selectedBufferID == vela.id)
        #expect(app.isShown(swift.id))
        return (app, session, vela, swift)
    }

    @Test func whatsUnreadInATileIsWhatsUnderItsMarker() throws {
        let (app, _, _, swift) = try tiledApp()
        #expect(swift.unreadCount == 0, "read as it came on screen")
        #expect(swift.unreadMarkerAfter != nil)
        #expect(CatchUpStore.hasUnread(swift, app: app), "the two lines under its New marker")
    }

    @Test func openingATilesCardDoesntSwitchTiles() throws {
        let (app, session, vela, swift) = try tiledApp()
        let store = CatchUpStore(summarizer: ManualSummarizer())
        let active = app.activeTileID
        store.openCard(for: swift, session: session, app: app)
        #expect(app.activeTileID == active)
        #expect(app.selectedBufferID == vela.id)
        #expect(store.card(for: swift.id) != nil)
    }
}
