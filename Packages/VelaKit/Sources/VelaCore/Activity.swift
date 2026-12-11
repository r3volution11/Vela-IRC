// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaIRC

// MARK: - Activity

/// Activity is the list behind the bell: every time someone in a channel
/// said your nick or one of your highlight words, or replied to one of your
/// messages, while you weren't looking at that channel (or a bouncer
/// replayed it after your read position). Private messages aren't in it:
/// their own tab badges them. It's for finding the message behind a
/// notification, so clicking an entry jumps to it.
///
/// Entries follow `history.save`: kept in the database while it's on,
/// in memory only while it's off.

/// Why a line is in Activity.
nonisolated public enum ActivityReason: String, Sendable, Codable, Hashable, CaseIterable {
    /// It said your nick.
    case nick
    /// It said one of your highlight words (``ActivityEntry/matchedWord``).
    case word
    /// It replied (IRCv3 `+draft/reply`) to one of your messages
    /// (`highlight.replies`).
    case reply
}

/// One mention in Activity. Holds no live objects, so it outlives its line
/// leaving memory, and can be saved and loaded.
nonisolated public struct ActivityEntry: Identifiable, Hashable, Sendable {
    /// Longest ``text`` kept: enough for two lines in the popover and a
    /// tooltip, without keeping a pasted wall of text twice.
    public static let maximumTextLength = 400

    /// The line's ``ChatLine/id``.
    public let id: UUID
    public let bufferID: BufferID
    /// The channel's name as shown when the line arrived ("#Vela").
    public let channel: String
    /// The network's name when the line arrived: shown when the network
    /// is gone or not loaded. Prefer the live name (``AppModel/session(for:)``).
    public let networkName: String
    /// IRCv3 msgid, when the server sent one: finds the line again when its
    /// id doesn't (it came back from a bouncer with a new id).
    public let msgid: String?
    public let time: Date
    public let nick: String
    /// The message, IRC formatting removed, at most ``maximumTextLength``.
    public let text: String
    /// A `/me` action: shown as "• nick text".
    public let isAction: Bool
    public let reason: ActivityReason
    /// The highlight word that matched (``ActivityReason/word``), as the
    /// line wrote it ("Deploy" for the word "deploy"). Nil otherwise.
    public let matchedWord: String?
    public internal(set) var isRead: Bool
    /// When it was read, which starts `activity.keepRead`'s clock. Nil
    /// while unread.
    public internal(set) var readAt: Date?

    public init(
        id: UUID,
        bufferID: BufferID,
        channel: String,
        networkName: String,
        msgid: String? = nil,
        time: Date,
        nick: String,
        text: String,
        isAction: Bool = false,
        reason: ActivityReason,
        matchedWord: String? = nil,
        isRead: Bool = false,
        readAt: Date? = nil
    ) {
        self.id = id
        self.bufferID = bufferID
        self.channel = channel
        self.networkName = networkName
        self.msgid = msgid
        self.time = time
        self.nick = nick
        self.text = String(text.prefix(Self.maximumTextLength))
        self.isAction = isAction
        self.reason = reason
        self.matchedWord = matchedWord
        self.isRead = isRead
        // Read without a time (made read, saved before times were kept):
        // its clock starts now.
        self.readAt = isRead ? (readAt ?? Date()) : nil
    }

    /// Where the message is, for ``AppModel/requestShow(_:draft:appendingDraft:line:)``.
    public var line: LineReference { LineReference(id: id, time: time, msgid: msgid) }
}

extension ActivityEntry {
    /// An entry for `line` in `buffer`. Strips IRC formatting from the text.
    public init(line: ChatLine, in buffer: BufferModel, networkName: String, reason: ActivityReason, matchedWord: String?) {
        self.init(
            id: line.id,
            bufferID: buffer.id,
            channel: buffer.name,
            networkName: networkName,
            msgid: line.msgid,
            time: line.time,
            nick: line.nick ?? "",
            text: IRCFormatting.strip(line.text),
            isAction: line.kind == .action,
            reason: reason,
            matchedWord: matchedWord
        )
    }
}

/// What changed in an ``ActivityStore``, for whoever keeps it on disk.
nonisolated public enum ActivityChange: Sendable, Equatable {
    case inserted([ActivityEntry])
    case readChanged(ids: [UUID], isRead: Bool)
    case removed(ids: [UUID])
    case removedAll
}

/// The Activity list: newest first, at most ``limit`` entries. Main-actor
/// and observable; the bell reads only ``unreadCount``, so new entries
/// don't redraw anything else until the popover is open.
@MainActor
@Observable
public final class ActivityStore {
    /// Most entries kept, in memory and on disk. Older ones fall off.
    public static let limit = 500

    /// Newest first.
    public private(set) var entries: [ActivityEntry] = []
    /// Entries not read yet: the bell's badge.
    public private(set) var unreadCount = 0

    /// The time, for when entries are read and expire. Tests set their own.
    @ObservationIgnored var now: () -> Date = { Date() }

    /// Told about every change, to save it (``AppModel`` sets this while
    /// `history.save` is on). Not called by ``load(_:)``.
    @ObservationIgnored var onChange: ((ActivityChange) -> Void)?

    public init(entries: [ActivityEntry] = []) {
        if !entries.isEmpty { load(entries) }
    }

    public func entry(id: UUID) -> ActivityEntry? {
        entries.first { $0.id == id }
    }

    // MARK: Actions (the popover, commands)

    public func markRead(_ id: UUID) {
        setRead(true, ids: [id])
    }

    public func markUnread(_ id: UUID) {
        setRead(false, ids: [id])
    }

    public func markAllRead() {
        setRead(true, ids: entries.lazy.filter { !$0.isRead }.map(\.id))
    }

    public func remove(_ id: UUID) {
        remove(ids: [id])
    }

    public func removeAll() {
        guard !entries.isEmpty else { return }
        entries = []
        setUnreadCount(0)
        onChange?(.removedAll)
    }

    // MARK: Recording and upkeep (AppModel)

    /// Replaces everything with `loaded` (from the database at launch),
    /// newest first, without telling ``onChange``.
    func load(_ loaded: [ActivityEntry]) {
        var seen = Set<UUID>()
        var sorted = loaded.sorted { $0.time > $1.time }.filter { seen.insert($0.id).inserted }
        if sorted.count > Self.limit { sorted.removeLast(sorted.count - Self.limit) }
        entries = sorted
        setUnreadCount(sorted.count(where: { !$0.isRead }))
    }

    /// Adds `entry` in time order, unless it's already there (same id, or
    /// same msgid in the same channel). Returns whether it was added. When
    /// that goes over ``limit``, the oldest entries are removed.
    @discardableResult
    func record(_ entry: ActivityEntry) -> Bool {
        guard !contains(entry) else { return false }
        // Newest first; most arrive newest, so the search is short.
        let index = entries.firstIndex { $0.time <= entry.time } ?? entries.endIndex
        guard index < Self.limit else { return false }
        entries.insert(entry, at: index)
        var unread = unreadCount + (entry.isRead ? 0 : 1)
        var dropped: [UUID] = []
        while entries.count > Self.limit, let last = entries.popLast() {
            dropped.append(last.id)
            if !last.isRead { unread -= 1 }
        }
        setUnreadCount(unread)
        onChange?(.inserted([entry]))
        if !dropped.isEmpty { onChange?(.removed(ids: dropped)) }
        return true
    }

    /// Adds what was saved (read from the database at launch) to what's
    /// been recorded meanwhile, which is kept: a saved copy of an entry
    /// (same id, or same msgid in the same channel) is left out. Newest
    /// first, at most ``limit``. Doesn't tell ``onChange``: the entries
    /// recorded meanwhile were saved as they came.
    func merge(_ loaded: [ActivityEntry]) {
        guard !entries.isEmpty else {
            load(loaded)
            return
        }
        let ids = Set(entries.map(\.id))
        let msgids = Set(entries.compactMap { entry in entry.msgid.map { MsgidKey(bufferID: entry.bufferID, msgid: $0) } })
        let saved = loaded.filter { entry in
            !ids.contains(entry.id) && !(entry.msgid.map { msgids.contains(MsgidKey(bufferID: entry.bufferID, msgid: $0)) } ?? false)
        }
        load(entries + saved)
    }

    /// Puts back entries that were removed (Edit → Undo, a reopened
    /// channel), with their read state, in time order. Ones already there
    /// are skipped. Tells ``onChange``, so they're saved again while
    /// `history.save` is on. Past ``limit``, the oldest go, as always.
    func restore(_ restored: [ActivityEntry]) {
        let ids = Set(entries.map(\.id))
        let msgids = Set(entries.compactMap { entry in entry.msgid.map { MsgidKey(bufferID: entry.bufferID, msgid: $0) } })
        let added = restored.filter { entry in
            !ids.contains(entry.id) && !(entry.msgid.map { msgids.contains(MsgidKey(bufferID: entry.bufferID, msgid: $0)) } ?? false)
        }
        guard !added.isEmpty else { return }
        var merged = (entries + added).sorted { $0.time > $1.time }
        var dropped: [UUID] = []
        if merged.count > Self.limit {
            dropped = merged[Self.limit...].map(\.id)
            merged.removeLast(merged.count - Self.limit)
        }
        entries = merged
        setUnreadCount(merged.count(where: { !$0.isRead }))
        let droppedIDs = Set(dropped)
        let kept = added.filter { !droppedIDs.contains($0.id) }
        if !kept.isEmpty { onChange?(.inserted(kept)) }
        let droppedExisting = dropped.filter { ids.contains($0) }
        if !droppedExisting.isEmpty { onChange?(.removed(ids: droppedExisting)) }
    }

    /// Marks what's in `bufferID` up to `time` read: the channel was read
    /// that far (its mention badge cleared). Called whenever a channel is
    /// read, so it costs nothing while everything's read.
    func markRead(in bufferID: BufferID, upTo time: Date) {
        guard unreadCount > 0 else { return }
        setRead(true, ids: entries.lazy.filter { !$0.isRead && $0.bufferID == bufferID && $0.time <= time }.map(\.id))
    }

    /// Removes a channel's entries: it was left or removed.
    func remove(bufferID: BufferID) {
        remove(ids: entries.lazy.filter { $0.bufferID == bufferID }.map(\.id))
    }

    /// Removes a network's entries: it was removed.
    func remove(networkID: UUID) {
        remove(ids: entries.lazy.filter { $0.bufferID.networkID == networkID }.map(\.id))
    }

    /// Removes the entries `shouldRemove` picks: the mentions of someone
    /// you just ignored, or that say a word you just hid.
    func remove(where shouldRemove: (ActivityEntry) -> Bool) {
        remove(ids: entries.lazy.filter(shouldRemove).map(\.id))
    }

    /// Removes the entry for a line (deleted with IRCv3 `REDACT`).
    func remove(lineID: UUID) {
        remove(ids: [lineID])
    }

    /// Removes the entry for a redacted line: by its id, or by its msgid in
    /// its channel (the entry may be for a copy of it with another id).
    func remove(lineID: UUID, msgid: String?, in bufferID: BufferID) {
        guard let msgid else { return remove(lineID: lineID) }
        remove(ids: entries.lazy.filter { $0.id == lineID || ($0.msgid == msgid && $0.bufferID == bufferID) }.map(\.id))
    }

    // MARK: Expiry

    /// When an entry goes: a read one `keepRead` after it was read, an
    /// unread one `keepUnread` after it was said. Nil keeps it.
    nonisolated static func expiry(of entry: ActivityEntry, keepRead: TimeInterval?, keepUnread: TimeInterval?) -> Date? {
        if entry.isRead {
            guard let keepRead else { return nil }
            return (entry.readAt ?? entry.time).addingTimeInterval(keepRead)
        }
        return keepUnread.map { entry.time.addingTimeInterval($0) }
    }

    /// Removes entries whose time is up (`activity.keepRead`,
    /// `activity.keepUnread`), telling ``onChange``.
    func removeExpired(keepRead: TimeInterval?, keepUnread: TimeInterval?) {
        guard keepRead != nil || keepUnread != nil, !entries.isEmpty else { return }
        let now = now()
        remove(ids: entries.lazy.filter { entry in
            Self.expiry(of: entry, keepRead: keepRead, keepUnread: keepUnread).map { $0 <= now } ?? false
        }.map(\.id))
    }

    /// When the next entry goes, or nil if none will. One pass over at
    /// most ``limit`` entries.
    func nextExpiry(keepRead: TimeInterval?, keepUnread: TimeInterval?) -> Date? {
        guard keepRead != nil || keepUnread != nil else { return nil }
        return entries.lazy.compactMap { Self.expiry(of: $0, keepRead: keepRead, keepUnread: keepUnread) }.min()
    }

    // MARK: Private

    /// A msgid is unique within its channel.
    private nonisolated struct MsgidKey: Hashable {
        let bufferID: BufferID
        let msgid: String
    }

    private func contains(_ entry: ActivityEntry) -> Bool {
        entries.contains { existing in
            existing.id == entry.id
                || (entry.msgid != nil && existing.msgid == entry.msgid && existing.bufferID == entry.bufferID)
        }
    }

    private func setRead<S: Sequence>(_ isRead: Bool, ids: S) where S.Element == UUID {
        let wanted = Set(ids)
        guard !wanted.isEmpty else { return }
        var changed: [UUID] = []
        var updated = entries
        let readAt = isRead ? now() : nil
        for index in updated.indices where wanted.contains(updated[index].id) && updated[index].isRead != isRead {
            updated[index].isRead = isRead
            updated[index].readAt = readAt
            changed.append(updated[index].id)
        }
        guard !changed.isEmpty else { return }
        entries = updated
        setUnreadCount(unreadCount + (isRead ? -changed.count : changed.count))
        onChange?(.readChanged(ids: changed, isRead: isRead))
    }

    private func remove<S: Sequence>(ids: S) where S.Element == UUID {
        let wanted = Set(ids)
        guard !wanted.isEmpty else { return }
        var removed: [UUID] = []
        var unread = unreadCount
        let kept = entries.filter { entry in
            guard wanted.contains(entry.id) else { return true }
            removed.append(entry.id)
            if !entry.isRead { unread -= 1 }
            return false
        }
        guard !removed.isEmpty else { return }
        entries = kept
        setUnreadCount(unread)
        onChange?(.removed(ids: removed))
    }

    /// Observers of the badge hear only real changes.
    private func setUnreadCount(_ count: Int) {
        if unreadCount != count { unreadCount = count }
    }
}

// MARK: - AppModel

extension AppModel {
    /// Removes an entry from Activity. Edit → Undo puts it back.
    public func removeActivity(_ id: UUID) {
        guard let entry = activity.entry(id: id) else { return }
        activity.remove(id)
        registerActivityUndo("Remove from Activity") { app in
            app.undoRemovingActivity([entry], named: "Remove from Activity") { $0.removeActivity(id) }
        }
        offerUndo("Remove from Activity", message: "Removed from Activity")
    }

    /// Clear All and Clear Activity: empties Activity. Edit → Undo puts
    /// every entry back, read or not as it was.
    public func clearActivity() {
        let cleared = activity.entries
        guard !cleared.isEmpty else { return }
        activity.removeAll()
        registerActivityUndo("Clear Activity") { app in
            app.undoRemovingActivity(cleared, named: "Clear Activity") { $0.clearActivity() }
        }
        offerUndo("Clear Activity", message: cleared.count == 1 ? "Cleared Activity" : "Cleared \(cleared.count) entries from Activity")
    }

    /// Puts `entries` back; redo runs `redo`.
    private func undoRemovingActivity(_ entries: [ActivityEntry], named name: String, redo: @escaping (AppModel) -> Void) {
        activity.restore(entries)
        registerActivityUndo(name, redo)
    }

    /// Registers an undo (or, while undoing, a redo) on the main window's
    /// stack, beside closing channels and typing. The store is the target.
    private func registerActivityUndo(_ name: String, _ action: @escaping (AppModel) -> Void) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: activity) { [weak self] _ in
            guard let self else { return }
            self.undoOfferUsed()
            action(self)
        }
        undoManager.setActionName(name)
    }

    /// Opens an Activity entry: marks it read and shows its message,
    /// selecting the channel, bringing the main window back if it's closed,
    /// and loading older history to find the line if need be.
    public func open(_ entry: ActivityEntry) {
        activity.markRead(entry.id)
        requestShow(entry.bufferID, line: entry.line)
    }
}
