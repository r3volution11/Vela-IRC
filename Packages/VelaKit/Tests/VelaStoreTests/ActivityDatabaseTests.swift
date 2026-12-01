// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SQLite3
import Testing
@testable import VelaStore

/// Activity's table: the mentions behind the bell, saved while
/// `history.save` is on (see AppModel+Activity.swift).
@Suite("Activity in the database")
struct ActivityDatabaseTests {
    let network = UUID()
    let other = UUID()
    let base = Date(timeIntervalSince1970: 1_700_000_000.123_456)

    var vela: BufferKey { BufferKey(networkID: network, foldedName: "#vela") }
    var swift: BufferKey { BufferKey(networkID: network, foldedName: "#swift") }

    private func record(
        _ text: String,
        at offset: TimeInterval,
        in buffer: BufferKey? = nil,
        msgid: String? = nil,
        id: UUID = UUID(),
        isRead: Bool = false
    ) -> ActivityRecord {
        let buffer = buffer ?? vela
        return ActivityRecord(
            id: id,
            networkID: buffer.networkID,
            bufferName: buffer.foldedName,
            channel: buffer.foldedName == "#vela" ? "#Vela" : buffer.foldedName,
            networkName: "Libera.Chat",
            msgid: msgid,
            time: base.addingTimeInterval(offset),
            nick: "ada",
            text: text,
            reason: "nick",
            isRead: isRead
        )
    }

    private func texts(_ db: VelaDatabase) async throws -> [String] {
        try await db.latestActivity(limit: 1_000).map(\.text)
    }

    @Test func insertRoundTripsEveryField() async throws {
        let db = try VelaDatabase.inMemory()
        let original = ActivityRecord(
            id: UUID(),
            networkID: network,
            bufferName: "#vela",
            channel: "#Vela",
            networkName: "Libera.Chat",
            msgid: "abc123",
            time: base,
            nick: "ada",
            text: "waves at doug 👋",
            isAction: true,
            reason: "word",
            matchedWord: "Doug",
            isRead: true,
            readAt: base.addingTimeInterval(30)
        )
        try await db.insertActivity([original])
        #expect(try await db.latestActivity(limit: 10) == [original])
        #expect(try await db.storageCounts().activity == 1)
    }

    @Test func insertSkipsWhatsSavedAlready() async throws {
        let db = try VelaDatabase.inMemory()
        let first = record("first", at: 0, msgid: "m1")
        try await db.insertActivity([first])
        // The same line again, and a copy of it with another id.
        try await db.insertActivity([first, record("copy", at: 1, msgid: "m1")])
        // The same msgid elsewhere is another line.
        try await db.insertActivity([record("elsewhere", at: 2, in: swift, msgid: "m1"), record("no msgid", at: 3)])
        #expect(try await texts(db) == ["no msgid", "elsewhere", "first"])
    }

    @Test func latestIsNewestFirstAndLimited() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.insertActivity([record("b", at: 20), record("c", at: 30), record("a", at: 10)])
        #expect(try await db.latestActivity(limit: 2).map(\.text) == ["c", "b"])
        #expect(try await db.latestActivity(limit: 0).isEmpty)
    }

    @Test func readAndDelete() async throws {
        let db = try VelaDatabase.inMemory()
        let a = record("a", at: 0), b = record("b", at: 1), c = record("c", at: 2)
        try await db.insertActivity([a, b, c])

        try await db.setActivityRead(true, ids: [a.id, b.id])
        try await db.setActivityRead(false, ids: [b.id])
        let read = try await db.latestActivity(limit: 10).filter(\.isRead).map(\.text)
        #expect(read == ["a"])

        try await db.deleteActivity(ids: [b.id, UUID()])
        #expect(try await texts(db) == ["c", "a"])
        try await db.deleteAllActivity()
        #expect(try await texts(db).isEmpty)
    }

    @Test func deleteByChannelAndNetwork() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.insertActivity([
            record("vela", at: 0),
            record("swift", at: 1, in: swift),
            record("other network", at: 2, in: BufferKey(networkID: other, foldedName: "#vela")),
        ])
        try await db.deleteActivity(in: vela)
        #expect(try await texts(db) == ["other network", "swift"])
        try await db.deleteActivity(networkID: network)
        #expect(try await texts(db) == ["other network"])
    }

    @Test func pruneAndTrim() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.insertActivity((0..<10).map { record("\($0)", at: Double($0) * 60) })
        try await db.pruneActivity(olderThan: base.addingTimeInterval(120))
        #expect(try await texts(db) == ["9", "8", "7", "6", "5", "4", "3", "2"])
        try await db.trimActivity(keeping: 3)
        #expect(try await texts(db) == ["9", "8", "7"])
        try await db.trimActivity(keeping: 0)
        #expect(try await texts(db).isEmpty)
    }

    /// A batch is made in order, in one go.
    @Test func writesHappenInOrder() async throws {
        let db = try VelaDatabase.inMemory()
        let gone = record("inserted then deleted", at: 0)
        let back = record("deleted then inserted", at: 1)
        try await db.writeActivity([
            .insert([gone]),
            .delete(ids: [gone.id, back.id]),
            .insert([back, record("read", at: 2)]),
            .setRead(ids: [back.id], isRead: true),
            .trim(keeping: 5),
        ])
        let saved = try await db.latestActivity(limit: 10)
        #expect(saved.map(\.text) == ["read", "deleted then inserted"])
        #expect(saved.map(\.isRead) == [false, true])
    }

    /// Reading keeps the first time it was read; unread forgets it.
    @Test func readingRecordsWhen() async throws {
        let db = try VelaDatabase.inMemory()
        let entry = record("mention", at: 0)
        try await db.insertActivity([entry])
        let before = Date()
        try await db.setActivityRead(true, ids: [entry.id])
        let firstRead = try #require(try await db.latestActivity(limit: 1).first?.readAt)
        #expect(firstRead >= before.addingTimeInterval(-1) && firstRead <= Date().addingTimeInterval(1))
        try await db.setActivityRead(true, ids: [entry.id])
        #expect(try await db.latestActivity(limit: 1).first?.readAt == firstRead)
        try await db.setActivityRead(false, ids: [entry.id])
        let unread = try #require(try await db.latestActivity(limit: 1).first)
        #expect(!unread.isRead)
        #expect(unread.readAt == nil)
    }

    // MARK: Alongside messages

    @Test func removingANetworkOrDeletingABufferWithItsMessagesDeletesItsEntries() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.insertActivity([
            record("vela", at: 0),
            record("swift", at: 1, in: swift),
            record("other network", at: 2, in: BufferKey(networkID: other, foldedName: "#vela")),
        ])
        // Closing a channel keeps its messages; Activity's entries go
        // through the app (deleteActivity(in:)).
        try await db.deleteBuffer(swift)
        #expect(try await texts(db) == ["other network", "swift", "vela"])
        try await db.deleteBuffer(swift, keepMessages: false)
        #expect(try await texts(db) == ["other network", "vela"])
        try await db.deleteNetwork(network)
        #expect(try await texts(db) == ["other network"])
    }

    @Test func retentionPrunesEntriesWithMessages() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.insertActivity([record("old", at: 0), record("new", at: 1_000)])
        try await db.pruneMessages(olderThan: base.addingTimeInterval(500))
        #expect(try await texts(db) == ["new"])
    }

    @Test func deletingSavedHistoryDeletesEntries() async throws {
        let db = try VelaDatabase.inMemory()
        try await db.append([MessageRecord(networkID: network, bufferName: "#vela", time: base, kind: "message", text: "doug: hi")])
        try await db.insertActivity([record("doug: hi", at: 0)])
        try await db.upsertBuffer(BufferRecord(networkID: network, name: "#vela", foldedName: "#vela", kind: "channel"))
        try await db.deleteSavedHistory()
        #expect(try await db.storageCounts() == StorageCounts(buffers: 1))
    }

    // MARK: Migration

    /// A database from before Activity gains its table, empty.
    @Test func olderDatabasesGainTheTable() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaActivity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("vela.sqlite")

        do {
            let db = try VelaDatabase(url: url)
            try await db.append([MessageRecord(networkID: network, bufferName: "#vela", time: base, kind: "message", text: "kept")])
        }
        var handle: OpaquePointer?
        #expect(sqlite3_open(url.path, &handle) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "DROP TABLE activity", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "DELETE FROM grdb_migrations WHERE identifier IN ('v4-activity', 'v5-activity-read-at')", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)

        let migrated = try VelaDatabase(url: url)
        #expect(try await migrated.latestActivity(limit: 10).isEmpty)
        #expect(try await migrated.messageCount() == 1)
        try await migrated.insertActivity([record("after", at: 0)])
        #expect(try await texts(migrated) == ["after"])
    }

    /// A database from before read times (v4): entries already read count
    /// from the migration, unread ones have none.
    @Test func readEntriesGainAReadTime() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaActivity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("vela.sqlite")
        let read = record("read", at: 0, isRead: true)
        let unread = record("unread", at: 1)
        do {
            let db = try VelaDatabase(url: url)
            try await db.insertActivity([read, unread])
        }
        var handle: OpaquePointer?
        #expect(sqlite3_open(url.path, &handle) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "ALTER TABLE activity DROP COLUMN read_at", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "DELETE FROM grdb_migrations WHERE identifier = 'v5-activity-read-at'", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)

        let before = Date()
        let migrated = try VelaDatabase(url: url)
        let saved = try await migrated.latestActivity(limit: 10)
        #expect(saved.map(\.text) == ["unread", "read"])
        #expect(saved[0].readAt == nil)
        let readAt = try #require(saved[1].readAt)
        #expect(readAt >= before.addingTimeInterval(-1) && readAt <= Date().addingTimeInterval(1))
    }
}
