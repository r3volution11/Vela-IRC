// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

// Tiling's settings, while tiling is being built.
//
// They're kept apart from SettingKeys.swift and NavigationSettings.swift on
// purpose: website/scripts/generate.mjs reads those files (and the number
// ranges in SettingsMetadata.swift) for velairc.app's settings reference,
// and nothing about tiling goes there until it ships. The catalog lists
// them only while ``TilingFeature/isEnabled`` (`SettingsCatalog.all`), so
// a release build's settings editor, default settings file and palette
// don't have them either. When tiling ships, they move into
// NavigationSettings.swift with the docs.

/// Tiling, while it's being built: on in Vela Dev (Debug builds) and with
/// the `--tiles` launch argument, off otherwise. Off, nothing tiles,
/// nothing about tiles is saved or restored, and tiling's settings, menus
/// and commands aren't there.
nonisolated public enum TilingFeature {
    public static let isEnabled: Bool = {
        #if DEBUG
        true
        #else
        ProcessInfo.processInfo.arguments.contains("--tiles")
        #endif
    }()

    /// Whether this device tiles: the Mac, the iPad and the iPhone, while
    /// tiling is on.
    public static let isOnThisDevice: Bool = isEnabled

    /// The iPhone's tiles follow the shape of the room they have, stacked
    /// upright and side by side in landscape, rather than the arrangement
    /// saved: decided by the device, not the size class, since a Plus or
    /// Pro Max is regular width in landscape.
    public static let tilesFollowShape: Bool = DeviceWords.device == "iPhone"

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

/// How the active tile stands out from the others (`navigation.activeTile`).
public enum ActiveTileStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Its message box always shows its while-typing highlight.
    case messageBox
    /// An accent frame around the tile.
    case border
    /// Its header in the selection color, with a bold title.
    case header
}

extension SettingKey where Value == ActiveTileStyle {
    public static var navigationActiveTile: SettingKey<ActiveTileStyle> {
        .init("navigation.activeTile", default: .messageBox,
              summary: "How the tile you're typing into stands out: messageBox keeps its message box highlighted, border frames it in the accent color, header tints its header. VoiceOver says which tile is selected either way.")
    }
}

/// What a divider between tiles shows as it's dragged with the pointer
/// (`navigation.tileDividerDrag`).
public enum TileDividerDrag: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// The tiles move with it, saved when the pointer rests and when it's
    /// let go.
    case moveTiles
    /// A line where it will go; the tiles take their new sizes when it's
    /// let go.
    case showLine
}

extension SettingKey where Value == TileDividerDrag {
    public static var navigationTileDividerDrag: SettingKey<TileDividerDrag> {
        .init("navigation.tileDividerDrag", default: .moveTiles,
              summary: "While dragging a divider between tiles: moveTiles moves the tiles with it; showLine shows a line where it will go, and the tiles take their new sizes when you let go, which is lighter work for a slower Mac.")
    }
}

extension SettingKey where Value == Double {
    public static var navigationTileGap: SettingKey<Double> {
        .init("navigation.tileGap", default: 0,
              summary: "Points between tiles: 0 is a hairline; more makes each tile a rounded panel, with the space between in the theme's tile.gap color.")
    }
}

extension SettingKey where Value == Bool {
    public static var navigationRestoreTiles: SettingKey<Bool> {
        .init("navigation.restoreTiles", default: true,
              summary: "Open the tiles you had when Vela last quit on this device. Tile layouts never sync.")
    }

    public static var navigationAnimateOtherTiles: SettingKey<Bool> {
        .init("navigation.animateOtherTiles", default: true,
              summary: "Let the tiles you aren't typing into move, such as the dots that show someone typing. Off, they hold still until you go to them. With Reduce Motion they hold still either way.")
    }

    public static var navigationPlayMediaInOtherTiles: SettingKey<Bool> {
        .init("navigation.playMediaInOtherTiles", default: true,
              summary: "Play GIFs and videos in the tiles you aren't typing into. Off, their GIFs show a still frame until you go to the tile, and a video that's playing pauses when you go to another tile.")
    }
}

/// Tiling's settings, for `SettingsCatalog` (only while tiling is on).
public enum TileSettingsCatalog {
    public static var descriptors: [SettingDescriptor] {
        guard TilingFeature.isEnabled else { return [] }
        return [
            SettingKey.navigationActiveTile.descriptor,
            SettingKey.navigationTileGap.descriptor,
            SettingKey.navigationRestoreTiles.descriptor,
            SettingKey.navigationTileDividerDrag.descriptor,
            SettingKey.navigationAnimateOtherTiles.descriptor,
            SettingKey.navigationPlayMediaInOtherTiles.descriptor,
        ]
    }

    /// Their number ranges (`SettingsMetadata.numberRange(forKey:)`).
    static let numberRanges: [String: ClosedRange<Double>] = [
        "navigation.tileGap": 0...12,
    ]

    /// Their names in the settings editor and the palette.
    static let names: [String: String] = [
        "navigation.activeTile": "Active Tile",
        "navigation.tileGap": "Space Between Tiles",
        "navigation.restoreTiles": "Reopen Tiles",
        "navigation.tileDividerDrag": "While Dragging a Divider",
        "navigation.animateOtherTiles": "Animate Other Tiles",
        "navigation.playMediaInOtherTiles": "Play GIFs and Videos in Other Tiles",
    ]

    /// Their choices' labels.
    static let choiceLabels: [String: String] = [
        "messageBox": "Message box highlight",
        "border": "Tile border",
        "header": "Tinted header",
        "moveTiles": "Move the tiles",
        "showLine": "Show a line",
    ]

    /// Whether `key` is one of them.
    static func contains(_ key: String) -> Bool {
        names[key] != nil
    }
}
