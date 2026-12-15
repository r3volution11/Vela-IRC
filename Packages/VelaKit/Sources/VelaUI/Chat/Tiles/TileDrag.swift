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

// Dragging a conversation onto the tiles (the Mac): a tab or a sidebar row
// dragged out of its row tears off (`tileTearOff`), the tiles show where
// it would go under the pointer (`TileDropOverlay`: the half a split would
// give it, or the whole tile, with a label saying what letting go does),
// and letting go there splits, swaps or replaces (`AppModel.drop`). Esc
// lets go of it without dropping. Every drag has a menu way too: Open in
// New Tile, a tile's Split Right and Split Down, Swap With and Move Beside.

/// A conversation being dragged onto the tiles, and where the tiles are.
@MainActor
@Observable
final class TileDrag {
    /// What's dragged; nil while nothing is.
    private(set) var bufferID: BufferID?
    /// The pointer, in the window's coordinates (SwiftUI's global space).
    private(set) var location: CGPoint = .zero

    /// The tiles' area in the window, and where its tiles are in it, as
    /// `TileArea` lays them out.
    @ObservationIgnored var areaFrame: CGRect = .zero
    @ObservationIgnored var geometry: TileGeometry?

    #if os(macOS)
    @ObservationIgnored private var escapeMonitor: Any?
    #endif

    var isDragging: Bool { bufferID != nil }

    func begin(_ id: BufferID, at location: CGPoint) {
        bufferID = id
        self.location = location
        installEscapeMonitor()
    }

    func move(to location: CGPoint) {
        guard isDragging, location != self.location else { return }
        self.location = location
    }

    /// Let go: where it would drop, if over a tile.
    func end() -> (tile: TileID, drop: TileDrop)? {
        defer { cancel() }
        return target(at: location)
    }

    func cancel() {
        bufferID = nil
        removeEscapeMonitor()
    }

    /// The tile under `location` (in the window), and what a drop there does.
    func target(at location: CGPoint) -> (tile: TileID, drop: TileDrop)? {
        guard let geometry, areaFrame.contains(location) else { return nil }
        let point = CGPoint(x: location.x - areaFrame.minX, y: location.y - areaFrame.minY)
        guard let tile = geometry.tile(at: point), let frame = geometry.tiles[tile],
              let drop = TileDropZone.drop(at: point, in: frame) else { return nil }
        return (tile, drop)
    }

    private func installEscapeMonitor() {
        #if os(macOS)
        guard escapeMonitor == nil else { return }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }   // Escape
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isDragging else { return false }
                self.cancel()
                return true
            }
            return handled ? nil : event
        }
        #endif
    }

    private func removeEscapeMonitor() {
        #if os(macOS)
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        #endif
    }
}

extension View {
    /// Lets this tab or sidebar row tear off onto the tiles when dragged
    /// out of its row: across it (`axis` is the row's), past a few points.
    /// `onTearOff` stops the row's own reordering. Only while tiling is on,
    /// on the Mac (an iPad drags with the system's drag and drop).
    func tileTearOff(_ buffer: BufferModel, along axis: Axis, onTearOff: @escaping () -> Void = {}) -> some View {
        modifier(TileTearOffModifier(buffer: buffer, axis: axis, onTearOff: onTearOff))
    }
}

private struct TileTearOffModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let buffer: BufferModel
    let axis: Axis
    let onTearOff: () -> Void

    /// How far across its row a drag goes before it tears off.
    static let threshold: CGFloat = 28

    @State private var isTornOff = false

    func body(content: Content) -> some View {
        #if os(macOS)
        if TilingFeature.isEnabled, app.tileLimit > 1 {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { value in
                        let across = axis == .horizontal ? abs(value.translation.height) : value.translation.width
                        if !isTornOff, across > Self.threshold {
                            isTornOff = true
                            onTearOff()
                            uiState.tileDrag.begin(buffer.id, at: value.location)
                        }
                        if isTornOff { uiState.tileDrag.move(to: value.location) }
                    }
                    .onEnded { _ in
                        guard isTornOff else { return }
                        isTornOff = false
                        guard uiState.tileDrag.isDragging, let target = uiState.tileDrag.end() else { return }
                        app.drop(buffer, on: target.tile, at: target.drop)
                        uiState.focusInput(tile: app.activeTileID)
                    }
            )
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Over the window while a conversation is dragged onto the tiles: the
/// part of the tile under the pointer it would take (a half for a split,
/// the whole tile in the middle), filled with the accent and outlined,
/// with a label of what letting go does ("Split Right", "Swap",
/// "Replace"), and the conversation's name at the pointer.
struct TileDropOverlay: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        let drag = uiState.tileDrag
        if let id = drag.bufferID {
            GeometryReader { proxy in
                let origin = proxy.frame(in: .global).origin
                ZStack(alignment: .topLeading) {
                    if let target = drag.target(at: drag.location), let geometry = drag.geometry, let frame = geometry.tiles[target.tile] {
                        let local = frame.offsetBy(dx: drag.areaFrame.minX - origin.x, dy: drag.areaFrame.minY - origin.y)
                        let zone = TileDropZone.highlight(for: target.drop, in: local).insetBy(dx: 6, dy: 6)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(theme[ThemeKey.accent].opacity((theme.kind == .dark) ? 0.2 : 0.14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(theme[ThemeKey.accent].opacity(0.7), lineWidth: 1.5)
                            }
                            .overlay {
                                DropChip(text: TileDropZone.label(for: target.drop, swaps: app.isTiled(id) && app.tilesOnScreen), drop: target.drop)
                            }
                            .frame(width: max(0, zone.width), height: max(0, zone.height))
                            .offset(x: zone.minX, y: zone.minY)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: zone)
                    }
                    DragGhost(bufferID: id)
                        .offset(x: drag.location.x - origin.x - 12, y: drag.location.y - origin.y - 10)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// "Split Right", with a glyph of the split, on the drop zone.
private struct DropChip: View {
    @Environment(\.theme) private var theme
    let text: String
    let drop: TileDrop

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.ui(size: 12, weight: .semibold))
            Text(text)
                .font(.ui(size: 12, weight: .semibold))
        }
        .foregroundStyle(theme[ThemeKey.accentForeground])
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(Capsule().fill(theme[ThemeKey.accent]))
        .shadow(color: theme[ThemeKey.accent].opacity(0.35), radius: 5, y: 2)
    }

    private var icon: String {
        switch drop {
        case .middle: "arrow.left.arrow.right"
        case .edge(.leading): "rectangle.lefthalf.inset.filled"
        case .edge(.trailing): "rectangle.righthalf.inset.filled"
        case .edge(.top): "rectangle.tophalf.inset.filled"
        case .edge(.bottom): "rectangle.bottomhalf.inset.filled"
        }
    }
}

/// The conversation being dragged, at the pointer: "# macdev".
private struct DragGhost: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    let bufferID: BufferID

    var body: some View {
        let session = app.session(for: bufferID.networkID)
        let buffer = session?.buffer(id: bufferID)
        HStack(spacing: 5) {
            // A channel's name has its # already.
            if buffer?.kind != .channel {
                Image(systemName: buffer?.kind == .query ? "bubble.left" : "server.rack")
                    .font(.ui(size: 11, weight: .semibold))
            }
            Text(buffer.flatMap { buffer in session.map { BufferTitle.title(for: buffer, in: $0) } } ?? "")
                .font(.ui(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(theme[ThemeKey.popoverForeground])
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme[ThemeKey.popoverBackground]))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme[ThemeKey.popoverBorder]))
        .shadow(color: .black.opacity((theme.kind == .dark) ? 0.5 : 0.18), radius: 9, y: 6)
        .fixedSize()
    }
}
