// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

/// A CHATHISTORY command sent and not answered yet
/// (``NetworkSession/historyRequests``).
enum HistoryRequest: Equatable {
    /// A page of a catch-up (``CatchUp/id``): what was said while Vela was
    /// away.
    case catchUp(UInt64)
    /// Older history, loaded by scrolling up.
    case older
}

/// A conversation catching up after connecting.
struct CatchUp {
    /// Tells it from one that took its place (a rejoin while it ran), whose
    /// pages may still be on their way.
    let id: UInt64
    /// The target, as named.
    let name: String
    /// The newest message Vela had there: everything after it was missed.
    /// Nil when Vela had nothing to go by: the newest page is all it asks
    /// for, and older ones load as you scroll up.
    let floor: Date?
    /// Lines a page asks for.
    let pageSize: Int
    /// Found with TARGETS, not open here: its first message opens it.
    let opensByMessage: Bool
    /// Lines its pages have brought.
    var received = 0
    /// The oldest line they brought: the next page ends there.
    var oldest: Date?
    /// A page brought something newer than where you'd read.
    var hasNews = false
    /// The page in flight took one of ``NetworkSession/catchUpQueue``'s turns.
    var tookTurn = false
}

/// Asking who messaged you while Vela was away (`CHATHISTORY TARGETS`).
struct MissedConversations {
    /// Where it looks from: the newest message Vela had on the network.
    let since: Date
    /// The answer's batch, once it starts.
    var batchID: String?
    /// The conversations the answer named.
    var names: [String] = []
    /// The ones it found whose first page hasn't come yet (folded names).
    var waiting: Set<String> = []
    /// The answer has ended.
    var answered = false
}

// MARK: - Catching up after connecting (IRCv3 `draft/chathistory`)

/// A bouncer such as soju keeps what's said while Vela is away and, once
/// Vela turns `draft/chathistory` on, plays nothing back by itself: Vela
/// asks, in every conversation.
///
/// - **Channels** as they're joined, and **private conversations** open
///   here once connected, ask for what was said after the newest message
///   Vela has there (``catchUpPoint(for:received:)``): first the newest page
///   (`LATEST <target> timestamp=…`), then, while pages come back full, the
///   page before the oldest so far (`BEFORE`), until a page reaches that
///   message or comes back short. With nothing to go by, the newest page
///   (`LATEST <target> *`) is all, and older ones load as you scroll up.
/// - **Private conversations not open here**: `CHATHISTORY TARGETS` lists
///   who messaged you since the newest message Vela has on the network, and
///   each catches up the same way, opening with its first message.
/// - **Taking turns.** A channel's first page goes as it's joined, as it
///   always has. The pages after it, and the first pages of conversations
///   TARGETS found, take turns, ``catchUpPagesAtOnce`` at a time per
///   connection and the conversation on screen first, so hundreds of busy
///   channels never fill the send queue (flood control) ahead of what you
///   type.
/// - **A limit, and no silent gap.** At ``catchUpLineLimit`` lines (or the
///   lines a conversation keeps in memory, if fewer) a conversation stops.
///   What's left is a gap: the lines older than what it fetched let go of
///   their place (they're saved, and on the server), and scrolling up loads
///   the gap from the server before anything saved
///   (``BufferModel/historyGapFloor``).
/// - **Cut short.** A catch-up the connection drops in the middle of starts
///   over next time from the same message (``BufferModel/unfinishedCatchUpFloor``),
///   so the pages it didn't get aren't skipped.
/// - **Unread, never notified.** What's fetched after where you'd read
///   counts as unread, and mentions go to Activity, like any replayed line
///   (`countReplayed`); nothing fetched notifies.
///
/// Answers are matched to requests by target, in the order sent
/// (``historyRequests``): a server answers a connection's commands in order.
extension NetworkSession {
    /// The most lines one catch-up brings a conversation.
    static let catchUpLineLimit = 1000

    /// Catch-up pages taking turns (``catchUpQueue``) sent at once, per
    /// connection.
    static let catchUpPagesAtOnce = 2

    /// The most lines a catch-up brings here: ``catchUpLineLimit``, or what
    /// the conversation keeps in memory (`chat.scrollbackInMemory`) if
    /// that's fewer, since more would only be let go again.
    var catchUpLineCap: Int {
        min(Self.catchUpLineLimit, max(1, host?.behavior.scrollbackInMemory ?? Self.catchUpLineLimit))
    }

    // MARK: Requests and answers

    /// Sends `CHATHISTORY <command>`, whose answer for `target` is `request`.
    func sendHistory(_ command: String, target: String, as request: HistoryRequest) {
        historyRequests[fold(target), default: []].append(request)
        sendRaw("CHATHISTORY \(command)")
    }

    /// What the next answer for `target` answers, taken off its list: nil
    /// when nothing was asked.
    func takeHistoryRequest(for target: String) -> HistoryRequest? {
        let folded = fold(target)
        guard var pending = historyRequests[folded], !pending.isEmpty else { return nil }
        let request = pending.removeFirst()
        historyRequests[folded] = pending.isEmpty ? nil : pending
        return request
    }

    /// `FAIL CHATHISTORY <code> <subcommand> <target> :<description>`: the
    /// request for that target won't be answered. (The server's words go
    /// to the console as any FAIL's do.)
    func historyRequestFailed(_ message: IRCMessage) {
        // A server that can't list conversations (`FAIL CHATHISTORY
        // INVALID_PARAMS TARGETS :…`): nothing more to wait for.
        if message.param(2) == "TARGETS" {
            if missedConversations?.batchID == nil { missedConversations = nil }
            return
        }
        guard message.params.count >= 5, let target = message.param(3),
              let request = takeHistoryRequest(for: target) else { return }
        switch request {
        case .older:
            buffer(named: target)?.isLoadingHistory = false
        case .catchUp(let id):
            guard let state = catchingUp[fold(target)], state.id == id else { return }
            if state.tookTurn { catchUpPagesSent -= 1 }
            // What it brought stays; what it didn't waits for scrolling up.
            finishCatchUp(state, leavesGap: state.oldest != nil)
            sendNextCatchUpPages()
            completeMissedConversationsIfDone()
        }
    }

    /// The connection dropped: nothing asked will be answered. Catch-ups
    /// under way start over next time, from where they started (their
    /// buffers keep it), and so does asking who messaged you.
    func catchUpsInterrupted() {
        for (folded, requests) in historyRequests where requests.contains(.older) {
            bufferIndex[folded]?.isLoadingHistory = false
        }
        historyRequests = [:]
        catchingUp = [:]
        catchUpQueue = []
        catchUpPagesSent = 0
        if let missed = missedConversations {
            missedConversations = MissedConversations(since: missed.since)
        }
    }

    // MARK: Catching up

    /// Catches `buffer` up on what was said while Vela was away: a channel
    /// as it's joined, a private conversation once connected.
    func catchUp(_ buffer: BufferModel) {
        guard supportsChatHistory, buffer.kind != .server else { return }
        // Read before your own JOIN line is added (see catchUpPoint(for:received:)).
        let received = buffer.newestReceivedAt
        Task { [weak self] in
            guard let self else { return }
            let floor = await self.catchUpPoint(for: buffer, received: received)
            self.startCatchUp(buffer.name, floor: floor, opensByMessage: false)
        }
    }

    private func startCatchUp(_ name: String, floor: Date?, opensByMessage: Bool) {
        let folded = fold(name)
        guard isConnected else { return }
        // A rejoin while one runs (after a kick, say, or one the server
        // never answered) takes its place, from where it started (the
        // floor is the buffer's unfinished one). Its pages still on their
        // way bring their lines, and nothing more.
        if let running = catchingUp.removeValue(forKey: folded) {
            if running.tookTurn { catchUpPagesSent -= 1 }
            catchUpQueue.removeAll { $0 == folded }
        }
        nextCatchUpID &+= 1
        let state = CatchUp(id: nextCatchUpID, name: name, floor: floor, pageSize: historyLimit, opensByMessage: opensByMessage)
        catchingUp[folded] = state
        if let floor { bufferIndex[folded]?.unfinishedCatchUpFloor = floor }
        if opensByMessage {
            // TARGETS can name dozens at once: they take turns.
            catchUpQueue.append(folded)
            sendNextCatchUpPages()
        } else {
            sendHistory(pageCommand(for: state), target: name, as: .catchUp(state.id))
        }
    }

    /// `folded`'s conversation closed: its catch-up stops, and a page on its
    /// way brings nothing (see `handle`).
    func stopCatchingUp(_ folded: String) {
        guard let state = catchingUp.removeValue(forKey: folded) else { return }
        if state.tookTurn { catchUpPagesSent -= 1 }
        catchUpQueue.removeAll { $0 == folded }
        missedConversations?.waiting.remove(folded)
        sendNextCatchUpPages()
        completeMissedConversationsIfDone()
    }

    /// The page `state` asks for next: the newest lines after its floor,
    /// then the page before the oldest line so far.
    private func pageCommand(for state: CatchUp) -> String {
        if let oldest = state.oldest {
            // The oldest line's own millisecond too, in case lines stamped
            // alike were cut off at the page's end (copies are dropped).
            return "BEFORE \(state.name) timestamp=\(IRCTime.format(oldest.addingTimeInterval(0.001))) \(state.pageSize)"
        }
        if let floor = state.floor {
            return "LATEST \(state.name) timestamp=\(IRCTime.format(floor)) \(state.pageSize)"
        }
        return "LATEST \(state.name) * \(state.pageSize)"
    }

    /// A catch-up's page arrived: the conversation is caught up, or at its
    /// limit, or its page before waits for a turn.
    func catchUpPageEnded(_ page: HistoryBatch, id: UInt64, cutShort: Bool) {
        guard var state = catchingUp[page.target], state.id == id else { return }
        if state.tookTurn {
            catchUpPagesSent -= 1
            state.tookTurn = false
        }
        // The connection dropped: the next catch-up starts over.
        guard !cutShort else {
            catchingUp[page.target] = state
            return
        }
        // Closed meanwhile, or found with TARGETS and nothing came: no more
        // pages (the answer would open it).
        guard bufferIndex[page.target] != nil else {
            catchingUp[page.target] = nil
            missedConversations?.waiting.remove(page.target)
            sendNextCatchUpPages()
            completeMissedConversationsIfDone()
            return
        }
        // A conversation the page opened keeps where it started from now.
        if let floor = state.floor, let buffer = bufferIndex[page.target], buffer.unfinishedCatchUpFloor == nil {
            buffer.unfinishedCatchUpFloor = floor
        }
        missedConversations?.waiting.remove(page.target)
        state.received += page.count
        state.hasNews = state.hasNews || page.hasNews
        let previous = state.oldest
        if let oldest = page.oldest { state.oldest = min(previous ?? oldest, oldest) }
        let wentBack = state.oldest.map { oldest in previous.map { oldest < $0 } ?? true } ?? false
        let reachedFloor = state.floor.map { floor in page.oldest.map { $0 <= floor } ?? true } ?? true
        if reachedFloor || page.count < state.pageSize {
            finishCatchUp(state, leavesGap: false)
        } else if !wentBack || state.received >= catchUpLineCap {
            finishCatchUp(state, leavesGap: true)
        } else {
            catchingUp[page.target] = state
            catchUpQueue.append(page.target)
        }
        sendNextCatchUpPages()
        completeMissedConversationsIfDone()
    }

    private func finishCatchUp(_ state: CatchUp, leavesGap: Bool) {
        let folded = fold(state.name)
        catchingUp[folded] = nil
        missedConversations?.waiting.remove(folded)
        guard let buffer = bufferIndex[folded] else { return }
        buffer.unfinishedCatchUpFloor = nil
        if leavesGap, let floor = state.floor, let oldest = state.oldest {
            // More was missed than one catch-up brings. What's older than
            // the lines it brought lets go of its place (it's saved, and on
            // the server), so nothing hides the gap: scrolling up loads it
            // from the server first.
            buffer.dropLines(before: oldest)
            buffer.historyGapFloor = min(buffer.historyGapFloor ?? floor, floor)
        }
        // Caught up on lines missed while away: the list lands on them.
        if state.hasNews { buffer.catchUps &+= 1 }
        // A conversation it opened asks for its read marker, as the ones
        // open as Vela connects do (NetworkSession+ReadMarkers.swift).
        if state.opensByMessage, buffer.kind == .query, supportsReadMarkers {
            sendRaw("MARKREAD \(buffer.name)")
        }
    }

    /// Sends the pages waiting for a turn, while there are turns free: the
    /// conversation on screen first.
    private func sendNextCatchUpPages() {
        while catchUpPagesSent < Self.catchUpPagesAtOnce, isConnected, !catchUpQueue.isEmpty {
            let index = catchUpQueue.firstIndex { folded in
                bufferIndex[folded].map { host?.isBufferVisible($0.id) ?? false } ?? false
            } ?? catchUpQueue.startIndex
            let folded = catchUpQueue.remove(at: index)
            guard var state = catchingUp[folded] else { continue }
            state.tookTurn = true
            catchingUp[folded] = state
            catchUpPagesSent += 1
            sendHistory(pageCommand(for: state), target: state.name, as: .catchUp(state.id))
        }
    }

    // MARK: Conversations missed

    /// Once connected: asks who messaged you since the newest message Vela
    /// has on the network (`CHATHISTORY TARGETS`). Each one with no
    /// conversation open here catches up (open ones already do), opening
    /// with its first message. With nothing to go by (just launched, with
    /// history not saved), there's nothing to ask.
    func requestMissedConversations() {
        guard supportsChatHistory, !isBouncerControl else { return }
        let received = newestReceivedAt
        Task { [weak self] in
            guard let self else { return }
            let point = await self.catchUpPoint(for: nil, received: received)
            // One cut short looks from where it looked.
            guard self.isConnected, let since = [point, self.missedConversations?.since].compactMap({ $0 }).min() else { return }
            self.missedConversations = MissedConversations(since: since)
            // The later bound first: the newest first, so a limit leaves out
            // the longest ago. A day's leeway for a server clock ahead.
            let until = Date().addingTimeInterval(86_400)
            self.sendRaw("CHATHISTORY TARGETS timestamp=\(IRCTime.format(until)) timestamp=\(IRCTime.format(since)) \(self.historyLimit)")
        }
    }

    /// A `draft/chathistory-targets` batch began: the answer.
    func missedConversationsStarted(_ batch: IRCBatch) {
        guard let missed = missedConversations, missed.batchID == nil, !missed.answered else { return }
        missedConversations?.batchID = batch.id
    }

    /// `CHATHISTORY TARGETS <target> <time>`, in the answer.
    func missedConversationNamed(_ target: String, in batch: IRCBatch) {
        guard missedConversations?.batchID == batch.id else { return }
        missedConversations?.names.append(target)
    }

    /// The answer ended: the conversations it named that aren't open here
    /// catch up.
    func missedConversationsEnded(cutShort: Bool) {
        guard var missed = missedConversations, !cutShort else { return }
        var found: [String] = []
        for name in missed.names where isMissedConversation(name) && missed.waiting.insert(fold(name)).inserted {
            found.append(name)
        }
        missed.batchID = nil
        missed.names = []
        missed.answered = true
        missedConversations = missed
        for name in found {
            startCatchUp(name, floor: missed.since, opensByMessage: true)
        }
        completeMissedConversationsIfDone()
    }

    /// Whether a conversation TARGETS named is one to fetch here: someone's,
    /// with no conversation open (open ones catch up already, and channels
    /// as they're joined), and not you, the bouncer's service, ZNC's
    /// modules (`*status`) or a server (`irc.example.net`).
    private func isMissedConversation(_ name: String) -> Bool {
        guard !name.isEmpty, !isupport.isChannel(name), !isSelf(name), bufferIndex[fold(name)] == nil,
              !name.hasPrefix("*"), !name.contains(".") else { return false }
        if let service = bouncerServiceNick, fold(service) == fold(name) { return false }
        return true
    }

    private func completeMissedConversationsIfDone() {
        if let missed = missedConversations, missed.answered, missed.waiting.isEmpty {
            missedConversations = nil
        }
    }
}
