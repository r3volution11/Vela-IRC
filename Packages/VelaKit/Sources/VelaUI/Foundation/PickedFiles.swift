// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import Foundation

/// Files picked in the Files app (`fileImporter`) on iPhone and iPad. The
/// picker grants access to each one only while it's being read: inside
/// `withAccess`, or long enough to copy it into Vela's temporary folder.
enum PickedFiles {
    /// Runs `body` with permission to read `url`.
    static func withAccess<T>(to url: URL, _ body: (URL) throws -> T) rethrows -> T {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try body(url)
    }

    /// A copy of `url` in Vela's temporary folder, under its own name, to
    /// read later (a certificate waiting for its password).
    static func copy(_ url: URL) throws -> URL {
        try withAccess(to: url) { url in
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "Picked Files", directoryHint: .isDirectory)
                .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: copy)
            return copy
        }
    }
}
#endif
