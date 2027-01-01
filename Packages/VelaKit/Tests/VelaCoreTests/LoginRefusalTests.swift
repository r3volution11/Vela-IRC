// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// A network with a login (SASL PLAIN or EXTERNAL), however it was added,
/// stops at a login the server turns down: no `CAP END`, nothing joined
/// as someone not logged in, and no trying again in a loop. It says so in
/// its console and waits until the login changes or you reconnect.
@MainActor
@Suite("A refused login stops the connection")
struct LoginRefusalTests {
    /// An app whose networks connect to `server`.
    private func app(_ server: ScriptedServer) async throws -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaLoginRefusal-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        app.transportFactory = server.factory.makeTransport
        return app
    }

    /// A network added as Settings → Networks adds one, with a login.
    private func libera(_ kind: SASLKind = .plain, bouncer: BouncerKind = .none) -> NetworkConfig {
        NetworkConfig(
            name: "Libera.Chat", host: "irc.libera.chat", nick: "doug",
            saslKind: kind, saslAccount: kind == .plain ? "doug" : nil,
            autoJoin: [AutoJoinChannel(name: "#vela")], bouncerKind: bouncer
        )
    }

    private func console(_ session: NetworkSession) -> [String] {
        session.serverBuffer.lines.map(\.text)
    }

    /// It stopped at the login and stays stopped: nothing registered or
    /// joined, no reconnect scheduled, and neither a network change nor
    /// waking connects it.
    private func expectStopped(_ session: NetworkSession, server: ScriptedServer, transports: Int, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(session.connectionState == .disconnected, sourceLocation: sourceLocation)
        #expect(!server.sent.contains("CAP END"), "never registered without the login", sourceLocation: sourceLocation)
        #expect(!server.sent.contains { $0.hasPrefix("JOIN") }, "nor joined anything", sourceLocation: sourceLocation)
        #expect(!console(session).contains { $0.hasPrefix("Reconnecting in") }, "no reconnect scheduled", sourceLocation: sourceLocation)
        #expect(!session.isAwaitingConnection, sourceLocation: sourceLocation)
        session.networkPathBecameAvailable()
        session.networkPathChanged()
        #expect(session.stoppedAtLogin != nil, "a network change doesn't connect it", sourceLocation: sourceLocation)
        #expect(server.factory.transports.count == transports, sourceLocation: sourceLocation)
    }

    @Test func aWrongPasswordStopsAndSaysSo() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter3"))
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }

        #expect(session.stoppedAtLogin == LoginRefusal(reason: "SASL authentication failed", isOffered: true))
        #expect(server.sent.contains("AUTHENTICATE PLAIN"))
        expectStopped(session, server: server, transports: 1)
        // In the console, the server's words, then Vela's.
        let lines = console(session)
        #expect(lines.contains("SASL authentication failed: SASL authentication failed"))
        #expect(lines.contains {
            $0.hasPrefix("Libera.Chat didn't accept your account and password, so Vela stopped connecting rather than join without logging you in.")
                && $0.contains("Edit Network…") && $0.contains("Reconnect")
        }, "\(lines)")
        // For the connection bubble and Settings → Networks.
        #expect(session.lastError == "Libera.Chat didn't accept your login")
        session.disconnect()
    }

    @Test func aNewPasswordConnectsAgainAndLogsIn() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        var config = libera()
        app.addNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter3"))
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }

        // Saving it unchanged (another setting) doesn't try again.
        config = try #require(app.networkStore.network(id: config.id))
        config.highlightWords = ["vela"]
        app.updateNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter3"))
        #expect(session.stoppedAtLogin != nil)
        #expect(server.factory.transports.count == 1)

        // The right password, from the network editor: it connects again.
        app.updateNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter2"))
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(session.stoppedAtLogin == nil)
        #expect(session.account == "doug")
        #expect(server.sent.contains("CAP END"))
        #expect(server.factory.transports.count == 2)
        session.disconnect()
    }

    @Test func reconnectTriesTheLoginAgainOnce() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter3"))
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }

        // Reconnect with the same login: tried once more, turned down, and
        // stopped again.
        session.reconnect()
        #expect(session.stoppedAtLogin == nil, "Reconnect lifts the stop")
        try await waitUntil { server.factory.transports.count == 2 && session.stoppedAtLogin != nil && session.connectionState == .disconnected }
        expectStopped(session, server: server, transports: 2)

        // The password corrected elsewhere (iCloud Keychain, say), then
        // Reconnect: logged in and joined.
        try app.keychain.setSecret("hunter2", account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        session.reconnect()
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(session.account == "doug")
        session.disconnect()
    }

    @Test func aCertificateTheNetworkTurnsDownStopsToo() async throws {
        // SASL EXTERNAL: the server answers 904 (no certificate it knows).
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let config = libera(.external)
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }

        #expect(server.sent.contains("AUTHENTICATE EXTERNAL"))
        #expect(session.stoppedAtLogin?.usesCertificate == true)
        expectStopped(session, server: server, transports: 1)
        #expect(console(session).contains { $0.hasPrefix("Libera.Chat didn't accept your client certificate, so Vela stopped connecting") })
        session.disconnect()
    }

    @Test func aServerWithoutLoginsStopsALoginToo() async throws {
        // No `sasl` capability: logging in can't happen, so it doesn't
        // connect without it.
        let server = ScriptedServer()
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter2"))
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }

        #expect(session.stoppedAtLogin?.isOffered == false)
        expectStopped(session, server: server, transports: 1)
        #expect(console(session).contains { $0.hasPrefix("Libera.Chat doesn't offer logging in as you connect, so Vela stopped connecting") })
        #expect(session.lastError == "Libera.Chat doesn't offer logging in")
        session.disconnect()
    }

    @Test func aNetworkThatClosesTheConnectionOnAWrongPasswordStops() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"], closesOnFailedLogin: true)
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets(saslPassword: "hunter3"))
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.stoppedAtLogin != nil && session.connectionState == .disconnected }
        expectStopped(session, server: server, transports: 1)
        session.disconnect()
    }

    @Test func withoutALoginNothingChanges() async throws {
        // No login: a server without SASL is no reason to stop.
        let server = ScriptedServer()
        let app = try await app(server)
        let config = libera(.none)
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(!server.sent.contains { $0.hasPrefix("AUTHENTICATE") })
        #expect(session.stoppedAtLogin == nil)
        #expect(!app.clientConfig(for: session).saslRequired)
        session.disconnect()
    }

    /// A bouncer logs in the same way (soju with SASL, or ZNC with
    /// `user/network` as the account), and the same rule holds. A soju
    /// bouncer's networks log in with its login: they stop with it, and
    /// connect again when it's corrected.
    @Test func aBouncersLoginStopsItAndItsNetworks() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let bouncer = libera(bouncer: .soju)
        app.addNetwork(bouncer, secrets: NetworkSecrets(saslPassword: "hunter3"))
        let child = NetworkConfig(name: "Libera.Chat", host: "", nick: "doug", bouncerKind: .soju, parentNetworkID: bouncer.id, bouncerNetworkID: "1")
        app.addNetwork(child, secrets: NetworkSecrets())
        let parentSession = try #require(app.session(for: bouncer.id))
        let childSession = try #require(app.session(for: child.id))
        try await waitUntil {
            parentSession.stoppedAtLogin != nil && childSession.stoppedAtLogin != nil
                && parentSession.connectionState == .disconnected && childSession.connectionState == .disconnected
        }
        #expect(!server.sent.contains("CAP END"))
        #expect(!console(parentSession).contains { $0.hasPrefix("Reconnecting in") })
        #expect(!console(childSession).contains { $0.hasPrefix("Reconnecting in") })

        // The bouncer's password corrected: both connect again.
        let saved = try #require(app.networkStore.network(id: bouncer.id))
        app.updateNetwork(saved, secrets: NetworkSecrets(saslPassword: "hunter2"))
        try await waitUntil { parentSession.isConnected && childSession.isConnected }
        #expect(parentSession.stoppedAtLogin == nil && childSession.stoppedAtLogin == nil)
        childSession.disconnect()
        parentSession.disconnect()
    }

    // MARK: A password this device doesn't have

    /// A login whose password isn't in the keychain (never entered, or not
    /// here yet from another device) doesn't connect at all, rather than
    /// connect without logging in.
    @Test func aLoginWithoutItsPasswordDoesntConnect() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))

        #expect(session.stoppedAtLogin == .passwordMissing)
        #expect(server.factory.transports.isEmpty, "never connected")
        expectStopped(session, server: server, transports: 0)
        #expect(session.lastError == "Libera.Chat needs your password")
        let said = console(session).filter { $0.hasPrefix("Vela doesn't have your password for Libera.Chat") }
        #expect(said.count == 1, "\(console(session))")

        // Reconnect with it still missing: stopped again.
        session.reconnect()
        #expect(session.stoppedAtLogin == .passwordMissing)
        #expect(server.factory.transports.isEmpty)

        // Entered in the network editor: it connects and logs in.
        let saved = try #require(app.networkStore.network(id: config.id))
        app.updateNetwork(saved, secrets: NetworkSecrets(saslPassword: "hunter2"))
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(session.account == "doug")
        #expect(session.stoppedAtLogin == nil)
        session.disconnect()
    }

    /// The password arrives later through iCloud Keychain: Vela connects
    /// as it comes back to the front, once it's there, and not before.
    @Test func aPasswordThatArrivesLaterConnectsWhenVelaComesBack() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        #expect(session.stoppedAtLogin == .passwordMissing)

        // Still missing: nothing happens, and nothing more is said.
        let before = console(session).count
        app.connectNetworksWhosePasswordArrived()
        #expect(server.factory.transports.isEmpty)
        #expect(console(session).count == before)

        try app.keychain.setSecret("hunter2", account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        app.connectNetworksWhosePasswordArrived()
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(session.account == "doug")
        session.disconnect()
        try await waitUntil { session.connectionState == .disconnected }

        // Disconnected by you, it stays disconnected.
        app.keychain.deleteSecret(account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        session.connect()
        #expect(session.stoppedAtLogin == .passwordMissing)
        session.disconnect()
        try app.keychain.setSecret("hunter2", account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        app.connectNetworksWhosePasswordArrived()
        #expect(session.connectionState == .disconnected)
        #expect(server.factory.transports.count == 1)
    }

    /// Where passwords sync, one that arrives while Vela is open and in
    /// front connects its network by itself (#285).
    /// Until then, Vela says it's waiting for iCloud.
    @Test func aPasswordThatArrivesWhileVelaIsOpenConnects() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await app(server)
        app.passwordWatchInterval = .milliseconds(20)
        app.keychain.setSyncsSecrets(true)
        let config = libera()
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        #expect(session.stoppedAtLogin == .passwordNotHereYet)
        #expect(session.lastError == "Waiting for Libera.Chat's password from iCloud")

        // Looked for many times, and said once.
        try await Task.sleep(for: .milliseconds(200))
        #expect(server.factory.transports.isEmpty)
        #expect(console(session).filter { $0.hasPrefix("Vela doesn't have your password") }.count == 1)

        // As iCloud Keychain would bring it: nothing tells Vela.
        try app.keychain.setSecret("hunter2", account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        try await waitUntil { session.isConnected && session.buffer(named: "#vela")?.isJoined == true }
        #expect(session.account == "doug")
        #expect(session.stoppedAtLogin == nil)
        session.disconnect()
        try await waitUntil { session.connectionState == .disconnected }

        // Missing again, then disconnected by you: it stays disconnected.
        app.keychain.deleteSecret(account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        session.connect()
        #expect(session.stoppedAtLogin == .passwordNotHereYet)
        session.disconnect()
        try app.keychain.setSecret("hunter2", account: Keychain.account(networkID: config.id, purpose: .saslPassword))
        try await Task.sleep(for: .milliseconds(200))
        #expect(session.connectionState == .disconnected)
        #expect(server.factory.transports.count == 1)
    }

    /// A server password (a bouncer's, say) that isn't here stops it too,
    /// and a bouncer's networks, which log in with it.
    @Test func aMissingServerPasswordStopsABouncerAndItsNetworks() async throws {
        let server = ScriptedServer()
        let app = try await app(server)
        var bouncer = libera(.none, bouncer: .soju)
        bouncer.autoConnect = false
        app.addNetwork(bouncer, secrets: NetworkSecrets(serverPassword: "doug:hunter2"))
        var child = NetworkConfig(name: "Libera.Chat", host: "", nick: "doug", bouncerKind: .soju, parentNetworkID: bouncer.id, bouncerNetworkID: "1")
        child.autoConnect = false
        app.addNetwork(child, secrets: NetworkSecrets())
        #expect(app.networkStore.network(id: bouncer.id)?.hasServerPassword == true)
        // On a device the password hasn't reached.
        app.keychain.deleteSecret(account: Keychain.account(networkID: bouncer.id, purpose: .serverPassword))

        let parentSession = try #require(app.session(for: bouncer.id))
        let childSession = try #require(app.session(for: child.id))
        parentSession.connect()
        childSession.connect()
        #expect(parentSession.stoppedAtLogin == .passwordMissing)
        #expect(childSession.stoppedAtLogin == .passwordMissing)
        #expect(server.factory.transports.isEmpty)
        parentSession.disconnect()
        childSession.disconnect()
    }

    @Test func whatTheBubbleAndConsoleSay() {
        let refused = LoginRefusal(reason: "Invalid credentials", isOffered: true)
        #expect(refused.summary(network: "Libera.Chat") == "Libera.Chat didn't accept your login")
        #expect(refused.explanation(network: "Libera.Chat")
            == "Libera.Chat didn't accept your account and password, so Vela stopped connecting rather than join without logging you in. Correct them in Edit Network… and Vela connects again, or choose Reconnect to try again.")
        let certificate = LoginRefusal(reason: "", isOffered: true, usesCertificate: true)
        #expect(certificate.explanation(network: "OFTC").hasPrefix("OFTC didn't accept your client certificate"))
        let none = LoginRefusal(reason: "The server does not support SASL", isOffered: false)
        #expect(none.summary(network: "SmallNet") == "SmallNet doesn't offer logging in")
        #expect(none.explanation(network: "SmallNet").contains("Turn the login off in Edit Network…"))
        let missing = LoginRefusal.passwordMissing
        #expect(missing.summary(network: "Libera.Chat") == "Libera.Chat needs your password")
        #expect(missing.explanation(network: "Libera.Chat").contains("Enter it in Edit Network…"))
        // Quick Connect, should the keychain not keep a password just typed.
        let error = DiscoveryError(missing, network: "Libera.Chat")
        #expect(error == .passwordNotSaved(network: "Libera.Chat"))
        #expect(error.fix == .logIn, "shows the login to enter it again")
    }
}
