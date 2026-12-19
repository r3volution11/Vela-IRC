// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore
import VelaTheme

// The tiles move as a divider is dragged with the pointer ("Move the
// tiles", `navigation.tileDividerDrag`'s default), without being laid out:
// laying four tiles out on every frame takes longer than a frame has, even
// on a fast Mac. The tiles keep their frames meanwhile, and the drag shows
// only through effects applied as the window is drawn: each tile clipped
// to its new frame, its header, list and message box moved with the edges
// they belong to, its message box, highlight and header line drawn at its
// new width, and the tiles' backgrounds and dividers drawn beneath where
// they'd go. When the pointer rests, and when it's let go, the shares are
// saved: one real layout.
//
// The divider's keyboard and VoiceOver steps don't drag: each saves at once.

/// How a divider drag shows, as `navigation.tileDividerDrag` says.
enum TileResizeStyle: String {
    /// The tiles move as they're drawn (`TileDragTransform`); the shares
    /// are saved when the pointer rests and when it's let go.
    case transform
    /// "Show a line": a line where the divider will go; the tiles take
    /// their new sizes when it's let go.
    case line

    /// The pointer rests this long, and for `restFrames` display frames
    /// (so one slow frame never passes for a rest), before the shares are
    /// saved mid-drag.
    static let restMilliseconds: Double = 200
    static let restFrames = 4
}

/// A tile's frame as it's laid out, and as the drag would have it.
nonisolated struct TileDragFrames: Equatable, Sendable {
    var laidOut: CGRect
    var live: CGRect

    /// What the drag moves each edge by.
    var leading: CGFloat { live.minX - laidOut.minX }
    var trailing: CGFloat { live.maxX - laidOut.maxX }
    var top: CGFloat { live.minY - laidOut.minY }
    var bottom: CGFloat { live.maxY - laidOut.maxY }
}

extension TileLiveFractions {
    /// Tile `id`'s frames while a divider is dragged; nil otherwise. Reads
    /// `laidOut`, so a view that calls it runs again as the drag goes.
    ///
    /// `frame` is where the layout has the tile now (`tileLaidOutFrame`),
    /// handed down with the layout: when a rest saves the shares, the tiles
    /// move to their new frames and the effects start from those in the
    /// same update. (Worked out here from the tree as it was last laid
    /// out instead, they'd start from the old frames until the next move,
    /// on top of the new: everything pushed twice.)
    func dragFrames(of id: TileID, laidOut frame: CGRect?) -> TileDragFrames? {
        guard style == .transform, !laidOut.isEmpty, let area = dragArea, let root = layoutRoot,
              let live = liveGeometry(in: area), let to = live.tiles[id],
              let from = frame ?? TileGeometry(root, in: area, spacing: layoutSpacing).tiles[id] else { return nil }
        return TileDragFrames(laidOut: from, live: to)
    }
}

/// The part of a tile an effect moves with.
enum TileDragPart {
    /// With the leading and top edges.
    case header
    /// With the trailing edge, inside the header.
    case headerButtons
    /// With the leading edge, and the bottom while the list of this
    /// conversation follows its newest line (the top otherwise).
    case list(BufferID)
    /// With the leading and bottom edges.
    case footer
    /// With the trailing edge, inside the message box (drawn at the tile's
    /// new width).
    case footerButtons
    /// Inside the list, pinned to its bottom (the typing line, Jump to
    /// Present): with the bottom edge even while the list moves with the
    /// top, so they stay at the bottom it shows, never cut off by it or
    /// left over the messages; `centered`, also kept in the middle.
    case listBottom(BufferID, centered: Bool)
}

extension View {
    /// Moves this part of the tile as a divider is dragged, as it's drawn:
    /// no layout.
    func tileDragShift(_ part: TileDragPart) -> some View {
        modifier(TileDragShift(part: part))
    }

    /// Masks the tile to its frame as a divider is dragged; `laidOut`, its
    /// frame as the layout has it now.
    func tileDragMask(_ id: TileID, laidOut: CGRect?) -> some View {
        modifier(TileDragMask(id: id, laidOut: laidOut))
    }
}

private struct TileDragShift: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame
    @Environment(\.theme) private var theme
    let part: TileDragPart

    func body(content: Content) -> some View {
        let frames = tileID.flatMap { uiState.tileFractions.dragFrames(of: $0, laidOut: laidOutFrame) }
        let offset = frames.map(offset(for:)) ?? .zero
        content
            // The header's buttons, kept at the edge, cover what slides
            // under them; the list shows only between the header and the
            // message box where they've moved to.
            .background {
                if case .headerButtons = part {
                    // The header's height, and a little before the buttons.
                    theme[ThemeKey.chatBackground].opacity(frames == nil ? 0 : 1)
                        .padding(.vertical, -14)
                        .padding(.leading, -8)
                }
            }
            .clipShape(TileDragListClip(edges: frames.flatMap { listEdges(for: $0, shift: offset.height) }))
            .visualEffect { effect, _ in effect.offset(offset) }
    }

    /// For the list: how far its top and bottom edges move in its own
    /// coordinates (before it's moved by `shift`), so it shows only below
    /// the header's new bottom and above the message box's new top.
    private func listEdges(for frames: TileDragFrames, shift: CGFloat) -> (top: CGFloat, bottom: CGFloat)? {
        guard case .list = part else { return nil }
        return (frames.top - shift, frames.bottom - shift)
    }

    private func offset(for frames: TileDragFrames) -> CGSize {
        switch part {
        case .header: CGSize(width: frames.leading, height: frames.top)
        case .headerButtons: CGSize(width: frames.trailing - frames.leading, height: 0)
        case .list(let buffer):
            CGSize(width: frames.leading, height: uiState.listHandover.isFollowing(buffer) ? frames.bottom : frames.top)
        case .footer: CGSize(width: frames.leading, height: frames.bottom)
        case .footerButtons: CGSize(width: frames.trailing - frames.leading, height: 0)
        case .listBottom(let buffer, let centered):
            // On top of the list's own move (`.list`): from where that
            // takes it to the bottom edge.
            CGSize(
                width: centered ? (frames.trailing - frames.leading) / 2 : 0,
                height: frames.bottom - (uiState.listHandover.isFollowing(buffer) ? frames.bottom : frames.top)
            )
        }
    }
}

/// Clips the tile to its frame as the drag would have it, as it's drawn.
/// A shape with the rectangle as a value, not a masking view: a mask's
/// view is laid out, and laying it out every frame re-placed every row of
/// the tile's list. One modifier whether dragging or not, so the tile
/// (and its list) is never made anew as a drag starts or ends.
private struct TileDragMask: ViewModifier {
    @Environment(UIState.self) private var uiState
    let id: TileID
    let laidOut: CGRect?

    func body(content: Content) -> some View {
        let clip = uiState.tileFractions.dragFrames(of: id, laidOut: laidOut).map {
            CGRect(x: $0.leading, y: $0.top, width: $0.live.width, height: $0.live.height)
        }
        content.clipShape(TileDragClip(rect: clip))
    }
}

/// The list's own height with its top and bottom edges moved; all of it
/// (and beyond, sideways) without.
private struct TileDragListClip: Shape {
    var edges: (top: CGFloat, bottom: CGFloat)?

    nonisolated func path(in bounds: CGRect) -> Path {
        guard let edges else { return Path(bounds.insetBy(dx: -10_000, dy: -10_000)) }
        let top = bounds.minY + edges.top
        let bottom = bounds.maxY + edges.bottom
        return Path(CGRect(x: bounds.minX - 10_000, y: top, width: bounds.width + 20_000, height: max(0, bottom - top)))
    }
}

/// `rect` in the view's own coordinates, or all of it (and beyond).
struct TileDragClip: Shape {
    var rect: CGRect?

    nonisolated func path(in bounds: CGRect) -> Path {
        Path(rect.map { $0.offsetBy(dx: bounds.minX, dy: bounds.minY) } ?? bounds.insetBy(dx: -10_000, dy: -10_000))
    }
}

#if os(macOS)
/// The message lists' scroll views, for a divider drag: their overlay
/// scrollers stay out of sight from the drag's start until a moment after
/// it's let go, so the saves (each moves what a list shows, which flashes
/// its scroller) don't show them. Nothing changes at rest, nor with
/// scroll bars always shown (they don't flash, and hiding them would change
/// the lists' width).
@MainActor
enum TileDragScrollers {
    /// How long after letting go they stay out of sight: past the release's
    /// own layout and the flash it would start.
    static let afterRelease: Duration = .seconds(1)

    private static let lists = NSHashTable<NSScrollView>.weakObjects()
    private static let hidden = NSHashTable<NSScroller>.weakObjects()
    private static var showing: Task<Void, Never>?

    /// A message list's scroll view (`MessageListController.scrollView`).
    static func register(_ scrollView: NSScrollView) {
        lists.add(scrollView)
    }

    /// A divider drag started in `window`.
    static func dragStarted(in window: NSWindow?) {
        showing?.cancel()
        showing = nil
        guard NSScroller.preferredScrollerStyle == .overlay else { return }
        for scrollView in lists.allObjects where scrollView.window === window {
            guard let scroller = scrollView.verticalScroller, scroller.alphaValue > 0 else { continue }
            scroller.alphaValue = 0
            hidden.add(scroller)
        }
    }

    /// The drag was let go: back a moment later.
    static func dragEnded() {
        showing?.cancel()
        showing = Task { @MainActor in
            try? await Task.sleep(for: afterRelease)
            guard !Task.isCancelled else { return }
            show()
        }
    }

    /// Someone scrolls a list: back at once.
    static func userScrolls() {
        guard hidden.count > 0 else { return }
        showing?.cancel()
        showing = nil
        show()
    }

    private static func show() {
        for scroller in hidden.allObjects { scroller.alphaValue = 1 }
        hidden.removeAllObjects()
    }
}
#endif

/// The tile's outline: its own bounds, or, while a divider is dragged, its
/// frame as the drag has it (each edge moved as far as the drag moves it).
struct TileFrameOutline: InsettableShape {
    var cornerRadius: CGFloat
    var frames: TileDragFrames?
    var inset: CGFloat = 0

    nonisolated func path(in rect: CGRect) -> Path {
        var rect = rect
        if let frames {
            rect = CGRect(
                x: rect.minX + frames.leading, y: rect.minY + frames.top,
                width: max(0, rect.width + frames.trailing - frames.leading),
                height: max(0, rect.height + frames.bottom - frames.top)
            )
        }
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).inset(by: inset).path(in: rect)
    }

    nonisolated func inset(by amount: CGFloat) -> TileFrameOutline {
        var shape = self
        shape.inset += amount
        return shape
    }
}

/// Under the tiles while a divider is dragged: each tile's background at
/// its new frame (what it gains shows that), and the dividers' color
/// between, where they'd go. The real dividers are hidden meanwhile.
struct TileDragStrips: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    let root: TileNode
    let spacing: CGFloat
    let gap: CGFloat
    /// The panels' corner radius, with a gap (`TilePanel`); 0 without.
    var radius: CGFloat = 0

    var body: some View {
        let live = uiState.tileFractions
        if live.style == .transform, !live.laidOut.isEmpty, let area = live.dragArea, let moved = live.liveGeometry(in: area) {
            let now = TileGeometry(root, in: area, spacing: spacing)
            ZStack(alignment: .topLeading) {
                // Between the tiles: the space, or the dividers' line.
                gap > 0 ? theme[ThemeKey.tileGap] : theme[ThemeKey.paneDivider]
                ForEach(Array(moved.tiles.keys), id: \.self) { id in
                    if let to = moved.tiles[id], now.tiles[id] != nil {
                        // Rounded as the panel is, so what a tile gains
                        // has its corners.
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(theme[ThemeKey.chatBackground])
                            .frame(width: to.width, height: to.height)
                            .offset(x: to.minX, y: to.minY)
                    }
                }
            }
            .frame(width: area.width, height: area.height, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

extension View {
    /// A divider's line and handle, hidden while the tiles move with a
    /// drag: the dividers are drawn where they'd go instead
    /// (`TileDragStrips`). Only what's drawn: the divider stays where
    /// VoiceOver and the pointer have it (`tileDividerDragShape`).
    func hiddenWhileTransformDragging() -> some View {
        modifier(HiddenWhileTransformDragging())
    }

    /// The divider's accessibility frame: its pointer target, `target`
    /// points across, moved to where the drag draws it while the tiles
    /// move with one, as each tile's is (`tileDragAccessibilityFrame`).
    func tileDividerDragShape(_ divider: TileGeometry.Divider, target: CGFloat) -> some View {
        modifier(TileDividerDragShape(divider: divider, target: target))
    }

    /// The tile's accessibility frame: where the drag draws it while a
    /// divider is dragged. Otherwise a group's frame takes in everything
    /// its content draws, and the drag moves the content past the tile's
    /// new edges (clipped from sight, not from VoiceOver): a shrinking
    /// tile's frame would reach over its neighbor and past the window.
    func tileDragAccessibilityFrame() -> some View {
        modifier(TileDragAccessibilityFrame())
    }
}

private struct HiddenWhileTransformDragging: ViewModifier {
    @Environment(UIState.self) private var uiState

    func body(content: Content) -> some View {
        let live = uiState.tileFractions
        content.opacity(live.style == .transform && !live.laidOut.isEmpty ? 0 : 1)
    }
}

private struct TileDividerDragShape: ViewModifier {
    @Environment(UIState.self) private var uiState
    let divider: TileGeometry.Divider
    let target: CGFloat

    func body(content: Content) -> some View {
        let live = uiState.tileFractions
        let moved: CGRect? = if live.style == .transform, !live.laidOut.isEmpty, let area = live.dragArea {
            live.liveGeometry(in: area)?.dividers.first { $0.id == divider.id }
                .map { $0.frame.offsetBy(dx: -divider.frame.minX, dy: -divider.frame.minY) }
        } else {
            nil
        }
        content.contentShape(.accessibility, TileDividerShape(rect: moved, isHorizontal: divider.axis == .horizontal, target: target))
    }
}

/// A divider's line (`rect` in its own coordinates, or its bounds), at
/// least `target` points across.
private struct TileDividerShape: Shape {
    var rect: CGRect?
    var isHorizontal: Bool
    var target: CGFloat

    nonisolated func path(in bounds: CGRect) -> Path {
        var line = rect.map { $0.offsetBy(dx: bounds.minX, dy: bounds.minY) } ?? bounds
        if isHorizontal {
            line = line.insetBy(dx: min(0, (line.width - target) / 2), dy: 0)
        } else {
            line = line.insetBy(dx: 0, dy: min(0, (line.height - target) / 2))
        }
        return Path(line)
    }
}

private struct TileDragAccessibilityFrame: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame

    func body(content: Content) -> some View {
        let drawn = tileID.flatMap { uiState.tileFractions.dragFrames(of: $0, laidOut: laidOutFrame) }.map {
            CGRect(x: $0.leading, y: $0.top, width: $0.live.width, height: $0.live.height)
        }
        content.contentShape(.accessibility, TileAccessibilityShape(rect: drawn))
    }
}

/// `rect` in the view's own coordinates, or its bounds.
private struct TileAccessibilityShape: Shape {
    var rect: CGRect?

    nonisolated func path(in bounds: CGRect) -> Path {
        Path(rect.map { $0.offsetBy(dx: bounds.minX, dy: bounds.minY) } ?? bounds)
    }
}

// MARK: Drawn at the new width

/// How much wider (or narrower) the tile is drawn while a divider is
/// dragged: 0 otherwise.
@MainActor
private func dragWidthChange(_ uiState: UIState, _ tileID: TileID?, _ laidOut: CGRect?) -> CGFloat {
    guard let tileID, let frames = uiState.tileFractions.dragFrames(of: tileID, laidOut: laidOut) else { return 0 }
    return frames.trailing - frames.leading
}

/// A rounded rectangle drawn `extra` points wider than it's laid out (to
/// the trailing side): the message box's field at the tile's new width.
struct StretchedRoundedRectangle: InsettableShape {
    var cornerRadius: CGFloat
    var extra: CGFloat = 0
    var inset: CGFloat = 0

    nonisolated func path(in rect: CGRect) -> Path {
        var rect = rect
        rect.size.width = max(cornerRadius * 2, rect.width + extra)
        // SwiftUI's own inset shape, so it draws exactly as the plain
        // rounded rectangle did when nothing's dragged.
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).inset(by: inset).path(in: rect)
    }

    nonisolated func inset(by amount: CGFloat) -> StretchedRoundedRectangle {
        var shape = self
        shape.inset += amount
        return shape
    }
}

extension View {
    /// The message box's field: its fill, clip and border, at the tile's
    /// new width while a divider is dragged.
    func messageBoxField(cornerRadius: CGFloat, fill: Color, stroke: (color: Color, width: CGFloat)?) -> some View {
        modifier(MessageBoxFieldShape(cornerRadius: cornerRadius, fill: fill, stroke: stroke))
    }

    /// Drawn at the tile's new width while a divider is dragged, stretched
    /// from its leading edge: a line or a flat background, never text.
    func tileDragStretched() -> some View {
        modifier(TileDragStretched())
    }

    /// `color` behind this view at the tile's new width, only while a
    /// divider is dragged wider (a header on a material keeps it
    /// otherwise).
    func tileDragBackground(_ color: Color) -> some View {
        modifier(TileDragBackground(color: color))
    }
}

private struct TileDragBackground: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame
    let color: Color

    func body(content: Content) -> some View {
        let change = dragWidthChange(uiState, tileID, laidOutFrame)
        content.background {
            if change > 0 {
                color.visualEffect { effect, proxy in
                    effect.scaleEffect(x: proxy.size.width > 0 ? (proxy.size.width + change) / proxy.size.width : 1, y: 1, anchor: .leading)
                }
            }
        }
    }
}

private struct MessageBoxFieldShape: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame
    let cornerRadius: CGFloat
    let fill: Color
    let stroke: (color: Color, width: CGFloat)?

    func body(content: Content) -> some View {
        let shape = StretchedRoundedRectangle(cornerRadius: cornerRadius, extra: dragWidthChange(uiState, tileID, laidOutFrame))
        content
            .background(shape.fill(fill))
            .clipShape(shape)
            .overlay {
                if let stroke { shape.strokeBorder(stroke.color, lineWidth: stroke.width) }
            }
    }
}

private struct TileDragStretched: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame

    func body(content: Content) -> some View {
        let change = dragWidthChange(uiState, tileID, laidOutFrame)
        content.visualEffect { effect, proxy in
            effect.scaleEffect(x: proxy.size.width > 0 ? max(0, proxy.size.width + change) / proxy.size.width : 1, y: 1, anchor: .leading)
        }
    }
}
