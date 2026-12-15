// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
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
/// place. Fractions live only in the layout: a divider dragged re-places
/// the tiles without running a tile's body.
///
/// When the tiles don't fit (`TileFit`), the window shows the active tile
/// alone ("folded"), its header saying which of how many it is, with a
/// menu of the others; ⌘[ and ⌘] still go round them.
struct TileArea: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast

    /// The tiles' area, for folding.
    @State private var size: CGSize = .zero
    /// A divider's split while it's dragged: its fractions, by path
    /// (`TileLiveFractions`).
    private var liveFractions: [[Int]: [Double]] { uiState.tileFractions.fractions }

    var body: some View {
        if let group = app.tileGroup, group.isShown, group.layout.count > 1 {
            tiled(group.layout)
        } else {
            solo
        }
    }

    // MARK: One tile

    /// The window's one tile: today's conversation, with its tab stacks
    /// inside it.
    private var solo: some View {
        let id = app.activeTileID
        let tile = Tile(id: id, bufferID: app.selectedBufferID)
        return TileView(tile: tile)
            .id(tile.id)
            .environment(\.tileID, tile.id)
            .environment(\.tileContext, TileContext(id: tile.id, isActive: true, index: 0, count: 1, edges: .all, hostsAccessories: true))
            .environment(\.textCacheCapacity, MessageTextCache.capacity(forTiles: 1))
            .publishesTileDropTargets(.tile(tile), spacing: 0, drag: uiState.tileDrag)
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

    private func tiled(_ layout: TileLayout) -> some View {
        let tiles = layout.tiles
        let minimum = TileFit.minimum(textScale: CGFloat(style.fontSize / 13))
        let fits = size == .zero || TileFit.fits(layout.root, in: size, minimum: minimum, spacing: spacing)
        let edges = TileTreeEdges.edges(of: layout.root)
        let placement = placement
        return VStack(spacing: 0) {
            if placement.tabsAbove {
                TabStackView(placement: style.tabPlacement)
            }
            Group {
                if fits {
                    tree(layout, tiles: tiles, edges: edges, minimum: minimum)
                } else {
                    folded(layout, tiles: tiles)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(gap)
            .background { if gap > 0 { theme[ThemeKey.tileGap] } }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
                size = CGSize(width: max(0, new.width - gap * 2), height: max(0, new.height - gap * 2))
            }
            if placement.tabsBelow {
                TabStackView(placement: .bottom)
            }
        }
        .onChange(of: fits, initial: true) { _, fits in app.setTilesFolded(!fits) }
        .onDisappear { app.setTilesFolded(false) }
        // Switching tiles is said, with where the tile is.
        .onChange(of: layout.activeTileID) { _, id in announceActiveTile(id) }
    }

    private func tree(_ layout: TileLayout, tiles: [Tile], edges: [TileID: TileEdges], minimum: CGSize) -> some View {
        let geometry = TileGeometry(layout.root, in: CGRect(origin: .zero, size: size), spacing: spacing, fractions: liveFractions)
        let capacity = MessageTextCache.capacity(forTiles: tiles.count)
        return TileTreeLayout(root: layout.root, spacing: spacing, fractions: liveFractions) {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                let tileEdges = edges[tile.id] ?? []
                TileView(tile: tile)
                    .environment(\.tileID, tile.id)
                    .environment(\.tileContext, context(for: tile, index: index, count: tiles.count, edges: tileEdges, activeID: layout.activeTileID))
                    .environment(\.textCacheCapacity, capacity)
                    .tilePanel(gap: gap, edges: tileEdges)
                    .layoutValue(key: TileSlotKey.self, value: .tile(tile.id))
            }
            ForEach(geometry.dividers, id: \.id) { divider in
                TileDivider(
                    divider: divider,
                    gap: gap,
                    names: (tileName(divider.before, in: layout), tileName(divider.after, in: layout)),
                    minimumFraction: TileFit.minimumFraction(along: divider.axis, length: divider.length, minimum: minimum),
                    liveFractions: Bindable(uiState.tileFractions).fractions
                ) { fractions, minimumShare in
                    app.setTileFractions(fractions, at: divider.path, minimum: minimumShare)
                }
                .layoutValue(key: TileSlotKey.self, value: .divider(divider.id))
            }
        }
        #if os(macOS)
        // A click anywhere in a tile makes it the active one, and lets the
        // click go on to what's under it.
        .background {
            TileClickMonitor(geometry: geometry) { [app] id in
                if app.activeTileID != id { app.activateTile(id) }
            }
        }
        #endif
        .publishesTileDropTargets(layout.root, spacing: spacing, fractions: liveFractions, drag: uiState.tileDrag)
    }

    /// The active tile alone, too many for the window to show.
    private func folded(_ layout: TileLayout, tiles: [Tile]) -> some View {
        let active = layout.activeTile
        let index = tiles.firstIndex { $0.id == active.id } ?? 0
        return TileView(tile: active)
            .id(active.id)
            .environment(\.tileID, active.id)
            .environment(\.tileContext, context(for: active, index: index, count: tiles.count, edges: .all, activeID: active.id, isFolded: true))
            .environment(\.textCacheCapacity, MessageTextCache.capacity(forTiles: 1))
            .tilePanel(gap: gap, edges: .all)
            .publishesTileDropTargets(.tile(active), spacing: 0, drag: uiState.tileDrag)
    }

    private func context(
        for tile: Tile, index: Int, count: Int, edges: TileEdges, activeID: TileID, isFolded: Bool = false
    ) -> TileContext {
        let placement = placement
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
            isActive: tile.id == activeID,
            index: index,
            count: count,
            edges: edgeSet,
            // The bell is in the top-trailing tile's header, or in the
            // title bar's strip when the tabs are there.
            hostsAccessories: isTop && edges.contains(.trailing) && !placement.stripHostsAccessories,
            isTiled: true,
            isFolded: isFolded,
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

/// The shares of a split whose divider is being dragged, by the split's
/// path: the layout follows them until the drag ends and they're saved.
/// Only the tiles' layout reads them. (The scroll benchmark's resize
/// scenario moves them every frame, as a drag would.)
@Observable
final class TileLiveFractions {
    var fractions: [[Int]: [Double]] = [:]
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
/// (while a divider is dragged) its live fractions.
nonisolated struct TileTreeLayout: Layout {
    var root: TileNode
    var spacing: CGFloat
    var fractions: [[Int]: [Double]]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let geometry = TileGeometry(root, in: bounds, spacing: spacing, fractions: fractions)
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
    /// hairline, a plain rectangle.
    func tilePanel(gap: CGFloat, edges: TileEdges) -> some View {
        modifier(TilePanel(gap: gap))
    }
}

/// The panel a tile is with a gap: rounded, its corners growing with the
/// gap up to the tabs' own roundness (with tabs) or the message box's.
private struct TilePanel: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let gap: CGFloat

    /// The corner radius for `gap`.
    static func radius(gap: CGFloat, style: ChatStyle) -> CGFloat {
        guard gap > 0 else { return 0 }
        let maximum = style.navigationStyle == .tabs ? CGFloat(style.tabRoundness) * CGFloat(style.tabHeight) / 2 : 10
        return min(maximum, gap * 10 / 6)
    }

    func body(content: Content) -> some View {
        let radius = Self.radius(gap: gap, style: style)
        if gap > 0 {
            content
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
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

// MARK: - Clicks

#if os(macOS)
/// Watches the window's mouse-downs and says which tile each lands in,
/// without taking them: the click still goes to the list, the message box
/// or the button under it.
private struct TileClickMonitor: NSViewRepresentable {
    let geometry: TileGeometry
    let onTile: (TileID) -> Void

    final class MonitorView: NSView {
        var geometry: TileGeometry?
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
            guard let window, event.window === window, let geometry, let onTile else { return }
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
        view.geometry = geometry
        view.onTile = onTile
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.geometry = geometry
        view.onTile = onTile
    }
}
#endif

extension Comparable {
    fileprivate func clamped(to range: ClosedRange<Self>) -> Self {
        min(range.upperBound, max(range.lowerBound, self))
    }
}
