// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// The window's tiles: their layout, and whether they're on screen. Going
/// to a network's tab (or Discover) parks them, and coming back shows them
/// again as they were. A group always has two tiles or more: down to one,
/// the window untiles.
nonisolated public struct TileGroup: Hashable, Sendable, Codable {
    public var layout: TileLayout
    /// On screen, rather than parked.
    public var isShown: Bool

    public init(layout: TileLayout, isShown: Bool = true) {
        self.layout = layout
        self.isShown = isShown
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

/// Tiling, while it's being built: on in Vela Dev (Debug builds) and with
/// the `--tiles` launch argument, off otherwise. Off, nothing tiles and
/// nothing about tiles is saved or restored.
nonisolated public enum TilingFeature {
    public static let isEnabled: Bool = {
        #if DEBUG
        true
        #else
        ProcessInfo.processInfo.arguments.contains("--tiles")
        #endif
    }()

    /// The most tiles a window holds on this device: 6 on a Mac, 4 on an
    /// iPad, 2 on an iPhone.
    public static let deviceLimit: Int = {
        switch DeviceWords.device {
        case "Mac": 6
        case "iPad": 4
        default: 2
        }
    }()
}
