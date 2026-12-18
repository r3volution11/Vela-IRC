// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore

// An iPhone's two stacked tiles with the on-screen keyboard up: the tile
// you're typing in grows, and the other folds to its header (an empty one
// hides), a button that switches to it with the keyboard staying up
// (`TileFit.keyboardFold`). In landscape the two stay side by side.

/// Each tile's folding, on iPhone (`TilingFeature.tilesFollowShape`;
/// nothing elsewhere). Folded, the tile keeps the height it had at rest,
/// laid out as before and clipped to its strip (`TileFoldFrame`), so its
/// list isn't laid out again and keeps its place; its header is one
/// button. The same structure whether or not it's folded, so nothing is
/// made anew.
struct TileKeyboardFold: ViewModifier {
    let tile: Tile
    let box: TileFoldBox
    /// It's the tile that folds while the keyboard is up (the one you
    /// aren't typing in, of two stacked).
    let mayFold: Bool
    /// Folded to its header now, as the keyboard's notification says: its
    /// button shows over it.
    let isFolded: Bool

    func body(content: Content) -> some View {
        if TilingFeature.tilesFollowShape {
            // Its button covers the strip; nothing under it is made
            // untouchable, which would take the keys from a message box
            // that has them (UIKit gives them back as it unfolds, the
            // keyboard going down and up again in a loop).
            TileFoldFrame(id: tile.id, box: box) { content }
                .clipShape(TileFoldClip(clips: mayFold))
                .overlay {
                    if isFolded, tile.bufferID != nil {
                        FoldedTileButton(tile: tile)
                    }
                }
        } else {
            content
        }
    }
}

/// The tile's own bounds while it may be folded; otherwise nothing is
/// clipped, so what reaches past the tile (the message box's suggestions)
/// still shows.
private struct TileFoldClip: Shape {
    var clips: Bool

    nonisolated func path(in bounds: CGRect) -> Path {
        Path(clips ? bounds : bounds.insetBy(dx: -10_000, dy: -10_000))
    }
}

/// A folded tile's header, as one button: a tap (VoiceOver's double-tap,
/// Space with Full Keyboard Access) switches to the tile, the other folding
/// in its place, and the keyboard stays up for its message box. VoiceOver
/// hears "#vela, folded, 2 unread, button", and what it does.
struct FoldedTileButton: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reducesMotion
    let tile: Tile

    var body: some View {
        Button {
            withAnimation(reducesMotion ? nil : .snappy(duration: 0.3)) {
                app.activateTile(tile.id)
            }
            uiState.focusInput(forTyping: true, tile: tile.id)
        } label: {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(TileNames.name(of: tile, in: app)), folded")
        .accessibilityValue(unread)
        .accessibilityHint("Switches to this tile, to type in it")
        .accessibilityIdentifier("folded-tile")
    }

    /// "1 mention, 3 unread": a folded tile's conversation isn't on screen,
    /// so what arrives there counts.
    private var unread: String {
        guard let id = tile.bufferID, let buffer = app.session(for: id.networkID)?.buffer(id: id) else { return "" }
        var parts: [String] = []
        if buffer.highlightCount > 0 { parts.append(buffer.highlightCount == 1 ? "1 mention" : "\(buffer.highlightCount) mentions") }
        if buffer.unreadCount > 0 { parts.append("\(buffer.unreadCount) unread") }
        return parts.joined(separator: ", ")
    }
}

/// Lays its tile out as tall as the tiles' layout says it was at rest
/// while it's folded (`TileFoldBox`), from its top; otherwise as tall as
/// it's given.
nonisolated struct TileFoldFrame: Layout {
    let id: TileID
    let box: TileFoldBox

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height = max(bounds.height, box.folded[id] ?? 0)
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
        }
    }
}

/// What an iPhone's tile layout keeps from one layout to the next for its
/// keyboard fold (`TileTreeLayout.Folding`): the tiles' height at rest,
/// with the keyboard down, and the height the folded tile keeps inside its
/// strip (`TileFoldFrame`). Written as the tiles are laid out and read by
/// their frames as they are, and by `TileArea`'s body after: all on the
/// main thread.
nonisolated final class TileFoldBox: @unchecked Sendable {
    private var resting = CGSize.zero
    /// The folded tile, and the height it keeps.
    var folded: [TileID: CGFloat] = [:]

    /// The tiles' height at rest, given an area of `size` now and whether
    /// the keyboard's notification says it's up (`keyboardIsUp`). The
    /// area at a new width, grown, or shrunk by no more than a hardware
    /// keyboard's bar is the new rest; shrunk by more, the on-screen
    /// keyboard took it (its notification comes after the first layout),
    /// and the rest is kept. While the keyboard is up, the rest is kept
    /// as it's swiped away, until it's gone.
    func rest(_ size: CGSize, keyboardIsUp: Bool) -> CGFloat {
        let drop = resting.height - size.height
        if size.width != resting.width || drop <= 0 || (!keyboardIsUp && drop <= PhoneKeyboard.foldingOverlap) {
            resting = size
        }
        return resting.height
    }

    /// The tiles' height at rest, at `width`.
    func restingHeight(width: CGFloat) -> CGFloat? {
        resting.width == width && resting.height > 0 ? resting.height : nil
    }
}

/// Each tile header's height, on iPhone: the strip its tile folds to.
struct TileHeaderHeight: ViewModifier {
    @Environment(UIState.self) private var uiState
    let tile: TileID

    func body(content: Content) -> some View {
        if TilingFeature.tilesFollowShape {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if uiState.tileHeaderHeights[tile] != height { uiState.tileHeaderHeights[tile] = height }
            }
        } else {
            content
        }
    }
}

/// The on-screen keyboard, as an iPhone's tiles see it.
nonisolated enum PhoneKeyboard {
    /// More than a hardware keyboard's bar reaches: the on-screen keyboard,
    /// which folds the tile you aren't typing in.
    static let foldingOverlap: CGFloat = 120
}

#if os(iOS)
extension PhoneKeyboard {
    /// How far the keyboard in `note` reaches into the window, above the
    /// home indicator's safe area: what SwiftUI takes off the tiles'
    /// height. 0 as it goes down or leaves the window.
    @MainActor
    static func overlap(for note: Notification) -> CGFloat {
        guard note.name != UIResponder.keyboardWillHideNotification,
              let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue, frame.height > 0,
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { return 0 }
        let local = window.convert(frame, from: window.screen.coordinateSpace)
        guard local.minY < window.bounds.maxY else { return 0 }
        return max(0, window.bounds.maxY - max(local.minY, window.bounds.minY) - window.safeAreaInsets.bottom)
    }
}
#endif
