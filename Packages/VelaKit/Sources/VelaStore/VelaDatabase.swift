// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
internal import GRDB

/// SQLite storage for scrollback, buffer state, reactions, Activity and the
/// link preview cache. Configuration lives in plain JSON files instead (see
/// ``NetworkConfigStore`` and ``SettingsStore``) so it can sync as files.
///
/// All methods are `async` and safe to call from any isolation domain; GRDB
/// serializes writes and runs reads concurrently (WAL mode).
///
/// Conventions: UUIDs are stored as uppercase strings, dates as `REAL`
/// seconds since 1970 (exact round-trip), booleans as 0/1.
public final class VelaDatabase: Sendable {
    private let writer: any DatabaseWriter

    /// Why a database wasn't opened.
    public enum OpenError: Error, Equatable, LocalizedError {
        /// A newer version of Vela, such as a beta, migrated the database
        /// in ways this version doesn't know (it has migrations this
        /// version doesn't). It's left exactly as it is: this version
        /// neither migrates it nor writes to it, since its rows may not
        /// mean what this version thinks.
        case newerVersion

        public var errorDescription: String? {
            switch self {
            case .newerVersion:
                "A newer version of Vela, such as a beta, changed the message history in a way this version can't read."
            }
        }
    }

    /// Opens (creating if needed) the database at `url` as a WAL-mode
    /// `DatabasePool` and runs pending migrations.
    ///
    /// - Throws: ``OpenError/newerVersion`` when a newer Vela migrated the
    ///   database. It's checked on a read-only connection first, so such a
    ///   database is never opened for writing. Should that check itself
    ///   fail, the database opens as before and the writer checks again
    ///   before migrating, so either way nothing is migrated or written:
    ///   the error is thrown before anything gets the database.
    public convenience init(url: URL) throws {
        try self.init(url: url, checksReadOnlyFirst: true)
    }

    /// Tests skip the read-only check to reach the writer's.
    init(url: URL, checksReadOnlyFirst: Bool) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if checksReadOnlyFirst, (try? Self.isFromNewerVersion(at: url)) == true { throw OpenError.newerVersion }
        var configuration = Configuration()
        configuration.label = "VelaDatabase"
        configuration.busyMode = .timeout(5)
        writer = try DatabasePool(path: url.path(percentEncoded: false), configuration: configuration)
        try Self.migrate(writer)
    }

    private init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrate(writer)
    }

    /// Runs pending migrations, unless a newer Vela migrated the database
    /// (checked again on the writer: GRDB's migrator would otherwise skip
    /// the unknown migrations and carry on). Nothing else has the writer
    /// before `init` returns.
    private static func migrate(_ writer: any DatabaseWriter) throws {
        let migrator = Self.migrator
        try writer.barrierWriteWithoutTransaction { db in
            if try migrator.hasBeenSuperseded(db) { throw OpenError.newerVersion }
        }
        try migrator.migrate(writer)
    }

    /// Whether the database at `url` has migrations this version of Vela
    /// doesn't know: a newer version (a beta) changed it. Read on a
    /// read-only connection, so it changes nothing; false when there's no
    /// database there yet. Costs one open and one small query at launch.
    public static func isFromNewerVersion(at url: URL) throws -> Bool {
        let path = url.path(percentEncoded: false)
        guard FileManager.default.fileExists(atPath: path) else { return false }
        var configuration = Configuration()
        configuration.label = "VelaDatabase.versionCheck"
        configuration.readonly = true
        configuration.busyMode = .timeout(5)
        let queue = try DatabaseQueue(path: path, configuration: configuration)
        defer { try? queue.close() }
        let migrator = Self.migrator
        return try queue.read { try migrator.hasBeenSuperseded($0) }
    }

    /// A private in-memory database (`DatabaseQueue`), for tests and previews.
    public static func inMemory() throws -> VelaDatabase {
        var configuration = Configuration()
        configuration.label = "VelaDatabase.inMemory"
        return try VelaDatabase(writer: DatabaseQueue(configuration: configuration))
    }

    // MARK: Messages

    /// How far apart two stored copies of one message without a msgid can
    /// be stamped: a bouncer's replay of a line seen live carries the
    /// bouncer's timestamp.
    public static let copyWindow: TimeInterval = 3

    /// Inserts messages, skipping any whose `msgid` already exists in the
    /// same buffer (or whose `id` already exists), and copies of stored
    /// lines without a msgid: the same kind, nick and text in the same
    /// buffer within `copyWindow` (ZNC replays its buffer on every connect
    /// without msgids). Returns the records that were actually inserted,
    /// in input order.
    @discardableResult
    public func append(_ messages: [MessageRecord]) async throws -> [MessageRecord] {
        guard !messages.isEmpty else { return [] }
        return try await writer.write { db in
            let statement = try db.cachedStatement(sql: Self.insertMessageSQL)
            let copyStatement = try db.cachedStatement(sql: Self.storedCopySQL)
            var inserted: [MessageRecord] = []
            inserted.reserveCapacity(messages.count)
            for message in messages {
                if message.msgid == nil, Self.copyKinds.contains(message.kind) {
                    let time = message.time.timeIntervalSince1970
                    let arguments: StatementArguments = [
                        message.networkID.uuidString, message.bufferName,
                        time - Self.copyWindow, time + Self.copyWindow,
                        message.kind, message.nick, message.text,
                    ]
                    if try Bool.fetchOne(copyStatement, arguments: arguments) == true { continue }
                }
                try statement.execute(arguments: Self.arguments(for: message))
                if db.changesCount > 0 {
                    inserted.append(message)
                }
            }
            return inserted
        }
    }

    /// The newest `limit` messages of a buffer, in ascending time order.
    public func latestMessages(in buffer: BufferKey, limit: Int) async throws -> [MessageRecord] {
        try await fetchMessages(
            sql: """
                SELECT \(Self.messageColumns) FROM messages
                WHERE network_id = ? AND buffer_name = ?
                ORDER BY time DESC, seq DESC LIMIT ?
                """,
            arguments: [buffer.networkID.uuidString, buffer.foldedName, limit],
            reverse: true
        )
    }

    /// Up to `limit` messages strictly older than `before`, in ascending
    /// time order (for "load earlier" paging).
    public func messages(in buffer: BufferKey, before: Date, limit: Int) async throws -> [MessageRecord] {
        try await fetchMessages(
            sql: """
                SELECT \(Self.messageColumns) FROM messages
                WHERE network_id = ? AND buffer_name = ? AND time < ?
                ORDER BY time DESC, seq DESC LIMIT ?
                """,
            arguments: [buffer.networkID.uuidString, buffer.foldedName, before.timeIntervalSince1970, limit],
            reverse: true
        )
    }

    /// Up to `limit` messages that sort before the message with `id`
    /// (by time, then insertion order), ascending. Unlike the `Date`
    /// variant this never skips messages sharing the boundary timestamp.
    /// Returns an empty array if `id` is unknown.
    public func messages(in buffer: BufferKey, olderThan id: UUID, limit: Int) async throws -> [MessageRecord] {
        try await fetchMessages(
            sql: """
                SELECT \(Self.messageColumns) FROM messages
                WHERE network_id = ? AND buffer_name = ?
                  AND (time, seq) < (SELECT time, seq FROM messages WHERE id = ?)
                ORDER BY time DESC, seq DESC LIMIT ?
                """,
            arguments: [buffer.networkID.uuidString, buffer.foldedName, id.uuidString, limit],
            reverse: true
        )
    }

    /// Up to `limit` messages strictly newer than `after`, ascending.
    public func messages(in buffer: BufferKey, after: Date, limit: Int) async throws -> [MessageRecord] {
        try await fetchMessages(
            sql: """
                SELECT \(Self.messageColumns) FROM messages
                WHERE network_id = ? AND buffer_name = ? AND time > ?
                ORDER BY time ASC, seq ASC LIMIT ?
                """,
            arguments: [buffer.networkID.uuidString, buffer.foldedName, after.timeIntervalSince1970, limit],
            reverse: false
        )
    }

    // MARK: Recaps

    /// What people said on a network (or in one of its buffers) after
    /// `after`, up to `limit` of the newest, ascending: messages, actions
    /// and notices that aren't redacted. With `mentioning`, only lines by
    /// that nick, naming it or in a private conversation with it (matched
    /// loosely here, ignoring ASCII case; the caller checks each line
    /// properly). Read on GRDB's reader, off the main thread, with the
    /// `messages_buffer_time` or `messages_network_time` index.
    public func conversation(
        networkID: UUID,
        bufferName: String? = nil,
        after: Date,
        mentioning nick: String? = nil,
        limit: Int
    ) async throws -> [MessageRecord] {
        guard limit > 0 else { return [] }
        var sql = """
            SELECT \(Self.messageColumns) FROM messages
            WHERE network_id = ?
            """
        var arguments: StatementArguments = [networkID.uuidString]
        if let bufferName {
            sql += " AND buffer_name = ?"
            arguments += [bufferName]
        }
        sql += " AND time > ? AND kind IN ('message', 'action', 'notice') AND is_redacted = 0"
        arguments += [after.timeIntervalSince1970]
        if let nick, !nick.isEmpty {
            let escaped = nick
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%", with: "\\%")
                .replacingOccurrences(of: "_", with: "\\_")
            sql += " AND (nick = ? COLLATE NOCASE OR buffer_name = ? COLLATE NOCASE OR text LIKE ? ESCAPE '\\')"
            arguments += [nick, nick, "%\(escaped)%"]
        }
        sql += " ORDER BY time DESC, seq DESC LIMIT ?"
        arguments += [limit]
        return try await fetchMessages(sql: sql, arguments: arguments, reverse: true)
    }

    /// The oldest saved message's time in each of a network's buffers
    /// (case-folded names), so a Recap can say how far back it goes.
    public func oldestMessageTimes(networkID: UUID) async throws -> [String: Date] {
        try await writer.read { db in
            var times: [String: Date] = [:]
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT buffer_name, MIN(time) AS oldest FROM messages WHERE network_id = ? GROUP BY buffer_name",
                arguments: [networkID.uuidString]
            )
            for row in rows {
                let name: String = row["buffer_name"]
                let oldest: Double = row["oldest"]
                times[name] = Date(timeIntervalSince1970: oldest)
            }
            return times
        }
    }

    /// The message with the given IRCv3 `msgid` in a buffer (e.g. to render
    /// reply context), if stored.
    public func message(msgid: String, in buffer: BufferKey) async throws -> MessageRecord? {
        try await fetchMessages(
            sql: """
                SELECT \(Self.messageColumns) FROM messages
                WHERE network_id = ? AND buffer_name = ? AND msgid = ?
                LIMIT 1
                """,
            arguments: [buffer.networkID.uuidString, buffer.foldedName, msgid],
            reverse: false
        ).first
    }

    /// What someone said (`ChatLineKind.isConversation`): the lines a
    /// server's history holds, stamped by the server. Vela's own notes,
    /// such as "Disconnected", are stamped by this device's clock when they
    /// happen, which can be well after the last line that arrived, and so
    /// are your own messages with no msgid (a server that doesn't echo
    /// them).
    private static let conversationKinds = "kind IN ('message', 'action', 'notice') AND NOT (is_self = 1 AND msgid IS NULL)"

    /// When the newest message in `buffer` was said (its `CHATHISTORY`
    /// catch-up point after reconnecting). Only what someone said counts,
    /// never Vela's own notes: a "Disconnected" stamped once a dead
    /// connection timed out would skip what was said before it.
    public func newestMessageTime(in buffer: BufferKey) async throws -> Date? {
        try await writer.read { db in
            try Double.fetchOne(
                db,
                sql: "SELECT time FROM messages WHERE network_id = ? AND buffer_name = ? AND \(Self.conversationKinds) ORDER BY time DESC LIMIT 1",
                arguments: [buffer.networkID.uuidString, buffer.foldedName]
            ).map(Date.init(timeIntervalSince1970:))
        }
    }

    /// When the newest message across all of a network's buffers was said
    /// (where to look for conversations missed after reconnecting), as
    /// ``newestMessageTime(in:)`` counts them, leaving out the buffer named
    /// `excluded` (folded; the server console, whose notices greet a
    /// connection before anything's fetched).
    public func newestMessageTime(networkID: UUID, excludingBuffer excluded: String? = nil) async throws -> Date? {
        try await writer.read { db in
            try Double.fetchOne(
                db,
                sql: "SELECT time FROM messages WHERE network_id = ? AND buffer_name != ? AND \(Self.conversationKinds) ORDER BY time DESC LIMIT 1",
                arguments: [networkID.uuidString, excluded ?? ""]
            ).map(Date.init(timeIntervalSince1970:))
        }
    }

    /// Flags a message as redacted. The text is kept (the UI decides whether
    /// to reveal it) but redacted messages are excluded from search.
    public func markRedacted(msgid: String, in buffer: BufferKey) async throws {
        try await writer.write { db in
            try db.execute(
                sql: "UPDATE messages SET is_redacted = 1 WHERE network_id = ? AND buffer_name = ? AND msgid = ?",
                arguments: [buffer.networkID.uuidString, buffer.foldedName, msgid]
            )
        }
    }

    // MARK: Reactions

    /// Adds (`active == true`) or removes a reaction. Adding is idempotent.
    public func setReaction(_ reaction: ReactionRecord, in buffer: BufferKey, active: Bool) async throws {
        try await writer.write { db in
            if active {
                try db.execute(
                    sql: """
                        INSERT OR IGNORE INTO reactions (network_id, buffer_name, msgid, nick, emoji, time)
                        VALUES (?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        buffer.networkID.uuidString, buffer.foldedName, reaction.msgid,
                        reaction.nick, reaction.emoji, Date().timeIntervalSince1970,
                    ]
                )
            } else {
                try db.execute(
                    sql: """
                        DELETE FROM reactions
                        WHERE network_id = ? AND buffer_name = ? AND msgid = ? AND nick = ? AND emoji = ?
                        """,
                    arguments: [
                        buffer.networkID.uuidString, buffer.foldedName, reaction.msgid,
                        reaction.nick, reaction.emoji,
                    ]
                )
            }
        }
    }

    /// Reactions to any of `msgids`, oldest first.
    public func reactions(in buffer: BufferKey, msgids: [String]) async throws -> [ReactionRecord] {
        let unique = Array(Set(msgids))
        guard !unique.isEmpty else { return [] }
        return try await writer.read { db in
            var timed: [(record: ReactionRecord, time: Double)] = []
            // Stay well below SQLite's bound-parameter limit.
            for start in stride(from: 0, to: unique.count, by: 500) {
                let chunk = Array(unique[start..<min(start + 500, unique.count)])
                let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
                var arguments: StatementArguments = [buffer.networkID.uuidString, buffer.foldedName]
                arguments += StatementArguments(chunk)
                let rows = try Row.fetchAll(
                    db,
                    sql: """
                        SELECT msgid, nick, emoji, time FROM reactions
                        WHERE network_id = ? AND buffer_name = ? AND msgid IN (\(placeholders))
                        """,
                    arguments: arguments
                )
                for row in rows {
                    let record = ReactionRecord(msgid: row["msgid"], nick: row["nick"], emoji: row["emoji"])
                    timed.append((record, row["time"]))
                }
            }
            return timed
                .sorted { lhs, rhs in
                    if lhs.time != rhs.time { return lhs.time < rhs.time }
                    return (lhs.record.msgid, lhs.record.nick, lhs.record.emoji)
                        < (rhs.record.msgid, rhs.record.nick, rhs.record.emoji)
                }
                .map(\.record)
        }
    }

    // MARK: Search

    /// Full-text search (FTS5, `unicode61 remove_diacritics 2`) over message
    /// text, newest first. Every whitespace-separated word of `query` must
    /// match (as a prefix); FTS syntax characters are treated literally.
    /// Redacted messages are excluded.
    public func search(_ query: String, networkID: UUID?, limit: Int) async throws -> [MessageRecord] {
        try await search(query, networkID: networkID, bufferName: nil, limit: limit)
    }

    /// Full-text search restricted to one buffer, newest first.
    public func search(_ query: String, in buffer: BufferKey, limit: Int) async throws -> [MessageRecord] {
        try await search(query, networkID: buffer.networkID, bufferName: buffer.foldedName, limit: limit)
    }

    private func search(
        _ query: String,
        networkID: UUID?,
        bufferName: String?,
        limit: Int
    ) async throws -> [MessageRecord] {
        guard let pattern = Self.ftsPattern(for: query), limit > 0 else { return [] }
        var sql = """
            SELECT \(Self.messageColumns(prefix: "m.")) FROM messages_fts
            JOIN messages m ON m.seq = messages_fts.rowid
            WHERE messages_fts MATCH ? AND m.is_redacted = 0
            """
        var arguments: StatementArguments = [pattern]
        if let networkID {
            sql += " AND m.network_id = ?"
            arguments += [networkID.uuidString]
        }
        if let bufferName {
            sql += " AND m.buffer_name = ?"
            arguments += [bufferName]
        }
        sql += " ORDER BY m.time DESC, m.seq DESC LIMIT ?"
        arguments += [limit]
        return try await fetchMessages(sql: sql, arguments: arguments, reverse: false)
    }

    /// Turns free text into a safe FTS5 query: each word becomes a quoted
    /// prefix phrase, all of which must match.
    static func ftsPattern(for query: String) -> String? {
        let terms = query
            .split(whereSeparator: \.isWhitespace)
            .filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
            .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"*" }
        return terms.isEmpty ? nil : terms.joined(separator: " ")
    }

    // MARK: Buffers

    /// Saved buffers of a network, ordered by `sortOrder` then name.
    public func buffers(networkID: UUID) async throws -> [BufferRecord] {
        try await writer.read { db in try Self.buffers(networkID: networkID, in: db) }
    }

    /// ``buffers(networkID:)``, read now, blocking the caller: for a script
    /// that asks for conversations while Vela is still launching, which
    /// Cocoa scripting can't wait for. One small table, once.
    public func buffersNow(networkID: UUID) throws -> [BufferRecord] {
        try writer.read { db in try Self.buffers(networkID: networkID, in: db) }
    }

    private static func buffers(networkID: UUID, in db: Database) throws -> [BufferRecord] {
        try Row.fetchAll(
            db,
            sql: """
                SELECT network_id, folded_name, name, kind, last_read_at, is_pinned, is_muted, sort_order,
                       auto_rejoin, is_detached, is_hidden,
                       left_auto_join_name, left_auto_join_has_key, left_auto_join_index
                FROM buffers WHERE network_id = ?
                ORDER BY sort_order, folded_name
                """,
            arguments: [networkID.uuidString]
        ).compactMap(buffer(from:))
    }

    public func upsertBuffer(_ buffer: BufferRecord) async throws {
        try await writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO buffers
                        (network_id, folded_name, name, kind, last_read_at, is_pinned, is_muted, sort_order,
                         auto_rejoin, is_detached, is_hidden,
                         left_auto_join_name, left_auto_join_has_key, left_auto_join_index)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (network_id, folded_name) DO UPDATE SET
                        name = excluded.name,
                        kind = excluded.kind,
                        last_read_at = excluded.last_read_at,
                        is_pinned = excluded.is_pinned,
                        is_muted = excluded.is_muted,
                        sort_order = excluded.sort_order,
                        auto_rejoin = excluded.auto_rejoin,
                        is_detached = excluded.is_detached,
                        is_hidden = excluded.is_hidden,
                        left_auto_join_name = excluded.left_auto_join_name,
                        left_auto_join_has_key = excluded.left_auto_join_has_key,
                        left_auto_join_index = excluded.left_auto_join_index
                    """,
                arguments: [
                    buffer.networkID.uuidString, buffer.foldedName, buffer.name, buffer.kind,
                    buffer.lastReadAt?.timeIntervalSince1970, buffer.isPinned, buffer.isMuted, buffer.sortOrder,
                    buffer.autoRejoin, buffer.isDetached, buffer.isHidden,
                    buffer.leftAutoJoin?.entry.name, buffer.leftAutoJoin?.entry.hasKey ?? false,
                    buffer.leftAutoJoin?.index ?? 0,
                ]
            )
        }
    }

    /// Removes a buffer's saved state (closing it in the UI). By default its
    /// message history (and the reactions on it) is kept as a log; with
    /// `keepMessages: false` messages, reactions and Activity entries are
    /// deleted too.
    public func deleteBuffer(_ buffer: BufferKey, keepMessages: Bool = true) async throws {
        try await writer.write { db in
            let arguments: StatementArguments = [buffer.networkID.uuidString, buffer.foldedName]
            if !keepMessages {
                try db.execute(sql: "DELETE FROM messages WHERE network_id = ? AND buffer_name = ?", arguments: arguments)
                try db.execute(sql: "DELETE FROM reactions WHERE network_id = ? AND buffer_name = ?", arguments: arguments)
                try db.execute(sql: "DELETE FROM activity WHERE network_id = ? AND buffer_name = ?", arguments: arguments)
            }
            try db.execute(sql: "DELETE FROM buffers WHERE network_id = ? AND folded_name = ?", arguments: arguments)
        }
    }

    /// Deletes everything stored for a network: buffers, messages,
    /// reactions, Activity entries.
    public func deleteNetwork(_ networkID: UUID) async throws {
        try await writer.write { db in
            let arguments: StatementArguments = [networkID.uuidString]
            try db.execute(sql: "DELETE FROM messages WHERE network_id = ?", arguments: arguments)
            try db.execute(sql: "DELETE FROM reactions WHERE network_id = ?", arguments: arguments)
            try db.execute(sql: "DELETE FROM activity WHERE network_id = ?", arguments: arguments)
            try db.execute(sql: "DELETE FROM buffers WHERE network_id = ?", arguments: arguments)
        }
    }

    // MARK: Activity

    /// The newest `limit` Activity entries, newest first. Read with the
    /// `activity_time` index.
    public func latestActivity(limit: Int) async throws -> [ActivityRecord] {
        guard limit > 0 else { return [] }
        return try await writer.read { db in
            try Row.fetchAll(
                db,
                sql: "SELECT \(Self.activityColumns) FROM activity ORDER BY time DESC, rowid DESC LIMIT ?",
                arguments: [limit]
            ).compactMap(Self.activity(from:))
        }
    }

    /// Makes `writes` in order, in one transaction: a burst of changes
    /// (a bouncer's replay) is one write.
    public func writeActivity(_ writes: [ActivityWrite]) async throws {
        guard !writes.isEmpty else { return }
        try await writer.write { db in
            for write in writes { try Self.apply(write, in: db) }
        }
    }

    /// Adds entries, skipping any already saved (same id, or same msgid in
    /// the same channel).
    public func insertActivity(_ records: [ActivityRecord]) async throws {
        try await writeActivity([.insert(records)])
    }

    public func setActivityRead(_ isRead: Bool, ids: [UUID]) async throws {
        try await writeActivity([.setRead(ids: ids, isRead: isRead)])
    }

    public func deleteActivity(ids: [UUID]) async throws {
        try await writeActivity([.delete(ids: ids)])
    }

    public func deleteAllActivity() async throws {
        try await writeActivity([.deleteAll])
    }

    /// Deletes a channel's entries.
    public func deleteActivity(in buffer: BufferKey) async throws {
        try await writeActivity([.deleteBuffer(buffer)])
    }

    /// Deletes a network's entries.
    public func deleteActivity(networkID: UUID) async throws {
        try await writeActivity([.deleteNetwork(networkID)])
    }

    /// Deletes entries older than `date`.
    public func pruneActivity(olderThan date: Date) async throws {
        try await writeActivity([.prune(olderThan: date)])
    }

    /// Keeps only the newest `count` entries.
    public func trimActivity(keeping count: Int) async throws {
        try await writeActivity([.trim(keeping: count)])
    }

    private static func apply(_ write: ActivityWrite, in db: Database) throws {
        switch write {
        case .insert(let records):
            let statement = try db.cachedStatement(sql: insertActivitySQL)
            for record in records { try statement.execute(arguments: arguments(for: record)) }
        case .setRead(let ids, let isRead):
            // Read keeps the first time it was read; unread forgets it.
            let statement = try db.cachedStatement(sql: """
                UPDATE activity SET is_read = ?1, read_at = CASE WHEN ?1 THEN COALESCE(read_at, ?2) END WHERE id = ?3
                """)
            let now = Date().timeIntervalSince1970
            for id in ids { try statement.execute(arguments: [isRead, now, id.uuidString]) }
        case .delete(let ids):
            let statement = try db.cachedStatement(sql: "DELETE FROM activity WHERE id = ?")
            for id in ids { try statement.execute(arguments: [id.uuidString]) }
        case .deleteAll:
            try db.execute(sql: "DELETE FROM activity")
        case .deleteBuffer(let buffer):
            try db.execute(
                sql: "DELETE FROM activity WHERE network_id = ? AND buffer_name = ?",
                arguments: [buffer.networkID.uuidString, buffer.foldedName]
            )
        case .deleteNetwork(let networkID):
            try db.execute(sql: "DELETE FROM activity WHERE network_id = ?", arguments: [networkID.uuidString])
        case .prune(let date):
            try db.execute(sql: "DELETE FROM activity WHERE time < ?", arguments: [date.timeIntervalSince1970])
        case .trim(let count):
            // Newest first, as ``latestActivity(limit:)`` reads them.
            try db.execute(
                sql: """
                    DELETE FROM activity WHERE rowid NOT IN (
                        SELECT rowid FROM activity ORDER BY time DESC, rowid DESC LIMIT ?
                    )
                    """,
                arguments: [max(0, count)]
            )
        }
    }

    // MARK: Link previews

    /// The cached preview blob for `url` (VelaMedia's `LinkPreview` as JSON).
    public func cachedPreviewJSON(url: String) async throws -> Data? {
        try await writer.read { db in
            try Data.fetchOne(db, sql: "SELECT json FROM link_previews WHERE url = ?", arguments: [url])
        }
    }

    public func storePreviewJSON(_ data: Data, url: String) async throws {
        try await writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO link_previews (url, json, fetched_at) VALUES (?, ?, ?)
                    ON CONFLICT (url) DO UPDATE SET json = excluded.json, fetched_at = excluded.fetched_at
                    """,
                arguments: [url, data, Date().timeIntervalSince1970]
            )
        }
    }

    /// Drops cached previews fetched before `date`.
    public func prunePreviews(olderThan date: Date) async throws {
        try await writer.write { db in
            try db.execute(
                sql: "DELETE FROM link_previews WHERE fetched_at < ?",
                arguments: [date.timeIntervalSince1970]
            )
        }
    }

    // MARK: Maintenance

    /// Deletes messages older than `date` (history retention), plus
    /// reactions that no longer point at a stored message and were
    /// recorded before `date`, and Activity entries older than `date`.
    public func pruneMessages(olderThan date: Date) async throws {
        try await writer.write { db in
            let cutoff = date.timeIntervalSince1970
            try db.execute(sql: "DELETE FROM messages WHERE time < ?", arguments: [cutoff])
            try db.execute(sql: "DELETE FROM activity WHERE time < ?", arguments: [cutoff])
            try db.execute(
                sql: """
                    DELETE FROM reactions WHERE time < ? AND NOT EXISTS (
                        SELECT 1 FROM messages m
                        WHERE m.network_id = reactions.network_id
                          AND m.buffer_name = reactions.buffer_name
                          AND m.msgid = reactions.msgid
                    )
                    """,
                arguments: [cutoff]
            )
        }
    }

    /// Total number of stored messages (diagnostics, tests).
    public func messageCount() async throws -> Int {
        try await writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM messages") ?? 0
        }
    }

    // MARK: Saved history

    /// What's saved besides buffer state (`history.save`): whether any
    /// messages, reactions or cached link previews are on disk. Each is an
    /// `EXISTS` check, cheap on any size of database.
    public func savedHistory() async throws -> SavedHistory {
        try await writer.read(Self.savedHistory(in:))
    }

    /// ``savedHistory()`` without suspending, for launch, before the first
    /// window: a few index lookups.
    public func savedHistoryNow() throws -> SavedHistory {
        try writer.read(Self.savedHistory(in:))
    }

    private static func savedHistory(in db: Database) throws -> SavedHistory {
        func exists(_ table: String) throws -> Bool {
            try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM \(table))") ?? false
        }
        return SavedHistory(
            hasMessages: try exists("messages"),
            hasReactions: try exists("reactions"),
            hasLinkPreviews: try exists("link_previews")
        )
    }

    /// Deletes every saved message, its full-text index, every reaction,
    /// every Activity entry and every cached link preview, then compacts the
    /// file so the deleted text doesn't linger in free pages or the
    /// write-ahead log. Buffer state (channels, read positions, mute, order)
    /// is kept.
    ///
    /// The index is emptied in one step rather than row by row through its
    /// delete trigger, so this stays quick on a large history.
    public func deleteSavedHistory() async throws {
        try await writer.write { db in
            let trigger = "messages_fts_delete"
            let triggerSQL = try String.fetchOne(
                db,
                sql: "SELECT sql FROM sqlite_master WHERE type = 'trigger' AND name = ?",
                arguments: [trigger]
            )
            if triggerSQL != nil { try db.execute(sql: "DROP TRIGGER \(trigger)") }
            try db.execute(sql: "DELETE FROM messages")
            try db.execute(sql: "INSERT INTO messages_fts (messages_fts) VALUES ('delete-all')")
            if let triggerSQL { try db.execute(sql: triggerSQL) }
            try db.execute(sql: "DELETE FROM reactions")
            try db.execute(sql: "DELETE FROM activity")
            try db.execute(sql: "DELETE FROM link_previews")
        }
        // What's left (buffer state) is small, so this is quick.
        try await writer.vacuum()
        try await writer.writeWithoutTransaction { db in
            _ = try db.checkpoint(.truncate)
        }
    }

    /// Row counts of every table (diagnostics, tests). `fullTextEntries` is
    /// the number of messages in the full-text index.
    public func storageCounts() async throws -> StorageCounts {
        try await writer.read { db in
            func count(_ table: String) throws -> Int {
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") ?? 0
            }
            return StorageCounts(
                messages: try count("messages"),
                fullTextEntries: try count("messages_fts_docsize"),
                reactions: try count("reactions"),
                linkPreviews: try count("link_previews"),
                buffers: try count("buffers"),
                activity: try count("activity")
            )
        }
    }

    // MARK: Row mapping

    private static let messageColumnNames = [
        "id", "network_id", "buffer_name", "msgid", "time", "kind", "nick", "user_host", "account",
        "text", "is_self", "is_highlight", "reply_to", "tags", "is_redacted",
    ]

    private static let messageColumns = messageColumns(prefix: "")

    private static func messageColumns(prefix: String) -> String {
        messageColumnNames.map { prefix + $0 }.joined(separator: ", ")
    }

    /// Kinds of lines that can be replayed copies (what people say).
    private static let copyKinds: Set<String> = ["message", "action", "notice"]

    private static let storedCopySQL = """
        SELECT EXISTS (
            SELECT 1 FROM messages
            WHERE network_id = ? AND buffer_name = ? AND time BETWEEN ? AND ?
              AND kind = ? AND nick IS ? AND text = ?
        )
        """

    private static let insertMessageSQL = """
        INSERT OR IGNORE INTO messages (\(messageColumns))
        VALUES (\(Array(repeating: "?", count: messageColumnNames.count).joined(separator: ", ")))
        """

    private static func arguments(for message: MessageRecord) -> StatementArguments {
        [
            message.id.uuidString,
            message.networkID.uuidString,
            message.bufferName,
            message.msgid,
            message.time.timeIntervalSince1970,
            message.kind,
            message.nick,
            message.userHost,
            message.account,
            message.text,
            message.isSelf,
            message.isHighlight,
            message.replyTo,
            encodeTags(message.tags),
            message.isRedacted,
        ]
    }

    private func fetchMessages(
        sql: String,
        arguments: StatementArguments,
        reverse: Bool
    ) async throws -> [MessageRecord] {
        let records = try await writer.read { db in
            try Row.fetchAll(db, sql: sql, arguments: arguments).compactMap(Self.message(from:))
        }
        return reverse ? records.reversed() : records
    }

    private static func message(from row: Row) -> MessageRecord? {
        guard let id = UUID(uuidString: row["id"]),
              let networkID = UUID(uuidString: row["network_id"])
        else { return nil }
        return MessageRecord(
            id: id,
            networkID: networkID,
            bufferName: row["buffer_name"],
            msgid: row["msgid"],
            time: Date(timeIntervalSince1970: row["time"]),
            kind: row["kind"],
            nick: row["nick"],
            userHost: row["user_host"],
            account: row["account"],
            text: row["text"],
            isSelf: row["is_self"],
            isHighlight: row["is_highlight"],
            replyTo: row["reply_to"],
            tags: decodeTags(row["tags"]),
            isRedacted: row["is_redacted"]
        )
    }

    private static let activityColumnNames = [
        "id", "network_id", "buffer_name", "channel", "network_name", "msgid", "time", "nick", "text",
        "is_action", "reason", "matched_word", "is_read", "read_at",
    ]

    private static let activityColumns = activityColumnNames.joined(separator: ", ")

    private static let insertActivitySQL = """
        INSERT OR IGNORE INTO activity (\(activityColumns))
        VALUES (\(Array(repeating: "?", count: activityColumnNames.count).joined(separator: ", ")))
        """

    private static func arguments(for record: ActivityRecord) -> StatementArguments {
        [
            record.id.uuidString,
            record.networkID.uuidString,
            record.bufferName,
            record.channel,
            record.networkName,
            record.msgid,
            record.time.timeIntervalSince1970,
            record.nick,
            record.text,
            record.isAction,
            record.reason,
            record.matchedWord,
            record.isRead,
            record.readAt?.timeIntervalSince1970,
        ]
    }

    private static func activity(from row: Row) -> ActivityRecord? {
        guard let id = UUID(uuidString: row["id"]),
              let networkID = UUID(uuidString: row["network_id"])
        else { return nil }
        return ActivityRecord(
            id: id,
            networkID: networkID,
            bufferName: row["buffer_name"],
            channel: row["channel"],
            networkName: row["network_name"],
            msgid: row["msgid"],
            time: Date(timeIntervalSince1970: row["time"]),
            nick: row["nick"],
            text: row["text"],
            isAction: row["is_action"],
            reason: row["reason"],
            matchedWord: row["matched_word"],
            isRead: row["is_read"],
            readAt: (row["read_at"] as Double?).map(Date.init(timeIntervalSince1970:))
        )
    }

    private static func buffer(from row: Row) -> BufferRecord? {
        guard let networkID = UUID(uuidString: row["network_id"]) else { return nil }
        let lastRead: Double? = row["last_read_at"]
        let leftName: String? = row["left_auto_join_name"]
        let leftAutoJoin = leftName.map { name in
            LeftAutoJoin(
                entry: AutoJoinChannel(name: name, hasKey: row["left_auto_join_has_key"]),
                index: row["left_auto_join_index"]
            )
        }
        return BufferRecord(
            networkID: networkID,
            name: row["name"],
            foldedName: row["folded_name"],
            kind: row["kind"],
            lastReadAt: lastRead.map(Date.init(timeIntervalSince1970:)),
            isPinned: row["is_pinned"],
            isMuted: row["is_muted"],
            sortOrder: row["sort_order"],
            autoRejoin: row["auto_rejoin"],
            isDetached: row["is_detached"],
            isHidden: row["is_hidden"],
            leftAutoJoin: leftAutoJoin
        )
    }

    private static func encodeTags(_ tags: [String: String]) -> String {
        guard !tags.isEmpty else { return "{}" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(tags) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func decodeTags(_ string: String?) -> [String: String] {
        guard let string, string != "{}", !string.isEmpty else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: Data(string.utf8))) ?? [:]
    }
}
