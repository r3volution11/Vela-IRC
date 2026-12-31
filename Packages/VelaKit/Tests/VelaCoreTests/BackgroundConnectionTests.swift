// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// On iPhone and iPad, iOS suspends Vela 25 seconds after you leave it.
/// With `connection.keepOpenInBackground` on, as it is by default, the
/// connections stay open through the suspension, and coming back checks
/// each with a PING instead of leaving and rejoining every network. Off,
/// Vela quits every network and reconnects, as it always did. (The app
/// reports the suspension at the end of `BackgroundGrace`; these tests
/// call what it ends up calling.)
///
/// Every wait counts only time the test could run (`waitUntil`,
/// `RunningDeadline.holds`). A hang still fails, after 30 seconds of
/// running time, but a stalled run doesn't: on CI's iOS Simulator the
/// whole run once stopped for more than a minute while its output went
/// unread, and the suite's wall-clock limit failed all ten tests (#238).
@MainActor
@Suite("Connections kept open in the background")
struct BackgroundConnectionTests {
    /// Whether the server answers PING: a connection that died while Vela
    /// was suspended, without a word, doesn't.
    private final class Answers: Sendable {
        private let value = Mutex(true)
        var pings: Bool {
            get { value.withLock { $0 } }
            set { value.withLock { $0 = newValue } }
        }
    }

    /// Posts nothing; remembers what it was asked to post.
    private final class Notifications: Notifier {
        var bodies: [String] = []
        func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
            bodies.append(body)
        }
    }

    /// Registers, lets you join, and answers PING while `answers.pings`.
    private func server(_ answers: Answers) -> MockTransportFactory {
        MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ ") { return [":irc.test CAP * ACK :server-time"] }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# PREFIX=(ov)@+ :are supported"] }
                if line.hasPrefix("JOIN ") {
                    let channel = line.dropFirst("JOIN ".count)
                    return [":doug!d@host JOIN \(channel)", ":irc.test 353 doug = \(channel) :doug @alice", ":irc.test 366 doug \(channel) :End"]
                }
                if line.hasPrefix("PING "), answers.pings { return [":irc.test PONG irc.test :\(line.dropFirst("PING ".count))"] }
                return []
            }
        }
    }

    private struct Fixture {
        let app: AppModel
        let session: NetworkSession
        let factory: MockTransportFactory
        let notifications: Notifications
        /// The connection Vela had when it went to the background.
        let first: MockTransport
    }

    private func connected(_ factory: MockTransportFactory, keepOpen: Bool = true) async throws -> Fixture {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaBackgroundConnections-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings[.connectionKeepOpenInBackground] = keepOpen
        let notifications = Notifications()
        let app = AppModel(
            settings: settings,
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: notifications
        )
        app.start()
        await app.ready()
        app.transportFactory = factory.makeTransport
        // In front, with no conversation on screen: a mention notifies.
        app.isAppActive = { true }
        let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: [AutoJoinChannel(name: "#vela")])
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        // The network's console on screen, so #vela isn't.
        app.select(bufferID: session.serverBuffer.id)
        return Fixture(app: app, session: session, factory: factory, notifications: notifications, first: try #require(factory.latest))
    }

    @Test func theSettingIsOnByDefault() {
        #expect(SettingKey.connectionKeepOpenInBackground.defaultValue == true)
        #expect(SettingsCatalog.descriptor(forKey: "connection.keepOpenInBackground")?.settingsCategory == .connection)
    }

    /// The server answers: no QUIT, no reconnect, no rejoin, and what was
    /// said meanwhile comes in from the socket.
    @Test func aConnectionThatAnswersCarriesOn() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session, connection) = (fixture.app, fixture.session, fixture.first)
        defer { session.shutdown() }
        let joins = connection.sentLines.filter { $0.hasPrefix("JOIN ") }.count

        app.systemWillSuspend()
        // Said while Vela couldn't run: it waited in the socket.
        connection.receive(":alice!a@host PRIVMSG #vela :doug, are you there?")
        app.systemDidResume()

        try await waitUntil { connection.sentLines.contains { $0.hasPrefix("PING vela-ping-") } }
        try await waitUntil { !session.keptThroughSuspension }
        #expect(session.isConnected)
        #expect(fixture.factory.transports.count == 1, "no reconnect")
        #expect(!connection.sentLines.contains { $0.hasPrefix("QUIT") })
        #expect(connection.sentLines.filter { $0.hasPrefix("JOIN ") }.count == joins, "no rejoin")
        let channel = try #require(session.buffer(named: "#vela"))
        #expect(channel.isJoined)
        #expect(!channel.lines.contains { $0.text == "Disconnected" })
        // It counts as a mention, as a live line does, but it's old news:
        // no banner.
        try await waitUntil { channel.lines.contains { $0.text == "doug, are you there?" } }
        #expect(channel.highlightCount == 1)
        #expect(fixture.notifications.bodies.isEmpty)

        // Checked: what comes now is live, and notifies.
        connection.receive(":alice!a@host PRIVMSG #vela :doug?")
        try await waitUntil { fixture.notifications.bodies == ["doug?"] }
    }

    /// A connection that died without a word (a phone network that let it
    /// go): no answer, so Vela connects again, at once.
    @Test func noAnswerMeansAReconnect() async throws {
        let answers = Answers()
        let fixture = try await connected(server(answers))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }
        session.resumeCheckTimeout = .milliseconds(300)

        app.systemWillSuspend()
        answers.pings = false
        app.systemDidResume()

        try await waitUntil { fixture.factory.transports.count == 2 }
        try await waitUntil { session.isConnected }
        #expect(fixture.first.isClosed)
        #expect(!fixture.first.sentLines.contains { $0.hasPrefix("QUIT") })
        #expect(session.serverBuffer.lines.contains { $0.text.hasPrefix("Disconnected: Ping timeout") })
        // At once, not after the backoff that follows a drop.
        #expect(!session.serverBuffer.lines.contains { $0.text.hasPrefix("Reconnecting in") })
        // And it joins its channels again, as after any reconnect.
        try await waitUntil { session.buffer(named: "#vela")?.isJoined == true }
    }

    /// The server timed Vela out, or iOS took the socket back, while Vela
    /// was suspended: the first read or write fails as Vela thaws, before
    /// it's told it's back. It waits for that, with no backoff (which could
    /// fire with no time to finish), and then connects again at once, once.
    @Test func aConnectionThatDiedWhileSuspendedReconnectsAtOnce() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }

        app.systemWillSuspend()
        fixture.first.finish(throwing: IRCTransportError.connectionFailed("Software caused connection abort"))
        try await waitUntil { session.connectionState == .disconnected }
        #expect(session.lastError == "Software caused connection abort")
        #expect(!session.serverBuffer.lines.contains { $0.text.hasPrefix("Reconnecting in") })
        // Past the backoff's 2 seconds or so: nothing connects until Vela
        // is back.
        #expect(await RunningDeadline.holds(for: .seconds(3)) { fixture.factory.transports.count == 1 })

        app.systemDidResume()
        // Connecting clears the error at once.
        #expect(session.lastError == nil)
        try await waitUntil { session.isConnected }
        #expect(fixture.factory.transports.count == 2)
        #expect(await RunningDeadline.holds(for: .seconds(3)) { fixture.factory.transports.count == 2 }, "once")
        #expect(session.isConnected)
    }

    /// Vela can hear of the network while it thaws for a moment in the
    /// background. That leaves the networks kept open alone, the live ones
    /// and the ones that closed: a connection checked or made then would
    /// have no time to finish. Coming back checks each, or connects it
    /// again, once.
    @Test func aNetworkChangeWhileSuspendedWaitsForVelaToBeBack() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }

        app.systemWillSuspend()
        // A live connection isn't checked.
        let pings = fixture.first.sentLines.filter { $0.hasPrefix("PING ") }.count
        app.networkPathUpdated(changed: true)
        // For as long as a check would take to go out.
        #expect(await RunningDeadline.holds(for: .seconds(1)) { fixture.first.sentLines.filter { $0.hasPrefix("PING ") }.count == pings })
        // One that closed doesn't connect.
        fixture.first.finish(throwing: IRCTransportError.connectionFailed("Software caused connection abort"))
        try await waitUntil { session.connectionState == .disconnected }
        app.networkPathUpdated(changed: false)
        app.networkPathUpdated(changed: true)
        #expect(await RunningDeadline.holds(for: .seconds(1)) { fixture.factory.transports.count == 1 })

        app.systemDidResume()
        try await waitUntil { session.isConnected }
        #expect(await RunningDeadline.holds(for: .seconds(1)) { fixture.factory.transports.count == 2 }, "once")
    }

    /// Away from a suspension, a network change still checks each
    /// connection, as it always did.
    @Test func aNetworkChangeInTheForegroundChecksTheConnection() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }

        let pings = fixture.first.sentLines.filter { $0.hasPrefix("PING ") }.count
        app.networkPathUpdated(changed: true)
        try await waitUntil { fixture.first.sentLines.filter { $0.hasPrefix("PING ") }.count > pings }
        #expect(session.isConnected)
        #expect(fixture.factory.transports.count == 1)
    }

    /// A drop Vela heard about before it was suspended reconnects as any
    /// drop does, and coming back doesn't add a second connection.
    @Test func aDropBeforeTheSuspensionReconnectsAsUsual() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }

        fixture.first.finish(throwing: IRCTransportError.connectionFailed("Connection reset by peer"))
        try await waitUntil { session.connectionState == .disconnected }
        #expect(session.serverBuffer.lines.contains { $0.text.hasPrefix("Reconnecting in") })
        app.systemWillSuspend()
        app.systemDidResume()

        try await waitUntil { session.isConnected }
        #expect(await RunningDeadline.holds(for: .seconds(3)) { fixture.factory.transports.count == 2 })
    }

    /// The check and a network change's check both find the connection
    /// dead: one reconnect, not two.
    @Test func oneReconnectWhenBothChecksFail() async throws {
        let answers = Answers()
        let fixture = try await connected(server(answers))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }
        session.resumeCheckTimeout = .milliseconds(300)

        app.systemWillSuspend()
        answers.pings = false
        app.systemDidResume()
        // The phone's network changed while Vela was suspended, too.
        session.networkPathChanged()

        try await waitUntil { session.isConnected && fixture.factory.transports.count == 2 }
        #expect(await RunningDeadline.holds(for: .seconds(3)) { fixture.factory.transports.count == 2 })
        #expect(session.isConnected)
    }

    /// Off: Vela quits every network as it's suspended, and reconnects when
    /// it's back, as before.
    @Test func offQuitsAndReconnects() async throws {
        let fixture = try await connected(server(Answers()), keepOpen: false)
        let (app, session, connection) = (fixture.app, fixture.session, fixture.first)
        defer { session.shutdown() }

        app.systemWillSuspend()
        try await waitUntil { connection.sentLines.contains { $0.hasPrefix("QUIT ") } }
        try await waitUntil { session.connectionState == .disconnected }

        app.systemDidResume()
        try await waitUntil { session.isConnected && fixture.factory.transports.count == 2 }
        #expect(!connection.sentLines.contains { $0.hasPrefix("PING vela-ping-") })
    }

    /// A network that wasn't connected when Vela was suspended is left as
    /// it was: coming back doesn't connect it.
    @Test func aDisconnectedNetworkStaysDisconnected() async throws {
        let fixture = try await connected(server(Answers()))
        let (app, session) = (fixture.app, fixture.session)
        defer { session.shutdown() }
        session.disconnect()
        try await waitUntil { session.connectionState == .disconnected }

        app.systemWillSuspend()
        app.systemDidResume()

        #expect(await RunningDeadline.holds(for: .milliseconds(500)) {
            session.connectionState == .disconnected && fixture.factory.transports.count == 1
        })
    }
}
