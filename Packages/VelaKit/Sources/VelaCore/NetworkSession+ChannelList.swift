// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

/// A channel a network lists in reply to LIST (RPL_LIST).
nonisolated public struct ListedChannel: Sendable, Hashable {
    public var name: String
    /// People in it, as the server counted them.
    public var users: Int
    /// The topic, with the server's mode prefix ("[+nt] ") removed.
    public var topic: String

    public init(name: String, users: Int, topic: String) {
        self.name = name
        self.users = users
        self.topic = topic
    }
}

/// What a channel list request came back with.
nonisolated public struct ChannelListResult: Sendable, Equatable {
    public var channels: [ListedChannel]
    /// Why the list is missing or partial: the server refused, asked to
    /// wait, or took too long. Nil for a whole list.
    public var problem: String?

    public init(channels: [ListedChannel], problem: String? = nil) {
        self.channels = channels
        self.problem = problem
    }
}

/// One LIST waiting for its replies.
@MainActor
final class ChannelListRequest {
    let id = UUID()
    var channels: [ListedChannel] = []
    let progress: (@MainActor (Int) -> Void)?
    private var continuation: CheckedContinuation<ChannelListResult, Never>?

    init(progress: (@MainActor (Int) -> Void)?, continuation: CheckedContinuation<ChannelListResult, Never>) {
        self.progress = progress
        self.continuation = continuation
    }

    func finish(problem: String? = nil) {
        continuation?.resume(returning: ChannelListResult(channels: channels, problem: problem))
        continuation = nil
    }
}

extension NetworkSession {
    /// Whether the network filters LIST by name itself (`ELIST=M`), so a
    /// search asks for `*text*` instead of every channel.
    public var listsByMask: Bool {
        isupport.tokens["ELIST"]?.uppercased().contains("M") ?? false
    }

    /// Whether the network can count people in LIST (`ELIST=U`): `>N`.
    public var listsByUserCount: Bool {
        isupport.tokens["ELIST"]?.uppercased().contains("U") ?? false
    }

    /// Asks the network for its channels: those whose names match `mask`
    /// (`*swift*`) when it can filter by name, and with more than
    /// `minUsers` people when it can count. Replies aren't shown in the
    /// console. Requests are answered in the order they're sent; one that
    /// takes longer than ``channelListTimeout`` comes back with what had
    /// arrived and a problem.
    public func listChannels(
        matching mask: String? = nil,
        minUsers: Int? = nil,
        progress: (@MainActor (Int) -> Void)? = nil
    ) async -> ChannelListResult {
        guard isConnected else {
            return ChannelListResult(channels: [], problem: "\(displayName) isn't connected.")
        }
        var targets: [String] = []
        if let mask, !mask.isEmpty, listsByMask { targets.append(mask) }
        if let minUsers, minUsers > 0, listsByUserCount { targets.append(">\(minUsers - 1)") }
        let params = targets.isEmpty ? [] : [targets.joined(separator: ",")]
        return await withCheckedContinuation { continuation in
            let request = ChannelListRequest(progress: progress, continuation: continuation)
            channelListRequests.append(request)
            send(IRCMessage(command: "LIST", params: params))
            let timeout = channelListTimeout
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.finishChannelList(request.id, problem: "\(self?.displayName ?? "The network") took too long to list its channels.")
            }
        }
    }

    /// Handles the numerics of a channel list Vela asked for. False when
    /// there's no such request, so they show as usual (`/list` typed by
    /// hand).
    func handleChannelListReply(_ command: String, _ params: [String]) -> Bool {
        guard let request = channelListRequests.first else { return false }
        switch command {
        case "321":   // RPL_LISTSTART
            return true
        case "322":   // RPL_LIST: <channel> <users> :<topic>
            guard params.count >= 2 else { return true }
            let topic = params.count >= 3 ? ChannelTopic.withoutModes(params[2]) : ""
            request.channels.append(ListedChannel(name: params[0], users: Int(params[1]) ?? 0, topic: topic))
            if request.channels.count % 250 == 0 { request.progress?(request.channels.count) }
            return true
        case "323":   // RPL_LISTEND
            finishChannelList(request.id)
            return true
        case "263", "416":   // RPL_TRYAGAIN, ERR_TOOMANYMATCHES
            finishChannelList(request.id, problem: params.last ?? "\(displayName) refused to list its channels.")
            return true
        default:
            return false
        }
    }

    func finishChannelList(_ id: UUID, problem: String? = nil) {
        guard let index = channelListRequests.firstIndex(where: { $0.id == id }) else { return }
        let request = channelListRequests.remove(at: index)
        request.progress?(request.channels.count)
        request.finish(problem: problem)
    }

    /// Fails every list still waiting, as when the connection drops.
    func failChannelLists(_ problem: String) {
        let requests = channelListRequests
        channelListRequests = []
        for request in requests { request.finish(problem: problem) }
    }

}
