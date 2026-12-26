// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// Find Channels and Discover: public information only (your networks'
/// lists and erkstats.info), filtered, with Hide and joining.
@MainActor
@Suite("Finding channels")
struct ChannelDiscoveryTests {
    private struct FakeSearch: ChannelSearchService {
        var results: [DiscoveredChannel]
        func searchChannels(_ query: String, limit: Int) async throws -> [DiscoveredChannel] {
            results.filter { ($0.name + $0.topic).lowercased().contains(query.lowercased()) }
        }
        func largestChannels(limit: Int) async throws -> [DiscoveredChannel] { Array(results.prefix(limit)) }
    }

    static let libera = DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat")
    static let hackint = DiscoveryNetwork(name: "hackint", host: "irc.hackint.org")

    private func app(networks: [NetworkConfig] = []) throws -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaDiscovery-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        for network in networks { store.upsert(network) }
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: store,
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        // The servers here answer at once: the wait is only for a runner
        // stalled for longer than Vela's own 20 seconds.
        app.discovery.defaultTimeout = .seconds(120)
        app.discovery.service = FakeSearch(results: [
            DiscoveredChannel(name: "#python", network: Self.libera, users: 1317, topic: "Anything Python", source: .erkstats),
            DiscoveredChannel(name: "#swift", network: Self.hackint, users: 41, topic: "[+nt] Server-side Swift", source: .erkstats),
            DiscoveredChannel(name: "#nsfw-pics", network: Self.hackint, users: 90, topic: "", source: .erkstats),
            DiscoveredChannel(name: "#tiny", network: Self.hackint, users: 1, topic: "swift talk", source: .erkstats),
        ])
        return app
    }

    // MARK: The filter

    @Test func adultChannelsAreFound() {
        #expect(ChannelSafety.isForAdults(name: "#nsfw-pics", topic: ""))
        #expect(ChannelSafety.isForAdults(name: "#chat", topic: "18+ only, be nice"))
        #expect(ChannelSafety.isForAdults(name: "#pornhub", topic: ""))
        #expect(!ChannelSafety.isForAdults(name: "#python", topic: "Anything Python is on-topic"))
        #expect(!ChannelSafety.isForAdults(name: "#essex", topic: "Sussex and Essex meetups"), "whole words, not pieces")
        #expect(!ChannelSafety.isForAdults(name: "##books", topic: "Philip K. Dick and friends"))
    }

    @Test func theFilterLeavesOutAdultsSmallAndHidden() throws {
        let app = try app()
        let channels = try #require(try? app.discovery.filtered(FakeSearch(results: []).results))
        #expect(channels.isEmpty)
        let sample = [
            DiscoveredChannel(name: "#ok", network: Self.libera, users: 10, topic: "", source: .erkstats),
            DiscoveredChannel(name: "#nsfw", network: Self.libera, users: 10, topic: "", source: .erkstats),
            DiscoveredChannel(name: "#two", network: Self.libera, users: 2, topic: "", source: .erkstats),
        ]
        #expect(app.discovery.filtered(sample).map(\.name) == ["#ok"], "three people at least, by default")
        app.settings[.discoverShowAdultChannels] = true
        app.settings[.discoverMinimumPeople] = 0
        #expect(app.discovery.filtered(sample).count == 3)
        app.discovery.hide(sample[0])
        #expect(app.settings[.discoverHiddenChannels] == ["irc.libera.chat/#ok"])
        #expect(app.discovery.filtered(sample).map(\.name) == ["#nsfw", "#two"])
        app.discovery.unhide("irc.libera.chat/#ok")
        #expect(app.discovery.filtered(sample).count == 3)
    }

    // MARK: erkstats.info

    @Test func erkstatsAnswersAreRead() throws {
        let json = """
        {"query":"swift","count":2,"results":[
          {"name":"#swift-lang","topic":"[+nt] The Swift language","users":50,"connect_uri":"ircs://irc.libera.chat:6697/#swift-lang",
           "network":{"slug":"libera","name":"Libera.Chat","server":"irc.libera.chat","port":6697,"tls":true,"website":"https://libera.chat"}},
          {"name":"#nonet","topic":"lost","users":3}
        ]}
        """
        let page = try JSONDecoder().decode(ErkstatsClient.Page<ErkstatsClient.SearchResult>.self, from: Data(json.utf8))
        let channels = page.results.compactMap(\.channel)
        #expect(channels.count == 1, "a result without its network is dropped")
        #expect(channels[0].name == "#swift-lang")
        #expect(channels[0].topic == "The Swift language")
        #expect(channels[0].network == DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat", port: 6697, tls: true, website: URL(string: "https://libera.chat"), slug: "libera"))
        #expect(channels[0].joinLink?.url.absoluteString == "https://velairc.app/join/?server=irc.libera.chat&channel=%23swift-lang")
    }

    @Test func otherNetworksLeaveOutYoursAndFollowTheSetting() async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug", autoConnect: false)])
        app.start()
        await app.ready()
        let found = try await app.discovery.searchOtherNetworks("swift")
        #expect(found.map(\.name) == ["#swift"], "#tiny has too few people")
        let python = try await app.discovery.searchOtherNetworks("python")
        #expect(python.isEmpty, "Libera.Chat is yours: its own list answers")
        #expect(try await app.discovery.searchOtherNetworks("python", includingYours: true).map(\.name) == ["#python"])
        app.settings[.discoverOtherNetworks] = false
        #expect(try await app.discovery.searchOtherNetworks("swift").isEmpty)
    }

    @Test func topicsMergeTheirWords() async throws {
        let app = try app()
        let topic = DiscoveryTopic(id: "t", title: "T", symbol: "star", terms: ["python", "swift"])
        let channels = try await app.discovery.channels(about: topic)
        #expect(channels.map(\.name) == ["#python", "#swift"])
    }

    /// What erkstats.info answered before is there without asking, as its
    /// searches show it (for Discover to show at once): nothing until it
    /// has answered, and the filter as it is now.
    @Test func earlierAnswersAreKnownWithoutAsking() async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug", autoConnect: false)])
        app.start()
        await app.ready()
        let discovery = app.discovery
        let topic = DiscoveryTopic(id: "t", title: "T", symbol: "star", terms: ["python", "swift"])
        #expect(discovery.knownLargestChannels() == nil)
        #expect(discovery.knownSearch("swift") == nil)
        #expect(discovery.knownChannels(about: topic) == nil)

        let largest = try await discovery.largestChannels()
        let swift = try await discovery.searchOtherNetworks("swift")
        #expect(discovery.knownLargestChannels()?.channels == largest)
        #expect(discovery.knownLargestChannels()?.isFresh == true)
        #expect(discovery.knownSearch(" Swift ")?.channels == swift, "as the search reads what's typed")
        #expect(discovery.knownSearch("python") == nil, "not asked yet")
        // One of the topic's words is known: not the topic.
        #expect(discovery.knownChannels(about: topic) == nil)

        let channels = try await discovery.channels(about: topic)
        #expect(discovery.knownChannels(about: topic)?.channels == channels)
        // Libera.Chat is yours: its #python shows only in the topic, which
        // includes your networks.
        #expect(discovery.knownSearch("python")?.channels.isEmpty == true)

        discovery.hide(swift[0])
        #expect(discovery.knownSearch("swift")?.channels.isEmpty == true)
        #expect(discovery.knownLargestChannels()?.channels.contains(swift[0]) == false)
        app.settings[.discoverOtherNetworks] = false
        #expect(discovery.knownLargestChannels() == nil)
    }

    // MARK: Your networks

    @Test func yourNetworksAreRecognizedByName() async throws {
        let app = try app(networks: [NetworkConfig(name: "My Libera", host: "bouncer.example", nick: "doug", autoConnect: false)])
        app.start()
        await app.ready()
        let session = try #require(app.sessions.first)
        #expect(app.discovery.session(for: Self.libera) == nil)
        var support = ISupport()
        support.apply(["NETWORK=Libera.Chat"])
        session.isupport = support
        #expect(app.discovery.session(for: Self.libera) === session, "a bouncer passes on the network's name")
        #expect(app.discovery.session(for: DiscoveryNetwork(name: "Elsewhere", host: "BOUNCER.example")) === session, "or by address")
    }

    @Test func yourListsAreSearchedOnTheDevice() async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug", autoConnect: false)])
        app.start()
        await app.ready()
        let session = try #require(app.sessions.first)
        session.connectionState = .connected
        let list = app.discovery.loadList(for: session)
        for _ in 0..<100 where session.channelListRequests.isEmpty { await Task.yield() }
        for line in [
            ":irc.test 322 doug #swift-lang 50 :The Swift language",
            ":irc.test 322 doug #ios 288 :iOS: Swift, UIKit",
            ":irc.test 322 doug #python 1317 :Python",
            ":irc.test 323 doug :End",
        ] { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
        for _ in 0..<100 where list.isLoading { await Task.yield() }
        #expect(list.channels.map(\.name) == ["#python", "#ios", "#swift-lang"], "busiest first")
        let found = app.discovery.searchLists("swift")
        #expect(found.map(\.name) == ["#swift-lang", "#ios"], "names first, then topics")
        #expect(found.first?.source == .network(session.id))
        #expect(app.discovery.loadList(for: session) === list)
        #expect(session.channelListRequests.isEmpty, "a fresh list isn't asked for again")
    }

    // MARK: Joining a network you don't have (Quick Connect)

    static let swift = DiscoveredChannel(name: "#swift", network: hackint, users: 41, topic: "", source: .erkstats)

    /// The SASL password saved for `networkID`, in the tests' in-memory
    /// Keychain.
    private func savedPassword(_ app: AppModel, _ networkID: UUID) -> String? {
        app.keychain.secret(account: Keychain.account(networkID: networkID, purpose: .saslPassword))
    }

    /// An app whose new networks connect to `server` instead of the
    /// network, with Libera.Chat already added (offline) for its nick.
    private func joiningApp(_ server: ScriptedServer) async throws -> AppModel {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "dougH", autoConnect: false)])
        app.start()
        await app.ready()
        app.transportFactory = server.factory.makeTransport
        return app
    }

    @Test func joiningANetworkYouDontHaveAddsItWaitsAndOpensTheChannel() async throws {
        let server = ScriptedServer()
        let app = try await joiningApp(server)
        #expect(app.discovery.preferredNick == "dougH")
        var steps: [ChannelDiscovery.JoinStep] = []
        let buffer = try await app.discovery.join(Self.swift) { steps.append($0) }
        #expect(buffer.name == "#swift")
        #expect(buffer.isJoined)
        #expect(app.selectedBufferID == buffer.id, "the channel opens, not the network's console")
        #expect(steps == [.connecting, .joining])
        let added = try #require(app.networkStore.networks.first { $0.id == buffer.id.networkID })
        // Vela's own values for a network it knows.
        #expect(added.name == "hackint")
        #expect(added.host == "irc.hackint.org")
        #expect(added.port == 6697)
        #expect(added.useTLS)
        #expect(added.nick == "dougH")
        #expect(added.autoJoin.map(\.name) == ["#swift"])
        #expect(server.sent.contains("JOIN #swift"))
        app.session(for: added.id)?.disconnect()
    }

    @Test func aChannelOnANetworkYouHaveIsJoinedAndOpened() async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "dougH", autoConnect: false)])
        app.start()
        await app.ready()
        let session = try #require(app.sessions.first)
        session.connectionState = .connected
        let python = DiscoveredChannel(name: "#python", network: Self.libera, users: 1317, topic: "", source: .erkstats)
        let buffer = try await app.discovery.join(python)
        #expect(app.selectedBufferID == buffer.id)
        #expect(app.sessions.count == 1, "no network added")
        session.connectionState = .disconnected
    }

    @Test func aFirstNetworkNeedsANick() async throws {
        let app = try app()
        await #expect(throws: DiscoveryError.needsNick) { try await app.discovery.join(Self.swift) }
        await #expect(throws: DiscoveryError.invalidNick("Nicknames can't start with a digit or - # & : $")) {
            try await app.discovery.join(Self.swift, nick: "9lives")
        }
        #expect(app.sessions.isEmpty, "nothing added")
    }

    @Test func aNickInUseSaysSoAndTryAgainTakesAnother() async throws {
        let server = ScriptedServer(nicksInUse: ["dougH"])
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.nickInUse(nick: "dougH", network: "hackint")) {
            try await app.discovery.join(Self.swift)
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        #expect(app.networkStore.networks.contains { $0.id == session.id }, "the network stays")
        try await waitUntil { session.connectionState == .disconnected }
        #expect(app.selectedBufferID?.networkID != session.id, "nothing of it opened")

        let buffer = try await app.discovery.retryJoin(Self.swift, on: session.id, nick: "dougH2")
        #expect(buffer.isJoined)
        #expect(session.config.nick == "dougH2")
        #expect(app.networkStore.networks.first { $0.id == session.id }?.nick == "dougH2", "saved")
        #expect(app.selectedBufferID == buffer.id)
        session.disconnect()
    }

    @Test func aNickTheNetworkDoesntAllow() async throws {
        let server = ScriptedServer(nicksInUse: [], nicksNotAllowed: ["dougH"])
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.nickNotAllowed(nick: "dougH", network: "hackint")) {
            try await app.discovery.join(Self.swift)
        }
    }

    @Test(arguments: [
        ("477", DiscoveryError.needsRegisteredNick(channel: "#swift", network: "hackint"), DiscoveryError.Fix.registerNick),
        ("474", .banned(channel: "#swift", network: "hackint"), .askTheChannel),
        ("473", .inviteOnly(channel: "#swift", network: "hackint"), .askTheChannel),
        ("475", .needsKey(channel: "#swift", network: "hackint"), .askTheChannel),
        ("471", .channelFull(channel: "#swift", network: "hackint"), .tryAgain),
    ])
    func aChannelThatTurnsYouAwaySaysWhy(_ numeric: String, _ expected: DiscoveryError, _ fix: DiscoveryError.Fix) async throws {
        let server = ScriptedServer(joinReply: { channel in [":irc.test \(numeric) dougH \(channel) :Cannot join channel"] })
        let app = try await joiningApp(server)
        await #expect(throws: expected) { try await app.discovery.join(Self.swift) }
        #expect(expected.fix == fix)
        #expect(expected.errorDescription?.isEmpty == false)
        #expect(expected.recoverySuggestion?.isEmpty == false)
        // Still connected: registering a nick, say, happens there.
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        #expect(session.isConnected)
        session.disconnect()
    }

    @Test func aForwardOpensTheChannelTheServerSentYouTo() async throws {
        let server = ScriptedServer(joinReply: { channel in
            [":irc.test 470 dougH \(channel) ##swift-overflow :Forwarding to another channel",
             ":dougH!d@host JOIN ##swift-overflow", ":irc.test 366 dougH ##swift-overflow :End"]
        })
        let app = try await joiningApp(server)
        let buffer = try await app.discovery.join(Self.swift)
        #expect(buffer.name == "##swift-overflow")
        #expect(app.selectedBufferID == buffer.id)
        app.session(for: buffer.id.networkID)?.disconnect()
    }

    @Test func noAnswerTimesOut() async throws {
        let server = ScriptedServer(registers: false)
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.timedOut(network: "hackint")) {
            try await app.discovery.join(Self.swift, timeout: .milliseconds(400))
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        try await waitUntil { session.connectionState == .disconnected }
        #expect(app.networkStore.networks.contains { $0.id == session.id }, "the network stays")
    }

    @Test(arguments: [
        (IRCTransportError.connectionFailed("Host not found"), DiscoveryError.cannotConnect(network: "hackint", reason: "Host not found")),
        (.connectionFailed("TLS error: bad record"), .secureConnectionFailed(network: "hackint", reason: "TLS error: bad record")),
        (.certificateRejected("self-signed certificate"),
         .secureConnectionFailed(network: "hackint", reason: "The server's TLS certificate was rejected: self-signed certificate")),
    ])
    func aConnectionThatFailsSaysWhy(_ failure: IRCTransportError, _ expected: DiscoveryError) async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "dougH", autoConnect: false)])
        app.start()
        await app.ready()
        app.transportFactory = { _ in MockTransport(openError: failure) }
        await #expect(throws: expected) { try await app.discovery.join(Self.swift) }
        #expect(expected.fix == .editNetwork)
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        // It stopped trying on its own: Try Again connects.
        #expect(session.connectionState == .disconnected)
        #expect(!session.isAwaitingConnection)
    }

    // MARK: irc:// links: a key, the network alone, without encryption

    /// An irc:// link's key: joined with, and kept where the network editor
    /// keeps a channel's key, for reconnecting and Try Again.
    @Test func aKeyIsJoinedWithAndKept() async throws {
        let server = ScriptedServer()
        let app = try await joiningApp(server)
        let buffer = try await app.discovery.join(Self.swift, key: "hunter2")
        #expect(buffer.isJoined)
        #expect(server.sent.contains("JOIN #swift hunter2"))
        let added = try #require(app.networkStore.networks.first { $0.id == buffer.id.networkID })
        #expect(added.autoJoin == [AutoJoinChannel(name: "#swift", hasKey: true)])
        #expect(app.keychain.secret(account: Keychain.channelKeyAccount(networkID: added.id, channel: "#swift")) == "hunter2")
        app.session(for: added.id)?.disconnect()
    }

    /// An ircs:// link to a network alone: added, connected, nothing joined.
    @Test func connectingWithoutAChannel() async throws {
        let server = ScriptedServer()
        let app = try await joiningApp(server)
        var steps: [ChannelDiscovery.JoinStep] = []
        let session = try await app.discovery.connect(to: DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 7000)) { steps.append($0) }
        #expect(session.isConnected)
        #expect(steps == [.connecting])
        #expect(session.config.host == "irc.example.org")
        #expect(session.config.port == 7000)
        #expect(session.config.useTLS)
        #expect(session.config.autoJoin.isEmpty)
        #expect(!server.sent.contains { $0.hasPrefix("JOIN") })
        // A network you have: as it is.
        #expect(try await app.discovery.connect(to: DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org")) === session)
        session.disconnect()
    }

    /// Whether each connection was with TLS, in order.
    private final class ConnectionLog: Sendable {
        let tls = Mutex<[Bool]>([])
        var all: [Bool] { tls.withLock { $0 } }
    }

    /// An app whose TLS connections are refused, and whose plain ones reach
    /// `server`; `connections` records each one's TLS.
    private func plainOnlyApp(_ server: ScriptedServer, connections: ConnectionLog) async throws -> AppModel {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "dougH", autoConnect: false)])
        app.start()
        await app.ready()
        let makePlain = server.factory.makeTransport
        app.transportFactory = { config in
            connections.tls.withLock { $0.append(config.useTLS) }
            return config.useTLS ? MockTransport(openError: IRCTransportError.connectionFailed("Connection refused")) : makePlain(config)
        }
        return app
    }

    private static let example = DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org")
    private static let examplePlain = DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 6667, tls: false)

    /// Connect Without Encryption: Try Again at the link's plain address,
    /// saved in the network, after the secure connection failed. Nothing
    /// connects without TLS before.
    @Test func joiningWithoutEncryptionAfterTheSecureConnectionFailed() async throws {
        let server = ScriptedServer()
        let connections = ConnectionLog()
        let app = try await plainOnlyApp(server, connections: connections)
        let channel = DiscoveredChannel(name: "#x", network: Self.example, topic: "", source: .link)
        do {
            _ = try await app.discovery.join(channel)
            Issue.record("joined over TLS")
        } catch let error as DiscoveryError {
            #expect(error == .cannotConnect(network: "irc.example.org", reason: "Connection refused"))
            #expect(error.withoutSecureConnection == .noSecureConnection(network: "irc.example.org", reason: "Connection refused"))
            #expect(error.withoutSecureConnection?.fix == .connectWithoutEncryption)
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.example.org" })
        #expect(!connections.all.isEmpty && connections.all.allSatisfy { $0 }, "TLS only, until asked")

        let buffer = try await app.discovery.retryJoin(channel, on: session.id, nick: "dougH", address: Self.examplePlain)
        #expect(buffer.isJoined)
        #expect(session.config.useTLS == false)
        #expect(session.config.port == 6667)
        #expect(app.networkStore.networks.first { $0.id == session.id }?.useTLS == false, "saved")
        #expect(connections.all.last == false)
        session.disconnect()
    }

    /// The same for the network alone.
    @Test func connectingWithoutEncryptionAfterTheSecureConnectionFailed() async throws {
        let server = ScriptedServer()
        let connections = ConnectionLog()
        let app = try await plainOnlyApp(server, connections: connections)
        await #expect(throws: DiscoveryError.cannotConnect(network: "irc.example.org", reason: "Connection refused")) {
            try await app.discovery.connect(to: Self.example)
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.example.org" })
        #expect(!connections.all.isEmpty && connections.all.allSatisfy { $0 })
        let connected = try await app.discovery.retryConnect(on: session.id, nick: "dougH", address: Self.examplePlain)
        #expect(connected === session)
        #expect(session.isConnected)
        #expect(session.config.useTLS == false)
        session.disconnect()
    }

    /// Only failures to connect become "no secure connection": not a
    /// nickname, a login or a channel's answer.
    @Test func whatCountsAsNoSecureConnection() {
        #expect(DiscoveryError.timedOut(network: "x").withoutSecureConnection == .noSecureConnection(network: "x", reason: "it didn't answer in time"))
        #expect(DiscoveryError.secureConnectionFailed(network: "x", reason: "TLS error: bad record").withoutSecureConnection != nil)
        #expect(DiscoveryError.nickInUse(nick: "a", network: "x").withoutSecureConnection == nil)
        #expect(DiscoveryError.loginFailed(network: "x").withoutSecureConnection == nil)
        #expect(DiscoveryError.needsKey(channel: "#a", network: "x").withoutSecureConnection == nil)
        let problem = DiscoveryError.noSecureConnection(network: "irc.example.org", reason: "Connection refused")
        #expect(problem.errorDescription == "Vela couldn't make a secure connection to irc.example.org: Connection refused.")
        #expect(problem.recoverySuggestion == "The link doesn't ask for encryption (it starts with irc://), so irc.example.org may not offer it.")
    }

    @Test func demoModeConnectsWithoutAChannel() async throws {
        let app = AppModel.demo(networks: false)
        await app.ready()
        app.actionClock = ActionClock(now: { .zero }, sleep: { _ in })
        var steps: [ChannelDiscovery.JoinStep] = []
        let session = try await app.discovery.connect(to: DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org"), nick: "visitor") { steps.append($0) }
        #expect(steps == [.connecting])
        #expect(session.isConnected)
        #expect(session.displayName == "irc.example.org")
        #expect(app.networkStore.networks.isEmpty, "never saved")
    }

    @Test func demoModeAddsTheDemoNetworkAndNeverConnects() async throws {
        let app = AppModel.demo(networks: false)
        await app.ready()
        app.actionClock = ActionClock(now: { .zero }, sleep: { _ in })
        #expect(app.discovery.preferredNick == "doug", "the demo's nick, never the account's name")
        let python = try #require(ChannelDiscovery.demoChannel("#python"))
        var steps: [ChannelDiscovery.JoinStep] = []
        let buffer = try await app.discovery.join(python, nick: "visitor") { steps.append($0) }
        #expect(steps == [.connecting, .joining])
        #expect(buffer.name == "#python")
        #expect(buffer.isJoined)
        #expect(buffer.memberCount > 3)
        #expect(app.selectedBufferID == buffer.id)
        let session = try #require(app.session(for: buffer.id.networkID))
        #expect(session.displayName == "Libera.Chat")
        #expect(session.buffer(named: "#vela") != nil, "with the demo's content")
        #expect(app.networkStore.networks.isEmpty, "never saved")
        // Another channel there: joined on the network now added.
        let linux = try #require(ChannelDiscovery.demoChannel("Libera.Chat/#linux"))
        #expect(try await app.discovery.join(linux).name == "#linux")
        #expect(app.sessions.count == 1)
    }

    // MARK: Logging in (Quick Connect's "I have an account")

    @Test func aLoginLogsInAsItConnectsAndKeepsThePasswordInTheKeychain() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await joiningApp(server)
        let login = ChannelDiscovery.Login(account: "doug", password: "hunter2")
        let buffer = try await app.discovery.join(Self.swift, login: login)
        #expect(buffer.isJoined)
        #expect(app.selectedBufferID == buffer.id, "the channel opens")
        let sent = server.sent
        #expect(sent.contains { $0.hasPrefix("CAP REQ") && $0.contains("sasl") })
        let authenticate = try #require(sent.firstIndex(of: "AUTHENTICATE PLAIN"))
        #expect(sent[authenticate + 1] == "AUTHENTICATE \(ScriptedServer.plainPayload(account: "doug", password: "hunter2"))")
        let capEnd = try #require(sent.firstIndex(of: "CAP END"))
        #expect(capEnd > authenticate, "logged in before registering")
        #expect(sent.contains("JOIN #swift"))
        let session = try #require(app.session(for: buffer.id.networkID))
        #expect(session.account == "doug")
        // Saved as the network editor saves SASL PLAIN.
        let added = try #require(app.networkStore.networks.first { $0.id == session.id })
        #expect(added.saslKind == .plain)
        #expect(added.saslAccount == "doug")
        #expect(savedPassword(app, session.id) == "hunter2")
        #expect(app.secrets(for: session.id) == NetworkSecrets(saslPassword: "hunter2"))
        // The password is never in networks.json.
        let file = try String(contentsOf: app.networkStore.fileURL, encoding: .utf8)
        #expect(file.contains("\"doug\""))
        #expect(!file.contains("hunter2"))
        #expect(app.clientConfig(for: session).saslRequired, "later connections stop at a refused login, as any network's with a login do")
        // Nor in a log or a test's failure.
        var dumped = ""
        dump(login, to: &dumped)
        for text in [String(describing: login), String(reflecting: login), dumped] {
            #expect(!text.contains("hunter2") && text.contains("doug"), "\(text)")
        }
        session.disconnect()
    }

    @Test func anEmptyAccountLogsInAsTheNickname() async throws {
        let server = ScriptedServer(accounts: ["dougH": "hunter2"])
        let app = try await joiningApp(server)
        let buffer = try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: " ", password: "hunter2"))
        #expect(server.sent.contains("AUTHENTICATE \(ScriptedServer.plainPayload(account: "dougH", password: "hunter2"))"))
        let added = try #require(app.networkStore.networks.first { $0.id == buffer.id.networkID })
        #expect(added.saslKind == .plain)
        #expect(added.saslAccount == nil, "the nickname, as the network editor leaves it")
        app.session(for: added.id)?.disconnect()
    }

    @Test func noLoginMeansNoSASL() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await joiningApp(server)
        // An empty password is no login, whatever the account says.
        let buffer = try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: ""))
        #expect(buffer.isJoined)
        #expect(!server.sent.contains { $0.hasPrefix("AUTHENTICATE") })
        let added = try #require(app.networkStore.networks.first { $0.id == buffer.id.networkID })
        #expect(added.saslKind == SASLKind.none)
        #expect(added.saslAccount == nil)
        #expect(savedPassword(app, added.id) == nil)
        app.session(for: added.id)?.disconnect()
    }

    @Test func aLoginTheNetworkTurnsDownSaysSoAndTryAgainTakesAnother() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"])
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.loginFailed(network: "hackint")) {
            try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: "hunter3"))
        }
        let error = DiscoveryError.loginFailed(network: "hackint")
        #expect(error.errorDescription == "hackint didn't accept that account and password.")
        #expect(error.recoverySuggestion?.isEmpty == false)
        #expect(error.fix == .logIn)
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        try await waitUntil { session.connectionState == .disconnected }
        // It stopped at the login: never registered or joined without it.
        #expect(!server.sent.contains("CAP END"))
        #expect(!server.sent.contains { $0.hasPrefix("JOIN") })
        #expect(!session.isAwaitingConnection, "and stopped trying")
        #expect(app.networkStore.networks.contains { $0.id == session.id }, "the network stays")
        #expect(savedPassword(app, session.id) == "hunter3", "saved as typed, to correct")

        let buffer = try await app.discovery.retryJoin(
            Self.swift, on: session.id, nick: "dougH", login: ChannelDiscovery.Login(account: "doug", password: "hunter2")
        )
        #expect(buffer.isJoined)
        #expect(app.selectedBufferID == buffer.id)
        #expect(session.account == "doug")
        #expect(savedPassword(app, session.id) == "hunter2", "the corrected password replaces it")
        #expect(app.networkStore.networks.first { $0.id == session.id }?.saslAccount == "doug")
        session.disconnect()
    }

    @Test func aNetworkThatClosesTheConnectionOnAWrongLoginSaysSo() async throws {
        let server = ScriptedServer(accounts: ["doug": "hunter2"], closesOnFailedLogin: true)
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.loginFailed(network: "hackint")) {
            try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: "wrong"))
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        try await waitUntil { session.connectionState == .disconnected }
        #expect(!session.isAwaitingConnection)
    }

    @Test func aNetworkWithoutLoginsSaysSoAndTryAgainJoinsWithout() async throws {
        let server = ScriptedServer()
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.loginUnavailable(network: "hackint")) {
            try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: "hunter2"))
        }
        #expect(DiscoveryError.loginUnavailable(network: "hackint").fix == .logIn)
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        try await waitUntil { session.connectionState == .disconnected }

        // Try Again with the password cleared: no login from now on.
        let buffer = try await app.discovery.retryJoin(Self.swift, on: session.id, nick: "dougH", login: .noAccount)
        #expect(buffer.isJoined)
        #expect(session.config.saslKind == SASLKind.none)
        #expect(app.networkStore.networks.first { $0.id == session.id }?.saslKind == SASLKind.none)
        #expect(savedPassword(app, session.id) == nil, "the password goes from the Keychain")
        session.disconnect()
    }

    @Test func aDisconnectIsTakenWithItsReasonAllAtOnce() async throws {
        // A connection ends with two events back to back: its state, then
        // its reason. Seen disconnected in between, a Try Again connected
        // and the old reason landed on the new connection, as a failure to
        // connect rather than the login it was (CI, 2026-12-11).
        let server = ScriptedServer()
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.loginUnavailable(network: "hackint")) {
            try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: "hunter2"))
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        try await waitUntil { session.connectionState == .disconnected }
        let refusal = try #require(session.stoppedAtLogin)
        #expect(!refusal.isOffered)
        #expect(session.lastError == "hackint doesn't offer logging in", "the reason came with the state")

        // The state alone no longer says disconnected; its reason does.
        session.handle(.stateChanged(.connecting))
        session.handle(.stateChanged(.disconnected))
        #expect(session.connectionState == .connecting)
        session.handle(.disconnected(reason: "Connection reset"))
        #expect(session.connectionState == .disconnected)
        #expect(session.lastError == "hackint doesn't offer logging in", "still stopped at the login")
        session.disconnect()
    }

    @Test func tryAgainWithoutANewLoginKeepsTheOne() async throws {
        // Turned away by the channel, not the login: Try Again keeps it.
        let server = ScriptedServer(accounts: ["doug": "hunter2"], joinReply: { channel in [":irc.test 471 dougH \(channel) :Cannot join channel (+l)"] })
        let app = try await joiningApp(server)
        await #expect(throws: DiscoveryError.channelFull(channel: "#swift", network: "hackint")) {
            try await app.discovery.join(Self.swift, login: ChannelDiscovery.Login(account: "doug", password: "hunter2"))
        }
        let session = try #require(app.sessions.first { $0.config.host == "irc.hackint.org" })
        #expect(session.account == "doug")
        await #expect(throws: DiscoveryError.channelFull(channel: "#swift", network: "hackint")) {
            try await app.discovery.retryJoin(Self.swift, on: session.id, nick: "dougH")
        }
        #expect(session.config.saslKind == .plain)
        #expect(savedPassword(app, session.id) == "hunter2")
        // The same login again changes nothing either.
        await #expect(throws: DiscoveryError.channelFull(channel: "#swift", network: "hackint")) {
            try await app.discovery.retryJoin(Self.swift, on: session.id, nick: "dougH", login: ChannelDiscovery.Login(account: "doug", password: "hunter2"))
        }
        #expect(session.isConnected, "no reconnecting for nothing")
        #expect(server.sent.filter { $0 == "AUTHENTICATE PLAIN" }.count == 1)
        session.disconnect()
    }

    @Test func demoModeSaysItLoggedInAndKeepsNoPassword() async throws {
        let app = AppModel.demo(networks: false)
        await app.ready()
        app.actionClock = ActionClock(now: { .zero }, sleep: { _ in })
        let python = try #require(ChannelDiscovery.demoChannel("#python"))
        let buffer = try await app.discovery.join(python, nick: "visitor", login: ChannelDiscovery.Login(account: "visitor", password: "secret"))
        #expect(buffer.isJoined)
        let session = try #require(app.session(for: buffer.id.networkID))
        #expect(session.serverBuffer.lines.contains { $0.text.contains("Authenticated as visitor") })
        #expect(!session.serverBuffer.lines.contains { $0.text.contains("secret") })
        #expect(app.networkStore.networks.isEmpty, "never saved")
    }

    // MARK: Known networks

    @Test func knownNetworksSayHowTheyLogIn() {
        func login(_ host: String) -> KnownNetwork.AccountLogin? { KnownNetworks.network(forHosts: [host])?.accountLogin }
        #expect(login("irc.hackint.org") == .required)
        #expect(login("irc.libera.chat") == .expected)
        #expect(login("irc.ergo.chat") == .expected)
        #expect(login("testnet.ergo.chat") == .expected)
        #expect(login("irc.rizon.net") == .optional)
        #expect(login("irc.oftc.net") == .unavailable, "no SASL")
        #expect(login("irc.efnet.org") == .unavailable, "no accounts")
        #expect(KnownNetworks.accountLogin(for: DiscoveryNetwork(name: "SmallNet", host: "irc.small.example")) == .optional)
    }

    @Test func aKnownNetworkIsAddedWithVelasValues() {
        let app = AppModel.demo(networks: false)
        // erkstats.info gave another port and no TLS: Vela's own win, its
        // count of people stays.
        let fromErkstats = DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat", port: 6667, tls: false, slug: "libera", people: 30_000)
        let channel = DiscoveredChannel(name: "#python", network: fromErkstats, topic: "", source: .erkstats)
        let added = app.discovery.networkToAdd(for: channel)
        #expect(added.port == 6697)
        #expect(added.tls)
        #expect(added.website?.absoluteString == "https://libera.chat")
        #expect(added.slug == "libera")
        #expect(added.people == 30_000)
        // One Vela doesn't know: as erkstats.info gave it.
        let other = DiscoveryNetwork(name: "SmallNet", host: "irc.small.example", port: 6697, tls: true, website: URL(string: "https://small.example"))
        #expect(app.discovery.networkToAdd(for: DiscoveredChannel(name: "#a", network: other, topic: "", source: .erkstats)) == other)
    }
}

/// A server for joining tests, over `MockTransport`: registers (unless
/// told not to), answers NICK for nicks in use or not allowed, logs in
/// with SASL PLAIN when it has `accounts`, and answers JOIN as `joinReply`
/// says (by default, it lets you in).
///
/// Like a real server, it welcomes a connection (001) only once it has
/// had a nick it took, USER and CAP END, in whatever order they come.
/// Vela can send CAP END before NICK: it reads the CAP answers while it's
/// still sending NICK and USER. Welcoming on CAP END alone registered it
/// before a nick it then turned away, and Vela, registered, ignored the 432.
final class ScriptedServer: Sendable {
    private final class State: Sendable {
        /// The nick the server accepted last.
        let nick = Mutex("*")
        let log = Mutex<[String]>([])
    }

    /// What one connection's registration has had so far.
    private struct Registration {
        var hasNick = false
        var hasUser = false
        var hasCapEnd = false
        var welcomed = false

        /// Notes one more piece; true when it completes registration.
        mutating func note(_ piece: WritableKeyPath<Registration, Bool>) -> Bool {
            self[keyPath: piece] = true
            guard hasNick, hasUser, hasCapEnd, !welcomed else { return false }
            welcomed = true
            return true
        }
    }

    /// SASL PLAIN's payload: "authzid NUL authcid NUL password", base64.
    static func plainPayload(account: String, password: String) -> String {
        Data("\(account)\0\(account)\0\(password)".utf8).base64EncodedString()
    }

    let factory: MockTransportFactory
    private let state: State

    /// - Parameters:
    ///   - accounts: The accounts SASL PLAIN logs in to (name: password);
    ///     nil for a server without SASL.
    ///   - closesOnFailedLogin: A wrong password closes the connection
    ///     (ERROR), rather than answering 904.
    init(
        nicksInUse: Set<String> = [],
        nicksNotAllowed: Set<String> = [],
        registers: Bool = true,
        accounts: [String: String]? = nil,
        closesOnFailedLogin: Bool = false,
        joinReply: (@Sendable (String) -> [String])? = nil
    ) {
        let state = State()
        self.state = state
        let nick: @Sendable () -> String = { state.nick.withLock { $0 } }
        let welcome: @Sendable () -> [String] = {
            guard registers else { return [] }
            let current = nick()
            return [":irc.test 001 \(current) :Welcome", ":irc.test 005 \(current) CHANTYPES=# PREFIX=(ov)@+ :are supported"]
        }
        factory = MockTransportFactory { transport, _ in
            let registration = Mutex(Registration())
            let completes: @Sendable (WritableKeyPath<Registration, Bool>) -> Bool = { piece in
                registration.withLock { $0.note(piece) }
            }
            transport.setResponder { [weak transport] line in
                state.log.withLock { $0.append(line) }
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time" + (accounts == nil ? "" : " sasl=PLAIN,EXTERNAL")] }
                if line.hasPrefix("CAP REQ") { return [":irc.test CAP * ACK :\(line.components(separatedBy: ":").last ?? "")"] }
                if line == "AUTHENTICATE PLAIN" { return ["AUTHENTICATE +"] }
                if line.hasPrefix("AUTHENTICATE "), let accounts {
                    let payload = Data(base64Encoded: String(line.dropFirst("AUTHENTICATE ".count))) ?? Data()
                    let parts = String(decoding: payload, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
                    if parts.count == 3, let password = accounts[parts[1]], password == parts[2] {
                        return [":irc.test 900 \(nick()) \(nick())!d@host \(parts[1]) :You are now logged in as \(parts[1])",
                                ":irc.test 903 \(nick()) :SASL authentication successful"]
                    }
                    if closesOnFailedLogin {
                        transport?.receive("ERROR :Closing Link: host (SASL authentication failed)")
                        transport?.finish()
                        return []
                    }
                    return [":irc.test 904 \(nick()) :SASL authentication failed"]
                }
                if line.hasPrefix("NICK ") {
                    let wanted = String(line.dropFirst(5))
                    if nicksInUse.contains(wanted) { return [":irc.test 433 * \(wanted) :Nickname is already in use"] }
                    if nicksNotAllowed.contains(wanted) { return [":irc.test 432 * \(wanted) :Erroneous Nickname"] }
                    state.nick.withLock { $0 = wanted }
                    return completes(\.hasNick) ? welcome() : []
                }
                if line.hasPrefix("USER ") { return completes(\.hasUser) ? welcome() : [] }
                if line == "CAP END" { return completes(\.hasCapEnd) ? welcome() : [] }
                if line.hasPrefix("JOIN ") {
                    let channel = String(line.dropFirst(5).split(separator: " ").first ?? "")
                    if let joinReply { return joinReply(channel) }
                    let current = nick()
                    return [":\(current)!d@host JOIN \(channel)", ":irc.test 353 \(current) = \(channel) :\(current) @alice", ":irc.test 366 \(current) \(channel) :End"]
                }
                return []
            }
        }
    }

    /// Every line Vela sent, across connections.
    var sent: [String] { state.log.withLock { $0 } }
}
