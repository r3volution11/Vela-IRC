// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaFoundation
import VelaTestKit

/// `FileWatcher` reports changes made outside Vela the same way on both
/// platforms: FSEvents on macOS, a directory source on iOS.
@MainActor
@Suite("FileWatcher")
struct FileWatcherTests {
    @Test("Reports a file saved atomically into the folder")
    func reportsAtomicSave() async throws {
        try await withWatchedFolder { folder, reports, _ in
            try save("settings.json", in: folder)
            #expect(await reports.see("settings.json"))
        }
    }

    @Test("Reports a file that's replaced again")
    func reportsReplacement() async throws {
        try await withWatchedFolder(existing: ["theme.json"]) { folder, reports, _ in
            try save("theme.json", in: folder, contents: #"{"name":"Changed"}"#)
            #expect(await reports.see("theme.json"))
        }
    }

    @Test("Reports a file that's removed")
    func reportsRemoval() async throws {
        try await withWatchedFolder(existing: ["old.json"]) { folder, reports, _ in
            try FileManager.default.removeItem(at: folder.appending(path: "old.json"))
            #expect(await reports.see("old.json"))
        }
    }

    @Test("Reports nothing after it's stopped")
    func silentAfterStop() async throws {
        try await withWatchedFolder { folder, reports, watcher in
            watcher.stop()
            try save("late.json", in: folder)
            // Half a second of running time is many times the latency.
            #expect(!(await reports.see("late.json", within: .milliseconds(500))))
        }
    }

    // MARK: Helpers

    /// File names the watcher has reported so far.
    final class Reports: Sendable {
        private let reported = Mutex<[String]>([])

        var names: [String] { reported.withLock { $0 } }

        func add(_ urls: [URL]) {
            reported.withLock { $0.append(contentsOf: urls.map(\.lastPathComponent)) }
        }

        func reset() {
            reported.withLock { $0.removeAll() }
        }

        /// Whether `name` is reported within `timeout` of running time. By
        /// default a guard against a hang, not the speed expected: the
        /// watcher's queue is a utility one, which a busy CI runner can
        /// leave waiting for seconds while the other suites start (on the
        /// iPhone Simulator, a probe took 11 s and three reports more than
        /// the 5 s this waited before).
        @MainActor
        func see(_ name: String, within timeout: Duration = .seconds(30)) async -> Bool {
            await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20)) { names.contains(name) }
        }
    }

    private func save(_ name: String, in folder: URL, contents: String = "{}") throws {
        try Data(contents.utf8).write(to: folder.appending(path: name), options: .atomic)
    }

    /// A fresh folder holding `existing` files, watched while `body` runs.
    /// Once a probe file is reported, the watcher is known to be live, and
    /// `body` sees only what it does itself.
    private func withWatchedFolder(
        existing: [String] = [],
        _ body: (URL, Reports, FileWatcher) async throws -> Void
    ) async throws {
        let folder = URL.temporaryDirectory.appending(path: "FileWatcherTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in existing { try save(name, in: folder) }
        let reports = Reports()
        let watcher = FileWatcher(directory: folder, latency: 0.05) { reports.add($0) }
        watcher.start()
        defer { watcher.stop() }
        try save("probe", in: folder)
        try #require(await reports.see("probe"))
        reports.reset()
        try await body(folder, reports, watcher)
    }
}
