// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SQLite3
import Testing
@testable import VelaStore

/// A message database a newer Vela (a beta) migrated, opened by this one:
/// it's refused and left exactly as it was, never migrated or written.
@Suite("Database from a newer version")
struct NewerDatabaseTests {
    /// A real database on disk, made by this version, then given a
    /// migration only a newer version knows, as a beta would.
    private struct Fixture {
        let directory: TemporaryDirectory
        let url: URL

        init(extraSQL: [String] = []) throws {
            directory = try TemporaryDirectory()
            url = directory.file("vela.sqlite")
            do { _ = try VelaDatabase(url: url) }
            try Self.execute(at: url, [
                "INSERT INTO link_previews (url, json, fetched_at) VALUES ('https://velairc.app', x'7B7D', 1)",
                // What a beta's migration might do.
                "ALTER TABLE messages ADD COLUMN beta_column TEXT NOT NULL DEFAULT ''",
                "CREATE TABLE beta_only (id INTEGER PRIMARY KEY)",
                "INSERT INTO grdb_migrations (identifier) VALUES ('v99-from-a-beta')",
            ] + extraSQL)
        }

        static func execute(at url: URL, _ statements: [String]) throws {
            var db: OpaquePointer?
            guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw FixtureError.sqlite }
            defer { sqlite3_close(db) }
            for statement in statements {
                guard sqlite3_exec(db, statement, nil, nil, nil) == SQLITE_OK else { throw FixtureError.sqlite }
            }
        }

        static func strings(at url: URL, _ sql: String) throws -> [String] {
            var db: OpaquePointer?
            guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw FixtureError.sqlite }
            defer { sqlite3_close(db) }
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw FixtureError.sqlite }
            defer { sqlite3_finalize(statement) }
            var values: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                values.append(sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? "")
            }
            return values
        }

        /// The database file's bytes, and how big its write-ahead log is
        /// (nil when there's none).
        func snapshot() throws -> (data: Data, walSize: Int?) {
            let wal = URL(fileURLWithPath: url.path + "-wal")
            let walSize = (try? FileManager.default.attributesOfItem(atPath: wal.path)[.size] as? Int) ?? nil
            return (try Data(contentsOf: url), walSize)
        }

        func cleanup() { directory.cleanup() }
    }

    private enum FixtureError: Error { case sqlite }

    @Test func aNewerDatabaseIsRefusedAndLeftAsItWas() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let before = try fixture.snapshot()

        #expect(try VelaDatabase.isFromNewerVersion(at: fixture.url))
        #expect(throws: VelaDatabase.OpenError.newerVersion) { _ = try VelaDatabase(url: fixture.url) }
        // Asking twice changes nothing either.
        #expect(throws: VelaDatabase.OpenError.newerVersion) { _ = try VelaDatabase(url: fixture.url) }

        let after = try fixture.snapshot()
        #expect(after.data == before.data)
        // The read-only check may leave an empty log behind, never one
        // with anything in it.
        #expect((after.walSize ?? 0) == 0)
        #expect(try Fixture.strings(at: fixture.url, "SELECT identifier FROM grdb_migrations WHERE identifier = 'v99-from-a-beta'") == ["v99-from-a-beta"])
        #expect(try Fixture.strings(at: fixture.url, "SELECT url FROM link_previews") == ["https://velairc.app"])
        #expect(try Fixture.strings(at: fixture.url, "SELECT name FROM sqlite_master WHERE name = 'beta_only'") == ["beta_only"])
    }

    /// A migration this version knows but the database lacks isn't run on
    /// a database a newer version changed: its tables may not be what the
    /// migration expects.
    @Test func knownMigrationsDontRunOnANewerDatabase() throws {
        let fixture = try Fixture(extraSQL: [
            "ALTER TABLE activity DROP COLUMN read_at",
            "DELETE FROM grdb_migrations WHERE identifier = 'v5-activity-read-at'",
        ])
        defer { fixture.cleanup() }
        let before = try fixture.snapshot()

        #expect(throws: VelaDatabase.OpenError.newerVersion) { _ = try VelaDatabase(url: fixture.url) }

        #expect(try fixture.snapshot().data == before.data)
        #expect(try Fixture.strings(at: fixture.url, "SELECT name FROM pragma_table_info('activity') WHERE name = 'read_at'").isEmpty)
        #expect(try Fixture.strings(at: fixture.url, "SELECT identifier FROM grdb_migrations WHERE identifier = 'v5-activity-read-at'").isEmpty)
    }

    /// Should the read-only check ever fail, the writer's own check still
    /// refuses the database before migrating or handing it to anyone.
    /// (Opening it for writing can touch the file's bytes, though not its
    /// rows: that's why the read-only check comes first.)
    @Test func theWriterChecksToo() throws {
        let fixture = try Fixture(extraSQL: [
            "ALTER TABLE activity DROP COLUMN read_at",
            "DELETE FROM grdb_migrations WHERE identifier = 'v5-activity-read-at'",
        ])
        defer { fixture.cleanup() }

        #expect(throws: VelaDatabase.OpenError.newerVersion) {
            _ = try VelaDatabase(url: fixture.url, checksReadOnlyFirst: false)
        }

        #expect(try Fixture.strings(at: fixture.url, "SELECT name FROM pragma_table_info('activity') WHERE name = 'read_at'").isEmpty)
        #expect(try Fixture.strings(at: fixture.url, "SELECT identifier FROM grdb_migrations WHERE identifier LIKE 'v%' ORDER BY identifier") == [
            "v1", "v2-remove-replayed-copies", "v3-detached-hidden-left-channels", "v4-activity", "v99-from-a-beta",
        ])
        #expect(try Fixture.strings(at: fixture.url, "SELECT url FROM link_previews") == ["https://velairc.app"])
    }

    @Test func currentDatabasesOpenAsBefore() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("vela.sqlite")

        // No database yet: the check doesn't make one.
        #expect(try !VelaDatabase.isFromNewerVersion(at: url))
        #expect(!FileManager.default.fileExists(atPath: url.path))

        do { _ = try VelaDatabase(url: url) }
        #expect(try !VelaDatabase.isFromNewerVersion(at: url))
        let reopened = try VelaDatabase(url: url)
        #expect(try await reopened.savedHistory().isEmpty)
    }

    @Test func explainsItself() {
        let message = VelaDatabase.OpenError.newerVersion.localizedDescription
        #expect(message.contains("newer version of Vela"))
    }
}
