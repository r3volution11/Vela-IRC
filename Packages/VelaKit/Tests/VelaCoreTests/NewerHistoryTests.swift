// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SQLite3
import Testing
@testable import VelaCore
import VelaStore

/// Launching with message history a beta changed: Vela runs without it and
/// never touches it (`AppModel.openDatabase(at:)`, as `live()` does).
@MainActor
@Suite("Message history from a newer version")
struct NewerHistoryTests {
    private func scratch() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "VelaNewerHistory-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Marks the database at `url` as migrated by a version this one
    /// doesn't know.
    private func addUnknownMigration(at url: URL) {
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        #expect(sqlite3_exec(db, "INSERT INTO grdb_migrations (identifier) VALUES ('v99-from-a-beta')", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
    }

    @Test func runsWithoutTheHistoryAndLeavesItAlone() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "vela.sqlite")
        do { _ = try VelaDatabase(url: url) }
        addUnknownMigration(at: url)
        let before = try Data(contentsOf: url)

        let opened = AppModel.openDatabase(at: url)
        #expect(opened.database == nil)
        #expect(opened.isFromNewerVersion)
        #expect(opened.error == AppModel.newerHistoryExplanation)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func aCurrentDatabaseOpens() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let opened = AppModel.openDatabase(at: directory.appending(path: "vela.sqlite"))
        #expect(opened.database != nil)
        #expect(!opened.isFromNewerVersion)
        #expect(opened.error == nil)
    }
}
