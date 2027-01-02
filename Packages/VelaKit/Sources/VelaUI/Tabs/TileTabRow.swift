// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The second row while tiles are on screen: one tab per tile, in reading
/// order, the active tile's selected. A click makes that tile active; a
/// tab's × is Close Tile, never Remove Channel (the conversation stays
/// open). With tiles on more than one network, each says its network.
/// ⌘1–⌘6 follow this row.
struct TileTabRow: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(TabInteraction.self) private var interaction
    @Environment(\.chatStyle) private var style
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.tabStripProbe) private var probe

    let surface: TabSurface
    let appearance: TabAppearance
    let rowHeight: CGFloat
    var dragsWindow = false
    var leadingInset: CGFloat = TabMetrics.stripInset

    @Namespace private var selectionNamespace
    @FocusState private var focusedTab: TabKey?

    var body: some View {
        let metrics = TabMetrics(style: style, height: TabMetrics.channelHeight(style), appearance: appearance)
        let palette = TabPalette.channels(on: surface, appearance: appearance)
        let tiles = app.screenTiles
        let activeID = app.activeTileID
        let networks = Set(tiles.compactMap { $0.bufferID?.networkID })
        let hovered = interaction.hovered
        let keyboardRow = interaction.keyboardRow

        HStack(spacing: 2) {
            TabScroller(target: activeID, dragsWindow: dragsWindow, isOverflowing: .constant(false)) {
                TabStripLayout(
                    spacing: metrics.gap,
                    minWidth: metrics.minWidth,
                    outsideWidth: leadingInset + Self.trailingPadding,
                    name: "tiles",
                    probe: probe
                ) {
                    ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                        let isActive = tile.id == activeID
                        Group {
                            if let id = tile.bufferID, let session = app.session(for: id.networkID), let buffer = session.buffer(id: id) {
                                ChannelTab(
                                    buffer: buffer,
                                    session: session,
                                    context: TabContext(
                                        metrics: metrics,
                                        palette: palette,
                                        appearance: appearance,
                                        selection: selectionNamespace,
                                        isSelected: isActive,
                                        isHovered: hovered == Self.hoverKey(for: tile),
                                        isFocused: focusedTab == .buffer(buffer.id) || (keyboardRow == .channels && isActive),
                                        showsSeparator: false
                                    ),
                                    showsNetworkName: true,
                                    shortcutNumber: index < 6 ? index + 1 : nil,
                                    focus: $focusedTab,
                                    reorder: nil,
                                    onSelect: { select(tile) },
                                    onClose: {
                                        interaction.setHovering(false, Self.hoverKey(for: tile))
                                        TileActions.close(tile.id, app: app, uiState: uiState)
                                    },
                                    onHover: { interaction.setHovering($0, Self.hoverKey(for: tile)) },
                                    closeTitle: "Close Tile",
                                    tileID: tile.id,
                                    networkSuffix: networks.count > 1 ? session.displayName : nil
                                )
                                // Dragged out of the row onto another tile:
                                // moved beside it, or swapped with it.
                                .tileTearOff(buffer, along: .horizontal)
                            } else {
                                EmptyTileTab(isSelected: isActive, metrics: metrics, palette: palette, selection: selectionNamespace, appearance: appearance) {
                                    select(tile)
                                } onClose: {
                                    interaction.setHovering(false, Self.hoverKey(for: tile))
                                    TileActions.close(tile.id, app: app, uiState: uiState)
                                } onHover: {
                                    interaction.setHovering($0, Self.hoverKey(for: tile))
                                }
                                .contextMenu { TileMenuItems(tile: tile.id) }
                            }
                        }
                        .excludedFromWindowDragRegion()
                        .tabScrollID(tile.id)
                        .tabStripRole(.tab(id: tile.id, isSelected: isActive))
                    }
                    TabStripWidthProbe()
                }
                .padding(.leading, leadingInset)
                .padding(.trailing, Self.trailingPadding)
                .frame(height: rowHeight, alignment: rowAlignment)
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: activeID)
            }
            // In the title bar: the room the tiles' tabs get, less the
            // row's insets, for whether they fit (`TitleBarFallback`), as
            // the channel row's room does. Unmeasured, the tiles' tabs
            // stayed in the title bar however narrow the window.
            .measuresTitleBarTabRoom(isTitleBar: surface == .titleBar, slot: metrics.minWidth + metrics.gap) { [leadingInset] width in
                width - leadingInset - Self.trailingPadding
            }
        }
        .frame(height: rowHeight)
        .onChange(of: focusedTab) { _, focused in
            interaction.setButtonFocused(focused != nil, in: .channels)
            uiState.setFocused(.navigation, interaction.hasKeyboardFocus)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tiles")
    }

    private static let trailingPadding: CGFloat = 8

    private var rowAlignment: Alignment {
        switch appearance.attachedEdge {
        case .bottom: .bottom
        case .top: .top
        case nil: .center
        }
    }

    private func select(_ tile: Tile) {
        interaction.yieldToClick(uiState)
        TileActions.activate(tile.id, app: app, uiState: uiState)
    }

    /// What the pointer on `tile`'s tab is (`TabInteraction.hovered`): the
    /// tile, not its conversation, so a middle-click closes the tile, as
    /// its × does, and never the conversation (`TabActions.middleClick`).
    static func hoverKey(for tile: Tile) -> TabKey { .tile(tile.id) }
}

/// A tile with no conversation yet, in the tiles' row.
private struct EmptyTileTab: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let isSelected: Bool
    let metrics: TabMetrics
    let palette: TabPalette
    let selection: Namespace.ID
    let appearance: TabAppearance
    let onSelect: () -> Void
    let onClose: () -> Void
    /// The pointer came onto the tab or left it, for a middle-click.
    let onHover: (Bool) -> Void

    @State private var hovering = false
    /// The pointer is on the ×.
    @State private var isSlotHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: metrics.spacing) {
                // The glyph, and the × over it (`TabCloseSlot`): dimmed
                // while the pointer is on the tab, gone while it's on the ×.
                ZStack {
                    Image(systemName: "square.dashed")
                        .font(.system(size: max(9, metrics.fontSize - 1)))
                        .foregroundStyle(theme[isSelected ? palette.selectedText : palette.dimText])
                        .opacity(isSlotHovered ? 0 : (hovering ? 0.55 : 1))
                        .animation(.easeOut(duration: 0.1), value: isSlotHovered)
                        .animation(.easeOut(duration: 0.12), value: hovering)
                        .accessibilityHidden(true)
                    TabCloseSlot(
                        size: metrics.closeSlot,
                        isHovering: $isSlotHovered,
                        foreground: isSelected ? palette.selectedText : palette.unreadText,
                        help: "Close Tile",
                        select: onSelect,
                        action: onClose
                    )
                }
                .frame(width: metrics.closeSlot, height: metrics.closeSlot)
                Text("Empty Tile")
                    .font(.system(size: metrics.fontSize, weight: isSelected ? .semibold : .regular))
                    .italic()
                    .foregroundStyle(theme[isSelected ? palette.selectedText : palette.dimText])
                    .lineLimit(1)
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(height: metrics.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabButtonStyle())
        .background {
            switch appearance {
            case .attached(let edge):
                if isSelected {
                    AttachedSelectionChrome(edge: edge, metrics: metrics, palette: palette)
                        .matchedGeometryEffect(id: "selected-tab", in: selection)
                } else if hovering {
                    FloatingTabFill(key: palette.hoverFill, radius: style.tabCornerRadius(forHeight: metrics.height - 6), liftBacking: nil)
                        .padding(.vertical, 3)
                        .padding(.horizontal, 2)
                }
            case .floating:
                if isSelected {
                    FloatingTabFill(key: palette.selectedFill, radius: metrics.radius, liftBacking: nil)
                        .matchedGeometryEffect(id: "selected-tab", in: selection)
                } else if hovering {
                    FloatingTabFill(key: palette.hoverFill, radius: metrics.radius, liftBacking: nil)
                }
            }
        }
        .onHover {
            hovering = $0
            onHover($0)
        }
        .accessibilityLabel("Empty tile")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityActions {
            Button("Close Tile", action: onClose)
        }
        .help("Empty Tile")
    }
}

/// The Tiles tab, first in the network row while the window has tiles:
/// "Tiles · 4" with the tiles' glyph, selected while they're on screen. A
/// click shows them again when a network's tab has parked them.
struct TilesStackTab: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    let metrics: TabMetrics
    let palette: TabPalette
    let selection: Namespace.ID
    let isSegmented: Bool

    @State private var hovering = false

    var body: some View {
        let isSelected = app.tilesOnScreen
        let count = app.tileCount
        Button {
            if !isSelected { app.showTiles() }
            uiState.focusInput(tile: app.activeTileID)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.split.2x2")
                    .font(.system(size: max(9, metrics.fontSize - 1), weight: .medium))
                Text("Tiles · \(count)")
                    .font(.system(size: metrics.fontSize, weight: isSelected ? .semibold : .medium).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(theme[isSelected ? palette.selectedText : palette.text])
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(height: metrics.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabButtonStyle())
        .background {
            if isSelected {
                FloatingTabFill(key: palette.selectedFill, radius: metrics.radius, liftBacking: nil)
                    .matchedGeometryEffect(id: "selected-tab", in: selection)
            } else if hovering {
                FloatingTabFill(key: palette.hoverFill, radius: metrics.radius, liftBacking: nil)
            }
        }
        .onHover { hovering = $0 }
        .excludedFromWindowDragRegion()
        .contextMenu {
            if !isSelected { Button("Show Tiles") { app.showTiles() } }
            Button("Untile") { app.untile() }
        }
        .accessibilityLabel("Tiles")
        .accessibilityValue("\(count) tiles\(isSelected ? "" : ", parked")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(isSelected ? "Tiles · \(count)" : "Show Tiles (\(count))")
    }
}
