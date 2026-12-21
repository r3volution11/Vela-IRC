// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaFoundation
import VelaIRC
import VelaStore

/// Identifies a buffer across the app: a network plus a case-folded name.
nonisolated public struct BufferID: Hashable, Sendable, Codable, CustomStringConvertible {
    public var networkID: UUID
    public var foldedName: String

    public init(networkID: UUID, foldedName: String) {
        self.networkID = networkID
        self.foldedName = foldedName
    }

    /// The server buffer of a network uses this reserved name.
    public static let serverBufferName = "*server*"

    public var storeKey: BufferKey { BufferKey(networkID: networkID, foldedName: foldedName) }

    /// `"<network-uuid>/<folded-name>"`, used by settings such as `media.disabledBuffers`.
    public var description: String { "\(networkID.uuidString)/\(foldedName)" }

    /// Parses ``description``. The UUID is case-insensitive; the name is
    /// everything after the first `/` (it may contain `/` itself) and must
    /// not be empty.
    public init?(string: String) {
        guard let slash = string.firstIndex(of: "/"),
              let networkID = UUID(uuidString: String(string[..<slash]))
        else { return nil }
        let name = String(string[string.index(after: slash)...])
        guard !name.isEmpty else { return nil }
        self.init(networkID: networkID, foldedName: name)
    }
}

nonisolated public enum BufferKind: String, Sendable, Codable {
    case server, channel, query
}

nonisolated public enum ChatLineKind: String, Sendable, Codable {
    case message, action, notice
    case join, part, quit, kick, nick, topic, mode, invite
    case info, error, motd, ctcp
    case dayChange

    /// Membership/state events that can be collapsed into a summary row.
    public var isMembershipEvent: Bool {
        switch self {
        case .join, .part, .quit, .nick: true
        default: false
        }
    }

    /// Lines that represent something a person said.
    public var isConversation: Bool {
        switch self {
        case .message, .action, .notice: true
        default: false
        }
    }
}

/// One rendered line of scrollback.
nonisolated public struct ChatLine: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var msgid: String?
    public var time: Date
    public var kind: ChatLineKind
    public var nick: String?
    public var userHost: String?
    public var account: String?
    public var text: String
    public var isSelf: Bool
    public var isHighlight: Bool
    public var replyTo: String?
    public var isRedacted: Bool
    public var tags: [String: String]
    /// True for lines loaded from history (playback/chathistory/DB) rather than live.
    public var isHistory: Bool
    /// The sender's highest status in the channel when the line came, as
    /// the network writes it (`@`, `+`, from ISUPPORT `PREFIX`), or "" for
    /// none: what the custom layout's `{mode}` shows, as `account` is for
    /// `{account}`. Recorded only for what's said live in a channel whose
    /// members Vela knows
    /// (`NetworkSession.senderStatus(of:in:serverTime:)`). Nil for the
    /// rest: history a bouncer brings, private conversations, lines saved
    /// before 2.6 and lines from before NAMES. They show the status the
    /// sender has now.
    public var senderStatus: String?

    public init(
        id: UUID = UUID(),
        msgid: String? = nil,
        time: Date = Date(),
        kind: ChatLineKind,
        nick: String? = nil,
        userHost: String? = nil,
        account: String? = nil,
        text: String,
        isSelf: Bool = false,
        isHighlight: Bool = false,
        replyTo: String? = nil,
        isRedacted: Bool = false,
        tags: [String: String] = [:],
        isHistory: Bool = false,
        senderStatus: String? = nil
    ) {
        self.id = id
        self.msgid = msgid
        self.time = time
        self.kind = kind
        self.nick = nick
        self.userHost = userHost
        self.account = account
        self.text = text
        self.isSelf = isSelf
        self.isHighlight = isHighlight
        self.replyTo = replyTo
        self.isRedacted = isRedacted
        self.tags = tags
        self.isHistory = isHistory
        self.senderStatus = senderStatus
    }

    /// Where saved history keeps `senderStatus`: in the line's tags, under
    /// a key of Vela's own. Lines keep only the client tags they came with,
    /// which start with `+`, so no server's tag can take its place. In the
    /// tags it needs no new column, and so no migration: a version before
    /// 2.6 opens the same database and loads the lines as before, ignoring
    /// the key.
    static let senderStatusTag = "vela/status"

    func record(networkID: UUID, bufferName: String) -> MessageRecord {
        var tags = tags
        if let senderStatus { tags[Self.senderStatusTag] = senderStatus }
        return MessageRecord(
            id: id,
            networkID: networkID,
            bufferName: bufferName,
            msgid: msgid,
            time: time,
            kind: kind.rawValue,
            nick: nick,
            userHost: userHost,
            account: account,
            text: text,
            isSelf: isSelf,
            isHighlight: isHighlight,
            replyTo: replyTo,
            tags: tags,
            isRedacted: isRedacted
        )
    }

    init(record: MessageRecord) {
        var tags = record.tags
        let senderStatus = tags.isEmpty ? nil : tags.removeValue(forKey: Self.senderStatusTag)
        self.init(
            id: record.id,
            msgid: record.msgid,
            time: record.time,
            kind: ChatLineKind(rawValue: record.kind) ?? .info,
            nick: record.nick,
            userHost: record.userHost,
            account: record.account,
            text: record.text,
            isSelf: record.isSelf,
            isHighlight: record.isHighlight,
            replyTo: record.replyTo,
            isRedacted: record.isRedacted,
            tags: tags,
            isHistory: true,
            senderStatus: senderStatus
        )
    }
}

/// A channel member.
nonisolated public struct Member: Identifiable, Hashable, Sendable {
    public var id: String { nick }
    public var nick: String
    /// Membership prefix symbols in rank order, e.g. `"@+"`.
    public var prefixes: String
    public var userHost: String?
    public var account: String?
    public var realname: String?
    public var isAway: Bool

    public init(nick: String, prefixes: String = "", userHost: String? = nil, account: String? = nil, realname: String? = nil, isAway: Bool = false) {
        self.nick = nick
        self.prefixes = prefixes
        self.userHost = userHost
        self.account = account
        self.realname = realname
        self.isAway = isAway
    }

    /// The highest-ranked prefix symbol, if any.
    public var topPrefix: Character? { prefixes.first }
}

/// Aggregated reactions to one message.
nonisolated public struct ReactionSummary: Hashable, Sendable, Identifiable {
    public var id: String { emoji }
    public var emoji: String
    public var nicks: [String]
    public var includesSelf: Bool
}

/// Typing state of another user in a buffer (IRCv3 `+typing`).
nonisolated public enum TypingState: String, Sendable {
    case active, paused, done
}

/// A buffer: the server console, a channel or a private conversation.
@Observable
public final class BufferModel: Identifiable, Hashable {
    public nonisolated let id: BufferID
    public var name: String
    public let kind: BufferKind

    public internal(set) var lines: [ChatLine] = [] {
        didSet { linesRevision &+= 1 }
    }
    /// Counts changes to `lines`, each once it's made. Observation tells of
    /// a change before it's made, and on macOS 26 SwiftUI can update a view
    /// right there: the view takes the old lines and isn't told again (the
    /// message list missed a line until the next one came). A view showing
    /// the lines reads this too, so it's told again after.
    public private(set) var linesRevision = 0
    public internal(set) var topic: String?
    public internal(set) var topicSetBy: String?
    public internal(set) var modes: String?
    /// The channel has `+t`: only halfops and up may set its topic. Nil
    /// until the server says; Vela asks for a channel's modes when it joins,
    /// and follows `+t` and `-t` from then on.
    public internal(set) var isTopicProtected: Bool?
    public internal(set) var isJoined = false
    /// A channel detached on a bouncer: the bouncer stays in it and keeps
    /// its history, but Vela isn't in it (`isJoined` is false) until it's
    /// joined again. It shows dimmed, like a channel you left.
    public internal(set) var isDetached = false
    public internal(set) var unreadCount = 0
    public internal(set) var highlightCount = 0
    /// Lines newer than this are "unread" (drives the unread marker).
    public internal(set) var lastReadAt: Date?
    /// When the buffer was opened with unread lines, the read position to draw
    /// the "new messages" marker after. Nil when there's nothing new.
    public internal(set) var unreadMarkerAfter: Date?
    /// Bumped each time a catch-up (chathistory after connecting, not older
    /// history loaded by scrolling up) ends having brought lines newer than
    /// where you'd read. The list on screen then lands on the New line, as
    /// opening the buffer would (`ListLanding.onCaughtUp`).
    public internal(set) var catchUps = 0
    /// Position among the network's buffers of the same kind (channels and
    /// queries are ordered separately). Ties sort by name.
    public internal(set) var sortOrder = 0
    public internal(set) var hasMoreHistory = true
    public internal(set) var isLoadingHistory = false
    public internal(set) var typingNicks: [String] = []
    public var isMuted = false

    /// Members keyed by case-folded nick. Changed only through the methods
    /// under "Members" below, which note who came or went (`nickChanges`).
    internal private(set) var memberMap: [String: Member] = [:] {
        didSet { membersDirty = true }
    }
    @ObservationIgnored private var membersDirty = true
    @ObservationIgnored private var sortedMembersCache: [Member] = []
    @ObservationIgnored internal var memberRank: (Member) -> Int = { _ in 0 }
    /// Whether the members are known: a NAMES reply came since you joined,
    /// and you haven't left. Until then, what's said here records no
    /// sender's status (`ChatLine.senderStatus`).
    @ObservationIgnored internal private(set) var hasMemberList = false
    /// When you last joined (the JOIN's server time): lines stamped before
    /// it, which a bouncer can replay without a batch, record no sender's
    /// status.
    @ObservationIgnored internal var joinedAt: Date?

    /// msgid → emoji → nicks (insertion ordered).
    internal var reactionMap: [String: [(emoji: String, nicks: [String])]] = [:]
    @ObservationIgnored internal var typingExpiry: [String: Date] = [:]
    @ObservationIgnored internal var selfNick: () -> String = { "" }
    /// The newest message received here since launch (live or replayed,
    /// not loaded from disk; never Vela's own notes, such as
    /// "Disconnected"), where missed messages are fetched from while
    /// history isn't saved.
    @ObservationIgnored internal var newestReceivedAt: Date?
    /// Lines missed while away that are on the server but not here: what
    /// catching up didn't fetch, between this time (the newest message Vela
    /// had) and the oldest line here. Older history loaded by scrolling up
    /// comes from the server until it reaches this, never from what's
    /// saved, which would skip them. Nil when there's no such gap.
    @ObservationIgnored internal var historyGapFloor: Date?
    /// Where the next page of that gap ends: the oldest line fetched above
    /// it, whatever older history has loaded above that since.
    @ObservationIgnored internal var historyGapTop: Date?
    /// That line's msgid, for a server that takes msgids as references.
    @ObservationIgnored internal var historyGapTopMsgid: String?
    /// A page asked for from this time (a millisecond on, by timestamp)
    /// brought nothing older: more lines are stamped alike there than a
    /// page holds. The next page from it asks for what's before it, past
    /// the ones that didn't fit, which a timestamp can't ask for.
    @ObservationIgnored internal var historySkipsMillisecond: Date?
    /// Where a catch-up that hasn't finished started: the newest message
    /// Vela had before it. A catch-up cut short (the connection dropped
    /// again) brought the newest lines first, so the next one starts here
    /// too, not after them.
    @ObservationIgnored internal var unfinishedCatchUpFloor: Date?
    /// The oldest line that unfinished catch-up brought, every line from
    /// it to the newest being here: the next one picks up from it once it
    /// has what came since, rather than fetching the newest pages again.
    @ObservationIgnored internal var unfinishedCatchUpOldest: Date?

    public init(id: BufferID, name: String, kind: BufferKind) {
        self.id = id
        self.name = name
        self.kind = kind
        if kind == .server { hasMoreHistory = false }
    }

    public nonisolated static func == (lhs: BufferModel, rhs: BufferModel) -> Bool { lhs.id == rhs.id }
    public nonisolated func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Members sorted by rank, then nick.
    public var members: [Member] {
        _ = memberMap
        if membersDirty {
            sortedMembersCache = memberMap.values.sorted {
                let lr = memberRank($0), rr = memberRank($1)
                if lr != rr { return lr < rr }
                return $0.nick.localizedCaseInsensitiveCompare($1.nick) == .orderedAscending
            }
            membersDirty = false
        }
        return sortedMembersCache
    }

    public var memberCount: Int { memberMap.count }

    public func member(named nick: String, caseMapping: CaseMapping = .rfc1459) -> Member? {
        memberMap[caseMapping.fold(nick)]
    }

    /// The member whose case-folded nick is `key`, for matching nicks in
    /// message text. Read from the members' storage without observing it:
    /// this runs inside a row's body, which would otherwise run again on
    /// every mode or away change in the channel. The message list follows
    /// who comes and goes through `nickChangeCount` instead.
    public func member(foldedNick key: String) -> Member? {
        _memberMap[key]
    }

    public func reactions(for msgid: String?) -> [ReactionSummary] {
        guard let msgid, let entries = reactionMap[msgid] else { return [] }
        let me = selfNick().lowercased()
        return entries.filter { !$0.nicks.isEmpty }.map {
            ReactionSummary(emoji: $0.emoji, nicks: $0.nicks, includesSelf: $0.nicks.contains { $0.lowercased() == me })
        }
    }

    /// The line a reply points at, if it's loaded.
    public func line(withMsgid msgid: String) -> ChatLine? {
        lines.last { $0.msgid == msgid }
    }

    /// The same, among the lines of a history page still landing too.
    func currentLine(withMsgid msgid: String) -> ChatLine? {
        currentLines.last { $0.msgid == msgid }
    }

    // MARK: A history page lands as one change

    /// While a history page lands: the lines with what it has brought so
    /// far. They become `lines` in one change when it ends
    /// (``publishStagedLines()``), so the list on screen takes in a page
    /// at once, not a line at a time.
    @ObservationIgnored private var stagedLines: [ChatLine]?
    @ObservationIgnored private var stagedLinesChanged = false

    /// The lines as they stand, with those of a page still landing.
    var currentLines: [ChatLine] { stagedLines ?? lines }

    /// Changes to the lines gather out of sight until
    /// ``publishStagedLines()``.
    func stageLines() {
        guard stagedLines == nil else { return }
        stagedLines = lines
        stagedLinesChanged = false
    }

    /// What was staged lands, as one change.
    func publishStagedLines() {
        guard let staged = stagedLines else { return }
        stagedLines = nil
        if stagedLinesChanged { lines = staged }
    }

    private func changeLines(_ change: (inout [ChatLine]) -> Void) {
        if stagedLines != nil {
            change(&stagedLines!)
            stagedLinesChanged = true
        } else {
            change(&lines)
        }
    }

    public var isChannel: Bool { kind == .channel }
    public var isServer: Bool { kind == .server }

    // MARK: Internal mutation

    /// Adds a line in time order. Returns false, adding nothing, for a
    /// copy of a line already here (see `isCopy(_:of:)`). `page`: the
    /// history batch it came in, whose lines keep the server's order among
    /// lines stamped alike.
    @discardableResult
    func append(_ line: ChatLine, limit: Int, page: String? = nil) -> Bool {
        // Anything else lands after the page so far.
        if page == nil { publishStagedLines() }
        if let msgid = line.msgid, currentLines.suffix(200).contains(where: { $0.msgid == msgid }) { return false }
        if line.isHistory, line.msgid == nil, containsCopy(of: line) { return false }
        if currentLines.last.map({ $0.time > line.time }) ?? false {
            guard let position = place(for: line, page: page) else { return false }
            changeLines { $0.insert(line, at: position) }
        } else {
            changeLines { $0.append(line) }
            trim(to: limit)
        }
        return true
    }

    /// Lets go of the oldest lines past `limit` (they're saved, and on the
    /// server) once there are 200 more, as a line arrives at the end. Never
    /// as older lines go in above the rest: that would take lines from
    /// between them and the ones on screen. Nor while a catch-up brings
    /// lines (``unfinishedCatchUpFloor``): its next page goes in above the
    /// ones it brought.
    private func trim(to limit: Int) {
        guard currentLines.count > limit + 200, unfinishedCatchUpFloor == nil else { return }
        changeLines { $0.removeFirst($0.count - limit) }
        hasMoreHistory = true
        // A gap's next page ends at the oldest line left.
        if let top = historyGapTop, let first = currentLines.first, first.time > top {
            historyGapTop = first.time
            historyGapTopMsgid = first.msgid
        }
    }

    /// Where the last line of a history page went in, so the page's next
    /// line stamped the same goes after it.
    @ObservationIgnored private var lastPageInsert: (page: String, index: Int, id: UUID)?

    /// Where one line older than the newest goes, without sorting every
    /// line again: catching up after a reconnect brings missed lines a page
    /// at a time, each older than the lines already here. Nil when the line
    /// is already here (by id, or by msgid further back than `append`
    /// looks: a copy from the server has the same stamp, so only lines
    /// stamped within a millisecond of it are looked at). `append` has
    /// already looked for copies without a msgid.
    ///
    /// A live line goes after any stamped the same. A history page's lines
    /// are older than the pages fetched after them, so the page's first
    /// goes before lines stamped the same, and each after it follows the
    /// one before: a burst in one second, split across two pages (servers
    /// that keep whole seconds), stays in order.
    /// (It reads the lines in here, so the caller's change to them doesn't
    /// copy them.)
    private func place(for line: ChatLine, page: String?) -> Int? {
        let lines = currentLines
        let near = Self.index(in: lines) { $0.time < line.time.addingTimeInterval(-0.001) }
        let past = Self.index(in: lines) { $0.time <= line.time.addingTimeInterval(0.001) }
        if lines[near..<past].contains(where: { $0.id == line.id || (line.msgid != nil && $0.msgid == line.msgid) }) { return nil }
        // The first after any stamped the same, and the first of them.
        let after = Self.index(in: lines) { $0.time <= line.time }
        var position = after
        if let page {
            position = Self.index(in: lines) { $0.time < line.time }
            if let last = lastPageInsert, last.page == page, last.index < lines.count, lines[last.index].id == last.id {
                position = min(max(position, last.index + 1), after)
            }
            lastPageInsert = (page, position, line.id)
        }
        return position
    }

    /// The first index whose line doesn't satisfy `isBefore` (lines are in
    /// time order, so those that do come first).
    private static func index(in lines: [ChatLine], where isBefore: (ChatLine) -> Bool) -> Int {
        var low = 0, high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if isBefore(lines[mid]) { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// Forgets the lines older than `time` (they're still saved, and on the
    /// server): what's left starts where older history loads from.
    func dropLines(before time: Date) {
        guard let first = currentLines.firstIndex(where: { $0.time >= time }), first > 0 else { return }
        changeLines { $0.removeFirst(first) }
        hasMoreHistory = true
    }

    /// Merges lines (any order), skipping lines already here (by id or
    /// msgid) and, for history, copies of them (see `isCopy(_:of:)`),
    /// including copies within `newLines`. Live lines that merely arrive
    /// out of order are never taken for copies.
    func insertSorted(_ newLines: [ChatLine]) {
        guard !newLines.isEmpty else { return }
        publishStagedLines()
        let knownMsgids = Set(lines.compactMap(\.msgid))
        let knownIDs = Set(lines.map(\.id))
        var fresh: [ChatLine] = []
        for line in newLines.sorted(by: { $0.time < $1.time }) {
            if knownIDs.contains(line.id) { continue }
            if let msgid = line.msgid {
                if knownMsgids.contains(msgid) { continue }
            } else if line.isHistory, containsCopy(of: line) || fresh.reversed().prefix(while: { line.time.timeIntervalSince($0.time) <= Self.copyWindow }).contains(where: { Self.isCopy(line, of: $0) }) {
                continue
            }
            fresh.append(line)
        }
        guard !fresh.isEmpty else { return }
        lines = (lines + fresh).sorted { $0.time < $1.time }
    }

    // MARK: Members

    /// Adds `member` under `key`, their case-folded nick, or updates them.
    func setMember(_ member: Member, forKey key: String) {
        if let old = memberMap.updateValue(member, forKey: key) {
            if old.prefixes != member.prefixes || old.account != member.account { noteStatusChange(member.nick) }
        } else {
            noteNickChange(member.nick)
            noteStatusChange(member.nick)
        }
    }

    /// Changes the member under `key`, if there is one: modes, away,
    /// account. Nobody comes or goes.
    func updateMember(forKey key: String, _ update: (inout Member) -> Void) {
        guard var member = memberMap[key] else { return }
        let (prefixes, account) = (member.prefixes, member.account)
        update(&member)
        memberMap[key] = member
        if member.prefixes != prefixes || member.account != account { noteStatusChange(member.nick) }
    }

    @discardableResult
    func removeMember(forKey key: String) -> Member? {
        guard let removed = memberMap.removeValue(forKey: key) else { return nil }
        noteNickChange(removed.nick)
        noteStatusChange(removed.nick)
        return removed
    }

    /// The member under `oldKey` is now `nick`, under `newKey`.
    func renameMember(from oldKey: String, to newKey: String, nick: String) {
        guard var member = memberMap.removeValue(forKey: oldKey) else { return }
        noteNickChange(member.nick)
        noteStatusChange(member.nick)
        member.nick = nick
        memberMap[newKey] = member
        noteNickChange(nick)
        noteStatusChange(nick)
    }

    /// Everyone left (we parted, were kicked or disconnected).
    func removeAllMembers() {
        hasMemberList = false
        guard !memberMap.isEmpty else { return }
        memberMap = [:]
        resetNickChanges()
        resetStatusChanges()
    }

    /// The members from a NAMES reply, keyed by case-folded nick. Only the
    /// nicks that came or went are noted, unless that's most of them (a
    /// first NAMES after joining).
    func replaceMembers(_ members: [String: Member]) {
        let old = memberMap
        memberMap = members
        hasMemberList = true
        var changed: [String] = []
        for (key, member) in members where old[key] == nil {
            changed.append(member.nick)
            if changed.count > Self.nickChangeLogLimit / 4 { break }
        }
        if changed.count <= Self.nickChangeLogLimit / 4 {
            for (key, member) in old where members[key] == nil {
                changed.append(member.nick)
                if changed.count > Self.nickChangeLogLimit / 4 { break }
            }
        }
        if changed.count > Self.nickChangeLogLimit / 4 {
            resetNickChanges()
        } else {
            changed.forEach(noteNickChange)
        }
        // Anyone's modes may have changed too (a NAMES reply after joining,
        // or /names): rare enough to start over.
        resetStatusChanges()
    }

    // MARK: Nick changes

    /// Counts changes to how nicks look in this buffer's messages: someone
    /// joining, leaving or changing nick, whose nick is then colored in
    /// message text, or no longer. Observed: the message list reads it and
    /// re-renders only the lines mentioning those nicks
    /// (`nickChanges(since:)`), and the member list reads it to show the
    /// new colors. Modes, away and account changes don't count.
    public private(set) var nickChangeCount = 0
    /// The nicks behind the latest changes, as sent, oldest first.
    @ObservationIgnored private var nickChangeLog: [String] = []
    /// Changes up to here can't be told apart: everyone left, or came at
    /// once.
    @ObservationIgnored private var nickChangesResetAt = 0
    private static let nickChangeLogLimit = 256

    func noteNickChange(_ nick: String) {
        memberSetRevision &+= 1
        nickChangeLog.append(nick)
        // Trimmed in batches, so it isn't shifted on every change.
        if nickChangeLog.count > Self.nickChangeLogLimit * 2 {
            nickChangeLog.removeFirst(nickChangeLog.count - Self.nickChangeLogLimit)
        }
        nickChangeCount += 1
    }

    private func resetNickChanges() {
        memberSetRevision &+= 1
        nickChangeLog.removeAll()
        nickChangeCount += 1
        nickChangesResetAt = nickChangeCount
    }

    /// The nicks (as sent) whose look in this buffer's messages may have
    /// changed since `nickChangeCount` was `count`, repeats included. Nil
    /// when that can't be told (it was too long ago, or everyone came or
    /// went at once), and any nick may have.
    public func nickChanges(since count: Int) -> [String]? {
        let missed = nickChangeCount - count
        guard missed > 0 else { return [] }
        guard count >= nickChangesResetAt, missed <= nickChangeLog.count else { return nil }
        return Array(nickChangeLog.suffix(missed))
    }

    // MARK: Member status

    /// Counts changes to what the custom layout's `{mode}` and `{account}`
    /// show of the people here: their modes (`@`, `+`…), their accounts,
    /// and their coming, going and changing nick. Observed only by the
    /// message list, and only while its format shows either: it then runs
    /// again just those people's rows that show them as they are now
    /// (`memberStatusChanges(since:)`): a line that recorded what the
    /// format shows (`ChatLine.senderStatus`, `account`) stays as it is.
    /// Away doesn't count.
    public private(set) var memberStatusCount = 0
    /// The nicks behind the latest changes, as sent, oldest first.
    @ObservationIgnored private var memberStatusLog: [String] = []
    /// Changes up to here can't be told apart: everyone left, or came at
    /// once.
    @ObservationIgnored private var memberStatusResetAt = 0

    func noteStatusChange(_ nick: String) {
        memberStatusLog.append(nick)
        // Trimmed in batches, as the nick change log is.
        if memberStatusLog.count > Self.nickChangeLogLimit * 2 {
            memberStatusLog.removeFirst(memberStatusLog.count - Self.nickChangeLogLimit)
        }
        memberStatusCount += 1
    }

    private func resetStatusChanges() {
        memberStatusLog.removeAll()
        memberStatusCount += 1
        memberStatusResetAt = memberStatusCount
    }

    /// The nicks (as sent) whose status here may have changed since
    /// `memberStatusCount` was `count`, repeats included. Nil when that
    /// can't be told (too long ago, or everyone came or went at once),
    /// and anyone's may have.
    public func memberStatusChanges(since count: Int) -> [String]? {
        let missed = memberStatusCount - count
        guard missed > 0 else { return [] }
        guard count >= memberStatusResetAt, missed <= memberStatusLog.count else { return nil }
        return Array(memberStatusLog.suffix(missed))
    }

    // MARK: Nick color clashes

    /// Counts changes to who's here (joins, parts, renames), unobserved,
    /// for keeping `clashTable` current.
    @ObservationIgnored private var memberSetRevision = 0
    /// Members by the palette color their names land on, each list sorted;
    /// and each member's place in theirs. For one palette, at one
    /// `memberSetRevision`.
    @ObservationIgnored private var clashTable: (signature: Int, count: Int, revision: Int, groups: [Int: [String]], ranks: [String: Int])?

    /// For telling apart people in a channel whose names land on the same
    /// palette color (`chat.nickColorSource`): how many members whose
    /// names land on `nick`'s color come before it, in RFC 1459 case-folded
    /// order. 0 for the first, who has the theme's color; the rest have
    /// shades of it. It depends only on who's in the channel, which is the
    /// same on every device, never on who spoke or in what order. Your own
    /// nick doesn't count (it has its own color). Someone not in the
    /// channel (they left) counts as if they were. 0 outside a channel.
    /// Reads nothing observed, so rows can ask in their bodies.
    public func nickClashRank(for nick: String, palette: NickPaletteGeometry) -> Int {
        guard kind == .channel, palette.count > 0 else { return 0 }
        let table = currentClashTable(palette)
        let key = NickColors.fold(nick)
        if let rank = table.ranks[key] { return rank }
        let index = NickColors.index(for: nick, palette: palette)
        return table.groups[index]?.count { $0 < key } ?? 0
    }

    /// Every member's clash rank (see `nickClashRank(for:palette:)`), by
    /// RFC 1459 case-folded nick: to tell which changed.
    public func nickClashRanks(palette: NickPaletteGeometry) -> [String: Int] {
        guard kind == .channel, palette.count > 0 else { return [:] }
        return currentClashTable(palette).ranks
    }

    private func currentClashTable(_ palette: NickPaletteGeometry) -> (signature: Int, count: Int, revision: Int, groups: [Int: [String]], ranks: [String: Int]) {
        if let table = clashTable, table.signature == palette.signature, table.count == palette.count, table.revision == memberSetRevision {
            return table
        }
        // Your own nick has its own color (`chat.selfNick`), not a palette
        // color, so it takes nobody's.
        let me = NickColors.fold(selfNick())
        var groups: [Int: [String]] = [:]
        for member in _memberMap.values {
            let key = NickColors.fold(member.nick)
            guard key != me else { continue }
            groups[NickColors.index(for: member.nick, palette: palette), default: []].append(key)
        }
        var ranks: [String: Int] = [:]
        for (index, keys) in groups {
            let sorted = keys.sorted()
            groups[index] = sorted
            for (rank, key) in sorted.enumerated() { ranks[key] = rank }
        }
        let table = (signature: palette.signature, count: palette.count, revision: memberSetRevision, groups: groups, ranks: ranks)
        clashTable = table
        return table
    }

    // MARK: Copies

    /// How far apart two copies of one message can be stamped. A bouncer
    /// replaying what it buffered (ZNC sends no msgids) stamps each line
    /// with its own clock, and our own lines were stamped locally.
    nonisolated static let copyWindow = VelaDatabase.copyWindow

    /// Whether `line` repeats `other`: something said (not an event) by the
    /// same nick with the same text, stamped within `copyWindow`. Lines
    /// that both have msgids are only ever matched by msgid.
    nonisolated static func isCopy(_ line: ChatLine, of other: ChatLine) -> Bool {
        guard line.kind.isConversation, line.kind == other.kind,
              line.msgid == nil || other.msgid == nil,
              line.nick == other.nick, line.text == other.text else { return false }
        return abs(line.time.timeIntervalSince(other.time)) <= copyWindow
    }

    /// Whether a line here is a copy of `line`. Lines are in time order, so
    /// only those within `copyWindow` of it are compared.
    func containsCopy(of line: ChatLine) -> Bool {
        guard line.kind.isConversation else { return false }
        let lines = currentLines
        let start = line.time.addingTimeInterval(-Self.copyWindow)
        // First line at or after `start`.
        var low = 0, high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if lines[mid].time < start { low = mid + 1 } else { high = mid }
        }
        var index = low
        while index < lines.count, lines[index].time.timeIntervalSince(line.time) <= Self.copyWindow {
            if Self.isCopy(line, of: lines[index]) { return true }
            index += 1
        }
        return false
    }

    func setReaction(msgid: String, nick: String, emoji: String, active: Bool) {
        var entries = reactionMap[msgid] ?? []
        if let index = entries.firstIndex(where: { $0.emoji == emoji }) {
            var nicks = entries[index].nicks
            nicks.removeAll { $0.caseInsensitiveCompare(nick) == .orderedSame }
            if active { nicks.append(nick) }
            entries[index].nicks = nicks
        } else if active {
            entries.append((emoji, [nick]))
        }
        reactionMap[msgid] = entries
    }

    func updateTyping(nick: String, state: TypingState, now: Date = Date()) {
        switch state {
        case .active: typingExpiry[nick] = now.addingTimeInterval(6)
        case .paused: typingExpiry[nick] = now.addingTimeInterval(30)
        case .done: typingExpiry.removeValue(forKey: nick)
        }
        refreshTyping(now: now)
    }

    func refreshTyping(now: Date = Date()) {
        typingExpiry = typingExpiry.filter { $0.value > now }
        let current = typingExpiry.keys.sorted()
        if current != typingNicks { typingNicks = current }
    }

    func clearTyping(nick: String) {
        guard typingExpiry.removeValue(forKey: nick) != nil else { return }
        refreshTyping()
    }
}
