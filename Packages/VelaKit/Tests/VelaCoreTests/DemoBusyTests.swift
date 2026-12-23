// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore

/// `--demo-busy`: more networks, channels and private conversations than
/// fit, for tests of rows that overflow; and the plain demo, which the
/// website's screenshots and clips depend on, just as it was.
@MainActor
@Suite("Busy demo")
struct DemoBusyTests {
    /// Every network's conversations, in order, with what's unread there
    /// ("#swift 4/0" is four unread lines, no mentions).
    private func outline(_ app: AppModel) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: app.sessions.map { session in
            (session.displayName, session.buffers.map { "\($0.name) \($0.unreadCount)/\($0.highlightCount)" })
        })
    }

    /// Without `--demo-busy`, the demo has the networks and conversations
    /// it always had, in the same order, with the same unread counts.
    @Test func plainDemoIsUnchanged() {
        let app = AppModel.demo()
        #expect(app.sessions.map(\.displayName) == ["Libera.Chat", "OFTC", "Ergo Testnet"])
        #expect(app.sessions.map(\.config.host) == ["irc.libera.chat", "irc.oftc.net", "testnet.ergo.chat"])
        #expect(outline(app) == [
            "Libera.Chat": ["#vela 0/0", "#swift 4/0", "#macdev 2/0", "#media 0/0", "#vela-offtopic 0/0", "marisol 1/1"],
            "OFTC": ["#debian 1/1"],
            "Ergo Testnet": ["#ergo 1/1"],
        ])
        #expect(app.selectedBuffer?.name == "#vela")
        #expect(app.session(for: app.selectedBuffer!.id.networkID)?.displayName == "Libera.Chat")
        #expect(app.activity.entries.count == 5)
        #expect(app.activity.unreadCount == 2)
        // The same lines as ever in the channels the screenshots show.
        let libera = app.sessions[0]
        #expect(libera.buffer(named: "#vela")?.lines.count == 21)
        #expect(libera.buffer(named: "#media")?.lines.count == 10)
    }

    /// `busy: false` is the plain demo, as `--demo` alone gives.
    @Test func notBusyIsThePlainDemo() {
        #expect(outline(AppModel.demo(busy: false)) == outline(AppModel.demo()))
    }

    @Test func busyAddsNetworksAfterThePlainOnes() throws {
        let app = AppModel.demo(busy: true)
        let names = app.sessions.map(\.displayName)
        #expect(names.count == 6)
        #expect(Array(names.prefix(3)) == ["Libera.Chat", "OFTC", "Ergo Testnet"])
        // Some networks have long names, for the network row and the
        // sidebar's headers.
        #expect(names.count { $0.count >= 25 } >= 2)
        // Every added network has channels, and nothing it has connects
        // anywhere real.
        for session in app.sessions.dropFirst(3) {
            #expect(session.config.host.hasSuffix(".example"), "\(session.displayName)")
            #expect(session.channels.count >= 3, "\(session.displayName)")
        }
        #expect(app.sessions.contains { $0.queries.count >= 1 && !["Libera.Chat"].contains($0.displayName) })
    }

    /// Libera.Chat, open on #vela at launch, has more channels than any
    /// tab row fits, its own first, as in the plain demo.
    @Test func liberaHasMoreChannelsThanFit() throws {
        let app = AppModel.demo(busy: true)
        let libera = try #require(app.sessions.first)
        #expect(libera.displayName == "Libera.Chat")
        #expect(app.selectedBuffer?.name == "#vela")
        #expect(app.selectedBuffer?.id.networkID == libera.id)

        let channels = libera.channels.map(\.name)
        #expect(channels.count >= 30)
        #expect(Array(channels.prefix(5)) == ["#vela", "#swift", "#macdev", "#media", "#vela-offtopic"])
        #expect(Set(channels).count == channels.count)
        #expect(channels.count { $0.count >= 25 } >= 5)
        // Private conversations too, marisol's first.
        let queries = libera.queries.map(\.name)
        #expect(queries.first == "marisol")
        #expect(queries.count >= 3)
    }

    /// Unread lines and mentions are spread out, some far down the list.
    @Test func unreadAndMentionsAreSpreadOut() throws {
        let app = AppModel.demo(busy: true)
        let libera = try #require(app.sessions.first)
        let channels = libera.channels
        #expect(channels.count { $0.unreadCount > 0 } >= 10)
        let mentioned = channels.indices.filter { channels[$0].highlightCount > 0 }
        #expect(mentioned.count >= 3)
        // One near the end of the list, out of sight in any tab row.
        #expect(mentioned.contains { $0 >= channels.count - 3 })
        #expect(libera.queries.count { $0.unreadCount > 0 } >= 2)
        // And on another network.
        #expect(app.sessions.dropFirst(3).contains { $0.channels.contains { $0.highlightCount > 0 } })
    }

    /// Each mention is in Activity, unread, as the plain demo's are: a
    /// channel's mention badge counts its unread entries.
    @Test func mentionsAreInActivity() throws {
        let app = AppModel.demo(busy: true)
        let plain = AppModel.demo()
        #expect(app.activity.entries.count > plain.activity.entries.count)
        for session in app.sessions {
            for buffer in session.channels {
                let unread = app.activity.entries.count { $0.bufferID == buffer.id && !$0.isRead }
                #expect(buffer.highlightCount == unread, "\(session.displayName) \(buffer.name)")
            }
        }
        for entry in app.activity.entries {
            let session = try #require(app.session(for: entry.bufferID.networkID))
            let buffer = try #require(session.buffer(id: entry.bufferID))
            let line = try #require(buffer.lines.first { $0.id == entry.id })
            #expect(line.isHighlight)
        }
    }

    /// The added conversations stay small, so launch stays quick, and
    /// have no links, so nothing is fetched.
    @Test func addedConversationsAreSmall() {
        let app = AppModel.demo(busy: true)
        let plain = AppModel.demo()
        let plainNames = Set(plain.sessions.flatMap { session in session.buffers.map { "\(session.displayName)/\($0.name)" } })
        var added = 0
        for session in app.sessions {
            for buffer in session.buffers where !plainNames.contains("\(session.displayName)/\(buffer.name)") {
                added += 1
                #expect((1...6).contains(buffer.lines.count), "\(buffer.name)")
                #expect(!buffer.lines.contains { $0.text.contains("://") }, "\(buffer.name)")
                // Unread lines are among its lines, after where you read.
                #expect(buffer.unreadCount <= buffer.lines.count, "\(buffer.name)")
                if buffer.unreadCount > 0, let read = buffer.lastReadAt {
                    #expect(buffer.lines.count { $0.time > read } == buffer.unreadCount, "\(buffer.name)")
                }
                if buffer.kind == .channel {
                    #expect(buffer.isJoined, "\(buffer.name)")
                    #expect(buffer.members.count >= 2, "\(buffer.name)")
                }
            }
        }
        #expect(added >= 40)
    }

    @Test func busyWithoutNetworksOrSelection() {
        #expect(AppModel.demo(networks: false, busy: true).sessions.isEmpty)
        let app = AppModel.demo(selectsChannel: false, busy: true)
        #expect(app.sessions.count == 6)
        #expect(app.selectedBufferID == nil)
    }
}
