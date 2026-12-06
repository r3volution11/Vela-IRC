// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The shape of a nick color palette: how many colors, how different each
/// pair looks, and which are kept back.
public struct NickPaletteGeometry: Sendable, Hashable {
    /// Perceptual distance between palette entries (`distances[i][j]`).
    public let distances: [[Double]]
    /// Entries closer than this look alike side by side.
    public let similar: Double
    /// Entries nobody is given: those that look like your own nick's color
    /// (`chat.selfNick`), which is in every conversation. Never all of them.
    public let reserved: Set<Int>
    /// Tells palettes apart cheaply (checked on every lookup).
    public let signature: Int
    /// Each entry, or for a reserved one the unreserved entry most like it:
    /// the color a nick that hashes to it gets.
    let usualIndexes: [Int]
    /// The entries that can be given (all but `reserved`), in palette order.
    public let available: [Int]

    public var count: Int { distances.count }

    /// OKLab distance under which two nick colors read as alike: red and
    /// orange, blue and lavender, teal and cyan in a typical palette.
    public static let oklabSimilar = 0.11

    public init(distances: [[Double]], similar: Double = oklabSimilar, reserved: Set<Int> = []) {
        self.distances = distances
        self.similar = similar
        let count = distances.count
        // Something must be left to give out.
        let inRange = reserved.filter { (0..<count).contains($0) }
        let kept = inRange.count < count ? inRange : []
        let available = (0..<count).filter { !kept.contains($0) }
        self.reserved = kept
        self.available = available
        usualIndexes = (0..<count).map { index in
            guard kept.contains(index) else { return index }
            return available.min { distances[index][$0] < distances[index][$1] } ?? index
        }
        var hasher = Hasher()
        hasher.combine(distances)
        hasher.combine(similar)
        hasher.combine(kept)
        signature = hasher.finalize()
    }

    /// The color of a nick hashed to `index`: `index`, unless it's reserved.
    public func usualIndex(_ index: Int) -> Int {
        usualIndexes.indices.contains(index) ? usualIndexes[index] : index
    }
}

/// A nick's color, as an index into a theme's nick palette: hashed from
/// the nick, so a nick has the same color in every conversation, in the
/// member list and Activity, on every device and across launches (with the
/// same theme). A nick that hashes to a reserved color (one that looks like
/// your own nick's, `NickPaletteGeometry.reserved`) gets the unreserved
/// color most like it, so nobody ever looks like you.
public enum NickColors {
    /// `nick`'s color in `palette`: its hashed entry, or the unreserved
    /// entry most like it.
    public static func index(for nick: String, palette: NickPaletteGeometry) -> Int {
        palette.usualIndex(preferredIndex(for: nick, paletteSize: palette.count))
    }

    // MARK: Hashing

    /// The color a nick starts from: FNV-1a over the RFC 1459 case-folded
    /// nick, so `Alice`, `alice` and `ALICE` match, as do `nick[away]` and
    /// `nick{away}`, and it doesn't change between launches.
    public static func preferredIndex(for nick: String, paletteSize: Int) -> Int {
        preferredIndex(folded: fold(nick), paletteSize: paletteSize)
    }

    private static func preferredIndex(folded: String, paletteSize: Int) -> Int {
        guard paletteSize > 0 else { return 0 }
        var hash: UInt32 = 2_166_136_261
        for byte in folded.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash % UInt32(paletteSize))
    }

    /// RFC 1459 case mapping: ASCII lowercase plus `[]\~` → `{}|^`.
    public static func fold(_ nick: String) -> String {
        String(nick.lowercased().map { character -> Character in
            switch character {
            case "[": "{"
            case "]": "}"
            case "\\": "|"
            case "~": "^"
            default: character
            }
        })
    }
}
