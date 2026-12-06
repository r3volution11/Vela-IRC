// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The copies iCloud keeps when two devices write the same file at the same
/// moment: it picks one as the file, and keeps the others as unresolved
/// conflict versions. `CloudSync` reads them to find a write of its own
/// that lost, and removes them once merged.
nonisolated public protocol CloudConflicts: Sendable {
    /// The contents of each unresolved conflict version of `url`.
    func versions(of url: URL) -> [Data]
    /// Resolves and removes the conflict versions of `url` whose contents
    /// `matches` says yes to.
    func resolve(of url: URL, where matches: (Data) -> Bool)
}

/// iCloud's conflict versions, through `NSFileVersion`.
nonisolated public struct FileVersionConflicts: CloudConflicts {
    public init() {}

    public func versions(of url: URL) -> [Data] {
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).compactMap { try? Data(contentsOf: $0.url) }
    }

    public func resolve(of url: URL, where matches: (Data) -> Bool) {
        let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []
        let resolved = versions.filter { version in (try? Data(contentsOf: version.url)).map(matches) ?? false }
        guard !resolved.isEmpty else { return }
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { _ in
            for version in resolved {
                version.isResolved = true
                try? version.remove()
            }
        }
    }
}
