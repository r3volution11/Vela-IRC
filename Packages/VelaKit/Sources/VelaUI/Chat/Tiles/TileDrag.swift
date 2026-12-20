// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UniformTypeIdentifiers
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// Dragging a conversation onto the tiles. On the Mac, a tab or a sidebar
// row dragged out of its row tears off (`tileTearOff`); on an iPad, it's
// the system's drag and drop (`TileDragItem`, `TileDropTarget`). The tiles
// show where it would go under the pointer or finger (`TileDropOverlay`:
// the half a split would give it, or the whole tile, with a label saying
// what letting go does), and letting go there splits, swaps or replaces
// (`AppModel.drop`). Esc lets go of it on the Mac without dropping. Every
// drag has a menu way too: Open in New Tile, a tile's Split Right and
// Split Down, Swap With and Move Beside.

/// A conversation being dragged onto the tiles, and where the tiles are.
@MainActor
@Observable
final class TileDrag {
    /// What's dragged; nil while nothing is.
    private(set) var bufferID: BufferID?
    /// The pointer, in the window's coordinates (SwiftUI's global space).
    private(set) var location: CGPoint = .zero

    /// The tiles' area in the window, and where its tiles are in it, as
    /// `TileArea` lays them out. Observed, so the drop zone follows a
    /// layout that changes under a pointer that doesn't move; only
    /// `TileDropOverlay` reads them in a body, and only while something
    /// is dragged, so a window resize with no drag redraws nothing more.
    var areaFrame: CGRect = .zero
    var geometry: TileGeometry?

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
    func end(in app: AppModel) -> (tile: TileID, drop: TileDrop)? {
        defer { cancel() }
        return target(at: location, in: app)
    }

    func cancel() {
        bufferID = nil
        removeEscapeMonitor()
    }

    /// The tile under `location` (in the window), and what a drop there
    /// does: nil where it does nothing, or where its tiles don't offer one
    /// (`TileDropZone.offers`, while they're parked).
    func target(at location: CGPoint, in app: AppModel) -> (tile: TileID, drop: TileDrop)? {
        guard let geometry, areaFrame.contains(location) else { return nil }
        let point = CGPoint(x: location.x - areaFrame.minX, y: location.y - areaFrame.minY)
        guard let tile = geometry.tile(at: point), let frame = geometry.tiles[tile],
              let drop = TileDropZone.drop(at: point, in: frame),
              TileDropZone.offers(drop, tilesParked: app.tileCount > 0 && !app.tilesOnScreen,
                                  draggingTiled: bufferID.map { app.isTiled($0) } ?? false)
        else { return nil }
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
    /// `onTearOff` stops the row's own reordering. Only while tiling is on.
    /// On an iPad, the row is dragged with the system's drag and drop
    /// instead: touched, held and moved.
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
    #if os(iOS)
    @Environment(\.theme) private var theme
    #endif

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
                        guard uiState.tileDrag.isDragging, let target = uiState.tileDrag.end(in: app) else { return }
                        app.drop(buffer, on: target.tile, at: target.drop)
                        uiState.focusInput(tile: app.activeTileID)
                    }
            )
        } else {
            content
        }
        #else
        if TilingFeature.isEnabled, app.tileLimit > 1 {
            // Its name, as the Mac shows it at the pointer.
            content.draggable(TileDragItem.lifting(buffer.id)) {
                DragGhost(bufferID: buffer.id)
                    .environment(app)
                    .environment(\.theme, theme)
            }
        } else {
            content
        }
        #endif
    }
}

#if os(iOS)
/// A conversation dragged with the system's drag and drop (iPad), from a
/// sidebar row or a tab onto the tiles. Only within Vela: no other app
/// sees it, and it's no text for a message box.
nonisolated struct TileDragItem: Codable, Transferable {
    let bufferID: BufferID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .velaConversation)
            .visibility(.ownProcess)
    }

    /// The conversation lifted last, for the drop zones while it's dragged
    /// over the tiles of any of Vela's windows: what's dragged can only be
    /// read once it's let go.
    @MainActor static var lifted: BufferID?

    /// The item for `id`, as it's lifted (called as the drag starts).
    @MainActor static func lifting(_ id: BufferID) -> TileDragItem {
        lifted = id
        return TileDragItem(bufferID: id)
    }
}

extension UTType {
    /// A conversation dragged onto the tiles (`TileDragItem`), declared in
    /// the app's Info.plist.
    nonisolated static let velaConversation = UTType(exportedAs: "io.github.r3volution11.vela.conversation")
}

/// The tiles as the system's drop target (iPad): the drop zones follow
/// the finger (`TileDrag`, `TileDropOverlay`), and letting go splits,
/// swaps or replaces, as the Mac's tear-off does.
struct TileDropTarget: DropDelegate {
    let app: AppModel
    let uiState: UIState

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.velaConversation])
    }

    func dropEntered(info: DropInfo) {
        guard let id = TileDragItem.lifted else { return }
        uiState.tileDrag.begin(id, at: global(info.location))
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let drag = uiState.tileDrag
        if !drag.isDragging, let id = TileDragItem.lifted { drag.begin(id, at: global(info.location)) }
        drag.move(to: global(info.location))
        return DropProposal(operation: drag.target(at: global(info.location), in: app) == nil ? .forbidden : .move)
    }

    func dropExited(info: DropInfo) {
        uiState.tileDrag.cancel()
    }

    func performDrop(info: DropInfo) -> Bool {
        let drag = uiState.tileDrag
        let target = drag.target(at: global(info.location), in: app)
        drag.cancel()
        TileDragItem.lifted = nil
        guard let target, let provider = info.itemProviders(for: [.velaConversation]).first else { return false }
        // What was dragged, read now it's let go: the conversation itself,
        // whichever window it came from.
        _ = provider.loadTransferable(type: TileDragItem.self) { [app, uiState] result in
            guard case .success(let item) = result else { return }
            Task { @MainActor in
                guard let buffer = app.session(for: item.bufferID.networkID)?.buffer(id: item.bufferID) else { return }
                app.drop(buffer, on: target.tile, at: target.drop)
                uiState.focusInput(tile: app.activeTileID)
            }
        }
        return true
    }

    /// `location` is in the tiles' area; the drag's is in the window.
    private func global(_ location: CGPoint) -> CGPoint {
        let area = uiState.tileDrag.areaFrame
        return CGPoint(x: location.x + area.minX, y: location.y + area.minY)
    }
}
#endif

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
                    if let target = drag.target(at: drag.location, in: app), let geometry = drag.geometry, let frame = geometry.tiles[target.tile] {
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
                    #if os(macOS)
                    // On an iPad, the system shows it under the finger.
                    DragGhost(bufferID: id)
                        .offset(x: drag.location.x - origin.x - 12, y: drag.location.y - origin.y - 10)
                    #endif
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// "Split Right" (on iPhone, "Split"), with a glyph of the split, on the
/// drop zone.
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
