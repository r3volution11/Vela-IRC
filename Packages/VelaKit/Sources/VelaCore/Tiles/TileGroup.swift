// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// The window's tiles: their layout, and whether they're on screen. Going
/// to a network's tab (or Discover) parks them, and coming back shows them
/// again as they were. A group always has two tiles or more: down to one,
/// the window untiles.
nonisolated public struct TileGroup: Hashable, Sendable, Codable, Identifiable {
    /// Which tiles these are: new tiles (the first split, Tile Tab Stack)
    /// are a new group, and changing them (a split, a tile closed, parking)
    /// keeps it. Undoing a close puts a tile back only in the group it
    /// came from.
    public let id: UUID
    public var layout: TileLayout
    /// On screen, rather than parked.
    public var isShown: Bool

    public init(id: UUID = UUID(), layout: TileLayout, isShown: Bool = true) {
        self.id = id
        self.layout = layout
        self.isShown = isShown
    }

    private enum CodingKeys: String, CodingKey {
        case id, layout, isShown
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // A record saved before groups had one gets a new one.
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        layout = try container.decode(TileLayout.self, forKey: .layout)
        isShown = try container.decode(Bool.self, forKey: .isShown)
    }
}

/// A tile group as saved on this device (`LaunchRecord.tiles`): versioned,
/// so a later Vela can tell an older record from its own, and never synced.
nonisolated struct TileRecord: Codable, Equatable {
    /// The format this Vela writes.
    static let currentVersion = 1

    var version: Int
    var group: TileGroup

    init(group: TileGroup) {
        version = Self.currentVersion
        self.group = group
    }

    /// The JSON saved, or nil if it can't be made.
    func encoded() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(self) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// A saved record, or nil when it's missing, damaged, from another
    /// version, or breaks a rule.
    static func decode(_ json: String) -> TileRecord? {
        guard let record = try? JSONDecoder().decode(TileRecord.self, from: Data(json.utf8)),
              record.version == currentVersion
        else { return nil }
        return record
    }
}

/// Where a tiled conversation is: its tile's place in reading order (1 is
/// the first), and whether the tiles are on screen, when ⌘1–⌘6 go to them.
nonisolated public struct TileMark: Hashable, Sendable {
    public var number: Int
    public var isShown: Bool

    public init(number: Int, isShown: Bool) {
        self.number = number
        self.isShown = isShown
    }
}

/// Where a conversation dropped on a tile goes: beside it on an edge (a
/// split), or in its place (``middle``: swapped with it if it's in a tile,
/// otherwise shown there instead).
nonisolated public enum TileDrop: Hashable, Sendable {
    case edge(TileEdge)
    case middle
}
