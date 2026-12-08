// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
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
        #expect(channels[0].link?.absoluteString == "ircs://irc.libera.chat:6697/%23swift-lang")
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

    // MARK: Joining

    @Test func joiningANetworkYouDontHaveAddsIt() async throws {
        let app = try app(networks: [NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "dougH", autoConnect: false)])
        app.start()
        await app.ready()
        let channel = DiscoveredChannel(name: "#swift", network: Self.hackint, users: 41, topic: "", source: .erkstats)
        #expect(app.discovery.preferredNick == "dougH")
        let id = try await app.discovery.join(channel)
        let added = try #require(app.networkStore.networks.first { $0.id == id })
        #expect(added.host == "irc.hackint.org")
        #expect(added.nick == "dougH")
        #expect(added.autoJoin.map(\.name) == ["#swift"])
        #expect(added.useTLS)
        app.session(for: id)?.disconnect()
    }

    @Test func aFirstNetworkNeedsANick() async throws {
        let app = try app()
        let channel = DiscoveredChannel(name: "#swift", network: Self.hackint, users: 41, topic: "", source: .erkstats)
        await #expect(throws: DiscoveryError.needsNick) { try await app.discovery.join(channel) }
    }
}
