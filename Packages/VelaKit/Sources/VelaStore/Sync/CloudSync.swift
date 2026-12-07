// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CryptoKit
import Foundation
import VelaFoundation

/// Where sync reads and writes on this device.
nonisolated public struct CloudSyncPaths: Sendable {
    /// This device's settings.json, networks.json and Themes folder: the
    /// files the app uses, edited in place.
    public var settings: URL
    public var networks: URL
    public var themes: URL
    /// A folder of this device's own for the last synced copies (the bases
    /// the merges compare against). Never synced.
    public var state: URL

    public init(settings: URL, networks: URL, themes: URL, state: URL) {
        self.settings = settings
        self.networks = networks
        self.themes = themes
        self.state = state
    }
}

/// What one sync changed.
nonisolated public struct CloudSyncReport: Sendable, Equatable {
    /// This device's settings.json was rewritten (the settings store picks
    /// it up as it does any edit).
    public var settingsChanged = false
    /// This device's networks.json was rewritten: the app reloads its
    /// networks.
    public var networksChanged = false
    /// Themes were added, changed or removed here.
    public var themesChanged = false
    /// Something was written to iCloud.
    public var uploaded = false
    /// Parts that couldn't sync this time, and why (an invalid file, say);
    /// the rest synced.
    public var problems: [String] = []
    /// A file here changed while it was being synced, so that part waits for
    /// the next sync, which should come soon.
    public var needsAnotherSync = false
    /// A shared file wasn't downloaded to this device yet: iCloud is asked
    /// for it, and that part syncs once it's here (iCloud's change notice
    /// starts the next sync).
    public var waitingForDownloads = false

    public init() {}
}

/// Syncs this device's settings.json, networks.json and Themes with the
/// shared copies in a folder in iCloud Drive (or, in tests, any folder).
///
/// Each part is merged three ways (`SyncMerge`) against the copy as it was
/// after this device's last sync, kept in `CloudSyncPaths.state`. A
/// settings.json rewritten here keeps its comments and layout (only the
/// keys that changed are edited); the shared copies are plain JSON. Files in
/// iCloud are read and written through file coordination, which also
/// downloads them first if iCloud evicted them. All of it is file work,
/// meant for a background queue; one sync runs at a time (`CloudSyncController`).
///
/// Some care for what iCloud can do:
/// - A shared file that's gone (a new iCloud account, or someone removed it
///   in iCloud Drive) syncs like a first sync: this device's copy is shared
///   again, never taken as everything having been removed.
/// - Signing in to another Apple Account forgets the last synced copies
///   (`account`), for the same reason.
/// - When two devices write a shared file at the same moment, iCloud keeps
///   one and the other as a conflict version. The device whose write lost
///   merges again from what that write started from (kept as the "parent"),
///   so its changes aren't lost, then removes its conflict version.
/// - A file of this device's that changes during a sync is left for the
///   next one (`CloudSyncReport.needsAnotherSync`), never overwritten.
nonisolated public final class CloudSync: Sendable {
    public let paths: CloudSyncPaths
    /// The shared folder: Vela's folder in its iCloud container.
    public let cloud: URL
    /// Who's signed in to iCloud (a digest of the ubiquity identity token),
    /// or nil when unknown.
    public let account: String?
    let conflicts: any CloudConflicts

    /// Which parts to sync (`sync.networks`, `sync.themes`); settings.json
    /// always syncs while sync is on.
    public struct Parts: Sendable, Equatable {
        public var networks = true
        public var themes = true

        public init(networks: Bool = true, themes: Bool = true) {
            self.networks = networks
            self.themes = themes
        }
    }

    public init(paths: CloudSyncPaths, cloud: URL, account: String? = nil, conflicts: any CloudConflicts = FileVersionConflicts()) {
        self.paths = paths
        self.cloud = cloud
        self.account = account
        self.conflicts = conflicts
    }

    /// Syncs once. A part that can't sync (an invalid file on either side)
    /// is reported and skipped; the others go ahead.
    public func sync(_ parts: Parts = Parts()) throws -> CloudSyncReport {
        try FileManager.default.createDirectory(at: paths.state, withIntermediateDirectories: true)
        try coordinatedCreateDirectory(cloud)
        forgetCopiesIfAccountChanged()
        let resumed = FileManager.default.fileExists(atPath: Self.pausedMarker(paths).path(percentEncoded: false))
        var report = CloudSyncReport()
        syncSettings(&report, resumed: resumed)
        if parts.networks { syncNetworks(&report, resumed: resumed) }
        if parts.themes { syncThemes(&report, resumed: resumed) }
        if resumed, report.problems.isEmpty, !report.needsAnotherSync, !report.waitingForDownloads {
            try? FileManager.default.removeItem(at: Self.pausedMarker(paths))
        }
        return report
    }

    /// Sync was turned off on this device. Until it's on again, people can
    /// change and remove things here; the first sync afterwards takes the
    /// changes, but restores what was removed from iCloud rather than
    /// removing it everywhere. (Reset All Settings, which also turns sync
    /// off, would otherwise clear the synced settings on every device.)
    /// Does nothing on a device that has never synced.
    public static func pause(_ paths: CloudSyncPaths) {
        let fileManager = FileManager.default
        let marker = pausedMarker(paths)
        guard !fileManager.fileExists(atPath: marker.path(percentEncoded: false)),
              fileManager.fileExists(atPath: paths.state.path(percentEncoded: false))
        else { return }
        try? Data().write(to: marker, options: .atomic)
    }

    private static func pausedMarker(_ paths: CloudSyncPaths) -> URL {
        paths.state.appending(path: "paused")
    }

    // MARK: settings.json

    private var remoteSettings: URL { cloud.appending(path: "settings.json") }
    private var baseSettings: URL { paths.state.appending(path: "settings.base.json") }
    private var parentSettings: URL { paths.state.appending(path: "settings.parent.json") }

    private func syncSettings(_ report: inout CloudSyncReport, resumed: Bool) {
        do {
            let localData = try FileSupport.readIfPresent(paths.settings)
            let localText = localData.map { String(decoding: $0, as: UTF8.self) } ?? ""
            guard let local = Self.object(localText) else {
                report.problems.append("settings.json on this device isn't valid, so it waits until it's fixed.")
                return
            }
            let (remoteData, remoteDate) = try coordinatedRead(remoteSettings)
            let remoteText = remoteData.map { String(decoding: $0, as: UTF8.self) }
            let remote: [String: JSONValue]?
            if let remoteData {
                guard let parsed = Self.object(String(decoding: remoteData, as: UTF8.self)) else {
                    report.problems.append("settings.json in iCloud isn't valid, so it waits until it's fixed.")
                    return
                }
                remote = parsed
            } else {
                remote = nil
            }
            let lastUpload = try readState(baseSettings)
            var base = remote == nil ? nil : lastUpload
            if let shared = remote, lastUpload != .object(shared),
               lostWrite(of: remoteSettings, lastUpload: lastUpload, parse: { Self.object(String(decoding: $0, as: UTF8.self)).map(JSONValue.object) })
            {
                base = try readState(parentSettings)
            }
            let merged = SyncMerge.settings(
                base: base?.objectValue,
                local: local,
                remote: remote,
                conflicts: winner(hasBase: base != nil, local: Self.modificationDate(paths.settings), remote: remoteDate),
                scope: SyncScope(settings: local),
                restoresRemovals: resumed
            )
            if merged.local != local {
                let changed = Set(local.keys).union(merged.local.keys).filter { local[$0] != merged.local[$0] }
                let changes: [SettingsFileWriter.Change] = changed.sorted().map { ($0, merged.local[$0]) }
                let text = try SettingsFileWriter.text(applying: changes, to: localText, fullValues: merged.local)
                guard try writeLocal(Data(text.utf8), to: paths.settings, expecting: localData) else {
                    report.needsAnotherSync = true
                    return
                }
                report.settingsChanged = true
            }
            if remote != merged.remote {
                // The shared copy is a file people edit too (in iCloud
                // Drive): only the changed keys are edited, so its comments
                // stay. A new one says what it is.
                let shared = remote ?? [:]
                let changed = Set(shared.keys).union(merged.remote.keys).filter { shared[$0] != merged.remote[$0] }
                let changes: [SettingsFileWriter.Change] = changed.sorted().map { ($0, merged.remote[$0]) }
                var text = try SettingsFileWriter.text(applying: changes, to: remoteText ?? "", fullValues: merged.remote)
                if remoteText == nil { text = Self.sharedSettingsHeader + text }
                try coordinatedWrite(Data(text.utf8), to: remoteSettings)
                try writeState(remote.map(JSONValue.object), to: parentSettings)
                report.uploaded = true
            }
            try writeState(.object(merged.remote), to: baseSettings)
            resolveConflicts(of: remoteSettings, matching: [lastUpload, .object(merged.remote)]) {
                Self.object(String(decoding: $0, as: UTF8.self)).map(JSONValue.object)
            }
        } catch is NotDownloaded {
            report.waitingForDownloads = true
        } catch {
            report.problems.append("Settings didn't sync: \(error.localizedDescription)")
        }
    }

    /// The first lines of a new shared settings.json.
    static let sharedSettingsHeader = """
    // Vela's settings, shared through iCloud by your Macs, iPhones and iPads
    // with iCloud sync on. Edit them here or in Vela on any device. A device
    // that keeps some settings for itself (Settings → iCloud Sync) ignores
    // them here, and doesn't change them.

    """

    // MARK: networks.json

    private var remoteNetworks: URL { cloud.appending(path: "networks.json") }
    private var baseNetworks: URL { paths.state.appending(path: "networks.base.json") }
    private var parentNetworks: URL { paths.state.appending(path: "networks.parent.json") }

    private func syncNetworks(_ report: inout CloudSyncReport, resumed: Bool) {
        do {
            let localData = try FileSupport.readIfPresent(paths.networks)
            guard let localFile = Self.networksFile(localData) else {
                report.problems.append("networks.json on this device isn't valid, so networks wait until it's fixed.")
                return
            }
            let (remoteData, remoteDate) = try coordinatedRead(remoteNetworks)
            let remoteFile: NetworksFile?
            if let remoteData {
                guard let parsed = Self.networksFile(remoteData) else {
                    report.problems.append("networks.json in iCloud isn't valid, so networks wait until it's fixed.")
                    return
                }
                remoteFile = parsed
            } else {
                remoteFile = nil
            }
            let lastUpload = try readState(baseNetworks)
            var base = remoteFile == nil ? nil : lastUpload
            if let shared = remoteFile, lastUpload != .array(shared.networks),
               lostWrite(of: remoteNetworks, lastUpload: lastUpload, parse: { Self.networksFile($0).map { .array($0.networks) } })
            {
                base = try readState(parentNetworks)
            }
            let removed = remoteFile?.rest[Self.removedKey]?.arrayValue ?? []
            let merged = SyncMerge.networks(
                base: base?.arrayValue,
                local: localFile.networks,
                remote: remoteFile?.networks,
                removed: removed,
                conflicts: winner(hasBase: base != nil, local: Self.modificationDate(paths.networks), remote: remoteDate),
                restoresRemovals: resumed
            )
            if merged.local != localFile.networks {
                var object = localFile.rest
                object["version"] = object["version"] ?? .number(Double(NetworkConfigStore.fileFormatVersion))
                object["networks"] = .array(merged.local)
                guard try writeLocal(Self.pretty(.object(object)), to: paths.networks, expecting: localData) else {
                    report.needsAnotherSync = true
                    return
                }
                report.networksChanged = true
            }
            if remoteFile?.networks != merged.remote || removed != merged.removed {
                var object = remoteFile?.rest ?? [:]
                object["version"] = .number(Double(NetworkConfigStore.fileFormatVersion))
                object["networks"] = .array(merged.remote)
                object[Self.removedKey] = merged.removed.isEmpty ? nil : .array(merged.removed)
                try coordinatedWrite(Self.pretty(.object(object)), to: remoteNetworks)
                try writeState(remoteFile.map { .array($0.networks) }, to: parentNetworks)
                report.uploaded = true
            }
            try writeState(.array(merged.remote), to: baseNetworks)
            resolveConflicts(of: remoteNetworks, matching: [lastUpload, .array(merged.remote)]) {
                Self.networksFile($0).map { .array($0.networks) }
            }
        } catch is NotDownloaded {
            report.waitingForDownloads = true
        } catch {
            report.problems.append("Networks didn't sync: \(error.localizedDescription)")
        }
    }

    /// The shared networks.json's list of networks removed (and when), so
    /// every device removes them; never in this device's file.
    static let removedKey = "removedNetworks"

    private struct NetworksFile {
        var networks: [JSONValue]
        /// The other top-level keys.
        var rest: [String: JSONValue]
    }

    /// networks.json's list and its other keys; a missing file is an empty
    /// list, a bare array is the list. Nil when it can't be read.
    private static func networksFile(_ data: Data?) -> NetworksFile? {
        guard let data, !String(decoding: data, as: UTF8.self).allSatisfy(\.isWhitespace) else {
            return NetworksFile(networks: [], rest: [:])
        }
        switch try? JSONC.value(from: data) {
        case .array(let networks)?:
            return NetworksFile(networks: networks, rest: [:])
        case .object(var object)?:
            guard case .array(let networks)? = object.removeValue(forKey: "networks") ?? .array([]) else { return nil }
            return NetworksFile(networks: networks, rest: object)
        default:
            return nil
        }
    }

    // MARK: Themes

    private var remoteThemes: URL { cloud.appending(path: "Themes", directoryHint: .isDirectory) }
    private var baseThemes: URL { paths.state.appending(path: "themes.base.json") }
    private var parentThemes: URL { paths.state.appending(path: "themes.parent.json") }

    private func syncThemes(_ report: inout CloudSyncReport, resumed: Bool) {
        do {
            try FileManager.default.createDirectory(at: paths.themes, withIntermediateDirectories: true)
            // A shared Themes folder that's gone syncs like a first sync.
            let remoteExisted = FileManager.default.fileExists(atPath: remoteThemes.path(percentEncoded: false))
            try coordinatedCreateDirectory(remoteThemes)
            let local = try Self.hashes(in: paths.themes)
            let remote = try coordinatedHashes(in: remoteThemes)
            let lastUpload = Self.hashMap(try readState(baseThemes))
            var base = remoteExisted ? lastUpload : nil
            // A theme whose last upload from here lost to another device's
            // write at the same moment merges from what it started from.
            if var known = base {
                let parent = Self.hashMap(try readState(parentThemes)) ?? [:]
                for (name, hash) in known where remote[name] != nil && remote[name] != hash {
                    let url = remoteThemes.appending(path: name)
                    if conflicts.versions(of: url).contains(where: { Self.hash($0) == hash }) {
                        known[name] = parent[name]
                    }
                }
                base = known
            }
            var dates: [String: SyncMerge.Winner] = [:]
            for name in Set(local.keys).intersection(remote.keys) where local[name] != remote[name] {
                let localDate = Self.modificationDate(paths.themes.appending(path: name))
                let remoteDate = Self.modificationDate(remoteThemes.appending(path: name))
                dates[name] = winner(hasBase: true, local: localDate, remote: remoteDate)
            }
            var actions = SyncMerge.themes(base: base, local: local, remote: remote, conflicts: dates)
            if resumed, let base {
                // Removed here while sync was off: back from iCloud.
                for name in base.keys where local[name] == nil && remote[name] != nil {
                    actions[name] = .download
                }
            }
            // Themes changed here during the sync wait for the next one, and
            // keep their last synced copy until then.
            var skipped: Set<String> = []
            func unchanged(_ name: String) throws -> Bool {
                let now = try FileSupport.readIfPresent(paths.themes.appending(path: name)).map(Self.hash)
                if now == local[name] { return true }
                skipped.insert(name)
                report.needsAnotherSync = true
                return false
            }
            for (name, action) in actions.sorted(by: { $0.key < $1.key }) {
                let here = paths.themes.appending(path: name)
                let there = remoteThemes.appending(path: name)
                switch action {
                case .upload:
                    try coordinatedWrite(try Data(contentsOf: here), to: there)
                    report.uploaded = true
                case .download:
                    if let data = try coordinatedRead(there).data, try unchanged(name) {
                        try FileSupport.writeAtomically(data, to: here)
                        report.themesChanged = true
                    }
                case .deleteRemote:
                    try coordinatedDelete(there)
                    report.uploaded = true
                case .deleteLocal:
                    if try unchanged(name) {
                        try? FileManager.default.removeItem(at: here)
                        report.themesChanged = true
                    }
                case .conflict(let winner):
                    // The newer copy wins on both sides; the other is kept
                    // beside it as a copy, on both sides.
                    let mine = try Data(contentsOf: here)
                    guard let theirs = try coordinatedRead(there).data, try unchanged(name) else { continue }
                    let (kept, other) = winner == .local ? (mine, theirs) : (theirs, mine)
                    let copy = Self.copyName(for: name, existing: Set(local.keys).union(remote.keys))
                    try FileSupport.writeAtomically(kept, to: here)
                    try FileSupport.writeAtomically(other, to: paths.themes.appending(path: copy))
                    try coordinatedWrite(kept, to: there)
                    try coordinatedWrite(other, to: remoteThemes.appending(path: copy))
                    report.themesChanged = true
                    report.uploaded = true
                }
            }
            if report.uploaded {
                try writeState(.object(remote.mapValues { .string($0) }), to: parentThemes)
            }
            var synced = try coordinatedHashes(in: remoteThemes)
            for name in skipped { synced[name] = lastUpload?[name] }
            try writeState(.object(synced.mapValues { .string($0) }), to: baseThemes)
            for (name, hash) in synced {
                let mine = lastUpload?[name]
                resolveConflicts(of: remoteThemes.appending(path: name), matching: [mine.map(JSONValue.string), .string(hash)]) {
                    .string(Self.hash($0))
                }
            }
        } catch is NotDownloaded {
            report.waitingForDownloads = true
        } catch {
            report.problems.append("Themes didn't sync: \(error.localizedDescription)")
        }
    }

    private static func hashMap(_ value: JSONValue?) -> [String: String]? {
        guard case .object(let object)? = value else { return nil }
        return object.compactMapValues { if case .string(let hash) = $0 { hash } else { nil } }
    }

    /// "Nord copy.json", or "Nord copy 2.json" when that's taken.
    static func copyName(for name: String, existing: Set<String>) -> String {
        let url = URL(fileURLWithPath: name)
        let stem = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var candidate = "\(stem) copy.\(ext)"
        var number = 2
        while existing.contains(candidate) {
            candidate = "\(stem) copy \(number).\(ext)"
            number += 1
        }
        return candidate
    }

    /// Each theme file's SHA-256, by file name. Hidden files and folders
    /// are left out.
    private static func hashes(in folder: URL) throws -> [String: String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []
        var result: [String: String] = [:]
        for file in files where file.pathExtension.lowercased() == "json" {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            result[file.lastPathComponent] = hash(try Data(contentsOf: file))
        }
        return result
    }

    private func coordinatedHashes(in folder: URL) throws -> [String: String] {
        // Every theme here first, all asked for at once.
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let missing = files.filter { $0.pathExtension.lowercased() == "json" && !Self.isDownloaded($0) }
        if !missing.isEmpty {
            for file in missing { try? FileManager.default.startDownloadingUbiquitousItem(at: file) }
            throw NotDownloaded()
        }
        var result: [String: String] = [:]
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: [], error: &coordinationError) { url in
            do { result = try Self.hashes(in: url) } catch { failure = error }
        }
        if let error = coordinationError ?? failure { throw error }
        return result
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Who wins

    /// On a device's first sync, iCloud's copy (the devices already syncing
    /// agree on it); after that, whichever file was saved last.
    private func winner(hasBase: Bool, local: Date?, remote: Date?) -> SyncMerge.Winner {
        guard hasBase else { return .remote }
        guard let local, let remote else { return local == nil ? .remote : .local }
        return local > remote ? .local : .remote
    }

    private static func modificationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    // MARK: Files

    /// A settings.json's object, or nil when it isn't valid. Blank is empty.
    private static func object(_ text: String) -> [String: JSONValue]? {
        let document = JSONCDocument(text)
        guard document.errors.isEmpty else { return nil }
        guard let root = document.root else { return [:] }
        guard case .object(let object)? = root.jsonValue else { return nil }
        return object
    }

    private static func pretty(_ value: JSONValue) throws -> Data {
        var data = try value.prettyPrinted()
        data.append(0x0A)
        return data
    }

    /// A last synced copy (or parent) kept in `paths.state`.
    private func readState(_ url: URL) throws -> JSONValue? {
        guard let data = try FileSupport.readIfPresent(url) else { return nil }
        return try? JSONC.value(from: data)
    }

    /// Keeps a copy in `paths.state` (nil removes it); unchanged copies
    /// aren't rewritten.
    private func writeState(_ value: JSONValue?, to url: URL) throws {
        guard let value else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let data = try Self.pretty(value)
        if try FileSupport.readIfPresent(url) == data { return }
        try FileSupport.writeAtomically(data, to: url)
    }

    /// Writes a file of this device's, unless it changed since the sync
    /// read it (`expecting`, nil for a file that wasn't there).
    private func writeLocal(_ data: Data, to url: URL, expecting original: Data?) throws -> Bool {
        guard try FileSupport.readIfPresent(url) == original else { return false }
        try FileSupport.writeAtomically(data, to: url)
        return true
    }

    // MARK: iCloud's own ways

    /// A shared file iCloud hasn't downloaded (its newest version) yet.
    private struct NotDownloaded: Error {}

    /// Whether `url` can be read now: it isn't in iCloud, isn't there at
    /// all, or its newest version is downloaded.
    private static func isDownloaded(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              values.isUbiquitousItem == true
        else { return true }
        return values.ubiquitousItemDownloadingStatus == .current
    }

    private var accountFile: URL { paths.state.appending(path: "account.txt") }

    /// Forgets the last synced copies when another Apple Account is signed
    /// in, so its iCloud is joined like a first sync.
    private func forgetCopiesIfAccountChanged() {
        guard let account else { return }
        let stored = try? String(contentsOf: accountFile, encoding: .utf8)
        guard stored != account else { return }
        for part in ["settings", "networks", "themes"] {
            for kind in ["base", "parent"] {
                try? FileManager.default.removeItem(at: paths.state.appending(path: "\(part).\(kind).json"))
            }
        }
        try? Data(account.utf8).write(to: accountFile, options: .atomic)
    }

    /// Whether this device's last upload of `url` lost to another device's
    /// write at the same moment: iCloud kept it as a conflict version.
    private func lostWrite(of url: URL, lastUpload: JSONValue?, parse: (Data) -> JSONValue?) -> Bool {
        guard let lastUpload else { return false }
        return conflicts.versions(of: url).contains { parse($0) == lastUpload }
    }

    /// Removes conflict versions of `url` that are this device's lost
    /// write (now merged again) or the same as what's shared. Other
    /// devices' are left for them.
    private func resolveConflicts(of url: URL, matching values: [JSONValue?], parse: @escaping (Data) -> JSONValue?) {
        let values = values.compactMap(\.self)
        guard !values.isEmpty else { return }
        conflicts.resolve(of: url) { data in parse(data).map(values.contains) ?? false }
    }

    /// A file in iCloud, read through file coordination (which downloads it
    /// first if it was evicted), and when it was last changed. Nil data for
    /// a file that isn't there.
    private func coordinatedRead(_ url: URL) throws -> (data: Data?, date: Date?) {
        // A read would wait for the download (forever, offline): ask for
        // it and sync once it's here instead.
        if !Self.isDownloaded(url) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            throw NotDownloaded()
        }
        var result: (Data?, Date?) = (nil, nil)
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
            do {
                result = (try FileSupport.readIfPresent(url), Self.modificationDate(url))
            } catch {
                failure = error
            }
        }
        if let error = coordinationError ?? failure {
            if (error as NSError).code == NSFileReadNoSuchFileError { return (nil, nil) }
            throw error
        }
        return result
    }

    private func coordinatedWrite(_ data: Data, to url: URL) throws {
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
            do { try data.write(to: url, options: .atomic) } catch { failure = error }
        }
        if let error = coordinationError ?? failure { throw error }
    }

    private func coordinatedDelete(_ url: URL) throws {
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
            do {
                if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: url)
                }
            } catch {
                failure = error
            }
        }
        if let error = coordinationError ?? failure { throw error }
    }

    private func coordinatedCreateDirectory(_ url: URL) throws {
        guard !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { url in
            do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) } catch { failure = error }
        }
        if let error = coordinationError ?? failure { throw error }
    }
}
