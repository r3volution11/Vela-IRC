// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

// Tiles: View → Tiles, the palette's "Tiles:" commands, and the tiles'
// items in conversations' and tiles' own menus. None of it is there while
// tiling is off (`TilingFeature`).

extension VelaCommandCatalog {
    enum TileShortcuts {
        static let splitRight = KeyboardShortcut("d", modifiers: .command)
        static let splitDown = KeyboardShortcut("d", modifiers: [.shift, .command])
        static let closeTile = KeyboardShortcut("w", modifiers: [.control, .command])
        /// Set Up Vela uses ⌘[ for Back while it shows, so these are
        /// disabled then.
        static let previousTile = KeyboardShortcut("[", modifiers: .command)
        static let nextTile = KeyboardShortcut("]", modifiers: .command)
    }

    /// Every tiling command, for the palette and the menu. An iPhone's
    /// tiles follow the shape of the screen, so it has one Split and no
    /// arrangements.
    var tileCommands: [VelaCommand] {
        guard TilingFeature.isEnabled, context.app.tileLimit > 1 else { return [] }
        if TilingFeature.tilesFollowShape {
            return [split, closeTile, previousTile, nextTile, tileTabStack, untile, showTiles]
        }
        return [splitRight, splitDown, closeTile, previousTile, nextTile]
            + [arrangeTiles(.sideBySide), arrangeTiles(.stacked), arrangeTiles(.grid)]
            + [tileTabStack, untile, showTiles]
    }

    /// Why a split can't be made: "Up to 6 tiles fit in a window."
    private var limitSummary: String {
        "Up to \(context.app.tileLimit) tiles fit in a window"
    }

    var splitRight: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        let canSplit = app.canAddTile && !app.setupGuide.isShowing
        return VelaCommand(
            id: "tiles.splitRight", category: .tiles, title: "Split Right",
            summary: canSplit ? "Opens a new tile beside this one, to choose a conversation for" : limitSummary,
            shortcut: TileShortcuts.splitRight, keywords: ["tile", "split", "side by side", "new tile", "pane"],
            isEnabled: canSplit
        ) { TileActions.split(.trailing, app: app, uiState: uiState) }
    }

    /// iPhone: one Split, as the screen's shape places the new tile
    /// (below upright, beside in landscape).
    var split: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        let canSplit = app.canAddTile && !app.setupGuide.isShowing
        return VelaCommand(
            id: "tiles.split", category: .tiles, title: "Split",
            summary: canSplit ? "Opens a new tile, to choose a conversation for" : limitSummary,
            shortcut: TileShortcuts.splitRight, keywords: ["tile", "split", "two", "new tile", "pane"],
            isEnabled: canSplit
        ) { TileActions.split(.bottom, app: app, uiState: uiState) }
    }

    var splitDown: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        let canSplit = app.canAddTile && !app.setupGuide.isShowing
        return VelaCommand(
            id: "tiles.splitDown", category: .tiles, title: "Split Down",
            summary: canSplit ? "Opens a new tile below this one, to choose a conversation for" : limitSummary,
            shortcut: TileShortcuts.splitDown, keywords: ["tile", "split", "below", "new tile", "pane"],
            isEnabled: canSplit
        ) { TileActions.split(.bottom, app: app, uiState: uiState) }
    }

    var closeTile: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        return VelaCommand(
            id: "tiles.closeTile", category: .tiles, title: "Close Tile",
            summary: "Closes this tile, keeping its conversation open",
            shortcut: TileShortcuts.closeTile, keywords: ["tile", "close", "remove tile", "pane"],
            isEnabled: app.tilesOnScreen
        ) { TileActions.close(app.activeTileID, app: app, uiState: uiState) }
    }

    var previousTile: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        return VelaCommand(
            id: "tiles.previousTile", category: .tiles, title: "Previous Tile",
            summary: "Goes to the tile before this one",
            menuTitle: "Show Previous Tile",
            shortcut: TileShortcuts.previousTile, keywords: ["tile", "switch", "left", "back", "pane"],
            isEnabled: app.tilesOnScreen && !app.setupGuide.isShowing
        ) { TileActions.adjacent(forward: false, app: app, uiState: uiState) }
    }

    var nextTile: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        return VelaCommand(
            id: "tiles.nextTile", category: .tiles, title: "Next Tile",
            summary: "Goes to the tile after this one",
            menuTitle: "Show Next Tile",
            shortcut: TileShortcuts.nextTile, keywords: ["tile", "switch", "right", "forward", "pane"],
            isEnabled: app.tilesOnScreen && !app.setupGuide.isShowing
        ) { TileActions.adjacent(forward: true, app: app, uiState: uiState) }
    }

    func arrangeTiles(_ arrangement: TileArrangement) -> VelaCommand {
        let app = context.app
        let (id, title, summary, keywords): (String, String, String, [String]) = switch arrangement {
        case .sideBySide: ("tiles.sideBySide", "Side by Side", "Puts every tile in one row, each as wide as the others", ["columns", "row", "horizontal"])
        case .stacked: ("tiles.stacked", "Stacked", "Puts every tile in one column, each as tall as the others", ["rows", "column", "vertical"])
        case .grid: ("tiles.grid", "Grid", "Puts the tiles in rows and columns of equal size", ["grid", "rows", "columns", "equal"])
        }
        return VelaCommand(
            id: id, category: .tiles, title: title, summary: summary,
            keywords: ["tile", "arrange", "layout", "reset sizes"] + keywords,
            isEnabled: app.tileCount >= 2
        ) { app.arrangeTiles(arrangement) }
    }

    /// The shown network's conversations, in tiles.
    var tileTabStack: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        let session = TabActions.shownSession(app: app)
        let count = session.map { $0.buffers.count + 1 } ?? 0
        return VelaCommand(
            id: "tiles.tileTabStack", category: .tiles, title: "Tile Tab Stack",
            summary: session.map { "Shows \($0.displayName)'s conversations side by side in tiles" } ?? "Shows a network's conversations in tiles",
            keywords: ["tile", "network", "all channels", "stack", "grid"],
            isEnabled: session != nil && count >= 2 && app.tileLimit >= 2
        ) {
            guard let session, app.tileTabStack(session) else { return }
            uiState.focusInput(tile: app.activeTileID)
        }
    }

    var untile: VelaCommand {
        let app = context.app
        return VelaCommand(
            id: "tiles.untile", category: .tiles, title: "Untile",
            summary: "Closes the tiles, keeping the active one's conversation on screen",
            keywords: ["tile", "close tiles", "single", "one conversation"],
            isEnabled: app.tileCount > 0
        ) { app.untile() }
    }

    var showTiles: VelaCommand {
        let app = context.app
        let uiState = context.uiState
        return VelaCommand(
            id: "tiles.showTiles", category: .tiles, title: "Show Tiles",
            summary: "Brings back the tiles you had, as they were",
            keywords: ["tile", "back", "restore", "parked"],
            isEnabled: app.tileCount > 0 && !app.tilesOnScreen
        ) {
            app.showTiles()
            uiState.focusInput(tile: app.activeTileID)
        }
    }
}

/// What the tile commands, the tiles' menus and their tabs do.
@MainActor
enum TileActions {
    /// Split Right, Split Down: a new, empty tile beside the active one,
    /// with the keyboard in its search field.
    static func split(_ edge: TileEdge, app: AppModel, uiState: UIState, beside tile: TileID? = nil) {
        guard let id = app.split(edge, beside: tile) else { return }
        uiState.focusInput(tile: id)
    }

    /// Open in New Tile: `buffer` in a new tile beside the active one.
    static func openInNewTile(_ buffer: BufferModel, app: AppModel, uiState: UIState) {
        guard let id = app.openInNewTile(buffer) else { return }
        uiState.focusInput(tile: id)
    }

    /// Close Tile. The keyboard goes to the tile that takes over.
    static func close(_ tile: TileID, app: AppModel, uiState: UIState) {
        guard app.closeTile(tile) != nil else { return }
        uiState.focusInput(tile: app.activeTileID)
    }

    /// Previous Tile and Next Tile, with the keyboard going along.
    static func adjacent(forward: Bool, app: AppModel, uiState: UIState) {
        app.selectAdjacentTile(forward: forward)
        uiState.focusInput(tile: app.activeTileID)
    }

    /// A tile's tab clicked (or ⌘1–⌘6): that tile, with the keyboard in it.
    static func activate(_ tile: TileID, app: AppModel, uiState: UIState) {
        app.activateTile(tile)
        uiState.focusInput(tile: tile)
    }

    /// What a click or a tap in a tile does before anything in it acts
    /// (`TileClickMonitor`, `TileTouchMonitor`), for an action that comes
    /// without one: VoiceOver's and Voice Control's, or a menu opened from
    /// the keyboard. The tile showing `buffer` becomes the active one, so
    /// what the action opens, sends or puts the keyboard in is that tile's,
    /// not the active one's (Message, Whois, a channel link, the palette's
    /// return). Nothing when it's active already, or isn't on screen.
    static func activateTile(showing buffer: BufferID, app: AppModel) {
        guard let group = app.tileGroup, group.isShown,
              let tile = group.layout.tile(showing: buffer), tile.id != group.layout.activeTileID
        else { return }
        app.activateTile(tile.id)
    }

    /// Members from a tile's header, its More menu or VoiceOver's Show
    /// Members, on iPhone (`CompactShell`): the panel shows the active
    /// tile's channel, so a tile that isn't active becomes active first,
    /// and its members show rather than toggle. VoiceOver's actions and a
    /// button it presses come with no touch for `TileTouchMonitor` to see.
    static func toggleMembers(from tile: TileID?, app: AppModel, uiState: UIState, shell: CompactShell) {
        guard let tile, let group = app.tileGroup, group.isShown,
              group.layout.tile(tile) != nil, tile != group.layout.activeTileID
        else {
            shell.toggleMembers()
            return
        }
        app.activateTile(tile)
        if uiState.compactPanel != .members { shell.toggleMembers() }
    }
}

/// "Open in New Tile", in a conversation's menus (the sidebar's, the tabs').
struct OpenInNewTileMenuItem: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let buffer: BufferModel

    var body: some View {
        if TilingFeature.isEnabled, app.tileLimit > 1, !app.isTiled(buffer.id) {
            Button("Open in New Tile", systemImage: "square.split.2x1") { TileActions.openInNewTile(buffer, app: app, uiState: uiState) }
                .disabled(!app.canAddTile)
        }
    }
}

/// A tile's own menu (its header's, its tab's): close it, split it, and
/// move it among the others: what dragging it would do, from the
/// keyboard and VoiceOver too. With `arrangements` (an iPad's header,
/// where there's no menu bar at hand), Side by Side, Stacked and Grid too.
/// On iPhone, where the screen's shape places the two tiles, there's one
/// Split, Swap With is the only move, and there are no arrangements.
struct TileMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let tile: TileID
    var arrangements = false

    var body: some View {
        if TilingFeature.isEnabled, let group = app.tileGroup, group.isShown, let index = group.layout.tiles.firstIndex(where: { $0.id == tile }) {
            let tiles = group.layout.tiles
            Button("Close Tile") { TileActions.close(tile, app: app, uiState: uiState) }
            if TilingFeature.tilesFollowShape {
                Button("Split") { TileActions.split(.bottom, app: app, uiState: uiState, beside: tile) }
                    .disabled(!app.canAddTile)
            } else {
                Button("Split Right") { TileActions.split(.trailing, app: app, uiState: uiState, beside: tile) }
                    .disabled(!app.canAddTile)
                Button("Split Down") { TileActions.split(.bottom, app: app, uiState: uiState, beside: tile) }
                    .disabled(!app.canAddTile)
            }
            if tiles.count > 1 {
                Menu("Swap With") {
                    ForEach(Array(tiles.enumerated()), id: \.element.id) { other, target in
                        if other != index {
                            Button("\(TileNames.name(of: target, in: app)) (Tile \(other + 1))") {
                                app.swapTiles(tile, target.id)
                            }
                        }
                    }
                }
                if !TilingFeature.tilesFollowShape {
                    Menu("Move Beside") {
                        ForEach(Array(tiles.enumerated()), id: \.element.id) { other, target in
                            if other != index {
                                let name = TileNames.name(of: target, in: app)
                                Section(name) {
                                    Button("Left of \(name)") { app.moveTile(tile, to: .leading, of: target.id) }
                                    Button("Right of \(name)") { app.moveTile(tile, to: .trailing, of: target.id) }
                                    Button("Above \(name)") { app.moveTile(tile, to: .top, of: target.id) }
                                    Button("Below \(name)") { app.moveTile(tile, to: .bottom, of: target.id) }
                                }
                            }
                        }
                    }
                }
            }
            if arrangements, tiles.count > 1, !TilingFeature.tilesFollowShape {
                Divider()
                Button("Side by Side") { app.arrangeTiles(.sideBySide) }
                Button("Stacked") { app.arrangeTiles(.stacked) }
                Button("Grid") { app.arrangeTiles(.grid) }
            }
            Divider()
            Button("Untile") { app.untile() }
        }
    }
}
