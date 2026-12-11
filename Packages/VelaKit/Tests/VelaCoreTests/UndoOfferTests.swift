// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// The Undo button iPhone and iPad show after leaving, removing, hiding or
/// closing, and after Activity's Remove and Clear All (`AppModel.undoOffer`):
/// what it says, that it undoes what ⌘Z would, and that it goes once
/// there's nothing left for it to undo.
@MainActor
@Suite("Undo offers")
struct UndoOfferTests {
    @MainActor
    private struct Fixture {
        let app: AppModel
        let session: NetworkSession
        let undoManager: UndoManager

        func buffer(_ name: String) throws -> BufferModel {
            try #require(session.buffer(named: name))
        }

        /// One event's worth of changes, as the run loop groups them.
        func event(_ body: () throws -> Void) rethrows {
            undoManager.beginUndoGrouping()
            defer { undoManager.endUndoGrouping() }
            try body()
        }
    }

    private func makeApp(channels: [String] = ["#a", "#b", "#c"]) -> Fixture {
        let folder = TemporaryFolder()
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.url.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.url.appending(path: "networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: SilentNotifier(),
            isDemo: true
        )
        let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: "doug"), database: nil)
        session.nick = "doug"
        session.connectionState = .connected
        var support = ISupport()
        support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
        session.isupport = support
        app.installDemoSessions([session])
        for channel in channels {
            session.handle(.message(IRCMessage(line: ":doug!d@host JOIN \(channel)")!, batch: nil))
        }
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        app.undoManager = undoManager
        return Fixture(app: app, session: session, undoManager: undoManager)
    }

    private func entry(in buffer: BufferModel, _ text: String) -> ActivityEntry {
        ActivityEntry(
            id: UUID(), bufferID: buffer.id, channel: buffer.name, networkName: "Libera.Chat",
            time: Date(), nick: "wren", text: text, reason: .nick
        )
    }

    @Test func eachActionSaysWhatHappened() throws {
        let fixture = makeApp(channels: ["#a", "#b", "#c"])
        let app = fixture.app
        try fixture.event { app.leave(try fixture.buffer("#a")) }
        #expect(app.undoOffer?.message == "Left #a")
        #expect(app.undoOffer?.actionName == "Leave Channel")
        #expect(app.undoOffer?.bufferID == (try fixture.buffer("#a")).id)

        try fixture.event { app.close(try fixture.buffer("#b")) }
        #expect(app.undoOffer?.message == "Removed #b")

        let alice = fixture.session.ensureBuffer(name: "alice", kind: .query)
        fixture.event { app.close(alice) }
        #expect(app.undoOffer?.message == "Closed the conversation with alice")
        #expect(app.undoOffer?.actionName == "Close Conversation")
    }

    @Test func theButtonUndoesWhatCommandZWould() throws {
        let fixture = makeApp()
        let app = fixture.app
        try fixture.event { app.close(try fixture.buffer("#b")) }
        let offer = try #require(app.undoOffer)

        #expect(app.undo(offer))
        #expect(fixture.session.buffer(named: "#b") != nil)
        #expect(app.undoOffer == nil)
        // Redo is still there, as after ⌘Z, and offers nothing.
        #expect(fixture.undoManager.canRedo)
        fixture.undoManager.redo()
        #expect(fixture.session.buffer(named: "#b") == nil)
        #expect(app.undoOffer == nil)
        // Undoing it again isn't the old offer's to do.
        #expect(!app.undo(offer))
        #expect(fixture.session.buffer(named: "#b") == nil)
    }

    @Test func undoingAnotherWayTakesTheOfferAway() throws {
        let fixture = makeApp()
        let app = fixture.app
        try fixture.event { app.leave(try fixture.buffer("#a")) }
        #expect(app.undoOffer != nil)
        fixture.undoManager.undo()
        #expect(app.undoOffer == nil)
        #expect(fixture.session.rejoins(try fixture.buffer("#a")))
    }

    @Test func reopeningAnotherWayTakesTheOfferAway() throws {
        let fixture = makeApp()
        let app = fixture.app
        try fixture.event { app.close(try fixture.buffer("#b")) }
        #expect(app.undoOffer != nil)
        app.reopenLastClosed()
        #expect(app.undoOffer == nil)
        #expect(fixture.session.buffer(named: "#b") != nil)
    }

    @Test func onlyTheNewestIsOffered() throws {
        let fixture = makeApp()
        let app = fixture.app
        try fixture.event { app.close(try fixture.buffer("#a")) }
        let first = try #require(app.undoOffer)
        try fixture.event { app.close(try fixture.buffer("#b")) }
        #expect(app.undoOffer?.message == "Removed #b")
        // The first one's button, still on screen somewhere, does nothing.
        #expect(!app.undo(first))
        #expect(fixture.session.buffer(named: "#a") == nil)
        #expect(fixture.session.buffer(named: "#b") == nil)
    }

    @Test func dismissingKeepsCommandZ() throws {
        let fixture = makeApp()
        let app = fixture.app
        try fixture.event { app.close(try fixture.buffer("#a")) }
        let offer = try #require(app.undoOffer)
        app.dismissUndoOffer(offer)
        #expect(app.undoOffer == nil)
        #expect(fixture.undoManager.canUndo)
        fixture.undoManager.undo()
        #expect(fixture.session.buffer(named: "#a") != nil)
    }

    @Test func withoutAnUndoManagerNothingIsOffered() throws {
        let fixture = makeApp()
        let app = fixture.app
        app.undoManager = nil
        app.close(try fixture.buffer("#a"))
        #expect(app.undoOffer == nil)
    }

    @Test func activitysRemoveAndClearAllAreOffered() throws {
        let fixture = makeApp()
        let app = fixture.app
        let a = try fixture.buffer("#a")
        let one = entry(in: a, "doug: one")
        let two = entry(in: a, "doug: two")
        app.activity.restore([one, two])

        fixture.event { app.removeActivity(one.id) }
        #expect(app.undoOffer?.message == "Removed from Activity")
        #expect(app.undoOffer?.bufferID == nil)
        let removal = try #require(app.undoOffer)
        #expect(app.undo(removal))
        #expect(app.activity.entries.count == 2)

        fixture.event { app.clearActivity() }
        #expect(app.undoOffer?.message == "Cleared 2 entries from Activity")
        #expect(app.undo(try #require(app.undoOffer)))
        #expect(app.activity.entries.count == 2)
        #expect(app.undoOffer == nil)
    }
}
