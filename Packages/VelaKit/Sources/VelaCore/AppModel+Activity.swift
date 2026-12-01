// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaStore

// MARK: - Activity: recording, reading and saving

/// Hosts that don't keep Activity (tests) ignore mentions and reads.
extension SessionHost {
    public func session(_ session: NetworkSession, didReceiveActivity line: ChatLine, in buffer: BufferModel, reason: ActivityReason, matchedWord: String?) {}
    public func session(_ session: NetworkSession, didMarkRead buffer: BufferModel, upTo time: Date) {}
}

/// Sessions tell the app about mentions and reads; ``AppModel/activity``
/// keeps them, and they're saved to the database as `history.save` says:
///
/// - Saving (``HistoryStorage/saveAndLoad``): new entries are written, and
///   the newest ``ActivityStore/limit`` load at launch.
/// - Saving turned off with what's saved kept (``HistoryStorage/loadOnly``):
///   saved entries load, and reading or removing them is saved, but new
///   ones stay in memory.
/// - Nothing saved (``HistoryStorage/memoryOnly``): the database isn't used.
///
/// Nothing is saved in demo mode, or for Vela Dev's Simulator network.
extension AppModel {
    // MARK: SessionHost

    public func session(_ session: NetworkSession, didReceiveActivity line: ChatLine, in buffer: BufferModel, reason: ActivityReason, matchedWord: String?) {
        activity.record(ActivityEntry(line: line, in: buffer, networkName: session.displayName, reason: reason, matchedWord: matchedWord))
    }

    public func session(_ session: NetworkSession, didMarkRead buffer: BufferModel, upTo time: Date) {
        activity.markRead(in: buffer.id, upTo: time)
    }

    // MARK: Upkeep

    /// A channel was closed (removed): its entries go, from the database
    /// too.
    func activityBufferClosed(_ buffer: BufferModel) {
        guard buffer.kind == .channel else { return }
        activity.remove(bufferID: buffer.id)
        if historyStorage.loads { activityWriter?.enqueue(.deleteBuffer(buffer.id.storeKey)) }
    }

    /// A line was deleted (IRCv3 `REDACT`): its entry goes.
    func activityLineRedacted(_ line: ChatLine, in buffer: BufferModel) {
        guard buffer.kind == .channel, !activity.entries.isEmpty else { return }
        activity.remove(lineID: line.id, msgid: line.msgid, in: buffer.id)
    }

    // MARK: Loading and saving

    /// Reads the newest saved entries into ``activity`` (at launch, while
    /// saved history loads), keeping anything recorded meanwhile. Entries
    /// older than `history.retentionDays` are left out: the launch's prune
    /// deletes them.
    func loadActivity() async {
        guard let activityWriter, historyStorage.loads,
              let records = try? await activityWriter.database.latestActivity(limit: ActivityStore.limit)
        else { return }
        let days = settings[.historyRetentionDays]
        let cutoff = days > 0 ? Date().addingTimeInterval(-Double(days) * 86_400) : .distantPast
        activity.merge(records.filter { $0.time >= cutoff }.map(ActivityEntry.init(record:)))
    }

    /// ``ActivityStore/onChange``: saves a change, as `history.save` says.
    func saveActivity(_ change: ActivityChange) {
        guard let activityWriter else { return }
        let storage = historyStorage
        guard storage.loads else { return }
        switch change {
        case .inserted(let entries):
            guard storage.saves else { return }
            let records = entries.filter(isSavedActivity).map(ActivityRecord.init(entry:))
            if !records.isEmpty { activityWriter.enqueue(.insert(records)) }
        case .readChanged(let ids, let isRead):
            activityWriter.enqueue(.setRead(ids: ids, isRead: isRead))
        case .removed(let ids):
            activityWriter.enqueue(.delete(ids: ids))
        case .removedAll:
            activityWriter.enqueue(.deleteAll)
        }
    }

    /// Writes Activity's waiting changes and waits for every write so far
    /// (tests).
    func activityWritesFinished() async {
        await activityWriter?.finish()
    }

    /// Vela Dev's Simulator network saves nothing.
    private func isSavedActivity(_ entry: ActivityEntry) -> Bool {
        #if DEBUG
        !DevSimulator.isSimulated(entry.bufferID.networkID)
        #else
        true
        #endif
    }

    // MARK: Expiry

    /// `activity.keepRead` and `activity.keepUnread`, as durations (nil:
    /// forever).
    var activityLifetimes: (keepRead: TimeInterval?, keepUnread: TimeInterval?) {
        (settings[.activityKeepRead].duration, settings[.activityKeepUnread].duration)
    }

    /// Removes the entries whose time is up, then waits for the next.
    func expireActivity() {
        let lifetimes = activityLifetimes
        activity.removeExpired(keepRead: lifetimes.keepRead, keepUnread: lifetimes.keepUnread)
        scheduleActivityExpiry(force: true)
    }

    /// Waits for the next entry's time to be up, then removes it. Called
    /// after every change to the list (one pass over it): a new wait starts
    /// only when something is due sooner than what's waited for. A wait is
    /// at most six hours, so a changed clock is caught up with; waking early
    /// just finds nothing due yet. Nothing expires in demo mode.
    func scheduleActivityExpiry(force: Bool = false) {
        guard !isDemo else { return }
        let lifetimes = activityLifetimes
        let next = activity.nextExpiry(keepRead: lifetimes.keepRead, keepUnread: lifetimes.keepUnread)
        if !force, activityExpiry.task != nil, let current = activityExpiry.deadline, let next, next >= current { return }
        activityExpiry.task?.cancel()
        activityExpiry.deadline = next
        guard let next else {
            activityExpiry.task = nil
            return
        }
        let delay = min(max(next.timeIntervalSinceNow, 1), ActivityExpiry.longestWait)
        activityExpiry.task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.expireActivity()
        }
    }

    /// Follows `activity.keepRead` and `activity.keepUnread`: a shorter
    /// time removes what's now past it at once.
    func observeActivitySettings() {
        withObservationTracking {
            _ = settings[.activityKeepRead]
            _ = settings[.activityKeepUnread]
        } onChange: { [weak self] in
            // Runs before the change lands; act on it right after.
            Task { @MainActor in
                self?.expireActivity()
                self?.observeActivitySettings()
            }
        }
    }

    // MARK: Highlight settings

    /// Follows `highlight.words` and `highlight.replies`, whether they
    /// change in Settings, the command palette or settings.json: connected
    /// networks match the new words from their next message on.
    func observeHighlightSettings() {
        withObservationTracking {
            _ = settings[.highlightWords]
            _ = settings[.highlightReplies]
        } onChange: { [weak self] in
            // Runs before the change lands; act on it right after.
            Task { @MainActor in
                self?.highlightSettingsChanged()
                self?.observeHighlightSettings()
            }
        }
    }

    func highlightSettingsChanged() {
        for session in sessions { session.behaviorDidChange() }
    }
}

/// Writes Activity's changes to the database in the order they're made,
/// off the main actor. Changes made close together (a bouncer replaying a
/// few mentions, Mark All Read) wait a moment and go in one transaction,
/// which also keeps the saved entries to the newest ``ActivityStore/limit``.
@MainActor
final class ActivityWriter {
    /// How long a change waits for others to be written with.
    static let delay: Duration = .milliseconds(250)

    let database: VelaDatabase
    private var pending: [ActivityWrite] = []
    private var flushTask: Task<Void, Never>?
    /// The latest write; each waits for the one before.
    private var latest: Task<Void, Never>?

    init(database: VelaDatabase) {
        self.database = database
    }

    func enqueue(_ write: ActivityWrite) {
        pending.append(write)
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes what's waiting now (quitting).
    func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard !pending.isEmpty else { return }
        var writes = pending
        pending = []
        if writes.contains(where: \.isInsert) { writes.append(.trim(keeping: ActivityStore.limit)) }
        let previous = latest
        let database = database
        latest = Task {
            await previous?.value
            try? await database.writeActivity(writes)
        }
    }

    /// Writes what's waiting and waits for every write so far.
    func finish() async {
        flush()
        await latest?.value
    }
}

private extension ActivityWrite {
    nonisolated var isInsert: Bool {
        if case .insert = self { true } else { false }
    }
}

// MARK: - Rows

extension ActivityRecord {
    nonisolated init(entry: ActivityEntry) {
        self.init(
            id: entry.id,
            networkID: entry.bufferID.networkID,
            bufferName: entry.bufferID.foldedName,
            channel: entry.channel,
            networkName: entry.networkName,
            msgid: entry.msgid,
            time: entry.time,
            nick: entry.nick,
            text: entry.text,
            isAction: entry.isAction,
            reason: entry.reason.rawValue,
            matchedWord: entry.matchedWord,
            isRead: entry.isRead,
            readAt: entry.readAt
        )
    }
}

extension ActivityEntry {
    /// A saved entry. A reason this version doesn't know shows as a mention.
    nonisolated init(record: ActivityRecord) {
        self.init(
            id: record.id,
            bufferID: BufferID(networkID: record.networkID, foldedName: record.bufferName),
            channel: record.channel,
            networkName: record.networkName,
            msgid: record.msgid,
            time: record.time,
            nick: record.nick,
            text: record.text,
            isAction: record.isAction,
            reason: ActivityReason(rawValue: record.reason) ?? .nick,
            matchedWord: record.matchedWord,
            isRead: record.isRead,
            readAt: record.readAt
        )
    }
}

/// Activity's expiry: the next time an entry goes, and the task waiting
/// for it.
struct ActivityExpiry {
    /// The longest a wait lasts before looking again.
    static let longestWait: TimeInterval = 6 * 3_600

    var deadline: Date?
    var task: Task<Void, Never>?
}
