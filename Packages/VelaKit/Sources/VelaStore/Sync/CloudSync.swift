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
nonisolated public final class CloudSync: Sendable {
    public let paths: CloudSyncPaths
    /// The shared folder: Vela's folder in its iCloud container.
    public let cloud: URL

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

    public init(paths: CloudSyncPaths, cloud: URL) {
        self.paths = paths
        self.cloud = cloud
    }

    /// Syncs once. A part that can't sync (an invalid file on either side)
    /// is reported and skipped; the others go ahead.
    public func sync(_ parts: Parts = Parts()) throws -> CloudSyncReport {
        try FileManager.default.createDirectory(at: paths.state, withIntermediateDirectories: true)
        try coordinatedCreateDirectory(cloud)
        var report = CloudSyncReport()
        syncSettings(&report)
        if parts.networks { syncNetworks(&report) }
        if parts.themes { syncThemes(&report) }
        return report
    }

    // MARK: settings.json

    private var remoteSettings: URL { cloud.appending(path: "settings.json") }
    private var baseSettings: URL { paths.state.appending(path: "settings.base.json") }

    private func syncSettings(_ report: inout CloudSyncReport) {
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
            let base = try readBase(baseSettings).flatMap { if case .object(let o) = $0 { o } else { nil } }
            let merged = SyncMerge.settings(
                base: base,
                local: local,
                remote: remote,
                conflicts: winner(hasBase: base != nil, local: Self.modificationDate(paths.settings), remote: remoteDate),
                scope: SyncScope(settings: local)
            )
            if merged.local != local {
                let changed = Set(local.keys).union(merged.local.keys).filter { local[$0] != merged.local[$0] }
                let changes: [SettingsFileWriter.Change] = changed.sorted().map { ($0, merged.local[$0]) }
                let text = try SettingsFileWriter.text(applying: changes, to: localText, fullValues: merged.local)
                try FileSupport.writeAtomically(Data(text.utf8), to: paths.settings)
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
                report.uploaded = true
            }
            try writeBase(.object(merged.remote), to: baseSettings)
        } catch {
            report.problems.append("Settings didn't sync: \(error.localizedDescription)")
        }
    }

    /// The first lines of a new shared settings.json.
    static let sharedSettingsHeader = """
    // Vela's settings, shared through iCloud by your Macs, iPhones and iPads
    // with iCloud sync on. Edit them here or in Vela on any device; settings
    // a device keeps for itself (Settings → iCloud Sync) aren't in this file.

    """

    // MARK: networks.json

    private var remoteNetworks: URL { cloud.appending(path: "networks.json") }
    private var baseNetworks: URL { paths.state.appending(path: "networks.base.json") }

    private func syncNetworks(_ report: inout CloudSyncReport) {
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
            let base = try readBase(baseNetworks).flatMap { if case .array(let a) = $0 { a } else { nil } }
            let merged = SyncMerge.networks(
                base: base,
                local: localFile.networks,
                remote: remoteFile?.networks,
                conflicts: winner(hasBase: base != nil, local: Self.modificationDate(paths.networks), remote: remoteDate)
            )
            if merged.local != localFile.networks {
                var object = localFile.rest
                object["version"] = object["version"] ?? .number(Double(NetworkConfigStore.fileFormatVersion))
                object["networks"] = .array(merged.local)
                try FileSupport.writeAtomically(Self.pretty(.object(object)), to: paths.networks)
                report.networksChanged = true
            }
            if remoteFile?.networks != merged.remote {
                var object = remoteFile?.rest ?? [:]
                object["version"] = .number(Double(NetworkConfigStore.fileFormatVersion))
                object["networks"] = .array(merged.remote)
                try coordinatedWrite(Self.pretty(.object(object)), to: remoteNetworks)
                report.uploaded = true
            }
            try writeBase(.array(merged.remote), to: baseNetworks)
        } catch {
            report.problems.append("Networks didn't sync: \(error.localizedDescription)")
        }
    }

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

    private func syncThemes(_ report: inout CloudSyncReport) {
        do {
            try FileManager.default.createDirectory(at: paths.themes, withIntermediateDirectories: true)
            try coordinatedCreateDirectory(remoteThemes)
            let local = try Self.hashes(in: paths.themes)
            let remote = try coordinatedHashes(in: remoteThemes)
            let base = try readBase(baseThemes).flatMap { value -> [String: String]? in
                guard case .object(let object) = value else { return nil }
                return object.compactMapValues { if case .string(let hash) = $0 { hash } else { nil } }
            }
            var conflicts: [String: SyncMerge.Winner] = [:]
            for name in Set(local.keys).intersection(remote.keys) where local[name] != remote[name] {
                let localDate = Self.modificationDate(paths.themes.appending(path: name))
                let remoteDate = Self.modificationDate(remoteThemes.appending(path: name))
                conflicts[name] = winner(hasBase: true, local: localDate, remote: remoteDate)
            }
            let actions = SyncMerge.themes(base: base, local: local, remote: remote, conflicts: conflicts)
            for (name, action) in actions.sorted(by: { $0.key < $1.key }) {
                let here = paths.themes.appending(path: name)
                let there = remoteThemes.appending(path: name)
                switch action {
                case .upload:
                    try coordinatedWrite(try Data(contentsOf: here), to: there)
                    report.uploaded = true
                case .download:
                    if let data = try coordinatedRead(there).data {
                        try FileSupport.writeAtomically(data, to: here)
                        report.themesChanged = true
                    }
                case .deleteRemote:
                    try coordinatedDelete(there)
                    report.uploaded = true
                case .deleteLocal:
                    try? FileManager.default.removeItem(at: here)
                    report.themesChanged = true
                case .conflict(let winner):
                    // The newer copy wins on both sides; the other is kept
                    // beside it as a copy, on both sides.
                    let mine = try Data(contentsOf: here)
                    guard let theirs = try coordinatedRead(there).data else { continue }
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
            try writeBase(.object(try coordinatedHashes(in: remoteThemes).mapValues { .string($0) }), to: baseThemes)
        } catch {
            report.problems.append("Themes didn't sync: \(error.localizedDescription)")
        }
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

    private func readBase(_ url: URL) throws -> JSONValue? {
        guard let data = try FileSupport.readIfPresent(url) else { return nil }
        return try? JSONC.value(from: data)
    }

    private func writeBase(_ value: JSONValue, to url: URL) throws {
        try FileSupport.writeAtomically(Self.pretty(value), to: url)
    }

    /// A file in iCloud, read through file coordination (which downloads it
    /// first if it was evicted), and when it was last changed. Nil data for
    /// a file that isn't there.
    private func coordinatedRead(_ url: URL) throws -> (data: Data?, date: Date?) {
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
