// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaCore

/// Quick Connect's state: what's typed, where it's got to, and the join
/// under way. It's a model rather than the sheet's own state so it
/// outlives the sheet's content: on iPhone and iPad a new text size builds
/// that again (`rebuildsForTextSize()`), and the nickname, the login, the
/// phase and a join in progress all carry on through it, shown as they go.
/// The request that opens the sheet (`QuickConnectRequest`) owns it.
@Observable
final class QuickConnectModel {
    typealias Phase = QuickConnectSheet.Phase

    let channel: DiscoveredChannel
    var nick: String
    var phase: Phase
    /// The network this sheet added, once joining it didn't work.
    var addedNetwork: UUID?
    /// The "I have an account" fold: open (it logs in only while open).
    var showsLogin: Bool
    /// The account, once edited or used; until then it's the nickname.
    var editedAccount: String?
    var password = ""
    /// The channel is open: the sheet closes, now or as it shows again.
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
    init(channel: DiscoveredChannel, nick: String? = nil, phase: Phase = .ready, showsLogin: Bool? = nil) {
        self.channel = channel
        self.nick = nick ?? ""
        self.phase = phase
        self.showsLogin = showsLogin ?? QuickConnectSheet.opensLogin(KnownNetworks.accountLogin(for: channel.network), phase: phase)
    }

    var accountLogin: KnownNetwork.AccountLogin { KnownNetworks.accountLogin(for: channel.network) }
    var nickProblem: String? { NetworkDraft.nickProblem(nick) }
    var isWorking: Bool { if case .working = phase { true } else { false } }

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

    /// Fills in what it starts with, once (not again when the sheet is
    /// built again): the nickname, and the network a failure shown from
    /// the start is about.
    func prepare(app: AppModel) {
        guard !isPrepared else { return }
        isPrepared = true
        if nick.isEmpty { nick = app.discovery.preferredNick ?? NetworkDraft.defaultNick }
        if addedNetwork == nil, case .failed = phase {
            addedNetwork = app.discovery.session(for: app.discovery.networkToAdd(for: channel))?.id
        }
    }

    /// Connect and Join, or Try Again: adds the network (or connects the
    /// one it added again) and joins, reporting each step. The task is the
    /// model's, so it goes on while the sheet is built again.
    func connect(app: AppModel, uiState: UIState) {
        guard !isWorking, nickProblem == nil else { return }
        let channel = channel
        let nick = nick.trimmingCharacters(in: .whitespaces)
        let login = login
        // The account logged in with stays, if the nickname changes.
        if let login { editedAccount = login.account }
        let networkName = app.discovery.networkToAdd(for: channel).name
        let retrying = addedNetwork
        if retrying == nil { networksBefore = Set(app.sessions.map(\.id)) }
        phase = .working(.connecting)
        task = Task {
            let report: (ChannelDiscovery.JoinStep) -> Void = { step in
                self.phase = .working(step)
                StatusAnnouncement.post(QuickConnectText.progress(step, channel: channel.name, network: networkName))
            }
            do {
                let buffer = if let retrying {
                    // With the fold closed or empty, no login from now on.
                    try await app.discovery.retryJoin(channel, on: retrying, nick: nick, login: login ?? .noAccount, progress: report)
                } else {
                    try await app.discovery.join(channel, nick: nick, login: login, progress: report)
                }
                StatusAnnouncement.post(QuickConnectText.joined(buffer.name, network: networkName))
                uiState.showsDiscover = false
                isFinished = true
            } catch is CancellationError {
                // Cancel: handled there.
            } catch {
                guard !Task.isCancelled else { return }
                addedNetwork = addedNetwork ?? newlyAddedNetwork(app: app)
                let problem = error as? DiscoveryError
                    ?? .refused(channel: channel.name, network: networkName, reason: error.localizedDescription)
                if problem.fix == .logIn { showsLogin = true }
                phase = .failed(problem)
                StatusAnnouncement.post([problem.errorDescription, problem.recoverySuggestion].compactMap { $0 }.joined(separator: " "))
            }
        }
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

    /// The network Connect and Join added: the channel's, and new since.
    private func newlyAddedNetwork(app: AppModel) -> UUID? {
        guard let session = app.discovery.session(for: app.discovery.networkToAdd(for: channel)),
              !networksBefore.contains(session.id)
        else { return nil }
        return session.id
    }
}
