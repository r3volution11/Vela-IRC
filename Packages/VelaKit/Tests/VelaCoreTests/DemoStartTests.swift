// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore

/// What demo mode starts with: the sample networks on #vela, or (for
/// screenshots of the welcome screen) no networks, or nothing selected.
@MainActor
@Suite("Demo mode's start")
struct DemoStartTests {
    @Test func sampleNetworksOnVela() {
        let app = AppModel.demo()
        #expect(app.sessions.map(\.displayName) == ["Libera.Chat", "OFTC", "Ergo Testnet"])
        #expect(app.selectedBuffer?.name == "#vela")
    }

    /// `--no-networks`: a first launch's welcome screen.
    @Test func noNetworks() {
        let app = AppModel.demo(networks: false)
        #expect(app.sessions.isEmpty)
        #expect(app.selectedBufferID == nil)
    }

    /// `--no-selection`: the networks, with no conversation open.
    @Test func nothingSelected() {
        let app = AppModel.demo(selectsChannel: false)
        #expect(app.sessions.count == 3)
        #expect(app.selectedBufferID == nil)
    }

    /// Activity (the bell) has a few mentions, a highlight word and a reply
    /// to you, some unread.
    @Test func activity() throws {
        let app = AppModel.demo()
        let entries = app.activity.entries
        #expect((5...7).contains(entries.count))
        #expect((2...3).contains(app.activity.unreadCount))
        #expect(Set(entries.map(\.reason)) == [.nick, .word, .reply])
        #expect(entries.contains { $0.matchedWord == "Vela" })
        // Each one jumps to a line that's there, in a channel whose mention
        // badge counts its unread entries.
        for entry in entries {
            let session = try #require(app.session(for: entry.bufferID.networkID))
            let buffer = try #require(session.buffer(id: entry.bufferID))
            #expect(buffer.kind == .channel)
            let line = try #require(buffer.lines.first { $0.id == entry.id })
            #expect(line.isHighlight)
            #expect(line.msgid == entry.msgid)
        }
        for session in app.sessions {
            for buffer in session.channels {
                let unread = entries.count { $0.bufferID == buffer.id && !$0.isRead }
                #expect(buffer.highlightCount == unread, "\(buffer.name)")
            }
        }
        // The reply answers one of yours.
        let reply = try #require(entries.first { $0.reason == .reply })
        let buffer = try #require(app.session(for: reply.bufferID.networkID)?.buffer(id: reply.bufferID))
        let parent = try #require(buffer.lines.first { $0.id == reply.id }?.replyTo)
        #expect(buffer.line(withMsgid: parent)?.isSelf == true)
    }

    /// #ergo, in the Mac App Store's "Reactions, Replies and History":
    /// the six lines it always had come last, as they were, and the
    /// regulars' lines before them fill the list. Those are read, mention
    /// neither you nor Vela, and have one reply and one message with two
    /// reactions; tester, there for the first time, says nothing in them.
    @Test func ergoHasItsRegularsAboveItsLines() throws {
        let app = AppModel.demo()
        let session = try #require(app.sessions.first { $0.displayName == "Ergo Testnet" })
        let ergo = try #require(session.buffer(named: "#ergo"))
        let ours = Array(ergo.lines.suffix(6))
        #expect(ours.map { $0.nick ?? "" } == ["tester", "tester", "tester", "slingamn", "doug", "slingamn"])
        #expect(ours.map(\.msgid).first == "demo-ergo-word")
        #expect(ours.first?.text == "first time on the testnet with Vela, and chathistory just works")
        #expect(ours[3].text == "reactions and typing indicators work here")
        #expect(ours.last?.text == "both: the TAGMSGs come back in the same batch")
        #expect(ours.last?.replyTo == "demo-ergo-doug")
        #expect(ergo.reactions(for: "demo-ergo-1").map(\.emoji) == ["🎉"])

        let earlier = Array(ergo.lines.dropLast(6))
        #expect((4...8).contains(earlier.count))
        let read = try #require(ergo.lastReadAt)
        for line in earlier {
            #expect(line.time < read, "\(line.text)")
            #expect(!line.isHighlight && !line.isSelf, "\(line.text)")
            #expect(line.nick != "tester", "\(line.text)")
            #expect(!line.text.localizedCaseInsensitiveContains("vela"), "\(line.text)")
            #expect(!line.text.localizedCaseInsensitiveContains(DemoContent.nick), "\(line.text)")
            #expect(line.nick.map { ergo.member(foldedNick: session.fold($0)) != nil } == true, "\(line.text)")
        }
        let replies = earlier.filter { $0.replyTo != nil }
        #expect(replies.count == 1)
        let parent = try #require(replies.first?.replyTo)
        #expect(earlier.contains { $0.msgid == parent })
        #expect(earlier.count { ergo.reactions(for: $0.msgid).count == 2 } == 1)
        #expect(ergo.unreadCount == 1 && ergo.highlightCount == 1)
    }
}
