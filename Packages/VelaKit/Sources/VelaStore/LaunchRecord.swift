// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// Small facts Vela remembers between launches, in user defaults rather
/// than settings.json: they describe this Mac's install, not preferences.
///
/// - The version What's New was last shown for (``lastWhatsNewVersion``).
/// - One-time migrations that have run (``hasRun(_:)``).
/// - Events a migration recorded for a What's New notice, with the version
///   they happened in (``event(_:)``).
/// - Messages hidden one at a time with Hide This Message
///   (``hiddenMessages``): on this device only, like the history they're in.
/// - The setup guide's progress (``setupGuide``): each device's own.
/// - The tiles the main window had (``tiles``): restored on the same
///   device only.
/// - The main window's notices answered here (``isNoticeAnswered(_:)``):
///   an offer turned down or taken, app status read.
///
/// Tests and demo mode use ``inMemory()``.
@MainActor
public final class LaunchRecord {
    private let read: (String) -> String?
    private let write: (String, String?) -> Void

    public init(read: @escaping (String) -> String?, write: @escaping (String, String?) -> Void) {
        self.read = read
        self.write = write
    }

    /// Backed by `defaults` (the app's standard user defaults).
    public static func userDefaults(_ defaults: UserDefaults = .standard) -> LaunchRecord {
        LaunchRecord(
            read: { defaults.string(forKey: $0) },
            write: { key, value in
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        )
    }

    /// Kept in memory only, for as long as the record lives.
    public static func inMemory(_ initial: [String: String] = [:]) -> LaunchRecord {
        let storage = Storage(initial)
        return LaunchRecord(read: { storage.values[$0] }, write: { storage.values[$0] = $1 })
    }

    private final class Storage {
        var values: [String: String]
        init(_ values: [String: String]) { self.values = values }
    }

    // MARK: What's New

    /// The app version What's New last opened for, or that a new install
    /// started at. Nil before this version of Vela first ran.
    public var lastWhatsNewVersion: String? {
        get { read(Keys.lastWhatsNewVersion) }
        set { write(Keys.lastWhatsNewVersion, newValue) }
    }

    // MARK: Migrations

    /// Whether the one-time migration `id` has run on this Mac.
    public func hasRun(_ id: String) -> Bool {
        read(Keys.migration(id)) != nil
    }

    /// Records that migration `id` ran, in `version`.
    public func markRun(_ id: String, version: String) {
        write(Keys.migration(id), version)
    }

    // MARK: Events

    /// The version event `name` happened in, if it did.
    public func event(_ name: String) -> String? {
        read(Keys.event(name))
    }

    /// Records event `name` as happening in `version`, for a What's New
    /// notice (see `WhatsNewNotice` in VelaCore).
    public func recordEvent(_ name: String, version: String) {
        write(Keys.event(name), version)
    }

    // MARK: Notices

    /// Whether the window notice `id` was answered on this device: an offer
    /// turned down or taken, or app status read (see `WindowNotices` in
    /// VelaCore). Device-local, never synced.
    public func isNoticeAnswered(_ id: String) -> Bool {
        read(Keys.notice(id)) != nil
    }

    /// Records that the window notice `id` was answered, in `version`.
    public func recordNoticeAnswered(_ id: String, version: String) {
        write(Keys.notice(id), version)
    }

    // MARK: Hidden messages

    /// The messages hidden one at a time (Hide This Message), oldest first:
    /// each by its IRCv3 `msgid` when it has one (a bouncer replaying it
    /// gives the line a new id), otherwise by its line's id. Keeps the
    /// newest ``hiddenMessageLimit``.
    public var hiddenMessages: [String] {
        get { read(Keys.hiddenMessages)?.split(separator: "\n").map(String.init) ?? [] }
        set {
            let kept = newValue.suffix(Self.hiddenMessageLimit)
            write(Keys.hiddenMessages, kept.isEmpty ? nil : kept.joined(separator: "\n"))
        }
    }

    /// How many hidden messages are remembered.
    public static let hiddenMessageLimit = 1_000

    // MARK: Setup guide

    /// The setup guide on this device: how it ended, where it was, and the
    /// offer to someone upgrading from Vela 1 (``SetupGuideProgress``).
    public var setupGuide: SetupGuideProgress {
        get { SetupGuideProgress(read: read) }
        set { newValue.write(to: write) }
    }

    // MARK: Tiles

    /// The main window's tiles as Vela last had them, as versioned JSON
    /// (VelaCore's `TileRecord`), or nil with none. On this device only:
    /// tile layouts never sync.
    public var tiles: String? {
        get { read(Keys.tiles) }
        set { write(Keys.tiles, newValue) }
    }

    enum Keys {
        static let tiles = "Vela.tiles"
        static let hiddenMessages = "Vela.hiddenMessages"
        static let lastWhatsNewVersion = "Vela.whatsNew.lastVersion"
        static func migration(_ id: String) -> String { "Vela.migrations.\(id)" }
        static func event(_ name: String) -> String { "Vela.events.\(name)" }
        static func notice(_ id: String) -> String { "Vela.notices.\(id)" }
    }
}

/// Decides `history.save` on a Mac that has never set it, once.
///
/// Before the setting existed Vela saved every message. A Mac whose
/// database already holds messages, and whose settings.json doesn't set
/// `history.save`, gets `true` written explicitly, so nothing changes for
/// it; a new install keeps the default, off. It runs once per Mac (see
/// ``LaunchRecord/hasRun(_:)``), so resetting the setting to its default
/// later isn't undone at the next launch.
public enum HistorySaveMigration {
    /// The ``LaunchRecord`` migration id.
    public static let id = "historySave"
    /// The ``LaunchRecord`` event recorded when history was kept, which
    /// the main window's card about it looks for (`WindowNotice.historyKept`
    /// in VelaCore).
    public static let keptHistoryEvent = "history.keptOnUpgrade"

    /// Runs the migration unless it has run before. `savedHistory` is nil
    /// when the database couldn't be read; it then waits for a launch where
    /// it can be. Returns true when it set `history.save` to true.
    @MainActor
    @discardableResult
    public static func run(
        settings: SettingsStore,
        savedHistory: SavedHistory?,
        record: LaunchRecord,
        version: String
    ) -> Bool {
        guard !record.hasRun(id), let savedHistory else { return false }
        record.markRun(id, version: version)
        guard !settings.isSet(.historySave), savedHistory.hasMessages else { return false }
        settings[.historySave] = true
        settings.flush()
        record.recordEvent(keptHistoryEvent, version: version)
        return true
    }
}

/// Vela 2.0 starts new installs on its own theme, Vela Night, kept whatever
/// the system's appearance (`appearance.switching` fixed). People upgrading
/// keep what they see: the old defaults (Palenight, matching the system
/// with Lighter in Light Mode) are written into settings.json, once, for
/// each of those settings they hadn't set. Settings they had set were
/// carried over to the new keys by ``SettingsMigration/Rule/themeSwitchingKeys``
/// before this runs.
public enum ThemeDefaultsMigration {
    /// The ``LaunchRecord`` migration id.
    public static let id = "themeDefaults2"

    /// Runs the migration unless it has run before. Returns true when it
    /// wrote anything.
    @MainActor
    @discardableResult
    public static func run(settings: SettingsStore, isExistingInstall: Bool, record: LaunchRecord, version: String) -> Bool {
        guard !record.hasRun(id) else { return false }
        record.markRun(id, version: version)
        guard isExistingInstall else { return false }
        var changes: [String: JSONValue?] = [:]
        if !settings.isSet(.appearanceTheme) { changes[SettingKey<String>.appearanceTheme.key] = "Palenight" }
        if !settings.isSet(.appearanceNightTheme) { changes[SettingKey<String>.appearanceNightTheme.key] = "Palenight" }
        if !settings.isSet(.appearanceDayTheme) { changes[SettingKey<String>.appearanceDayTheme.key] = "Lighter" }
        if !settings.isSet(.appearanceSwitching) { changes[SettingKey<ThemeSwitching>.appearanceSwitching.key] = .string(ThemeSwitching.system.rawValue) }
        guard !changes.isEmpty else { return false }
        settings.setValues(changes)
        settings.flush()
        return true
    }
}
