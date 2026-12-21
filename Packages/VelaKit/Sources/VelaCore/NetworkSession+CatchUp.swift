// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

/// What a CHATHISTORY command sent asks for (``PendingHistory``).
enum HistoryRequest: Equatable {
    /// A page of a catch-up (``CatchUp/id``): what was said while Vela was
    /// away.
    case catchUp(UInt64)
    /// Older history, loaded by scrolling up.
    case older
    /// Scrolling up into the gap a catch-up left
    /// (``BufferModel/historyGapFloor``).
    case gap
    /// Older history asked for before a catch-up let go of the lines it was
    /// asked from: its lines would land above the gap, so they're dropped.
    case discarded
    /// `CHATHISTORY TARGETS`: who messaged you while you were away.
    case targets
}

/// A CHATHISTORY command sent and not answered yet.
struct PendingHistory {
    /// Tells it apart for its time limit.
    let serial: UInt64
    /// Its target, folded; nil for TARGETS.
    let target: String?
    var request: HistoryRequest
    /// Where a page before a line was asked to end.
    var from: HistoryBound?
    /// Lines asked for.
    var asked: Int?
}

/// Where a page of the lines before one (`CHATHISTORY BEFORE`) was asked
/// to end, to tell whether it brought anything older
/// (``NetworkSession/pageBound(before:msgid:skipping:)``).
struct HistoryBound: Equatable {
    enum Reference: Equatable {
        /// By the line's msgid: exactly the lines before it, in the
        /// server's order, however many are stamped alike.
        case msgid(String)
        /// By its time, a millisecond on: lines stamped alike with it that
        /// a page cut off come too (it comes again, and copies are dropped).
        case millisecondOn
        /// By its time, before it: past lines stamped alike that a page
        /// couldn't hold (``BufferModel/historySkipsMillisecond``).
        case before
    }

    /// The line's time.
    let time: Date
    let reference: Reference

    /// As CHATHISTORY takes it.
    var argument: String {
        switch reference {
        case .msgid(let msgid): "msgid=\(msgid)"
        case .millisecondOn: "timestamp=\(IRCTime.format(time.addingTimeInterval(0.001)))"
        case .before: "timestamp=\(IRCTime.format(time))"
        }
    }

    /// Whether `page`, asked for this way, brought anything from before
    /// the line. Asked by time a millisecond on, a page of lines all
    /// stamped like it (more than a page holds) didn't, and the next asked
    /// the same way would bring the same.
    func wentBack(_ page: NetworkSession.HistoryBatch) -> Bool {
        switch reference {
        case .msgid(let msgid): page.count > 0 && page.oldestMsgid != msgid
        case .millisecondOn, .before: page.oldest.map { $0 < time } ?? false
        }
    }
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
    /// Where this run's pages stop: `floor`, or, picking up one cut short,
    /// the newest line it had (`resume`, see ``startCatchUp``).
    var stop: Date?
    /// Picking up a catch-up cut short: once the pages reach `stop`, they
    /// go on from the oldest line it had brought.
    var resume: Date?
    /// Lines its pages have added (not copies of lines already here): at
    /// ``NetworkSession/catchUpLineCap`` it stops.
    var kept = 0
    /// Lines its pages have brought, copies too.
    var fetched = 0
    /// The oldest line they brought: the next page ends there.
    var oldest: Date?
    /// That line's msgid.
    var oldestMsgid: String?
    /// A page asked for from this time brought nothing older: the next goes
    /// past lines stamped alike (``HistoryBound/Reference/before``).
    var skipsMillisecond: Date?
    /// A page brought something newer than where you'd read.
    var hasNews = false
    /// The page in flight took one of ``NetworkSession/catchUpQueue``'s turns.
    var tookTurn = false
}

/// Asking who messaged you while you were away (`CHATHISTORY TARGETS`).
struct MissedConversations {
    /// Where it looks from: the newest message Vela had on the network.
    let since: Date
    /// The answer's batch, once it starts.
    var batchID: String?
    /// The conversations the answer named, with their newest message.
    var names: [(name: String, newest: Date?)] = []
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
///   Vela has there, or, with none (after a relaunch with history off),
///   after where you'd read
///   (``catchUpPoint(for:received:readAt:)``): first the newest
///   page (`LATEST <target> timestamp=…`), then, while pages come back
///   full, the page before the oldest so far (`BEFORE`), until a page
///   reaches that point or comes back short. With nothing to go by (never
///   read), the newest page (`LATEST <target> *`) is all, and older ones
///   load as you scroll up.
/// - **Private conversations not open here**: `CHATHISTORY TARGETS` lists
///   who messaged you since the newest message Vela has on the network (or,
///   with none, the newest read position there), and each catches up the
///   same way, opening with its first message. One you closed stays closed
///   unless there's something newer than what it had.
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
///   (``BufferModel/historyGapFloor``). The gap is kept in memory only.
/// - **Cut short.** A catch-up the connection drops in the middle picks up
///   next time: what came since, then on from the oldest line it had
///   brought, down to where it started (``BufferModel/unfinishedCatchUpFloor``).
/// - **Pages by msgid, where the server takes them.** A page before the
///   oldest line so far names it by msgid where the server says it can
///   (`MSGREFTYPES`, as Ergo does), which is exact. soju 0.11 takes only
///   timestamps: the page asks from a millisecond after the line, so lines
///   stamped alike that the last page cut off come too (copies are
///   dropped). When more lines share that millisecond than a page holds, a
///   page brings nothing older; the next goes on from before that
///   millisecond, and the lines in it that didn't fit can't be asked for.
///   A page never asks the same thing twice.
/// - **One change a page.** A page's lines land in the conversation out of
///   sight, and show all at once when it ends
///   (``BufferModel/stageLines()``), so the list on screen lays itself out
///   once a page, not once a line.
/// - **Unread, never notified.** What's fetched after where you'd read
///   counts as unread, and mentions go to Activity, like any replayed line
///   (`countReplayed`); nothing fetched notifies.
/// - **Quiet failures.** A catch-up or TARGETS the server can't answer is
///   noted in the network's console, not in the conversation you're in.
///
/// **Matching answers.** A server answers a connection's commands in order,
/// and CHATHISTORY commands go out in the order they're asked for (each
/// waits for the one before, `historySends`), so ``historyRequests`` is
/// one list, oldest first. A batch for a target answers the oldest request
/// for it, and the ones before that got no answer Vela could tell (a FAIL
/// it couldn't place, say). A FAIL naming a request's target answers it;
/// one naming none answers the oldest. A request with no answer at all
/// gives up after ``historyAnswerTimeout``.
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

    /// Whether a page of `count` lines, asked for `asked` at a time, is
    /// full: there may be more. The server's limit (its `CHATHISTORY`
    /// token) counts as it is now: a page sized before the server said it
    /// comes back at most that long.
    func isFullPage(_ count: Int, asked: Int) -> Bool {
        count >= min(asked, historyLimit)
    }

    // MARK: Requests and answers

    /// Sends `CHATHISTORY <command>`, which asks for `request` (for
    /// `target`, nil for TARGETS): `asked` lines, before `from`.
    func sendHistory(_ command: String, target: String?, as request: HistoryRequest, from: HistoryBound? = nil, asked: Int? = nil) {
        nextHistorySerial &+= 1
        let serial = nextHistorySerial
        historyRequests.append(PendingHistory(serial: serial, target: target.map(fold), request: request, from: from, asked: asked))
        guard let client else { return }
        let line = "CHATHISTORY \(command)"
        let timeout = historyAnswerTimeout
        let previous = historySends
        // In the order asked: answers are matched by it.
        historySends = Task { [weak self] in
            await previous?.value
            await client.sendRaw(line)
            // Sent (flood control may have held it): the time limit starts.
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.historyRequestUnanswered(serial)
            }
        }
    }

    /// The request a `chathistory` batch for `target` answers, if Vela
    /// asked for one. Older requests are answered first, so any before it
    /// got no answer Vela could tell.
    func takeHistoryAnswer(for target: String) -> PendingHistory? {
        let folded = fold(target)
        guard let index = historyRequests.firstIndex(where: { $0.target == folded }) else { return nil }
        return takeHistoryRequest(at: index)
    }

    /// The TARGETS request a `draft/chathistory-targets` batch answers.
    func takeTargetsAnswer() -> PendingHistory? {
        guard let index = historyRequests.firstIndex(where: { $0.request == .targets }) else { return nil }
        return takeHistoryRequest(at: index)
    }

    private func takeHistoryRequest(at index: Int) -> PendingHistory {
        let unanswered = Array(historyRequests[..<index])
        let answered = historyRequests[index]
        historyRequests.removeFirst(index + 1)
        for request in unanswered { historyRequestFailed(request, code: nil) }
        return answered
    }

    /// `FAIL CHATHISTORY <code> [<subcommand> [<target> …]] :<description>`:
    /// a request won't be answered. Returns whether it was a catch-up's or
    /// TARGETS', which Vela notes quietly, in the network's console.
    func historyCommandFailed(_ message: IRCMessage) -> Bool {
        guard !historyRequests.isEmpty else { return false }
        let code = message.param(1)
        // The subcommand and target, when it names them (the description is last).
        let subcommand = message.params.count > 3 ? message.param(2)?.uppercased() : nil
        let named = message.params.count > 4 ? message.param(3).map(fold) : nil
        let index = if subcommand == "TARGETS" {
            historyRequests.firstIndex { $0.request == .targets }
        } else if let named, let match = historyRequests.firstIndex(where: { $0.target == named }) {
            match
        } else {
            // Naming none (or a timestamp where the target goes): the
            // oldest, since answers come in order.
            Optional(0)
        }
        guard let index else { return false }
        let failed = takeHistoryRequest(at: index)
        historyRequestFailed(failed, code: code)
        switch failed.request {
        case .catchUp, .targets, .discarded: return true
        case .older, .gap: return false
        }
    }

    /// `421 <nick> CHATHISTORY :Unknown command`: the oldest won't be answered.
    func historyCommandUnknown() {
        guard !historyRequests.isEmpty else { return }
        historyRequestFailed(takeHistoryRequest(at: 0), code: "UNKNOWN_COMMAND")
    }

    /// No answer came in time: the request, and any older (answered first),
    /// give up.
    func historyRequestUnanswered(_ serial: UInt64) {
        guard let index = historyRequests.firstIndex(where: { $0.serial == serial }) else { return }
        historyRequestFailed(takeHistoryRequest(at: index), code: nil)
    }

    /// A request won't be answered: `code` is the FAIL's, nil when nothing
    /// came.
    private func historyRequestFailed(_ failed: PendingHistory, code: String?) {
        switch failed.request {
        case .older, .gap, .discarded:
            guard let target = failed.target else { return }
            bufferIndex[target]?.isLoadingHistory = false
            // Asking again would fail again: scrolling up stops asking the
            // server for it until Vela connects again (a gap waits).
            if failed.request != .discarded { serverHistoryUnavailable.insert(target) }
        case .catchUp(let id):
            guard let target = failed.target, let state = catchingUp[target], state.id == id else { return }
            if state.tookTurn { catchUpPagesSent -= 1 }
            if state.oldest != nil {
                // What it brought stays; what it didn't waits for scrolling up.
                finishCatchUp(state, leavesGap: true)
            } else {
                // Nothing came: the next connection asks again, from the
                // same place.
                catchingUp[target] = nil
                missedConversations?.waiting.remove(target)
            }
            sendNextCatchUpPages()
            completeMissedConversationsIfDone()
        case .targets:
            guard missedConversations?.batchID == nil else { return }
            missedConversations = nil
            // A server without it says so every time: it isn't asked again.
            if let code, code != "MESSAGE_ERROR" { asksForMissedConversations = false }
        }
    }

    /// The connection dropped: nothing asked will be answered. Catch-ups
    /// under way pick up next time (their buffers keep where), and so does
    /// asking who messaged you.
    func catchUpsInterrupted() {
        publishStagedLines()
        for pending in historyRequests {
            if let target = pending.target { bufferIndex[target]?.isLoadingHistory = false }
        }
        historyRequests = []
        historySends = nil
        serverHistoryUnavailable = []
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
    /// `readAt`: its read position before your JOIN (which starts one).
    func catchUp(_ buffer: BufferModel, readAt: Date?) {
        guard supportsChatHistory, buffer.kind != .server else { return }
        // Read before your own JOIN line is added (see catchUpPoint(for:received:readAt:)).
        let received = buffer.newestReceivedAt
        Task { [weak self] in
            guard let self else { return }
            let floor = await self.catchUpPoint(for: buffer, received: received, readAt: readAt)
            self.startCatchUp(buffer.name, floor: floor, opensByMessage: false, received: received)
        }
    }

    /// `received`: the buffer's newest message when it asked, before the
    /// line that prompted it.
    private func startCatchUp(_ name: String, floor: Date?, opensByMessage: Bool, received: Date? = nil) {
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
        var state = CatchUp(id: nextCatchUpID, name: name, floor: floor, pageSize: historyLimit, opensByMessage: opensByMessage, stop: floor)
        if let buffer = bufferIndex[folded], let floor {
            // One cut short: what came since the newest line it had first,
            // then on from the oldest line it had brought, rather than the
            // newest pages again. (Everything between is here.)
            if buffer.unfinishedCatchUpFloor == floor, let oldest = buffer.unfinishedCatchUpOldest,
               let received, received > oldest {
                state.stop = received
                state.resume = oldest
            }
            buffer.unfinishedCatchUpFloor = floor
            // Cut short again before it goes back there, it couldn't tell
            // what's missing between: the next starts over.
            buffer.unfinishedCatchUpOldest = nil
        }
        catchingUp[folded] = state
        if opensByMessage {
            // TARGETS can name dozens at once: they take turns.
            catchUpQueue.append(folded)
            sendNextCatchUpPages()
        } else {
            sendPage(for: state)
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

    /// How to ask for the page before the line at `time` (`msgid` its
    /// msgid): by msgid where the server takes them (`MSGREFTYPES`), which
    /// is exact; else by time, a millisecond on, or, `skipping` that
    /// millisecond (a page asked that way brought nothing older), before it.
    func pageBound(before time: Date, msgid: String?, skipping: Bool) -> HistoryBound {
        if let msgid, isupport.messageReferenceTypes.contains("msgid") {
            return HistoryBound(time: time, reference: .msgid(msgid))
        }
        return HistoryBound(time: time, reference: skipping ? .before : .millisecondOn)
    }

    /// Asks for the page `state` needs next: the newest lines after where
    /// it stops, then the page before the oldest line so far. A page asks
    /// for no more than the lines left before the limit.
    private func sendPage(for state: CatchUp) {
        let room = max(1, catchUpLineCap - state.kept)
        if let oldest = state.oldest {
            let bound = pageBound(before: oldest, msgid: state.oldestMsgid, skipping: state.skipsMillisecond == oldest)
            // Asked by time a millisecond on, the oldest line comes again.
            let size = min(state.pageSize, room + (bound.reference == .millisecondOn ? 1 : 0))
            sendHistory("BEFORE \(state.name) \(bound.argument) \(size)", target: state.name, as: .catchUp(state.id), from: bound, asked: size)
            return
        }
        let size = min(state.pageSize, room)
        let after = state.stop.map { "timestamp=\(IRCTime.format($0))" } ?? "*"
        sendHistory("LATEST \(state.name) \(after) \(size)", target: state.name, as: .catchUp(state.id), asked: size)
    }

    /// A catch-up's page arrived: the conversation is caught up, or at its
    /// limit, or its page before waits for a turn.
    func catchUpPageEnded(_ page: HistoryBatch, id: UInt64, cutShort: Bool) {
        guard var state = catchingUp[page.target], state.id == id else { return }
        if state.tookTurn {
            catchUpPagesSent -= 1
            state.tookTurn = false
        }
        let buffer = bufferIndex[page.target]
        // A conversation the page opened keeps where it started from now,
        // even if the page was cut short.
        if let floor = state.floor, let buffer, buffer.unfinishedCatchUpFloor == nil {
            buffer.unfinishedCatchUpFloor = floor
        }
        // The connection dropped: the next catch-up picks up from the last
        // whole page (a cut page's lines are its oldest).
        guard !cutShort else {
            catchingUp[page.target] = state
            return
        }
        // Closed meanwhile, or found with TARGETS and nothing came: no more
        // pages (the answer would open it).
        guard buffer != nil else {
            catchingUp[page.target] = nil
            missedConversations?.waiting.remove(page.target)
            sendNextCatchUpPages()
            completeMissedConversationsIfDone()
            return
        }
        missedConversations?.waiting.remove(page.target)
        state.kept += page.kept
        state.fetched += page.count
        state.hasNews = state.hasNews || page.hasNews
        let wentBack = page.from.map { $0.wentBack(page) } ?? (page.oldest != nil)
        if wentBack, let oldest = page.oldest, oldest <= (state.oldest ?? .distantFuture) {
            state.oldest = oldest
            state.oldestMsgid = page.oldestMsgid
        }
        // Where the next catch-up picks up, if this one's cut short: every
        // line from here to the newest is here.
        if state.resume == nil { buffer?.unfinishedCatchUpOldest = state.oldest }
        let reachedStop = state.stop.map { stop in page.oldest.map { $0 <= stop } ?? true } ?? true
        if reachedStop || !isFullPage(page.count, asked: page.asked ?? state.pageSize) {
            if let resume = state.resume {
                // Caught up on what came since; on from where the last one stopped.
                state.resume = nil
                state.stop = state.floor
                if resume < (state.oldest ?? .distantFuture) {
                    state.oldest = resume
                    state.oldestMsgid = nil
                }
                buffer?.unfinishedCatchUpOldest = state.oldest
                catchingUp[page.target] = state
                catchUpQueue.append(page.target)
            } else {
                finishCatchUp(state, leavesGap: false)
            }
        } else if !wentBack {
            if page.from?.reference == .millisecondOn {
                // More lines stamped alike than a page holds: on past them.
                state.skipsMillisecond = state.oldest
                catchingUp[page.target] = state
                catchUpQueue.append(page.target)
            } else {
                // Nothing older comes back: what's left waits for scrolling up.
                finishCatchUp(state, leavesGap: true)
            }
        } else if state.kept >= catchUpLineCap || state.fetched >= 2 * catchUpLineCap {
            // At the limit (or, with most of what came already here or
            // left out, twice as many fetched).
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
        buffer.unfinishedCatchUpOldest = nil
        if leavesGap, let floor = state.floor, let oldest = state.oldest {
            // More was missed than one catch-up brings. What's older than
            // the lines it brought lets go of its place (it's saved, and on
            // the server), so nothing hides the gap: scrolling up loads it
            // from the server first, from the oldest line it brought.
            buffer.dropLines(before: oldest)
            buffer.historyGapFloor = min(buffer.historyGapFloor ?? floor, floor)
            buffer.historyGapTop = oldest
            buffer.historyGapTopMsgid = state.oldestMsgid
            if state.skipsMillisecond == oldest { buffer.historySkipsMillisecond = oldest }
            // Older history asked for before this lands above the gap.
            for index in historyRequests.indices where historyRequests[index].target == folded && historyRequests[index].request == .older {
                historyRequests[index].request = .discarded
            }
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
            sendPage(for: state)
        }
    }

    // MARK: Filling a gap

    /// Asks for the page above `buffer`'s gap (scrolling up): before the
    /// oldest line the catch-up brought, or the last page of the gap,
    /// whatever has been loaded above it since.
    func requestGapHistory(for buffer: BufferModel) {
        let top: Date, msgid: String?
        if let gapTop = buffer.historyGapTop {
            (top, msgid) = (gapTop, buffer.historyGapTopMsgid)
        } else if let first = buffer.currentLines.first {
            (top, msgid) = (first.time, first.kind.isConversation ? first.msgid : nil)
        } else {
            return
        }
        buffer.isLoadingHistory = true
        let bound = pageBound(before: top, msgid: msgid, skipping: buffer.historySkipsMillisecond == top)
        sendHistory("BEFORE \(buffer.name) \(bound.argument) \(historyLimit)", target: buffer.name, as: .gap, from: bound, asked: historyLimit)
    }

    /// A page of the gap arrived: filled once a page reaches back to where
    /// it starts, or there's no more.
    func gapHistoryEnded(_ page: HistoryBatch) {
        guard let buffer = page.buffer, let floor = buffer.historyGapFloor else { return }
        guard let oldest = page.oldest, oldest > floor, isFullPage(page.count, asked: page.asked ?? historyLimit) else {
            buffer.historyGapFloor = nil
            buffer.historyGapTop = nil
            buffer.historyGapTopMsgid = nil
            return
        }
        if page.from.map({ $0.wentBack(page) }) ?? true {
            if oldest <= (buffer.historyGapTop ?? .distantFuture) {
                buffer.historyGapTop = oldest
                buffer.historyGapTopMsgid = page.oldestMsgid
            }
        } else if let from = page.from, from.reference == .millisecondOn {
            // More lines stamped alike than a page holds: on past them.
            buffer.historySkipsMillisecond = from.time
        } else {
            // Nothing older comes back: asking again would bring the same.
            // The gap waits for the next connection.
            serverHistoryUnavailable.insert(page.target)
        }
    }

    // MARK: Conversations missed

    /// Once connected: asks who messaged you since the newest message Vela
    /// has on the network (`CHATHISTORY TARGETS`). Each one with no
    /// conversation open here catches up (open ones already do), opening
    /// with its first message. With no message to go by (just launched,
    /// with history not saved), it asks from the newest read position on
    /// the network; with none of those either, there's nothing to ask.
    func requestMissedConversations() {
        guard supportsChatHistory, asksForMissedConversations, !isBouncerControl else { return }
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
            self.sendHistory("TARGETS timestamp=\(IRCTime.format(until)) timestamp=\(IRCTime.format(since)) \(self.historyLimit)", target: nil, as: .targets)
        }
    }

    /// A `draft/chathistory-targets` batch began: the answer.
    func missedConversationsStarted(_ batch: IRCBatch) {
        guard takeTargetsAnswer() != nil, let missed = missedConversations, missed.batchID == nil, !missed.answered else { return }
        missedConversations?.batchID = batch.id
    }

    /// `CHATHISTORY TARGETS <target> <time>`, in the answer.
    func missedConversationNamed(_ target: String, newest: String?, in batch: IRCBatch) {
        guard missedConversations?.batchID == batch.id else { return }
        let time = newest.flatMap { IRCTime.parse($0.hasPrefix("timestamp=") ? String($0.dropFirst("timestamp=".count)) : $0) }
        missedConversations?.names.append((target, time))
    }

    /// The answer ended: the conversations it named that aren't open here
    /// catch up.
    func missedConversationsEnded(cutShort: Bool) {
        guard var missed = missedConversations, !cutShort else { return }
        var found: [String] = []
        for (name, newest) in missed.names where isMissedConversation(name, newest: newest) && missed.waiting.insert(fold(name)).inserted {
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
    /// modules (`*status`) or a server (`irc.example.net`). One you closed
    /// stays closed unless its newest message is newer than what it had.
    private func isMissedConversation(_ name: String, newest: Date?) -> Bool {
        let folded = fold(name)
        guard !name.isEmpty, !isupport.isChannel(name), !isSelf(name), bufferIndex[folded] == nil,
              !name.hasPrefix("*"), !name.contains(".") else { return false }
        if let service = bouncerServiceNick, fold(service) == folded { return false }
        if let closed = closedConversations[folded], (newest ?? .distantFuture) <= closed { return false }
        return true
    }

    private func completeMissedConversationsIfDone() {
        if let missed = missedConversations, missed.answered, missed.waiting.isEmpty {
            missedConversations = nil
        }
    }
}
