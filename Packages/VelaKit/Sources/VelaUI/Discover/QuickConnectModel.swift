// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaCore
import VelaStore

/// Quick Connect's state: what's typed, where it's got to, and the join
/// under way. It's a model rather than the sheet's own state so it
/// outlives the sheet's content: on iPhone and iPad a new text size builds
/// that again (`rebuildsForTextSize()`), and the nickname, the login, the
/// phase and a join in progress all carry on through it, shown as they go.
/// The request that opens the sheet (`QuickConnectRequest`) owns it.
@Observable
final class QuickConnectModel {
    typealias Phase = QuickConnectSheet.Phase

    /// What it's for: a channel to join, or (from an `irc://` or `ircs://`
    /// link) the network alone or a person.
    let offer: QuickConnectOffer
    var nick: String
    var phase: Phase
    /// The network this sheet added, once joining it didn't work.
    var addedNetwork: UUID?
    /// The "I have an account" fold: open (it logs in only while open).
    var showsLogin: Bool
    /// The account, once edited or used; until then it's the nickname.
    var editedAccount: String?
    var password = ""
    /// Connect Without Encryption was chosen, after an `irc://` link's
    /// secure connection failed: from then on it connects to the link's
    /// plain address (``QuickConnectOffer/plainNetwork``).
    private(set) var connectsWithoutEncryption = false
    /// The channel is open (or the network connected): the sheet closes,
    /// now or as it shows again.
    private(set) var isFinished = false

    /// The networks there were before Connect and Join, to tell the one
    /// it adds.
    @ObservationIgnored private var networksBefore: Set<UUID> = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isPrepared = false

    /// - Parameters:
    ///   - nick: What the nickname starts as; empty for your networks'
    ///     usual one, else one from your name (``prepare(app:)``).
    ///   - phase: Where it starts: ready to connect (tests show the
    ///     others).
    ///   - showsLogin: Whether the login starts open; by default, for a
    ///     network that needs it, or to correct a login it turned down.
    init(offer: QuickConnectOffer, nick: String? = nil, phase: Phase = .ready, showsLogin: Bool? = nil) {
        self.offer = offer
        self.nick = nick ?? ""
        self.phase = phase
        self.showsLogin = showsLogin ?? QuickConnectSheet.opensLogin(KnownNetworks.accountLogin(for: offer.network), phase: phase)
    }

    /// Quick Connect for joining `channel` (Discover, Find Channels, the
    /// welcome screen, a channel link).
    convenience init(channel: DiscoveredChannel, nick: String? = nil, phase: Phase = .ready, showsLogin: Bool? = nil) {
        self.init(offer: QuickConnectOffer(channel: channel), nick: nick, phase: phase, showsLogin: showsLogin)
    }

    /// The channel to join; nil to connect only.
    var channel: DiscoveredChannel? { offer.channel }
    var accountLogin: KnownNetwork.AccountLogin { KnownNetworks.accountLogin(for: offer.network) }
    var nickProblem: String? { NetworkDraft.nickProblem(nick) }
    var isWorking: Bool { if case .working = phase { true } else { false } }

    /// The network as Vela connects to it: Vela's own values for a network
    /// it knows (with TLS), or, once Connect Without Encryption was chosen,
    /// the link's plain address.
    func network(app: AppModel) -> DiscoveryNetwork {
        if connectsWithoutEncryption, let plain = offer.plainNetwork { return plain }
        return app.discovery.networkToAdd(for: offer.network)
    }

    /// The account: the nickname as typed, until it's edited.
    var account: String {
        get { editedAccount ?? nick }
        set { editedAccount = newValue }
    }

    /// The login to connect with: only while the fold is open, and with a
    /// password.
    var login: ChannelDiscovery.Login? {
        guard accountLogin != .unavailable, showsLogin, !password.isEmpty else { return nil }
        return ChannelDiscovery.Login(account: account.trimmingCharacters(in: .whitespaces), password: password)
    }

    /// Whether Connect Without Encryption would send a password too: the
    /// login's, while the fold is open with one.
    var sendsPasswordWithoutEncryption: Bool { login != nil }

    /// Fills in what it starts with, once (not again when the sheet is
    /// built again): the nickname, and the network a failure shown from
    /// the start is about.
    func prepare(app: AppModel) {
        guard !isPrepared else { return }
        isPrepared = true
        if nick.isEmpty { nick = app.discovery.preferredNick ?? NetworkDraft.defaultNick }
        if addedNetwork == nil, case .failed = phase {
            addedNetwork = app.discovery.session(for: app.discovery.networkToAdd(for: offer.network))?.id
        }
    }

    /// Connect and Join (or Connect), or Try Again: adds the network (or
    /// connects the one it added again) and joins, reporting each step.
    /// The task is the model's, so it goes on while the sheet is built
    /// again.
    func connect(app: AppModel, uiState: UIState) {
        start(app: app, uiState: uiState, address: nil)
    }

    /// Connect Without Encryption: only for an `irc://` link, only once
    /// its secure connection failed (the network it added stays, and
    /// connects to the link's plain address from now on), and only when
    /// you choose it.
    func connectWithoutEncryption(app: AppModel, uiState: UIState) {
        guard let plain = offer.plainNetwork, addedNetwork != nil, case .failed(let error) = phase,
              error.fix == .connectWithoutEncryption
        else { return }
        connectsWithoutEncryption = true
        start(app: app, uiState: uiState, address: plain)
    }

    private func start(app: AppModel, uiState: UIState, address: DiscoveryNetwork?) {
        guard !isWorking, nickProblem == nil else { return }
        let offer = offer
        let nick = nick.trimmingCharacters(in: .whitespaces)
        let login = login
        // The account logged in with stays, if the nickname changes.
        if let login { editedAccount = login.account }
        let networkName = network(app: app).name
        let retrying = addedNetwork
        YourIdentity.keepFirst(nick: nick, settings: app.settings)
        if retrying == nil { networksBefore = Set(app.sessions.map(\.id)) }
        phase = .working(.connecting)
        task = Task {
            let report: (ChannelDiscovery.JoinStep) -> Void = { step in
                self.phase = .working(step)
                StatusAnnouncement.post(QuickConnectText.progress(step, channel: offer.channel?.name ?? "", network: networkName))
            }
            do {
                // With the fold closed or empty, no login from now on.
                switch offer.goal {
                case .join(let channel, let key):
                    let buffer = if let retrying {
                        try await app.discovery.retryJoin(channel, on: retrying, nick: nick, login: login ?? .noAccount, address: address, progress: report)
                    } else {
                        try await app.discovery.join(channel, key: key, nick: nick, login: login, progress: report)
                    }
                    StatusAnnouncement.post(QuickConnectText.joined(buffer.name, network: networkName))
                case .channelList, .conversation:
                    let session = if let retrying {
                        try await app.discovery.retryConnect(on: retrying, nick: nick, login: login ?? .noAccount, address: address, progress: report)
                    } else {
                        try await app.discovery.connect(to: offer.network, nick: nick, login: login, progress: report)
                    }
                    StatusAnnouncement.post(QuickConnectText.connected(network: networkName))
                    connected(session, app: app, uiState: uiState)
                }
                uiState.showsDiscover = false
                isFinished = true
            } catch is CancellationError {
                // Cancel: handled there.
            } catch {
                guard !Task.isCancelled else { return }
                addedNetwork = addedNetwork ?? newlyAddedNetwork(app: app)
                var problem = error as? DiscoveryError ?? Self.problem(error, offer: offer, network: networkName)
                // An irc:// link's secure connection, which didn't work:
                // say so, and offer the plain one it doesn't ask for.
                if offer.plainNetwork != nil, !connectsWithoutEncryption,
                   let added = addedNetwork.flatMap({ app.session(for: $0) }), !added.isConnected,
                   let insecure = problem.withoutSecureConnection {
                    problem = insecure
                }
                if problem.fix == .logIn { showsLogin = true }
                phase = .failed(problem)
                StatusAnnouncement.post([problem.errorDescription, problem.recoverySuggestion].compactMap { $0 }.joined(separator: " "))
            }
        }
    }

    /// Once a network without a channel is connected: the private
    /// conversation the link named (started as `/query` does: nothing is
    /// sent), or the network's console with its channel list over it.
    private func connected(_ session: NetworkSession, app: AppModel, uiState: UIState) {
        switch offer.goal {
        case .conversation(let nick):
            let existing = session.buffer(named: nick).flatMap { $0.kind == .query ? $0 : nil }
            app.select(existing ?? session.ensureBuffer(name: nick, kind: .query))
        case .channelList:
            app.select(session.serverBuffer)
            uiState.showLinkChannelList(session.id)
        case .join:
            break
        }
    }

    /// A failure that isn't one Quick Connect knows, in the server's or
    /// the system's words.
    private static func problem(_ error: any Error, offer: QuickConnectOffer, network: String) -> DiscoveryError {
        if let channel = offer.channel {
            return .refused(channel: channel.name, network: network, reason: error.localizedDescription)
        }
        return .cannotConnect(network: network, reason: error.localizedDescription)
    }

    /// Cancel while connecting: stops, and a network this just added goes
    /// again, since you changed your mind before it was any use. After Try
    /// Again it had stayed already.
    func cancel(app: AppModel) {
        stop()
        if addedNetwork == nil, let id = newlyAddedNetwork(app: app), !app.isDemo {
            app.removeNetwork(id: id)
        }
    }

    /// Stops a join in progress, if there is one: the sheet went for
    /// good.
    func stop() {
        task?.cancel()
        task = nil
    }

    /// The network Connect and Join added: the offer's, and new since.
    private func newlyAddedNetwork(app: AppModel) -> UUID? {
        guard let session = app.discovery.session(for: app.discovery.networkToAdd(for: offer.network)),
              !networksBefore.contains(session.id)
        else { return nil }
        return session.id
    }
}
