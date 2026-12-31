// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Synchronization
import SwiftUI
import Testing
@testable import VelaCore
import VelaIRC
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

    @Test func whatTheLoginSays() {
        #expect(QuickConnectText.loginTitle(Self.libera) == "I Have an Account on Libera.Chat")
        #expect(QuickConnectText.loginHint(.expected, network: Self.libera) == "Libera.Chat expects registered users to log in as they connect.")
        let hackint = DiscoveryNetwork(name: "hackint", host: "irc.hackint.org")
        #expect(QuickConnectText.loginHint(.required, network: hackint) == "hackint logs you in to your account only as you connect.")
        #expect(QuickConnectText.loginHint(.optional, network: Self.libera) == nil)
        #expect(QuickConnectText.passwordNote(Self.libera) == "Vela keeps your password in your Keychain and sends it only to Libera.Chat, encrypted.")
        // Without TLS, as the network editor says: sent unencrypted.
        let plain = DiscoveryNetwork(name: "OldNet", host: "irc.old.example", port: 6667, tls: false)
        #expect(QuickConnectText.passwordNote(plain).contains("sent unencrypted"))
    }

    @Test func theLoginStartsOpenWhereItsNeeded() {
        #expect(QuickConnectSheet.opensLogin(.required, phase: .ready), "hackint")
        #expect(!QuickConnectSheet.opensLogin(.expected, phase: .ready), "Libera.Chat")
        #expect(!QuickConnectSheet.opensLogin(.optional, phase: .ready))
        #expect(QuickConnectSheet.opensLogin(.expected, phase: .failed(.loginFailed(network: "Libera.Chat"))), "to correct")
        #expect(QuickConnectSheet.opensLogin(.optional, phase: .failed(.loginUnavailable(network: "SmallNet"))))
        #expect(!QuickConnectSheet.opensLogin(.expected, phase: .failed(.needsRegisteredNick(channel: "#a", network: "Libera.Chat"))))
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

/// Lets demo mode's pauses go on only once opened: a join stays under way
/// until then.
@MainActor
private final class QuickConnectGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

/// Moves to build `RebuiltQuickConnect`'s sheet again.
@Observable
private final class RebuildGeneration {
    var value = 0
}

/// Quick Connect for `model`, built again (a new view, by its id) each time
/// `generation` moves: as a new text size does on iPhone and iPad.
private struct RebuiltQuickConnect: View {
    let model: QuickConnectModel
    let generation: RebuildGeneration

    var body: some View {
        QuickConnectSheet(model: model)
            .id(generation.value)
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

        /// Scrolls the window's scroll view to its end.
        private static func scrollToEnd(_ window: NSWindow) {
            func scrollView(in view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                for child in view.subviews {
                    if let found = scrollView(in: child) { return found }
                }
                return nil
            }
            guard let content = window.contentView, let scroll = scrollView(in: content),
                  let document = scroll.documentView else { return }
            let clip = scroll.contentView
            let end = document.isFlipped ? max(0, document.bounds.height - clip.bounds.height) : 0
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: end))
            scroll.reflectScrolledClipView(clip)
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

        /// A channel on hackint, whose accounts log in only with SASL.
        private var onHackint: DiscoveredChannel {
            DiscoveredChannel(name: "#hackint", network: DiscoveryNetwork(name: "hackint", host: "irc.hackint.org"), users: 420, topic: "", source: .erkstats)
        }

        private func value(of object: AnyObject?) -> String? {
            let raw: Any?? = object?.accessibilityValue?()
            return (raw ?? nil) as? String
        }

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
                "I Have an Account on Libera.Chat",
                "Libera.Chat expects registered users to log in as they connect.",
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

        // MARK: From a channel link

        /// A link to a server Vela doesn't know: the address is the
        /// network's name, and Vela says it doesn't know it, in VoiceOver's
        /// order, before the nickname.
        @Test func aLinkToAServerVelaDoesntKnowShowsItsAddress() async throws {
            let app = await demoApp()
            let link = try #require(JoinLink(channel: "#x", host: "irc.example.org", port: 7000))
            let hosted = try await host(QuickConnectSheet(channel: app.discovery.channel(for: link), nick: "visitor"), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            let order = [
                "Join #x on irc.example.org",
                "to irc.example.org, on port 7000, encrypted with TLS",
                "Vela doesn't know this network. Anyone can make a link to any server: connect only if irc.example.org is the one you expect.",
                "Nickname",
                "Connect and Join",
            ]
            let found = order.map { index(of: $0, in: all) }
            #expect(found.allSatisfy { $0 != nil }, "\(all)")
            let indices = found.compactMap { $0 }
            #expect(indices == indices.sorted(), "\(all)")
        }

        /// A link to a network Vela knows: its name and its own address,
        /// and nothing about not knowing it.
        @Test func aLinkToAKnownNetworkIsQuickConnectAsEver() async throws {
            let app = await demoApp()
            let link = try #require(JoinLink(channel: "#vela", host: "irc.eu.libera.chat"))
            let hosted = try await host(QuickConnectSheet(channel: app.discovery.channel(for: link), nick: "visitor"), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            #expect(index(of: "Join #vela on Libera.Chat", in: all) != nil, "\(all)")
            #expect(index(of: "to irc.libera.chat, on port 6697", in: all) != nil, "\(all)")
            #expect(index(of: "Vela doesn't know this network", in: all) == nil)
        }

        // MARK: From an irc:// or ircs:// link

        /// The network alone: Connect, not Connect and Join, and what
        /// follows; once connected, its console, with its channels asked for.
        @Test func anIRCLinkToANetworkConnectsOnly() async throws {
            let app = await demoApp()
            let uiState = UIState()
            let link = try #require(IRCLink(.network, host: "irc.example.org", port: 6697, isSecure: true))
            let model = QuickConnectModel(offer: app.discovery.offer(for: link), nick: "visitor")
            let hosted = try await host(QuickConnectSheet(model: model), app: app, size: CGSize(width: 480, height: 640), uiState: uiState)
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            let order = [
                "Connect to irc.example.org",
                "Once you're connected, its channels show, to choose one to join.",
                "to irc.example.org, on port 6697, encrypted with TLS",
                "Vela doesn't know this network.",
                "Nickname",
            ]
            let found = order.map { index(of: $0, in: all) }
            #expect(found.allSatisfy { $0 != nil }, "\(all)")
            #expect(found.compactMap { $0 } == found.compactMap { $0 }.sorted(), "\(all)")
            #expect(!all.contains("Connect and Join"))
            let connect = try #require(element(labeled: "Connect", in: hosted.window))
            #expect(connect.accessibilityPerformPress?() == true)
            try await waitUntil { model.isFinished }
            let session = try #require(app.sessions.first { $0.displayName == "irc.example.org" })
            #expect(app.selectedBufferID == session.serverBuffer.id)
            #expect(uiState.linkChannelList == session.id)
        }

        /// A person: Quick Connect says so, then opens your conversation
        /// with them. Nothing is sent.
        @Test func anIRCLinkToAPersonOpensTheConversationOnceConnected() async throws {
            let app = await demoApp()
            let link = try #require(IRCLink(.person("alice"), host: "irc.example.org", isSecure: false))
            let model = QuickConnectModel(offer: app.discovery.offer(for: link), nick: "visitor")
            let hosted = try await host(QuickConnectSheet(model: model), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            #expect(index(of: "Message alice on irc.example.org", in: all) != nil, "\(all)")
            #expect(index(of: "your private conversation with alice opens", in: all) != nil, "\(all)")
            #expect(element(labeled: "Connect", in: hosted.window)?.accessibilityPerformPress?() == true)
            try await waitUntil { model.isFinished }
            #expect(app.selectedBuffer?.name == "alice")
            #expect(app.selectedBuffer?.kind == .query)
            #expect(app.selectedBuffer?.lines.isEmpty == true)
        }

        /// After an irc:// link's secure connection failed: why, the
        /// warning, then Connect Without Encryption, in VoiceOver's order;
        /// the account's password named too when there's a login.
        @Test func connectWithoutEncryptionComesWithAWarning() async throws {
            let app = await demoApp()
            let link = try #require(IRCLink(.channel("#x", key: nil), host: "irc.example.org", isSecure: false))
            let model = QuickConnectModel(
                offer: app.discovery.offer(for: link), nick: "visitor",
                phase: .failed(.noSecureConnection(network: "irc.example.org", reason: "Connection refused")), showsLogin: true
            )
            let hosted = try await host(QuickConnectSheet(model: model), app: app, size: CGSize(width: 480, height: 760))
            defer { hosted.close() }
            var all = texts(in: hosted.window)
            let order = [
                "Vela couldn't make a secure connection to irc.example.org: Connection refused.",
                "The link doesn't ask for encryption (it starts with irc://), so irc.example.org may not offer it.",
                "Without encryption, Vela connects to irc.example.org on port 6667, as the link says. Messages and passwords are sent unencrypted.",
                "Connect Without Encryption",
                "Try Again",
            ]
            let found = order.map { index(of: $0, in: all) }
            #expect(found.allSatisfy { $0 != nil }, "\(all)")
            #expect(found.compactMap { $0 } == found.compactMap { $0 }.sorted(), "\(all)")
            #expect(!all.contains { $0.contains("including the password") }, "no login yet")
            model.password = "hunter2"
            try await settle(hosted.window)
            all = texts(in: hosted.window)
            #expect(all.contains { $0.contains("Messages and passwords are sent unencrypted, including the password for your account.") }, "\(all)")
        }

        /// An ircs:// link (or a channel link) never offers it.
        @Test func secureLinksNeverOfferWithoutEncryption() async throws {
            let app = await demoApp()
            let link = try #require(IRCLink(.channel("#x", key: nil), host: "irc.example.org", isSecure: true))
            let hosted = try await host(
                QuickConnectSheet(offer: app.discovery.offer(for: link), nick: "visitor", phase: .failed(.cannotConnect(network: "irc.example.org", reason: "Connection refused"))),
                app: app, size: CGSize(width: 480, height: 640)
            )
            defer { hosted.close() }
            let all = texts(in: hosted.window)
            #expect(all.contains { $0.contains("Vela couldn't connect to irc.example.org") }, "\(all)")
            #expect(!all.contains("Connect Without Encryption"))
        }

        /// The window's Quick Connect takes a link's channel; a sheet with
        /// something typed in it keeps it waiting until it's closed.
        @Test func theWindowsQuickConnectTakesALinksChannel() async throws {
            let app = await demoApp()
            let uiState = UIState()
            let link = try #require(JoinLink(channel: "#x", host: "irc.example.org"))
            uiState.networkEditor = .new
            uiState.showLinkQuickConnect(app.discovery.channel(for: link))
            let hosted = try await host(Color.clear.channelBrowserDialogs(takesLinks: true), app: app, size: CGSize(width: 900, height: 700), uiState: uiState)
            defer { hosted.close() }
            // On screen (offscreen, never activated): a sheet needs a window that shows.
            hosted.window.orderFrontRegardless()
            #expect(uiState.linkQuickConnect == nil, "taken")
            try await settle(hosted.window)
            #expect(hosted.window.attachedSheet == nil, "waiting for the network editor")
            uiState.networkEditor = nil
            try await waitUntil { hosted.window.attachedSheet != nil }
            let sheet = try #require(hosted.window.attachedSheet)
            #expect(texts(in: sheet).contains { $0.contains("Join #x on irc.example.org") })
            hosted.window.endSheet(sheet)
        }

        @Test func theLoginIsFoldedUntilOpened() async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor"), app: app, size: CGSize(width: 480, height: 760))
            defer { hosted.close() }
            let fold = try #require(element(labeled: "I Have an Account on Libera.Chat", in: hosted.window))
            #expect(value(of: fold) == "Collapsed")
            var all = texts(in: hosted.window)
            #expect(!all.contains("Account"), "\(all)")
            #expect(!all.contains("Password"))

            #expect(fold.accessibilityPerformPress?() == true)
            try await waitUntil { self.element(labeled: "Password", in: hosted.window) != nil }
            #expect(value(of: element(labeled: "I Have an Account on Libera.Chat", in: hosted.window)) == "Expanded")
            // The account is the nickname as typed.
            let accounts = elements(in: hosted.window).filter { ($0.accessibilityLabel?() ?? nil) == "Account" }
            #expect(accounts.contains { value(of: $0) == "visitor" }, "the nickname, prefilled")
            all = texts(in: hosted.window)
            let order = [
                "Nickname",
                "I Have an Account on Libera.Chat",
                "Account",
                "Your account name",
                "Password",
                "Vela keeps your password in your Keychain and sends it only to Libera.Chat, encrypted.",
                "Register your nickname with NickServ",
                "Connect and Join",
            ]
            let found = order.map { index(of: $0, in: all) }
            #expect(found.allSatisfy { $0 != nil }, "\(all)")
            let indices = found.compactMap { $0 }
            #expect(indices == indices.sorted(), "VoiceOver reads the login in the order it's drawn: \(all)")
            #expect(isEnabled(element(labeled: "Connect and Join", in: hosted.window)), "an empty password doesn't stop joining")

            // Closed again, the fields go.
            #expect(element(labeled: "I Have an Account on Libera.Chat", in: hosted.window)?.accessibilityPerformPress?() == true)
            try await waitUntil { self.element(labeled: "Password", in: hosted.window) == nil }
        }

        @Test func hackintsLoginStartsOpen() async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: onHackint, nick: "visitor"), app: app, size: CGSize(width: 480, height: 760))
            defer { hosted.close() }
            #expect(value(of: element(labeled: "I Have an Account on hackint", in: hosted.window)) == "Expanded")
            let all = texts(in: hosted.window)
            for text in ["hackint logs you in to your account only as you connect.", "Account", "Password", "Vela keeps your password in your Keychain"] {
                #expect(all.contains { $0.contains(text) }, "\(text) in \(all)")
            }
        }

        /// The editable text fields under `view`, in the order they're laid
        /// out (top to bottom).
        private func textFields(in view: NSView) -> [NSTextField] {
            var found: [NSTextField] = []
            func visit(_ view: NSView) {
                if let field = view as? NSTextField, field.isEditable { found.append(field) }
                view.subviews.forEach(visit)
            }
            visit(view)
            return found.sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }
        }

        /// Return, as the app gets it: a key equivalent first (the default
        /// button's), then the focused field.
        private func pressReturn(in window: NSWindow) throws {
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
            ))
            if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
        }

        @Test func returnInTheAccountGoesOnToThePasswordRatherThanJoining() async throws {
            let app = await demoApp()
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor", showsLogin: true), app: app, size: CGSize(width: 480, height: 760))
            defer { hosted.close() }
            let content = try #require(hosted.window.contentView)
            let fields = textFields(in: content)
            try #require(fields.count == 3, "nickname, account, password: \(fields)")
            let (account, password) = (fields[1], fields[2])
            #expect(password is NSSecureTextField)
            #expect(hosted.window.makeFirstResponder(account))
            try await settle(hosted.window)

            try pressReturn(in: hosted.window)
            try await settle(hosted.window)
            try await Task.sleep(for: .milliseconds(200))
            #expect(app.sessions.isEmpty, "didn't join without the password")
            let editor = hosted.window.firstResponder as? NSTextView
            #expect(editor?.delegate as? NSTextField === password, "the password is next: \(String(describing: hosted.window.firstResponder))")

            // With a password, Return there joins, logged in (demo mode:
            // nothing connects, and the password goes nowhere).
            editor?.insertText("hunter2", replacementRange: NSRange(location: NSNotFound, length: 0))
            try await settle(hosted.window)
            try pressReturn(in: hosted.window)
            try await waitUntil { app.selectedBuffer?.name == "##programming" }
            let console = try #require(app.selectedSession?.serverBuffer)
            #expect(console.lines.contains { $0.text.contains("Authenticated as visitor") })
        }

        @Test func noLoginWhereTheNetworkHasNone() async throws {
            // OFTC logs in without SASL, EFnet has no accounts.
            let app = await demoApp()
            for host in ["irc.oftc.net", "irc.efnet.org"] {
                let known = try #require(KnownNetworks.network(forHosts: [host]))
                let channel = DiscoveredChannel(name: "#help", network: known.discoveryNetwork, users: 100, topic: "", source: .erkstats)
                let hosted = try await self.host(QuickConnectSheet(channel: channel, nick: "visitor"), app: app, size: CGSize(width: 480, height: 640))
                defer { hosted.close() }
                #expect(!texts(in: hosted.window).contains { $0.hasPrefix("I have an account") }, "\(host)")
            }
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
            // With no nickname of your own yet, the one given here is Your
            // Nickname from now on.
            #expect(app.identity.nick == "visitor")
        }

        /// Your Nickname already set: Quick Connect's own nickname is the
        /// network's, and Your Nickname stays.
        @Test func connectAndJoinKeepsYourNickname() async throws {
            let app = await demoApp()
            app.settings[.identityNick] = "doug"
            let hosted = try await host(QuickConnectSheet(channel: programming, nick: "visitor"), app: app, size: CGSize(width: 480, height: 640))
            defer { hosted.close() }
            let connect = try #require(element(labeled: "Connect and Join", in: hosted.window))
            #expect(connect.accessibilityPerformPress?() == true)
            try await waitUntil { app.selectedBuffer?.name == "##programming" }
            #expect(app.identity.nick == "doug")
            #expect(app.selectedSession?.nick == "visitor")
        }

        @Test(arguments: [
            (QuickConnectSheet.Phase.working(.connecting), ["Connecting to Libera.Chat…", "Cancel"], ["Connect and Join", "Try Again"]),
            (.working(.joining), ["Joining ##programming…", "Cancel"], ["Connect and Join"]),
            (.failed(.nickInUse(nick: "doug", network: "Libera.Chat")),
             ["Someone on Libera.Chat is already using the nickname doug.", "Choose another nickname and try again.", "Nickname", "Close", "Try Again", "Open Libera.Chat's Website"],
             ["Connect and Join", "Use a Bouncer Instead…"]),
            (.failed(.needsRegisteredNick(channel: "##programming", network: "Libera.Chat")),
             ["lets in only registered nicknames", "Register your nickname", "I Have an Account on Libera.Chat", "Try Again"], ["Nickname", "Password"]),
            // A login turned down: the login, open, to correct.
            (.failed(.loginFailed(network: "Libera.Chat")),
             ["Libera.Chat didn't accept that account and password.", "Check your account name and password", "I Have an Account on Libera.Chat",
              "Expanded", "Account", "Password", "Close", "Try Again"],
             ["Nickname", "Connect and Join"]),
            (.failed(.loginUnavailable(network: "Libera.Chat")),
             ["Libera.Chat doesn't offer logging in as you connect.", "Clear the password", "Account", "Password", "Try Again"], ["Nickname"]),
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

        /// On iPhone and iPad a new text size builds Quick Connect's view
        /// again (`rebuildsForTextSize()`, nothing on the Mac): what's
        /// typed, the login, where it's got to and a join under way all
        /// live in its model, and carry on through it.
        @Test func whatsTypedAndAJoinUnderWaySurviveTheViewBeingBuiltAgain() async throws {
            let app = await demoApp()
            // Demo mode's join waits here, under way, until let go.
            let gate = QuickConnectGate()
            app.actionClock = ActionClock(now: { .zero }, sleep: { _ in await gate.wait() })
            let model = QuickConnectModel(channel: programming)
            let generation = RebuildGeneration()
            let hosted = try await host(RebuiltQuickConnect(model: model, generation: generation), app: app, size: CGSize(width: 480, height: 760))
            defer { hosted.close() }
            let content = try #require(hosted.window.contentView)

            /// Replaces what's in the field with `text`, as typing would.
            func type(_ text: String, into field: NSTextField) async throws {
                #expect(hosted.window.makeFirstResponder(field))
                try await settle(hosted.window)
                let editor = try #require(hosted.window.firstResponder as? NSTextView)
                editor.selectAll(nil)
                editor.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
                try await settle(hosted.window)
            }

            try await type("ada", into: try #require(textFields(in: content).first))
            #expect(model.nick == "ada", "typed into the model")
            #expect(element(labeled: "I Have an Account on Libera.Chat", in: hosted.window)?.accessibilityPerformPress?() == true)
            try await waitUntil { self.textFields(in: content).count == 3 }
            var fields = textFields(in: content)
            try await type("adalove", into: fields[1])
            try await type("hunter2", into: fields[2])
            #expect(model.account == "adalove")
            #expect(model.password == "hunter2")
            hosted.window.makeFirstResponder(nil)

            // Built again: a new view, as it was.
            let before = fields[0]
            generation.value += 1
            try await settle(hosted.window)
            fields = textFields(in: content)
            try #require(fields.count == 3, "the login stays open: \(fields)")
            #expect(fields[0] !== before, "a new view")
            #expect(fields.map(\.stringValue) == ["ada", "adalove", "hunter2"])
            #expect(value(of: element(labeled: "I Have an Account on Libera.Chat", in: hosted.window)) == "Expanded")

            // Connect and Join, then built again while it connects: it
            // carries on, and says so.
            #expect(element(labeled: "Connect and Join", in: hosted.window)?.accessibilityPerformPress?() == true)
            try await waitUntil { model.phase == .working(.connecting) }
            generation.value += 1
            try await settle(hosted.window)
            #expect(texts(in: hosted.window).contains { $0.contains("Connecting to Libera.Chat…") })
            #expect(element(labeled: "Cancel", in: hosted.window) != nil)
            #expect(model.phase == .working(.connecting), "not stopped by the view going")

            gate.open()
            try await waitUntil { app.selectedBuffer?.name == "##programming" }
            #expect(model.isFinished)
            let console = try #require(app.selectedSession?.serverBuffer)
            #expect(console.lines.contains { $0.text.contains("Authenticated as adalove") }, "logged in with what was typed before")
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
                // The scene's own light, whatever the date: in December,
                // with Reduce Motion on (as on CI), Santa stands in front
                // of the moon or the sun.
                app.settings[.appearanceCelebrateHolidays] = false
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
            // The cards are in a lazy grid, built only where they're on
            // screen: in a short window they're below it until scrolled to
            // (how far below depends on the machine's text layout).
            try await waitUntil(timeout: .seconds(5)) {
                Self.scrollToEnd(hosted.window)
                // A card is one button, named for the channel first.
                return self.texts(in: hosted.window).contains { $0.hasPrefix("##programming, ") }
            }
            #expect(erkstats.calls == ["search programming", "search coding"])
            all = texts(in: hosted.window)
            // The card is the button, which opens Quick Connect: no Join.
            let card = element(labeled: "##programming, \(channelSubtitle(programming))", in: hosted.window)
            #expect((card?.accessibilityRole?() ?? nil) == .button, "a card is one button")
            #expect((card?.accessibilityHelp?() ?? nil) == "Opens Quick Connect to add Libera.Chat and join it.")
            #expect(element(labeled: "Add Libera.Chat and join ##programming", in: hosted.window) == nil, "no Join button")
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

/// Quick Connect for an `irc://` link whose secure connection fails, over
/// a real connection (`MockTransport`, never the network): Connect
/// Without Encryption is offered only then, and only for `irc://`.
@MainActor
@Suite("Quick Connect without encryption")
struct QuickConnectWithoutEncryptionTests {
    /// Whether each connection was with TLS, in order.
    private final class ConnectionLog: Sendable {
        let tls = Mutex<[Bool]>([])
        var all: [Bool] { tls.withLock { $0 } }
    }

    /// A Mac's app (not demo mode) whose TLS connections are refused, and
    /// whose plain ones reach a server that registers and lets you in.
    private func app(_ connections: ConnectionLog) async throws -> AppModel {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaQuickConnect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let app = AppModel(
            settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        app.transportFactory = { config in
            connections.tls.withLock { $0.append(config.useTLS) }
            guard !config.useTLS else { return MockTransport(openError: IRCTransportError.connectionFailed("Connection refused")) }
            return MockTransport { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ") { return [":irc.test CAP * ACK :\(line.components(separatedBy: ":").last ?? "")"] }
                if line == "CAP END" { return [":irc.test 001 visitor :Welcome", ":irc.test 005 visitor CHANTYPES=# :are supported"] }
                if line.hasPrefix("JOIN ") {
                    let channel = String(line.dropFirst(5).split(separator: " ").first ?? "")
                    return [":visitor!v@host JOIN \(channel)", ":irc.test 366 visitor \(channel) :End"]
                }
                return []
            }
        }
        return app
    }

    private func failed(_ model: QuickConnectModel) -> DiscoveryError? {
        if case .failed(let error) = model.phase { error } else { nil }
    }

    @Test func offeredOnlyAfterAnIRCLinksSecureConnectionFailed() async throws {
        let connections = ConnectionLog()
        let app = try await app(connections)
        let uiState = UIState()
        let link = try #require(IRCLink(.channel("#x", key: nil), host: "irc.example.org", isSecure: false))
        let model = QuickConnectModel(offer: app.discovery.offer(for: link), nick: "visitor")
        model.prepare(app: app)
        // Not before it's failed.
        model.connectWithoutEncryption(app: app, uiState: uiState)
        #expect(model.phase == .ready)
        #expect(connections.all.isEmpty)

        model.connect(app: app, uiState: uiState)
        try await waitUntil(timeout: .seconds(30)) { failed(model) != nil }
        #expect(failed(model) == .noSecureConnection(network: "irc.example.org", reason: "Connection refused"))
        #expect(failed(model)?.fix == .connectWithoutEncryption)
        #expect(connections.all.allSatisfy { $0 }, "TLS only, until you choose")
        #expect(model.network(app: app).tls)

        let secure = connections.all.count
        model.connectWithoutEncryption(app: app, uiState: uiState)
        try await waitUntil(timeout: .seconds(30)) { model.isFinished || failed(model) != nil }
        #expect(model.isFinished, "\(model.phase)")
        // One plain connection, and nothing secure after it (#236).
        #expect(Array(connections.all.dropFirst(secure)) == [false])
        #expect(app.sessions.filter { $0.config.host == "irc.example.org" }.count == 1)
        let session = try #require(app.sessions.first { $0.config.host == "irc.example.org" })
        #expect(session.config.useTLS == false)
        #expect(session.config.port == 6667)
        #expect(model.network(app: app) == link.plainNetwork)
        #expect(app.selectedBuffer?.name == "#x")
        session.disconnect()
    }

    /// The network changing (Wi-Fi, a VPN, waking) while the secure
    /// connection is tried: each change asks the network to connect, and
    /// one asked for just before the session heard how the last went
    /// would carry on. It must neither stop Connect Without Encryption,
    /// nor connect securely after it (#236).
    @Test func networkChangesDuringTheSecureTryLeaveConnectWithoutEncryptionToIt() async throws {
        let connections = ConnectionLog()
        let app = try await app(connections)
        let uiState = UIState()
        let link = try #require(IRCLink(.channel("#x", key: nil), host: "irc.example.org", isSecure: false))
        let model = QuickConnectModel(offer: app.discovery.offer(for: link), nick: "visitor")
        model.prepare(app: app)
        model.connect(app: app, uiState: uiState)
        // Until the secure one's failure is reported, or for 3 seconds:
        // Quick Connect reports one only once no newer one is on its way.
        let changes = Task { @MainActor in
            let end = ContinuousClock.now + .seconds(3)
            while !Task.isCancelled, ContinuousClock.now < end {
                app.networkPathUpdated(changed: false)
                await Task.yield()
            }
        }
        try await waitUntil(timeout: .seconds(30)) { failed(model) != nil }
        changes.cancel()
        await changes.value
        #expect(failed(model)?.fix == .connectWithoutEncryption)
        let secure = connections.all.count
        #expect(connections.all.allSatisfy { $0 })

        model.connectWithoutEncryption(app: app, uiState: uiState)
        try await waitUntil(timeout: .seconds(30)) { model.isFinished || failed(model) != nil }
        #expect(model.isFinished, "\(model.phase)")
        #expect(Array(connections.all.dropFirst(secure)) == [false], "one plain connection, and nothing secure after it")
        #expect(app.sessions.filter { $0.config.host == "irc.example.org" }.count == 1)
        app.sessions.first { $0.config.host == "irc.example.org" }?.disconnect()
    }

    @Test func neverForAnIRCSLink() async throws {
        let connections = ConnectionLog()
        let app = try await app(connections)
        let uiState = UIState()
        let link = try #require(IRCLink(.network, host: "irc.example.org", isSecure: true))
        let model = QuickConnectModel(offer: app.discovery.offer(for: link), nick: "visitor")
        model.prepare(app: app)
        model.connect(app: app, uiState: uiState)
        try await waitUntil(timeout: .seconds(30)) { failed(model) != nil }
        #expect(failed(model) == .cannotConnect(network: "irc.example.org", reason: "Connection refused"))
        model.connectWithoutEncryption(app: app, uiState: uiState)
        #expect(!model.isWorking)
        #expect(connections.all.allSatisfy { $0 })
        app.sessions.first { $0.config.host == "irc.example.org" }?.disconnect()
    }
}

/// What Quick Connect says for an `irc://` or `ircs://` link.
@MainActor
@Suite("Quick Connect for IRC links' words")
struct QuickConnectIRCTextTests {
    private static let network = DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat")

    @Test func titlesButtonsAndTheWarning() {
        let channel = DiscoveredChannel(name: "#linux", network: Self.network, topic: "", source: .link)
        let join = QuickConnectOffer(channel: channel)
        let alone = QuickConnectOffer(network: Self.network, goal: .channelList, isFromLink: true)
        let person = QuickConnectOffer(network: Self.network, goal: .conversation("alice"), isFromLink: true)
        #expect(QuickConnectText.title(join, on: Self.network) == "Join #linux on Libera.Chat")
        #expect(QuickConnectText.title(alone, on: Self.network) == "Connect to Libera.Chat")
        #expect(QuickConnectText.title(person, on: Self.network) == "Message alice on Libera.Chat")
        #expect(QuickConnectText.connectButton(join) == "Connect and Join")
        #expect(QuickConnectText.connectButton(alone) == "Connect")
        #expect(QuickConnectText.connectButton(person) == "Connect")
        #expect(QuickConnectText.subtitle(join) == nil)
        #expect(QuickConnectText.connected(network: "Libera.Chat") == "Connected to Libera.Chat")
        let plain = DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 6667, tls: false)
        #expect(QuickConnectText.plainWarning(plain, sendsPassword: false)
            == "Without encryption, Vela connects to irc.example.org on port 6667, as the link says. Messages and passwords are sent unencrypted.")
        #expect(QuickConnectText.plainWarning(plain, sendsPassword: true).hasSuffix("Messages and passwords are sent unencrypted, including the password for your account."))
    }
}
