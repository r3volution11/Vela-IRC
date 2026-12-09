// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Synchronization
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

private struct WaitedTooLong: Error {}

/// Waits for `condition`, counting only time this test could run
/// (`RunningDeadline`).
@MainActor
private func waitUntil(timeout: Duration = .seconds(10), _ condition: () -> Bool) async throws {
    guard await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20), until: condition) else {
        throw WaitedTooLong()
    }
}

/// erkstats.info's stand-in that counts what it's asked, answering from
/// demo mode's sample.
final class CountingChannelSearch: ChannelSearchService {
    private let log = Mutex<[String]>([])
    private let sample = DemoChannelSearch()

    var calls: [String] { log.withLock { $0 } }

    func searchChannels(_ query: String, limit: Int) async throws -> [DiscoveredChannel] {
        log.withLock { $0.append("search \(query)") }
        return try await sample.searchChannels(query, limit: limit)
    }

    func largestChannels(limit: Int) async throws -> [DiscoveredChannel] {
        log.withLock { $0.append("largest") }
        return try await sample.largestChannels(limit: limit)
    }
}

/// Quick Connect's words, and the welcome screen's search asking nothing
/// until you do.
@MainActor
@Suite("Quick Connect and the welcome screen's search")
struct QuickConnectTextTests {
    /// EFnet: encrypted, but its certificate can't be verified, and the
    /// sheet says so; the network editor's preset accepts it too.
    @Test func efnetSaysItsCertificateCantBeVerified() throws {
        let efnet = try #require(KnownNetworks.network(forHosts: ["irc.efnet.org"]))
        let text = QuickConnectText.connection(efnet.discoveryNetwork)
        #expect(text.contains("encrypted with TLS"))
        #expect(text.contains("can't verify"))
        #expect(!text.contains("securely"))
        var draft = NetworkDraft()
        draft.apply(NetworkDraft.presets.first { $0.name == "EFnet" })
        #expect(draft.allowInvalidCertificates)
        draft.apply(NetworkDraft.presets.first { $0.name == "Libera.Chat" })
        #expect(!draft.allowInvalidCertificates)
    }

    static let libera = DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat", website: URL(string: "https://libera.chat"), people: 30_388)

    @Test func whatQuickConnectSays() {
        let channel = DiscoveredChannel(name: "#python", network: Self.libera, users: 1317, topic: "", source: .erkstats)
        #expect(QuickConnectText.title(channel, on: Self.libera) == "Join #python on Libera.Chat")
        #expect(QuickConnectText.about(Self.libera).contains("30,388 people") || QuickConnectText.about(Self.libera).contains("30388 people"))
        var unknownCount = Self.libera
        unknownCount.people = nil
        #expect(QuickConnectText.about(unknownCount) == "Libera.Chat is an IRC network.")
        #expect(QuickConnectText.connection(Self.libera) == "Vela connects to it directly and securely: to irc.libera.chat, on port 6697, encrypted with TLS.")
        let plain = DiscoveryNetwork(name: "OldNet", host: "irc.old.example", port: 6667, tls: false)
        #expect(QuickConnectText.connection(plain).contains("doesn't offer encryption"))
        #expect(QuickConnectText.nickExplanation(Self.libera) == "What people on Libera.Chat see you as. You can change it later in Settings → Networks.")
        #expect(QuickConnectText.progress(.connecting, channel: "#python", network: "Libera.Chat") == "Connecting to Libera.Chat…")
        #expect(QuickConnectText.progress(.joining, channel: "#python", network: "Libera.Chat") == "Joining #python…")
    }

    @Test func theTipComesFromWhatVelaKnows() {
        let libera = KnownNetworks.network(matching: Self.libera)
        #expect(QuickConnectText.registrationTip(known: libera, network: Self.libera)?.hasPrefix("Register your nickname with NickServ") == true)
        let efnet = KnownNetworks.network(forHosts: ["irc.efnet.org"])
        #expect(QuickConnectText.registrationTip(known: efnet, network: efnet!.discoveryNetwork) == "EFnet has no nickname registration: nicknames are first come, first served.")
        // A network Vela doesn't know: the website, if there is one.
        let small = DiscoveryNetwork(name: "SmallNet", host: "irc.small.example", website: URL(string: "https://small.example"))
        #expect(QuickConnectText.registrationTip(known: nil, network: small)?.contains("SmallNet's website") == true)
        #expect(QuickConnectText.registrationTip(known: nil, network: DiscoveryNetwork(name: "Bare", host: "irc.bare.example")) == nil)
    }

    @Test func thePresetsAreTheKnownNetworks() {
        #expect(NetworkDraft.presets.map(\.name) == KnownNetworks.offered.map(\.name))
        #expect(NetworkDraft.presets.map(\.host) == KnownNetworks.offered.map(\.host))
        var draft = NetworkDraft()
        draft.apply(NetworkDraft.presets[0])
        #expect(draft.host == "irc.libera.chat")
        #expect(draft.port == "6697")
        #expect(draft.useTLS)
        #expect(NetworkDraft.nickProblem("9lives") == Nickname.problem("9lives"))
    }

    @Test func theWelcomeScreensSearchLoadsNothingUntilAsked() async throws {
        let app = AppModel.demo(networks: false)
        let erkstats = CountingChannelSearch()
        app.discovery.service = erkstats
        let model = ChannelSearchModel(discovery: app.discovery, waitsToBeAsked: true)
        #expect(!model.hasRequest)
        // One letter isn't a search, and clearing it asks nothing either.
        model.query = "p"
        model.query = ""
        try await Task.sleep(for: .milliseconds(500))
        #expect(erkstats.calls.isEmpty)
        #expect(model.others.isEmpty)

        // A topic is asking.
        model.topic = DiscoveryTopic.all.first { $0.id == "programming" }
        #expect(model.hasRequest)
        try await waitUntil { !model.others.isEmpty }
        #expect(erkstats.calls == ["search programming", "search coding"])
        #expect(!erkstats.calls.contains("largest"))

        // Clearing it goes back to nothing, without asking.
        model.topic = nil
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.others.isEmpty)
        #expect(erkstats.calls.count == 2)

        // So is Show Popular Channels.
        model.showsPopular = true
        try await waitUntil { !model.others.isEmpty }
        #expect(erkstats.calls.last == "largest")

        // And a search.
        model.showsPopular = false
        model.query = "python"
        try await waitUntil { erkstats.calls.last == "search python" }
    }

    @Test func discoverAndFindChannelsLoadAsTheyOpen() async throws {
        let app = AppModel.demo(networks: false)
        let erkstats = CountingChannelSearch()
        app.discovery.service = erkstats
        let model = ChannelSearchModel(discovery: app.discovery)
        #expect(model.hasRequest)
        model.start()
        try await waitUntil { erkstats.calls == ["largest"] }
    }
}

extension LinkSelectionTests {
    /// Quick Connect and the welcome screen, hosted in offscreen windows
    /// and driven as VoiceOver would.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Quick Connect and the welcome screen, hosted", .serialized)
    struct QuickConnectHostedTests {
        private final class Hosted {
            let window: NSWindow
            init(window: NSWindow) { self.window = window }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private func host(_ view: some View, app: AppModel, size: CGSize, uiState: UIState = UIState()) async throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let content = view
                .velaEnvironment(
                    app: app,
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: uiState,
                    services: SceneServices(intelligence: .demo(), updates: AppUpdates(updater: DemoUpdater())),
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            try await settle(window)
            return Hosted(window: window)
        }

        private func settle(_ window: NSWindow) async throws {
            try await Task.sleep(for: .milliseconds(150))
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }

        /// Every accessibility element under `window`, in VoiceOver's
        /// order, with VoiceOver's view of SwiftUI turned on while it looks.
        private func elements(in window: NSWindow) -> [AnyObject] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found: [AnyObject] = []
            func walk(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                found.append(object)
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    walk(child as AnyObject, depth: depth + 1)
                }
            }
            walk(window, depth: 0)
            return found
        }

        private func element(labeled label: String, in window: NSWindow) -> AnyObject? {
            elements(in: window).first { ($0.accessibilityLabel?() ?? nil) == label }
        }

        /// The labels and values VoiceOver reads, in order.
        private func texts(in window: NSWindow) -> [String] {
            elements(in: window).flatMap { object -> [String] in
                let label = (object.accessibilityLabel?() ?? nil) ?? ""
                let raw: Any?? = object.accessibilityValue?()
                let value = (raw ?? nil) as? String ?? ((raw ?? nil) as? NSAttributedString)?.string ?? ""
                return [label, value].filter { !$0.isEmpty }
            }
        }

        private func index(of text: String, in texts: [String]) -> Int? {
            texts.firstIndex { $0.contains(text) }
        }

        private func isEnabled(_ object: AnyObject?) -> Bool {
            object?.isAccessibilityEnabled?() ?? false
        }

        private func demoApp() async -> AppModel {
            let app = AppModel.demo(networks: false)
            await app.ready()
            // Demo mode's pauses (for videos) aren't for tests.
            app.actionClock = ActionClock(now: { .zero }, sleep: { _ in })
            return app
        }

        private var programming: DiscoveredChannel { ChannelDiscovery.demoChannel("##programming")! }

        // MARK: Quick Connect

        @Test func readyToConnectInVoiceOversOrder() async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor"), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            let order = [
                "Join ##programming on Libera.Chat",
                "Libera.Chat is an IRC network",
                "Vela connects to it directly and securely",
                "Libera.Chat's Website",
                "Nickname",
                "Register your nickname with NickServ",
                "/msg NickServ REGISTER password email",
                "Libera.Chat's Guide",
                "Use a Bouncer Instead…",
                "Cancel",
                "Connect and Join",
            ]
            let found = order.map { index(of: $0, in: all) }
            #expect(found.allSatisfy { $0 != nil }, "\(all)")
            let indices = found.compactMap { $0 }
            #expect(indices == indices.sorted(), "VoiceOver reads it in the order it's drawn: \(all)")
            #expect(isEnabled(element(labeled: "Connect and Join", in: hosted.window)))
        }

        @Test func aNickThatWontDoIsSaidAndStopsConnecting() async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "9lives"), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            #expect(texts(in: hosted.window).contains { $0.contains("Nicknames can't start with a digit") })
            #expect(!isEnabled(element(labeled: "Connect and Join", in: hosted.window)))
        }

        @Test func connectAndJoinOpensTheChannel() async throws {
            let app = await demoApp()
            let uiState = UIState()
            uiState.showsDiscover = true
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor"), app: app, size: CGSize(width: 480, height: 640), uiState: uiState)
            defer { hosted.close() }
            let connect = try #require(element(labeled: "Connect and Join", in: hosted.window))
            #expect(connect.accessibilityPerformPress?() == true)
            try await waitUntil { app.selectedBuffer?.name == "##programming" }
            #expect(app.selectedBuffer?.isJoined == true)
            #expect(app.selectedSession?.displayName == "Libera.Chat")
            #expect(app.selectedSession?.nick == "visitor")
            #expect(!uiState.showsDiscover)
        }

        @Test(arguments: [
            (QuickConnectSheet.Phase.working(.connecting), ["Connecting to Libera.Chat…", "Cancel"], ["Connect and Join", "Try Again"]),
            (.working(.joining), ["Joining ##programming…", "Cancel"], ["Connect and Join"]),
            (.failed(.nickInUse(nick: "doug", network: "Libera.Chat")),
             ["Someone on Libera.Chat is already using the nickname doug.", "Choose another nickname and try again.", "Nickname", "Close", "Try Again", "Open Libera.Chat's Website"],
             ["Connect and Join", "Use a Bouncer Instead…"]),
            (.failed(.needsRegisteredNick(channel: "##programming", network: "Libera.Chat")),
             ["lets in only registered nicknames", "Register your nickname", "Try Again"], ["Nickname"]),
            (.failed(.cannotConnect(network: "Libera.Chat", reason: "Host not found")),
             ["Vela couldn't connect to Libera.Chat: Host not found.", "stays in your networks", "Try Again"], ["Nickname"]),
        ])
        func eachStepSaysWhereItIs(_ phase: QuickConnectSheet.Phase, _ shown: [String], _ hidden: [String]) async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "doug", phase: phase), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            for text in shown { #expect(all.contains { $0.contains(text) }, "\(text) in \(all)") }
            for text in hidden { #expect(!all.contains(text), "no \(text) in \(all)") }
        }

        @Test func theButtonsFitTheSheet() async throws {
            // The Mac's sheet is 480 points wide (iPhone and iPad stack the
            // buttons at the largest text sizes: the iOS audit's job).
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor"), app: app, size: CGSize(width: 480, height: 700))
            defer { hosted.close() }
            for label in ["Use a Bouncer Instead…", "Cancel", "Connect and Join"] {
                let button = try #require(element(labeled: label, in: hosted.window))
                let frame = button.accessibilityFrame?() ?? .zero
                #expect(frame.minX >= hosted.window.frame.minX - 1 && frame.maxX <= hosted.window.frame.maxX + 1, "\(label) fits: \(frame)")
            }
        }

        // MARK: The welcome screen

        /// The window's content as drawn.
        private func bitmap(of hosted: Hosted) throws -> WelcomeSceneRendering.Bitmap {
            let view = try #require(hosted.window.contentView)
            view.layoutSubtreeIfNeeded()
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            return WelcomeSceneRendering.bitmap(try #require(rep.cgImage))
        }

        @Test(arguments: [CGSize(width: 260, height: 220), CGSize(width: 480, height: 420), CGSize(width: 1100, height: 760), CGSize(width: 1800, height: 1200)])
        func theWelcomeScreenDrawsAtAnySize(_ size: CGSize) async throws {
            let app = await demoApp()
            for theme in ["Vela Night", "Vela Day"] {
                app.settings[.appearanceSwitching] = .fixed
                app.settings[.appearanceTheme] = theme
                let hosted = try await host(EmptyStateView(), app: app, size: size)
                defer { hosted.close() }
                #expect(texts(in: hosted.window).contains("Welcome to Vela"), "\(size)")
                let image = try bitmap(of: hosted)
                // With room for it, the scene leads, at the top: the moon
                // or the sun lights its upper right.
                guard let scene = WelcomeLayout.welcomeSceneSize(in: size, compact: false) else { continue }
                let scale = Double(image.width) / size.width
                let light = CGPoint(x: ((size.width - scene.width) / 2 + scene.width * 0.74) * scale, y: scene.height * 0.24 * scale)
                let p = image.pixel(Int(light.x), Int(light.y))
                #expect(p.r + p.g + p.b > 1.8, "\(size) \(theme): the scene's light, not the background: \(p)")
            }
        }

        @Test(arguments: [CGSize(width: 600, height: 560), CGSize(width: 1000, height: 760), CGSize(width: 1600, height: 1000)])
        func theWelcomeScreenAsksNothingUntilATopic(_ size: CGSize) async throws {
            // On through the waits, not just each look: SwiftUI builds its
            // elements while it's on.
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            let app = await demoApp()
            let erkstats = CountingChannelSearch()
            app.discovery.service = erkstats
            let hosted = try await host(EmptyStateView(), app: app, size: size)
            defer { hosted.close() }
            var all = texts(in: hosted.window)
            for text in ["Welcome to Vela", "Find a channel to start, or bring your own network.", DiscoverSearchBox.placeholder,
                         "Programming", "Show Popular Channels", "Add a Network or Bouncer…"] {
                #expect(all.contains { $0.contains(text) }, "\(text) in \(all)")
            }
            #expect(index(of: DiscoverSearchBox.placeholder, in: all)! < index(of: "Programming", in: all)!, "the search, then the topics")
            #expect(index(of: "Show Popular Channels", in: all)! < index(of: "Add a Network or Bouncer…", in: all)!)
            try await Task.sleep(for: .milliseconds(300))
            #expect(erkstats.calls.isEmpty, "nothing loads as it shows")

            let topic = try #require(element(labeled: "Programming", in: hosted.window))
            #expect(topic.accessibilityPerformPress?() == true)
            try await waitUntil(timeout: .seconds(5)) {
                self.texts(in: hosted.window).contains("##programming")
            }
            #expect(erkstats.calls == ["search programming", "search coding"])
            all = texts(in: hosted.window)
            #expect(element(labeled: "Add Libera.Chat and join ##programming", in: hosted.window) != nil, "a card's Join")
            #expect(!all.contains("Show Popular Channels"))
        }

        @Test func pickAConversationOnceThereAreNetworks() async throws {
            let app = AppModel.demo(networks: true, selectsChannel: false)
            await app.ready()
            let hosted = try await host(EmptyStateView(), app: app, size: CGSize(width: 900, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            #expect(all.contains("Pick a Conversation"))
            #expect(!all.contains("Welcome to Vela"))
            #expect(!all.contains { $0.contains(DiscoverSearchBox.placeholder) })
        }
    }
}
