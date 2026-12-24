// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The tiles on screen, laid out as their tree says (`TileTreeLayout`),
/// with the dividers between them and, with tabs, the window's tab stack
/// above or below them.
///
/// One flat `ForEach` of tiles, keyed by tile: a split, a swap or an
/// arrangement moves tiles without rebuilding any, so no list loses its
/// place. A divider dragged with the pointer moves the tiles as they're
/// drawn, not laid out (`TileDragTransform`), and its shares are saved
/// when the pointer rests and when it's let go (`TileLiveFractions`).
///
/// When the tiles don't fit (`TileFit`), the window shows the active tile
/// alone ("folded"), its header saying which of how many it is, with a
/// menu of the others; ⌘[ and ⌘] still go round them.
///
/// On iPhone (`TilingFeature.tilesFollowShape`) its two tiles follow the
/// shape of their room, stacked upright and side by side in landscape,
/// whatever arrangement was saved, with a smallest tile of its own, so
/// they fold to one at the accessibility text sizes. Stacked, with the
/// on-screen keyboard up, the tile you're typing in grows and the other
/// folds to its header (`TileKeyboardFold`); the keyboard never folds them
/// to one or turns them side by side.
struct TileArea: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    /// In a compact layout (a narrow iPad window), the tiles fold; not in
    /// the iPhone's, which is the layout it always has.
    @Environment(\.compactShell) private var compactShell
    @Environment(\.reducesMotion) private var reducesMotion

    /// On iPhone: how far the on-screen keyboard reaches into the tiles'
    /// area (`PhoneKeyboard`), 0 while it's down.
    @State private var keyboardOverlap: CGFloat = 0
    /// On iPhone: the tiles' height with the keyboard down, and the folded
    /// tile's, as the layout last had them (`TileFoldBox`).
    @State private var foldBox = TileFoldBox()

    private var followsShape: Bool { TilingFeature.tilesFollowShape }

    /// The room the tiles are shaped and fitted in, in an area `size`
    /// big: on iPhone with a keyboard up, as it was without it, so the
    /// keyboard never folds them to one, nor turns them side by side.
    private func fitSize(_ size: CGSize) -> CGSize {
        guard followsShape else { return size }
        return CGSize(width: size.width, height: foldBox.restingHeight(width: size.width) ?? size.height)
    }

    /// The on-screen keyboard is up (more than a hardware keyboard's bar).
    private var keyboardIsUp: Bool {
        keyboardOverlap > PhoneKeyboard.foldingOverlap
    }

    var body: some View {
        // One structure for one tile and several (and folded): the window's
        // one tile is the first tile when it's split, and the active tile
        // the one left when it untiles, so its list keeps its place.
        let layout = app.tileGroup.flatMap { $0.isShown && $0.layout.count > 1 ? $0.layout : nil }
        let placement = placement
        let gap = layout == nil ? 0 : self.gap
        VStack(spacing: 0) {
            if layout != nil, placement.tabsAbove {
                TabStackView(placement: style.tabPlacement)
            }
            // Offered once, after slow drags: show a line instead.
            if layout != nil, uiState.tileFractions.offerShown {
                TileDragOfferView()
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            // The tiles are shaped and fitted to the room they have as it's
            // laid out, not a pass later: read from the size the last
            // layout had, an iPhone turning laid them out once in the new
            // room as they were in the old, stacked across a landscape
            // screen with lists 68 points tall, and the turn's animation
            // showed that, the lists blank.
            GeometryReader { proxy in
                area(layout, size: CGSize(width: max(0, proxy.size.width - gap * 2), height: max(0, proxy.size.height - gap * 2)), gap: gap)
            }
            if layout != nil, placement.tabsBelow {
                TabStackView(placement: .bottom)
            }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            keyboardMoved(PhoneKeyboard.overlap(for: note))
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardMoved(0)
        }
        #endif
        // A list's place is kept while its conversation is in the window
        // (`ListHandover`).
        .onChange(of: app.shownBufferIDs.union(app.tiledBufferIDs), initial: true) { _, ids in
            uiState.listHandover.keepOnly(ids)
        }
        .onDisappear { app.setTilesFolded(false) }
    }

    /// The tiles in an area `size` big (inside the gap around them).
    private func area(_ layout: TileLayout?, size: CGSize, gap: CGFloat) -> some View {
        let minimum = TileFit.minimum(textScale: CGFloat(style.fontSize / 13), isPhone: followsShape)
        let foldsAlways = compactShell != nil && !followsShape
        let fitSize = fitSize(size)
        let (saved, fitted) = Self.arranged(
            layout, size: size, fitSize: fitSize, minimum: minimum, spacing: spacing, foldsAlways: foldsAlways, followsShape: followsShape
        )
        let fits = layout == nil || fitted != nil
        // iPhone, stacked: the tile that folds to its header while the
        // keyboard is up, and whether it is now.
        let fold = keyboardFold(fitted, layout: layout)
        let keyboardFolds = fold != nil && keyboardIsUp
        return tiles(layout, size: size, saved: saved, fitted: fitted, minimum: minimum, gap: gap, fold: fold, keyboardFolds: keyboardFolds)
            // Each tile's size, Narrow, Medium or Wide, and Short, for what
            // fits it (`WindowSizes`): as the tiles rest, without the
            // keyboard. Nothing while that's off.
            .modifier(TileSizeMeasuring(
                sizes: uiState.windowSizes,
                measure: tileMeasure(layout, size: size, fitted: fitted),
                area: fitSize
            ) { [layout, solo = soloTile, spacing, followsShape] area in
                Self.restingSizes(
                    layout, solo: solo, size: area, minimum: minimum, spacing: spacing, foldsAlways: foldsAlways, followsShape: followsShape
                )
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(gap)
            .background { if gap > 0 { theme[ThemeKey.tileGap] } }
            #if os(iOS)
            // VoiceOver finds the folded tile's button, and the other tile
            // where it is now: as a tile folds or unfolds, and as the two swap.
            .onChange(of: keyboardFolds ? fold?.tile : nil) { UIAccessibility.post(notification: .layoutChanged, argument: nil) }
            #endif
            // Folded to one, or (iPhone) to a header while the keyboard is up:
            // only the active tile's conversation is on screen.
            .onChange(of: layout != nil && (!fits || keyboardFolds), initial: true) { _, folded in app.setTilesFolded(folded) }
            #if DEBUG
            // `--demo-arrivals`: lines arriving in a tile out of sight.
            .task(id: outOfSight(layout, fits: fits, fold: keyboardFolds ? fold : nil)) {
                await TileDemoArrivals.deliver(to: outOfSight(layout, fits: fits, fold: keyboardFolds ? fold : nil), in: app)
            }
            #endif
            // Switching tiles is said, with where the tile is. On iPhone with
            // the keyboard folding a tile, the keys go with the active one,
            // however it was switched to: the tile you type in is the one
            // that's open.
            .onChange(of: layout?.activeTileID) { _, id in
                guard let id else { return }
                announceActiveTile(id)
                if keyboardFolds { uiState.focusInput(tile: id) }
            }
    }

    // MARK: Arranging

    /// The tree saved, as a window arranges it in an area `fitSize` big
    /// (on iPhone, by the shape of its room), and as laid out: its shares
    /// moved to give every tile room, or nil when they can't all have it
    /// (folded). `size` is the area's own; before it's laid out (zero),
    /// the tree is laid out as saved.
    static func arranged(
        _ layout: TileLayout?, size: CGSize, fitSize: CGSize, minimum: CGSize, spacing: CGFloat, foldsAlways: Bool, followsShape: Bool
    ) -> (saved: TileNode?, fitted: TileNode?) {
        let saved = layout.map { followsShape ? TileFit.followingShape($0.root, in: fitSize) : $0.root }
        let fitted = saved.flatMap { root in
            size == .zero && !foldsAlways
                ? root
                : TileFit.fitted(root, in: fitSize, minimum: minimum, spacing: spacing, isCompact: foldsAlways)
        }
        return (saved, fitted)
    }

    /// Where each tile rests in an area `size` big: every tile, or folded,
    /// the active one (`solo` without tiles) filling it. For the window's
    /// sizes, where a commit that changes the panes leaves the tiles.
    static func restingSizes(
        _ layout: TileLayout?, solo: Tile, size: CGSize, minimum: CGSize, spacing: CGFloat, foldsAlways: Bool, followsShape: Bool
    ) -> [TileID: CGSize] {
        let fitted = arranged(
            layout, size: size, fitSize: size, minimum: minimum, spacing: spacing, foldsAlways: foldsAlways, followsShape: followsShape
        ).fitted
        let isTree = layout != nil && fitted != nil
        let root: TileNode = fitted ?? .tile(layout?.activeTile ?? solo)
        return TileGeometry(root, in: CGRect(origin: .zero, size: size), spacing: isTree ? spacing : 0).tiles.mapValues(\.size)
    }

    /// The window's one tile, with no others.
    private var soloTile: Tile { Tile(id: app.activeTileID, bufferID: app.selectedBufferID) }

    /// What the window's sizes measure of the tiles in an area `size` big:
    /// where each rests, with the keyboard down (on iPhone, a tile folded
    /// to its header for it is measured as it was), at the text's size,
    /// and how much of a tile Columns takes before its text. Nil while the
    /// window sizes are off.
    private func tileMeasure(_ layout: TileLayout?, size: CGSize, fitted: TileNode?) -> TileMeasure? {
        guard uiState.windowSizes.isActive else { return nil }
        let isTree = layout != nil && fitted != nil
        let root: TileNode = fitted ?? .tile(layout?.activeTile ?? soloTile)
        let resting = CGRect(origin: .zero, size: fitSize(size))
        let tiles = TileGeometry(root, in: resting, spacing: isTree ? spacing : 0).tiles.mapValues(\.size)
        let columns = ColumnsMetrics(style: style)
        return TileMeasure(sizes: tiles, em: style.fontSize, columnsInset: Double(columns.textX + 2 * style.rowHorizontalPadding))
    }

    // MARK: Tiles

    private var gap: CGFloat { CGFloat(app.settings[.navigationTileGap].clamped(to: 0...12)) }

    /// Between tiles: a hairline (2 pt with Increase Contrast), or the gap.
    private var spacing: CGFloat {
        gap > 0 ? gap : ContrastStrength.lineWidth(1, increasesContrast: increasesContrast)
    }

    private var placement: TileChromePlacement {
        TileChromePlacement(style: style)
    }

    /// On iPhone, two tiles stacked: the one you aren't typing in, which
    /// folds to its header while the keyboard is up (an empty one hides).
    /// Not while something covers the tiles (the palette, a panel, a
    /// sheet), whose field the keyboard is for.
    private func keyboardFold(_ fitted: TileNode?, layout: TileLayout?) -> TileFold? {
        guard followsShape, let fitted, let layout, !Self.isCovered(uiState), uiState.compactPanel == nil else { return nil }
        return TileFit.keyboardFold(of: fitted, active: layout.activeTileID) { [uiState] tile in
            tile.bufferID == nil ? 0 : uiState.tileHeaderHeights[tile.id] ?? 52
        }
    }

    #if DEBUG
    /// A tile out of sight, for `--demo-arrivals`: the one folded to its
    /// header (`fold`, while the keyboard folds it), or the first the
    /// window hides while the tiles don't fit.
    private func outOfSight(_ layout: TileLayout?, fits: Bool, fold: TileFold?) -> TileID? {
        guard TileDemoArrivals.gap != nil, let layout else { return nil }
        if let fold { return fold.tile }
        return fits ? nil : layout.tiles.first { $0.id != layout.activeTileID && $0.bufferID != nil }?.id
    }
    #endif

    #if os(iOS)
    private func keyboardMoved(_ overlap: CGFloat) {
        guard followsShape, abs(overlap - keyboardOverlap) > 0.5 else { return }
        keyboardOverlap = overlap
    }
    #endif

    /// The tiles on screen: the window's one (no `layout`); every tile; or,
    /// when they don't fit, the active one alone.
    private func tiles(
        _ layout: TileLayout?, size: CGSize, saved: TileNode?, fitted: TileNode?, minimum: CGSize, gap: CGFloat, fold: TileFold?, keyboardFolds: Bool
    ) -> some View {
        let solo = soloTile
        let isTree = layout != nil && fitted != nil
        let fits = layout == nil || fitted != nil
        let root: TileNode = fitted ?? .tile(layout?.activeTile ?? solo)
        let shown: [Tile] = isTree ? layout!.tiles : [layout?.activeTile ?? solo]
        let spacing = isTree ? spacing : 0
        let bounds = CGRect(origin: .zero, size: size)
        let geometry = keyboardFolds ? fold!.geometry(of: root, in: bounds, spacing: spacing) : TileGeometry(root, in: bounds, spacing: spacing)
        let edges = TileTreeEdges.edges(of: root)
        let capacity = MessageTextCache.capacity(forTiles: shown.count)
        let animatesOthers = app.settings[.navigationAnimateOtherTiles]
        let playsInOthers = app.settings[.navigationPlayMediaInOtherTiles]
        // Dragging a divider, nothing plays: GIFs hold their frame.
        let dragging = uiState.tileFractions.isDragging
        // The tiles move as a divider is dragged, or "Show a line".
        let resize: TileResizeStyle = app.settings[.navigationTileDividerDrag] == .moveTiles ? .transform : .line
        // Laid out with the saved shares only: a drag moves the tiles as
        // they're drawn (`TileDragTransform`).
        // The fold follows the keyboard: laid out from the tiles' height as
        // it comes up and goes down, it moves with the keyboard's own
        // animation, and with a finger swiping it away. With Reduce Motion,
        // it's there at once, as the keyboard says it's up.
        let folding = TileTreeLayout.Folding(
            fold: fold, box: foldBox, keyboardOverlap: keyboardOverlap, followsTheKeyboard: !reducesMotion
        )
        return TileTreeLayout(root: root, spacing: spacing, fractions: [:], folding: followsShape ? folding : nil) {
            ForEach(shown) { tile in
                let isFoldedToHeader = keyboardFolds && fold?.tile == tile.id
                let context = context(
                    for: tile, in: layout, edges: edges[tile.id] ?? .all, isFolded: layout != nil && !fits, isFoldedToHeader: isFoldedToHeader
                )
                TileView(tile: tile)
                    // The message style and density for the tile's size.
                    .modifier(TileWindowSizeStyle(sizes: uiState.windowSizes, tile: tile.id))
                    .environment(\.tileID, tile.id)
                    .environment(\.tileContext, context)
                    .environment(\.tileRole, TileRole(
                        isTiled: context.isTiled,
                        hostsAccessories: context.hostsAccessories,
                        holdsWindowCard: context.edges.contains(.bottom) && context.edges.contains(.trailing)
                    ))
                    .environment(\.textCacheCapacity, capacity)
                    .environment(\.tileMotion, TileMotion(
                        animates: context.isActive || (animatesOthers && !isFoldedToHeader),
                        playsMedia: context.isActive || (playsInOthers && !isFoldedToHeader),
                        holdsForDrag: dragging
                    ))
                    .modifier(TileKeyboardFold(
                        tile: tile,
                        box: foldBox,
                        mayFold: fold?.tile == tile.id,
                        isFolded: isFoldedToHeader
                    ))
                    // Where the layout puts it: a drag's effects move from
                    // here, so a save at a rest moves both together.
                    .environment(\.tileLaidOutFrame, geometry.tiles[tile.id])
                    .tileDragMask(tile.id, laidOut: geometry.tiles[tile.id])
                    .tilePanel(gap: gap, edges: edges[tile.id] ?? .all, id: tile.id, laidOut: geometry.tiles[tile.id])
                    .layoutValue(key: TileSlotKey.self, value: .tile(tile.id))
            }
            if let layout, isTree {
                ForEach(geometry.dividers, id: \.id) { divider in
                    TileDivider(
                        divider: divider,
                        gap: gap,
                        names: (tileName(divider.before, in: layout), tileName(divider.after, in: layout)),
                        minimumFractions: TileFit.minimumFractions(beside: divider, in: root, minimum: minimum, spacing: spacing),
                        liveFractions: Bindable(uiState.tileFractions).fractions
                    ) { fractions, minimumShare in
                        app.setTileFractions(fractions, at: divider.path, minimum: minimumShare)
                    }
                    // With a tile folded to its header, the line between
                    // them is only drawn.
                    .allowsHitTesting(!keyboardFolds)
                    .accessibilityHidden(true, isEnabled: keyboardFolds)
                    .layoutValue(key: TileSlotKey.self, value: .divider(divider.id))
                }
            }
        }
        .background {
            if isTree {
                #if os(macOS)
                // A click anywhere in a tile makes it the active one, and
                // lets the click go on to what's under it.
                TileClickMonitor(geometry: geometry) { [uiState] in
                    Self.isCovered(uiState)
                } onTile: { [app] id in
                    if app.activeTileID != id { app.activateTile(id) }
                }
                #else
                // So does a tap (`TileTouch`), but not a scroll; not a
                // folded tile's, whose header's button switches to it as
                // the tiles move.
                let foldedTile = keyboardFolds ? fold?.tile : nil
                TileTouchMonitor(geometry: geometry) { [uiState] in
                    Self.isCovered(uiState)
                } onTile: { [app] id in
                    if id != foldedTile, app.activeTileID != id { app.activateTile(id) }
                }
                #endif
                // The display's frames, for a divider dragged.
                TileFramesProbe(
                    fractions: uiState.tileFractions, style: resize, root: root, saved: saved ?? root,
                    minimum: minimum, spacing: spacing, app: app
                )
            }
        }
        // "Show a line": where the divider would go, until it's let go.
        .overlay { if isTree, resize == .line { TileResizePreview(root: root, spacing: spacing) } }
        // The tiles moving: their backgrounds and dividers where they'd go.
        .background {
            if isTree, resize == .transform {
                TileDragStrips(root: root, spacing: spacing, gap: gap, radius: TilePanel.radius(gap: gap, style: style))
            }
        }
        .publishesTileDropTargets(root, spacing: spacing, drag: uiState.tileDrag)
        // A divider dragged: the tiles are restyled for their new sizes
        // once it's let go (`WindowSizes`).
        .windowSizeLive(.tileDivider, isOn: dragging)
        #if os(iOS)
        // A conversation dragged from the sidebar or the tabs (the Mac's
        // tear off with a gesture of their own).
        .onDrop(of: [.velaConversation], delegate: TileDropTarget(app: app, uiState: uiState))
        #endif
    }

    /// Something is over the tiles in their own window: a click or a tap
    /// there is its, not the tiles'. (Clicking the palette's row for a
    /// conversation made the tile under it the active one, and the
    /// conversation opened there.)
    static func isCovered(_ uiState: UIState) -> Bool {
        if uiState.commandPalette != nil || uiState.commandField != nil || EmbedPlayerStore.shared.expandedKey != nil {
            return true
        }
        #if os(macOS)
        return false
        #else
        // Activity's panel; a sheet, which UIKit puts beside the tiles'
        // view anyway (`TileTouchMonitor`); the sidebar's or the members'
        // panel over the tiles on iPhone. (A member picked over the other
        // tile made it the active one, and the panel went under the finger.)
        return uiState.isActivityShown || uiState.coversConversation || uiState.compactPanel != nil
        #endif
    }

    /// What tile `tile`'s views know about it: with no `layout`, the
    /// window's one tile.
    private func context(for tile: Tile, in layout: TileLayout?, edges: TileEdges, isFolded: Bool, isFoldedToHeader: Bool) -> TileContext {
        guard let layout else {
            return TileContext(id: tile.id, isActive: true, index: 0, count: 1, edges: .all, hostsAccessories: true)
        }
        let placement = placement
        let edges: TileEdges = isFolded ? .all : edges
        let isTop = edges.contains(.top)
        // The window's buttons sit over the top-leading tile when nothing
        // above or beside it holds them: no sidebar, no tab strip above.
        let underWindowButtons = isTop && edges.contains(.leading) && !placement.tabsAbove && style.navigationStyle != .sidebar
        var edgeSet: Edge.Set = []
        if edges.contains(.leading) { edgeSet.insert(.leading) }
        if edges.contains(.trailing) { edgeSet.insert(.trailing) }
        if edges.contains(.top) { edgeSet.insert(.top) }
        if edges.contains(.bottom) { edgeSet.insert(.bottom) }
        return TileContext(
            id: tile.id,
            isActive: tile.id == layout.activeTileID,
            index: layout.tiles.firstIndex { $0.id == tile.id } ?? 0,
            count: layout.count,
            edges: edgeSet,
            // The bell is in the top-trailing tile's header, or in the
            // title bar's strip when the tabs are there.
            hostsAccessories: isTop && edges.contains(.trailing) && !placement.stripHostsAccessories,
            isTiled: true,
            isFolded: isFolded,
            isFoldedToHeader: isFoldedToHeader,
            leadingInset: underWindowButtons ? trafficLightInset(style: style, sidebarCollapsed: false) : 16,
            dragsWindow: isTop && !placement.tabsAbove
        )
    }

    /// A tile's conversation, for VoiceOver: "#vela", or "Empty tile".
    private func tileName(_ id: TileID, in layout: TileLayout) -> String {
        guard let bufferID = layout.tile(id)?.bufferID, let session = app.session(for: bufferID.networkID),
              let buffer = session.buffer(id: bufferID) else { return "Empty tile" }
        return BufferTitle.title(for: buffer, in: session)
    }

    private func announceActiveTile(_ id: TileID) {
        guard let group = app.tileGroup, group.layout.count > 1,
              let index = group.layout.tiles.firstIndex(where: { $0.id == id }) else { return }
        StatusAnnouncement.post("\(tileName(id, in: group.layout)), tile \(index + 1) of \(group.layout.count)")
    }
}

/// What the window's sizes measure of the tiles (`TileArea.tileMeasure`).
private struct TileMeasure: Equatable {
    var sizes: [TileID: CGSize]
    var em: Double
    var columnsInset: Double
}

/// Measures the tiles for the window's sizes as their measure changes:
/// arithmetic, on the tiles' area, never per row. Nothing while the window
/// sizes are off (`measure` is nil), when it leaves the view as it was.
private struct TileSizeMeasuring: ViewModifier {
    let sizes: WindowSizes
    let measure: TileMeasure?
    /// The tiles' area, resting.
    let area: CGSize
    /// Where each tile rests in an area of another size.
    let layout: @MainActor (CGSize) -> [TileID: CGSize]

    func body(content: Content) -> some View {
        if let measure {
            content.onChange(of: measure, initial: true) { _, measure in
                sizes.tileArea(area, layout: layout)
                sizes.measure(tiles: measure.sizes, em: measure.em, columnsInset: measure.columnsInset)
            }
        } else {
            content
        }
    }
}

/// A tile's chat style at its size (`ChatStyle.applyingWindowSize`): read
/// here, once a tile, so a commit runs no more than this, and a style that
/// comes out the same leaves the rows alone. Nothing while the window sizes
/// are off, when it leaves the view as it was.
private struct TileWindowSizeStyle: ViewModifier {
    let sizes: WindowSizes
    let tile: TileID
    @Environment(\.chatStyle) private var style

    func body(content: Content) -> some View {
        if sizes.isActive {
            content.environment(\.chatStyle, style.applyingWindowSize(sizes.tiles[tile]))
        } else {
            content
        }
    }
}

/// Where the window's own chrome goes around its tiles.
struct TileChromePlacement: Equatable {
    /// The tab stack sits above the tiles (tabs on top, or in the title bar).
    var tabsAbove: Bool
    /// The tab stack sits below them (tabs at the bottom).
    var tabsBelow: Bool
    /// The title bar's strip has the bell, so no tile's header does.
    var stripHostsAccessories: Bool

    init(style: ChatStyle) {
        let tabs = style.navigationStyle == .tabs
        tabsAbove = tabs && style.tabPlacement != .bottom
        tabsBelow = tabs && style.tabPlacement == .bottom
        stripHostsAccessories = tabs && style.tabPlacement == .titleBar
    }
}

/// The shares of a split whose divider is being dragged with the pointer,
/// by the split's path, until the drag ends and they're saved.
///
/// The drag (and the scroll benchmark's `resize`) writes ``fractions`` as
/// it goes. What's drawn follows ``laidOut``, which takes them at most once
/// a display frame, and skips the frame after one that ran late so that
/// frame is shown before the next starts; without a display (tests) it
/// takes them at once. How the drag shows is the setting's ``style``: the
/// tiles move as they're drawn (`TileDragTransform`), and the shares are
/// saved when the pointer rests and when it's let go; or, with "Show a
/// line", a line shows where the divider will go (`TileResizePreview`),
/// and they're saved only when it's let go.
@Observable
final class TileLiveFractions {
    /// What the drag asks for. Not observed: nothing draws from it.
    @ObservationIgnored var fractions: [[Int]: [Double]] = [:] {
        didSet { fractionsChanged() }
    }
    /// What's drawn: the tiles' effects (`TileDragTransform`) or the line
    /// (`TileResizePreview`).
    private(set) var laidOut: [[Int]: [Double]] = [:]
    /// A divider is being dragged with the pointer (from its first move to
    /// its release): media and hover hold still meanwhile. Changes only as
    /// a drag starts and ends.
    private(set) var isDragging = false
    /// The one-time offer of the line is showing (`TileDragOfferView`).
    var offerShown = false
    /// How a drag shows: the setting's choice, handed down by the tiles
    /// (`TileFramesProbe`).
    @ObservationIgnored var style = TileResizeStyle.transform

    /// The tiles' tree and spacing as laid out (`TileDragTransform`).
    @ObservationIgnored var layoutRoot: TileNode?
    @ObservationIgnored var layoutSpacing: CGFloat = 0
    /// The tree as saved, before it's fitted to the window, and the
    /// smallest a tile may be: what the drag's frames are worked out
    /// from, as the layout will work them out (``liveGeometry(in:)``).
    @ObservationIgnored var savedRoot: TileNode?
    @ObservationIgnored var layoutMinimum: CGSize = .zero
    @ObservationIgnored private var liveCache: (fractions: [[Int]: [Double]], size: CGSize, root: TileNode, geometry: TileGeometry)?
    /// Saves shares (at a rest).
    @ObservationIgnored var commit: ([[Int]: [Double]]) -> Void = { _ in }
    /// How long each save at a rest took, in ms, layout included (the
    /// scroll benchmark's `resize-pauses`).
    @ObservationIgnored private(set) var restSaveTimes: [Double] = []

    /// When the shares last changed, and the display frames since.
    @ObservationIgnored private var lastChange: CFTimeInterval = 0
    @ObservationIgnored private var stillFrames = 0
    @ObservationIgnored private var savedAtRest = false

    /// How the drag ran, for the offer of the line (`TileDragSlowness`).
    @ObservationIgnored private var slowness = TileDragSlowness()
    @ObservationIgnored private var dragStarted: CFTimeInterval = 0
    @ObservationIgnored private var dragFrames = 0
    @ObservationIgnored private var dragLongFrames = 0
    @ObservationIgnored private var lastDragFrame: CFTimeInterval?

    /// A view in the tiles' window, for its display's frames.
    #if os(macOS)
    @ObservationIgnored weak var view: NSView?
    /// The window held unmovable for the drag (`TitleBarDragGuard`).
    @ObservationIgnored private var heldWindow: NSWindow?
    #else
    @ObservationIgnored weak var view: UIView?
    #endif
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var lastFrame: CFTimeInterval?
    @ObservationIgnored private var skipped = false
    @ObservationIgnored private var idleFrames = 0

    /// The tiles' area, for a drag's transforms.
    var dragArea: CGRect? {
        view.map { CGRect(origin: .zero, size: $0.bounds.size) }
    }

    /// The tiles as the drag has them: the saved tree with the drag's
    /// shares, fitted to the window as the layout fits it, so a rest or
    /// letting go puts every tile exactly where it was drawn. Worked out
    /// once for each step of the drag, however many views ask.
    func liveGeometry(in area: CGRect) -> TileGeometry? {
        guard let base = savedRoot ?? layoutRoot else { return nil }
        if let liveCache, liveCache.fractions == laidOut, liveCache.size == area.size, liveCache.root == base {
            return liveCache.geometry
        }
        let dragged = TileFit.applying(laidOut, to: base)
        let fitted = layoutMinimum == .zero ? dragged : TileFit.fitted(dragged, in: area.size, minimum: layoutMinimum, spacing: layoutSpacing) ?? dragged
        let geometry = TileGeometry(fitted, in: area, spacing: layoutSpacing)
        liveCache = (laidOut, area.size, base, geometry)
        return geometry
    }

    private func fractionsChanged() {
        if isDragging == fractions.isEmpty {
            isDragging = !fractions.isEmpty
            if isDragging {
                // Rows the pointer passes show no hover until it's let go
                // and the pointer moves.
                HoverHold.shared.dragStarted()
                #if os(macOS)
                // No scroller flashes as the saves move the lists.
                TileDragScrollers.dragStarted(in: view?.window)
                #endif
                dragStarted = CACurrentMediaTime()
                dragFrames = 0
                dragLongFrames = 0
                lastDragFrame = nil
            } else {
                HoverHold.shared.dragEnded()
                #if os(macOS)
                TileDragScrollers.dragEnded()
                #endif
                dragEnded()
            }
        }
        guard !fractions.isEmpty else {
            // Let go: at once.
            laidOut = [:]
            stop()
            #if os(macOS)
            if let heldWindow { TitleBarDragGuard.leave(heldWindow) }
            heldWindow = nil
            #endif
            return
        }
        #if os(macOS)
        // The window can't be moved during a divider drag anyway. Held
        // unmovable, AppKit doesn't work out the title bar's drag region
        // again on every frame as the top tiles' headers change (6% of a
        // resize frame).
        if heldWindow == nil, let window = view?.window {
            TitleBarDragGuard.enter(window)
            heldWindow = window
        }
        #endif
        // Saved when the pointer (or finger) rests (`frame(_:)`): counted
        // in frames as well as time, so a slow frame never passes for a
        // rest.
        lastChange = CACurrentMediaTime()
        stillFrames = 0
        // The first frame of a drag (or the first after a rest) goes at
        // once; the rest with the display's frames.
        if link == nil {
            laidOut = fractions
            start()
        }
    }

    private func start() {
        guard link == nil, let view else { return }
        let target = DisplayLinkTarget { [weak self] link in self?.frame(link) }
        #if os(macOS)
        let link = view.displayLink(target: target, selector: #selector(DisplayLinkTarget.fire(_:)))
        #else
        // The screen's own rate: 120 a second on an iPad with ProMotion.
        let link = CADisplayLink(target: target, selector: #selector(DisplayLinkTarget.fire(_:)))
        let fastest = Float(view.window?.screen.maximumFramesPerSecond ?? 60)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fastest), maximum: fastest, preferred: fastest)
        #endif
        link.add(to: .main, forMode: .common)
        self.link = link
        lastFrame = nil
        skipped = false
        idleFrames = 0
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    /// A drag ended: offers the line once if drags have run slowly
    /// (`TileDragSlowness`), when the tiles move as they're dragged.
    private func dragEnded() {
        guard style == .transform else { return }
        let seconds = CACurrentMediaTime() - dragStarted
        let slow = slowness.noteDrag(seconds: seconds, frames: dragFrames, longFrames: dragLongFrames)
        let defaults = UserDefaults.standard
        if slow, !defaults.bool(forKey: TileDragSlowness.offeredKey) {
            defaults.set(true, forKey: TileDragSlowness.offeredKey)
            withAnimation(.snappy(duration: 0.25)) { offerShown = true }
        }
    }

    /// The pointer (or finger) rested: the shares are saved, and the tiles
    /// laid out where the drag has drawn them, at once.
    private func rested() {
        guard !fractions.isEmpty else { return }
        let started = CACurrentMediaTime()
        commit(fractions)
        #if os(macOS)
        if let content = view?.window?.contentView {
            content.needsLayout = true
            content.layoutSubtreeIfNeeded()
        }
        #else
        if let content = view?.window?.rootViewController?.view {
            content.setNeedsLayout()
            content.layoutIfNeeded()
        }
        #endif
        restSaveTimes.append((CACurrentMediaTime() - started) * 1000)
    }

    private func frame(_ link: CADisplayLink) {
        if isDragging {
            if let last = lastDragFrame {
                dragFrames += 1
                if link.timestamp - last > 0.05 { dragLongFrames += 1 }
            }
            lastDragFrame = link.timestamp
        }
        if style == .transform, !fractions.isEmpty {
            stillFrames += 1
            if stillFrames == 1 { savedAtRest = false }
            if !savedAtRest, stillFrames >= TileResizeStyle.restFrames,
               (CACurrentMediaTime() - lastChange) * 1000 >= TileResizeStyle.restMilliseconds {
                savedAtRest = true
                rested()
            }
        }
        let now = link.timestamp
        let interval = link.targetTimestamp - link.timestamp
        let late = lastFrame.map { now - $0 > interval * 1.5 } ?? false
        lastFrame = now
        guard laidOut != fractions else {
            idleFrames += 1
            // Still: no need for frames until the drag moves again (once
            // a rest has been saved, while the tiles move).
            if idleFrames > 30, style == .line || savedAtRest { stop() }
            return
        }
        idleFrames = 0
        // The last frame ran over: show it before the next.
        if late, !skipped {
            skipped = true
            return
        }
        skipped = false
        laidOut = fractions
    }
}

/// A display link's target that doesn't keep its owner alive.
private final class DisplayLinkTarget: NSObject {
    let action: (CADisplayLink) -> Void
    init(_ action: @escaping (CADisplayLink) -> Void) { self.action = action }
    @objc func fire(_ link: CADisplayLink) { action(link) }
}

/// Hands the live fractions a view in the tiles' window (for its display's
/// frames), the setting's style, the tiles as laid out, and how to save.
private struct TileFramesProbe {
    let fractions: TileLiveFractions
    /// How a drag shows, as the setting says: with "Show a line", nothing
    /// is saved until it's let go.
    let style: TileResizeStyle
    let root: TileNode
    /// `root` as saved, before it's fitted, and the smallest tile.
    let saved: TileNode
    let minimum: CGSize
    let spacing: CGFloat
    let app: AppModel

    fileprivate func configure(_ view: PlatformView) {
        fractions.view = view
        fractions.style = style
        fractions.layoutRoot = root
        fractions.layoutSpacing = spacing
        fractions.savedRoot = saved
        fractions.layoutMinimum = minimum
        fractions.commit = { [app] live in
            for (path, shares) in live { app.setTileFractions(shares, at: path) }
        }
    }
}

#if os(macOS)
extension TileFramesProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        configure(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        configure(view)
    }
}
#else
extension TileFramesProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        configure(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        configure(view)
    }
}
#endif

/// Where the divider being dragged would go: a line in the focus color
/// over the tiles, until it's let go.
private struct TileResizePreview: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let root: TileNode
    let spacing: CGFloat

    var body: some View {
        let live = uiState.tileFractions.laidOut
        if !live.isEmpty {
            GeometryReader { proxy in
                let geometry = TileGeometry(root, in: CGRect(origin: .zero, size: proxy.size), spacing: spacing, fractions: live)
                let thickness = ContrastStrength.lineWidth(2, increasesContrast: increasesContrast)
                ForEach(geometry.dividers.filter { live[$0.path] != nil }, id: \.id) { divider in
                    let frame = divider.frame
                    let horizontal = divider.axis == .horizontal
                    Rectangle()
                        .fill(theme[ThemeKey.focusBorder])
                        .frame(width: horizontal ? max(thickness, frame.width) : frame.width, height: horizontal ? frame.height : max(thickness, frame.height))
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Layout

/// What a subview of `TileTreeLayout` is.
nonisolated enum TileSlot: Hashable, Sendable {
    case tile(TileID)
    case divider(TileGeometry.DividerID)
}

nonisolated struct TileSlotKey: LayoutValueKey {
    static let defaultValue: TileSlot? = nil
}

/// Places tiles and dividers where `TileGeometry` says, from the tree and
/// (while a divider is dragged) its live fractions; on iPhone, with the
/// tile you aren't typing in folded to its header while the keyboard is up
/// (`folding`).
nonisolated struct TileTreeLayout: Layout {
    var root: TileNode
    var spacing: CGFloat
    var fractions: [[Int]: [Double]]
    var folding: Folding?

    /// An iPhone's keyboard fold, worked out at the height the tiles are
    /// given, as they're laid out: as the keyboard comes up, SwiftUI lays
    /// them out at their new height before the keyboard's notification
    /// arrives, and lays them out frame by frame as a finger swipes it
    /// away, so the fold moves with the keyboard, its animation or the
    /// finger, rather than after it.
    struct Folding {
        /// The tile that folds, and its strip.
        var fold: TileFold?
        var box: TileFoldBox
        /// How far the keyboard reaches, as its notification said.
        var keyboardOverlap: CGFloat
        /// Folded as far as the keyboard has come; with Reduce Motion,
        /// all at once when its notification says it's up.
        var followsTheKeyboard: Bool

        /// How folded the tile is in an area `height` tall, from 0 (as
        /// laid out at rest) to 1 (down to its strip), with the area's
        /// height at rest.
        func amount(height: CGFloat, resting: CGFloat) -> CGFloat {
            guard fold != nil else { return 0 }
            guard followsTheKeyboard else { return keyboardOverlap > PhoneKeyboard.foldingOverlap ? 1 : 0 }
            let shrink = resting - height
            // The keyboard's whole reach: what its notification said, or
            // before that (the first layout as it comes up) all it took.
            let reach = max(keyboardOverlap, shrink)
            guard reach > PhoneKeyboard.foldingOverlap, shrink > 0 else { return 0 }
            return min(1, shrink / reach)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var folded: TileGeometry?
        if let folding {
            let resting = folding.box.rest(bounds.size, keyboardIsUp: folding.keyboardOverlap > PhoneKeyboard.foldingOverlap)
            let amount = folding.amount(height: bounds.height, resting: resting)
            if let fold = folding.fold, amount > 0 {
                // The tile keeps the height it had at rest, its strip
                // shrinking from that to its header's.
                let atRest = TileGeometry(root, in: CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: resting), spacing: spacing)
                let full = atRest.tiles[fold.tile]?.height ?? 0
                let strip = (fold.length + (full - fold.length) * (1 - amount)).rounded()
                folded = TileFold(tile: fold.tile, length: amount >= 1 ? fold.length : strip).geometry(of: root, in: bounds, spacing: spacing)
                folding.box.folded = [fold.tile: full]
            } else {
                folding.box.folded = [:]
            }
        }
        let geometry = folded ?? TileGeometry(root, in: bounds, spacing: spacing, fractions: fractions)
        let dividers = Dictionary(geometry.dividers.map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first })
        for subview in subviews {
            let frame: CGRect? = switch subview[TileSlotKey.self] {
            case .tile(let id): geometry.tiles[id]
            case .divider(let id): dividers[id]
            case nil: nil
            }
            guard let frame else {
                subview.place(at: bounds.origin, proposal: .zero)
                continue
            }
            subview.place(at: frame.origin, proposal: ProposedViewSize(frame.size))
        }
    }
}

/// The window's edges each tile touches, from the tree alone: a tile is at
/// the leading edge when every horizontal split above it has it in its
/// first child, and so on.
enum TileTreeEdges {
    static func edges(of root: TileNode) -> [TileID: TileEdges] {
        var result: [TileID: TileEdges] = [:]
        visit(root, edges: .all, into: &result)
        return result
    }

    private static func visit(_ node: TileNode, edges: TileEdges, into result: inout [TileID: TileEdges]) {
        switch node {
        case .tile(let tile):
            result[tile.id] = edges
        case .split(let split):
            for (index, child) in split.children.enumerated() {
                var childEdges = edges
                let first = index == 0
                let last = index == split.children.count - 1
                if split.axis == .horizontal {
                    if !first { childEdges.remove(.leading) }
                    if !last { childEdges.remove(.trailing) }
                } else {
                    if !first { childEdges.remove(.top) }
                    if !last { childEdges.remove(.bottom) }
                }
                visit(child, edges: childEdges, into: &result)
            }
        }
    }
}

// MARK: - Panels

extension View {
    /// With a gap between tiles, each is a rounded panel, outlined; with a
    /// hairline, a plain rectangle. `id` and `laidOut` (its frame as laid
    /// out): while a divider is dragged, the panel is clipped and outlined
    /// at the frame the drag has the tile at.
    func tilePanel(gap: CGFloat, edges: TileEdges, id: TileID? = nil, laidOut: CGRect? = nil) -> some View {
        modifier(TilePanel(gap: gap, id: id, laidOut: laidOut))
    }
}

/// The panel a tile is with a gap: rounded, its corners growing with the
/// gap up to the tabs' own roundness (with tabs) or the message box's.
private struct TilePanel: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(UIState.self) private var uiState
    let gap: CGFloat
    var id: TileID?
    var laidOut: CGRect?

    /// The corner radius for `gap`.
    static func radius(gap: CGFloat, style: ChatStyle) -> CGFloat {
        guard gap > 0 else { return 0 }
        let maximum = style.navigationStyle == .tabs ? CGFloat(style.tabRoundness) * CGFloat(style.tabHeight) / 2 : 10
        return min(maximum, gap * 10 / 6)
    }

    func body(content: Content) -> some View {
        let radius = Self.radius(gap: gap, style: style)
        if gap > 0 {
            // At the frame a divider drag has it at, so a tile that grows
            // is never cut at its old edge: the same corners, moved.
            let shape = TileFrameOutline(
                cornerRadius: radius, frames: id.flatMap { uiState.tileFractions.dragFrames(of: $0, laidOut: laidOut) }
            )
            content
                .clipShape(shape)
                .overlay {
                    shape
                        .strokeBorder(theme[ThemeKey.paneDivider], lineWidth: 1)
                        .allowsHitTesting(false)
                }
                .environment(\.tilePanelRadius, radius)
        } else {
            content
        }
    }
}

extension EnvironmentValues {
    /// The corner radius of the panel a tile is in (with space between
    /// tiles), for what's drawn along its edge: 0 without.
    @Entry var tilePanelRadius: CGFloat = 0
}

// MARK: - Drops

extension View {
    /// Tells `drag` where these tiles are in the window, for a drop on them
    /// (`TileDropOverlay`). Only read during a drag; nothing redraws for it.
    func publishesTileDropTargets(_ root: TileNode, spacing: CGFloat, fractions: [[Int]: [Double]] = [:], drag: TileDrag) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            drag.areaFrame = frame
            drag.geometry = TileGeometry(root, in: CGRect(origin: .zero, size: frame.size), spacing: spacing, fractions: fractions)
        }
        .onChange(of: root) { _, root in
            drag.geometry = TileGeometry(root, in: CGRect(origin: .zero, size: drag.areaFrame.size), spacing: spacing, fractions: fractions)
        }
    }
}

// MARK: - Clicks and taps

#if os(macOS)
/// Watches the window's mouse-downs and says which tile each lands in,
/// without taking them: the click still goes to the list, the message box
/// or the button under it.
private struct TileClickMonitor: NSViewRepresentable {
    let geometry: TileGeometry
    /// Something is over the tiles in their window (`TileArea.isCovered`).
    let isCovered: () -> Bool
    let onTile: (TileID) -> Void

    final class MonitorView: NSView {
        var geometry: TileGeometry?
        var isCovered: (() -> Bool)?
        var onTile: ((TileID) -> Void)?
        private var monitor: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                self?.handle(event)
                return event
            }
        }

        private func handle(_ event: NSEvent) {
            guard let window, event.window === window, let geometry, let onTile, isCovered?() != true else { return }
            let point = convert(event.locationInWindow, from: nil)
            guard bounds.contains(point), let id = geometry.tile(at: point) else { return }
            onTile(id)
        }

        isolated deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.geometry = geometry
        view.isCovered = isCovered
        view.onTile = onTile
    }
}
#else
/// Watches the window's touches and says which tile each is for, without
/// taking them: the touch still goes to the list, the message box or the
/// button under it. On a header or a button, as it lands, as on the Mac,
/// where a click makes its tile active as it goes down, and as iPadOS makes
/// a window active: before the button under the finger acts, so what it
/// opens (Search or Commands, a menu) is the tile's. In the messages, once
/// it's a tap or a touch and hold, never for a scroll (`TileTouch`): you
/// can read another tile while you type in yours. A pointer's click on an
/// iPad counts as a touch; its scrolls aren't touches.
private struct TileTouchMonitor: UIViewRepresentable {
    let geometry: TileGeometry
    /// Something is over the tiles in their own view (the palette,
    /// Activity, an expanded video, a sheet): a touch there isn't the
    /// tiles'.
    let isCovered: () -> Bool
    let onTile: (TileID) -> Void

    final class MonitorView: UIView {
        var geometry: TileGeometry?
        var isCovered: (() -> Bool)?
        var onTile: ((TileID) -> Void)?
        private var watcher: TileTouchWatcher?

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let watcher { watcher.view?.removeGestureRecognizer(watcher) }
            watcher = nil
            guard let window else { return }
            let watcher = TileTouchWatcher { [weak self] point, touched in self?.touched(at: point, on: touched) }
            window.addGestureRecognizer(watcher)
            self.watcher = watcher
        }

        /// `point` is in the window.
        private func touched(at point: CGPoint, on touched: UIView?) {
            guard window != nil, let geometry, let onTile, isCovered?() != true else { return }
            // Only touches in the view the tiles are in: not a sheet's, a
            // popover's or a menu's, which UIKit puts beside it.
            guard let touched, let root = rootView, touched.isDescendant(of: root) else { return }
            let local = convert(point, from: nil)
            guard bounds.contains(local), let id = geometry.tile(at: local) else { return }
            onTile(id)
        }

        /// The window's view the tiles are in, under the window: sheets,
        /// popovers and menus are beside it.
        private var rootView: UIView? {
            var view: UIView = self
            while let parent = view.superview, !(parent is UIWindow) { view = parent }
            return view.superview is UIWindow ? view : nil
        }

        isolated deinit {
            if let watcher { watcher.view?.removeGestureRecognizer(watcher) }
        }
    }

    func makeUIView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.isUserInteractionEnabled = false
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: MonitorView, context: Context) {
        view.geometry = geometry
        view.isCovered = isCovered
        view.onTile = onTile
    }
}

/// A gesture recognizer that never recognizes, and so never gets in the
/// way: it reports where the first finger of a touch went down, and what's
/// there, as it lands, or for one on something that scrolls, once it's a
/// tap or a touch and hold (`TileTouch`); never for a scroll. Then it lets
/// the rest of the touch go.
private final class TileTouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private let onTouch: (CGPoint, UIView?) -> Void
    /// A touch on something that scrolls, until it's a tap, a touch and
    /// hold or a scroll; and what it landed on.
    private var pending: (touch: TileTouch, view: UIView?)?
    private var pressTask: Task<Void, Never>?

    init(onTouch: @escaping (CGPoint, UIView?) -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard pending == nil else {
            // A second finger: a pinch or a two-finger scroll.
            pending?.touch.addedFinger()
            finish()
            return
        }
        guard let touch = touches.first, event.allTouches?.count ?? touches.count == touches.count else {
            state = .failed
            return
        }
        let point = touch.location(in: nil)
        let scrolling = Self.scrollingView(at: touch.view)
        switch TileTouch.landing(onScrollingView: scrolling != nil, isGliding: scrolling?.isDecelerating == true) {
        case .activates:
            onTouch(point, touch.view)
            state = .failed
        case .scrolls:
            state = .failed
        case .waits:
            pending = (TileTouch(start: point), touch.view)
            pressTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: TileTouch.pressDelay)
                guard !Task.isCancelled else { return }
                self?.land()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, pending != nil else { return }
        pending?.touch.moved(to: touch.location(in: nil))
        if pending?.touch.isScroll == true { finish() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        land()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        finish()
    }

    override func reset() {
        super.reset()
        pressTask?.cancel()
        pressTask = nil
        pending = nil
    }

    /// A tap, or a touch and hold: its tile becomes active.
    private func land() {
        guard let pending else { return }
        finish()
        if pending.touch.activates { onTouch(pending.touch.start, pending.view) }
    }

    private func finish() {
        pressTask?.cancel()
        pressTask = nil
        pending = nil
        if state == .possible { state = .failed }
    }

    /// The view that scrolls under the finger (the messages; a message box
    /// is a text view, which scrolls too), if there is one.
    private static func scrollingView(at view: UIView?) -> UIScrollView? {
        var view = view
        while let current = view, !(current is UIWindow) {
            if let scrollView = current as? UIScrollView { return scrollView }
            view = current.superview
        }
        return nil
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
#endif

extension Comparable {
    fileprivate func clamped(to range: ClosedRange<Self>) -> Self {
        min(range.upperBound, max(range.lowerBound, self))
    }
}
