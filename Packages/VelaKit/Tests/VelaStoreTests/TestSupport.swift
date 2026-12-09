// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaTestKit

/// A unique scratch directory, removed by `cleanup()`.
struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "VelaStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func file(_ name: String) -> URL {
        url.appending(path: name, directoryHint: .notDirectory)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Polls `condition` until it holds or `timeout` of running time has
/// passed (`RunningDeadline`): on a busy simulator, other suites can hold
/// the main actor the save needs for longer than a wall-clock limit (CI's
/// iOS runner took 109 seconds over one).
@MainActor
func waitUntil(
    timeout: Duration = .seconds(10),
    interval: Duration = .milliseconds(50),
    _ condition: () -> Bool
) async -> Bool {
    await RunningDeadline.wait(timeout: timeout, every: interval, until: condition)
}

func writeString(_ string: String, to url: URL) throws {
    try Data(string.utf8).write(to: url, options: .atomic)
}

func readString(_ url: URL) throws -> String {
    try String(decoding: Data(contentsOf: url), as: UTF8.self)
}
