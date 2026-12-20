// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// Vela 1.0's Modern Chat spacing (2 and 6) moving to today's (3 and 10),
/// once, and only when it's still exactly that.
@MainActor
@Suite("Modern Chat spacing migration")
struct ModernChatSpacingMigrationTests {
    private func settings(_ text: String?, in directory: TemporaryDirectory) throws -> (SettingsStore, URL) {
        let url = directory.file("settings.json")
        if let text { try writeString(text, to: url) }
        return (SettingsStore(fileURL: url, watchForChanges: false), url)
    }

    /// Modern Chat as Vela 1.0 wrote it when you applied it.
    private var modernChatFromVela1: String {
        var values = SettingsPreset.modern.values
        values["chat.lineSpacing"] = 2
        values["chat.messageSpacing"] = 6
        let lines = values.keys.sorted().map { key in
            let value = String(decoding: try! JSONEncoder().encode(values[key]!), as: UTF8.self)
            return "  \"\(key)\": \(value)"
        }
        return "{\n  // mine\n  \"appearance.theme\": \"Nord\",\n" + lines.joined(separator: ",\n") + "\n}\n"
    }

    @Test func oldModernChatSpacingMoves() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings(modernChatFromVela1, in: directory)
        #expect(settings.matchingPreset() == nil, "1.0's Modern Chat shows as Custom in 1.1")
        let record = LaunchRecord.inMemory()

        #expect(ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))

        #expect(settings[.chatLineSpacing] == 3)
        #expect(settings[.chatMessageSpacing] == 10)
        #expect(settings.matchingPreset()?.id == "modern")
        // Written to settings.json at once, explicitly, as applying the
        // preset writes them, keeping the rest of the file.
        let text = try readString(url)
        #expect(text.contains("\"chat.lineSpacing\": 3"))
        #expect(text.contains("\"chat.messageSpacing\": 10"))
        #expect(text.contains("// mine"))
        #expect(text.contains("\"appearance.theme\": \"Nord\""))
        #expect(record.event(ModernChatSpacingMigration.movedEvent) == "1.1.0")
        #expect(record.hasRun(ModernChatSpacingMigration.id))
    }

    @Test(arguments: [
        #"{"chat.lineSpacing": 2, "chat.messageSpacing": 8}"#,
        #"{"chat.lineSpacing": 3, "chat.messageSpacing": 6}"#,
        #"{"chat.lineSpacing": 2}"#,
        #"{"chat.messageSpacing": 6}"#,
        #"{"chat.lineSpacing": 2.5, "chat.messageSpacing": 6}"#,
        #"{"chat.lineSpacing": "2", "chat.messageSpacing": "6"}"#,
        #"{"chat.lineSpacing": 1, "chat.messageSpacing": 2}"#,
    ])
    func otherSpacingIsLeftAlone(_ text: String) throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings(text, in: directory)
        let before = settings.values
        let record = LaunchRecord.inMemory()

        #expect(!ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))

        #expect(settings.values == before)
        #expect(try readString(url) == text)
        #expect(record.event(ModernChatSpacingMigration.movedEvent) == nil)
        #expect(record.hasRun(ModernChatSpacingMigration.id))
    }

    /// Without the keys, the new defaults already apply: nothing is written.
    @Test func newInstallIsLeftAlone() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings(nil, in: directory)
        let record = LaunchRecord.inMemory()

        #expect(!ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))

        #expect(settings.values.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        #expect(settings[.chatLineSpacing] == 3)
        #expect(settings[.chatMessageSpacing] == 10)
        #expect(record.hasRun(ModernChatSpacingMigration.id))
    }

    /// Spacing set back to 2 and 6 by hand after the migration stays.
    @Test func runsOnce() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, _) = try settings(#"{"chat.lineSpacing": 2, "chat.messageSpacing": 6}"#, in: directory)
        let record = LaunchRecord.inMemory()
        #expect(ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))

        settings[.chatLineSpacing] = 2
        settings[.chatMessageSpacing] = 6
        settings.flush()
        #expect(!ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))
        #expect(!ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.2.0"))
        #expect(settings[.chatLineSpacing] == 2)
        #expect(settings[.chatMessageSpacing] == 6)
        #expect(record.event(ModernChatSpacingMigration.movedEvent) == "1.1.0")
    }

    /// A settings.json that can't be read reads as all defaults, so the
    /// migration waits for a launch where it can.
    @Test func waitsForAReadableSettingsFile() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings(#"{"chat.lineSpacing": 2, "chat.messageSpacing": 6"#, in: directory)
        let record = LaunchRecord.inMemory()
        #expect(settings.lastError != nil)

        #expect(!ModernChatSpacingMigration.run(settings: settings, record: record, version: "1.1.0"))
        #expect(!record.hasRun(ModernChatSpacingMigration.id))

        try writeString(#"{"chat.lineSpacing": 2, "chat.messageSpacing": 6}"#, to: url)
        let fixed = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(ModernChatSpacingMigration.run(settings: fixed, record: record, version: "1.1.0"))
        #expect(fixed[.chatLineSpacing] == 3)
        #expect(fixed[.chatMessageSpacing] == 10)
    }
}

/// 1.1 to 2.0's Standard spacing (4 and 12), as applying a preset wrote it,
/// moving to 2.5's 3 and 10, once, and only when it's still exactly that.
@MainActor
@Suite("Standard spacing migration")
struct StandardChatSpacingMigrationTests {
    private func settings(_ text: String?, in directory: TemporaryDirectory) throws -> (SettingsStore, URL) {
        let url = directory.file("settings.json")
        if let text { try writeString(text, to: url) }
        return (SettingsStore(fileURL: url, watchForChanges: false), url)
    }

    @Test func oldStandardSpacingMoves() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings("{\n  // mine\n  \"chat.lineSpacing\": 4,\n  \"chat.messageSpacing\": 12\n}\n", in: directory)
        #expect(settings.currentChoice(for: .density) == nil, "2.0's Standard shows as Customized in 2.5")
        let record = LaunchRecord.inMemory()

        #expect(StandardChatSpacingMigration.run(settings: settings, record: record, version: "2.5"))

        #expect(settings[.chatLineSpacing] == 3)
        #expect(settings[.chatMessageSpacing] == 10)
        #expect(settings.currentChoice(for: .density) == .standard)
        let text = try readString(url)
        #expect(text.contains("\"chat.lineSpacing\": 3"))
        #expect(text.contains("\"chat.messageSpacing\": 10"))
        #expect(text.contains("// mine"))
        #expect(record.hasRun(StandardChatSpacingMigration.id))
    }

    /// 1.0's spacing goes through both, once each, and ends on today's.
    @Test func vela1SpacingEndsOnTodays() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, _) = try settings(#"{"chat.lineSpacing": 2, "chat.messageSpacing": 6}"#, in: directory)
        let record = LaunchRecord.inMemory()
        #expect(ModernChatSpacingMigration.run(settings: settings, record: record, version: "2.5"))
        #expect(!StandardChatSpacingMigration.run(settings: settings, record: record, version: "2.5"))
        #expect(settings[.chatLineSpacing] == 3)
        #expect(settings[.chatMessageSpacing] == 10)
    }

    @Test(arguments: [
        #"{"chat.lineSpacing": 4, "chat.messageSpacing": 10}"#,
        #"{"chat.lineSpacing": 3, "chat.messageSpacing": 12}"#,
        #"{"chat.lineSpacing": 4}"#,
        #"{"chat.messageSpacing": 12}"#,
        #"{"chat.lineSpacing": 6, "chat.messageSpacing": 18}"#,
    ])
    func otherSpacingIsLeftAlone(_ text: String) throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, url) = try settings(text, in: directory)
        let before = settings.values
        let record = LaunchRecord.inMemory()

        #expect(!StandardChatSpacingMigration.run(settings: settings, record: record, version: "2.5"))

        #expect(settings.values == before)
        #expect(try readString(url) == text)
        #expect(record.hasRun(StandardChatSpacingMigration.id))
    }

    /// Set back to 4 and 12 by hand after the migration, it stays.
    @Test func runsOnce() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let (settings, _) = try settings(#"{"chat.lineSpacing": 4, "chat.messageSpacing": 12}"#, in: directory)
        let record = LaunchRecord.inMemory()
        #expect(StandardChatSpacingMigration.run(settings: settings, record: record, version: "2.5"))
        settings[.chatLineSpacing] = 4
        settings[.chatMessageSpacing] = 12
        settings.flush()
        #expect(!StandardChatSpacingMigration.run(settings: settings, record: record, version: "2.5.1"))
        #expect(settings[.chatLineSpacing] == 4)
        #expect(settings[.chatMessageSpacing] == 12)
    }
}
