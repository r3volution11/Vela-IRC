// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore
import VelaTheme

/// The line between two tiles (or, with space between tiles, the gap):
/// drag it to share the room between them differently.
///
/// It works as `PaneDivider` does, on either axis and in shares of the
/// split rather than points. Under the pointer it shows a handle and the
/// pointer turns to resize. While it's dragged the tiles move with it as
/// they're drawn (`TileDragTransform`), saved when the pointer rests and
/// when it's let go; or, with "Show a line" (`navigation.tileDividerDrag`),
/// a line shows where it would go (`TileResizePreview`), and the
/// tiles take their new sizes when it's let go (`TileLiveFractions`). It
/// stops where each side is as small as the layout keeps it (`TileFit`),
/// so a drag never folds the tiles, and letting go never moves them.
///
/// Its pointer is the system's two-way arrow for a divider, or, where one
/// side is as small as it may be, a one-way arrow pointing the way it can
/// still go, as a split view's is (`TileDividerPointer`).
///
/// On iPad it looks the same, a line, and takes a finger 20 points across
/// it rather than the pointer's 8; the handle shows as soon as a finger is
/// on it, before it moves.
///
/// VoiceOver hears a slider, "Divider between #vela and #swift", at the
/// percentage of the split before it; a swipe up or down moves it 5%.
/// With keyboard navigation on, Tab reaches it and the arrow keys along
/// its axis move it.
struct TileDivider: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let divider: TileGeometry.Divider
    /// The space between tiles (`navigation.tileGap`); 0 for a hairline.
    let gap: CGFloat
    /// The conversations on either side, for VoiceOver.
    let names: (before: String, after: String)
    /// The smallest shares the sides beside it may have: what the layout
    /// keeps them at (`TileFit.minimumFractions`), so a drag stops where
    /// letting go would leave it.
    let minimumFractions: (before: Double, after: Double)
    @Binding var liveFractions: [[Int]: [Double]]
    /// The new shares, and the smallest share, to save.
    let onCommit: (_ fractions: [Double], _ minimum: Double) -> Void

    @State private var dragStart: [Double]?
    @State private var hovering = false
    /// A finger (or the pointer's button) is down on it, moved or not.
    @State private var pressed = false
    @FocusState private var isFocused: Bool
    #if os(macOS)
    @State private var pointer = TileDividerPointer()
    #endif

    /// The share each arrow key or VoiceOver swipe moves it.
    nonisolated static let step: Double = 0.05

    private var isHorizontal: Bool { divider.axis == .horizontal }
    /// How wide its target is across the line: a pointer's on the Mac, a
    /// finger's on iPad.
    private var target: CGFloat {
        #if os(macOS)
        max(8, gap + 4)
        #else
        max(20, gap + 8)
        #endif
    }
    /// Where its drag starts: on iPad at the touch, so the handle shows
    /// while the finger rests.
    #if os(macOS)
    private static let minimumDistance: CGFloat = 1
    #else
    private static let minimumDistance: CGFloat = 0
    #endif

    /// On iPad, the divider across the whole of the tiles is over those
    /// inside them, where their fingers' targets cross its own.
    private var zIndex: Double {
        #if os(macOS)
        1
        #else
        divider.path.isEmpty ? 2 : 1
        #endif
    }

    /// The smallest share saved with new shares: both sides already have
    /// theirs, so it moves neither.
    private var minimumShare: Double { min(minimumFractions.before, minimumFractions.after) }
    private var fractions: [Double] { liveFractions[divider.path] ?? divider.fractions }

    /// The ways it can move from `fractions`.
    private func directions(_ fractions: [Double]) -> TileDividerDirections {
        TileFit.directions(of: fractions, divider: divider.index, length: divider.length, minimums: minimumFractions)
    }

    /// Where it is, as a share of its split: the shares before it, added.
    private var position: Double {
        fractions.prefix(divider.index + 1).reduce(0, +)
    }

    var body: some View {
        let showsHandle = hovering || pressed || dragStart != nil || isFocused
        ZStack {
            if gap == 0 {
                Rectangle().fill(theme[ThemeKey.paneDivider])
            } else {
                Color.clear
            }
            if showsHandle {
                Capsule()
                    .fill(isFocused ? theme[ThemeKey.focusBorder] : theme[ThemeKey.titleBarSecondaryForeground].opacity(0.85))
                    .frame(
                        width: isHorizontal ? ContrastStrength.lineWidth(4, increasesContrast: increasesContrast) : nil,
                        height: isHorizontal ? nil : ContrastStrength.lineWidth(4, increasesContrast: increasesContrast)
                    )
                    .padding(isHorizontal ? .vertical : .horizontal, 6)
                    .allowsHitTesting(false)
            }
        }
        // While the tiles move with a drag, drawn where it'd go instead.
        .hiddenWhileTransformDragging()
        .overlay {
            // A wider target than the line, for the pointer.
            Color.clear
                .frame(width: isHorizontal ? target : nil, height: isHorizontal ? nil : target)
                .contentShape(Rectangle())
                #if os(macOS)
                .pointerStyle(TileDividerPointer.style(for: directions(divider.fractions), isHorizontal: isHorizontal))
                #endif
                .onHover { hovering = $0 }
                .gesture(
                    DragGesture(minimumDistance: Self.minimumDistance, coordinateSpace: .global)
                        .onChanged { value in
                            if !pressed { pressed = true }
                            // On iPad it starts at the touch, for the handle;
                            // it moves from a point.
                            guard dragStart != nil || abs(value.translation.width) + abs(value.translation.height) >= 1 else { return }
                            let start = dragStart ?? divider.fractions
                            if dragStart == nil {
                                dragStart = start
                                #if os(macOS)
                                pointer.began(directions(start))
                                #endif
                            }
                            let delta = isHorizontal ? value.translation.width : value.translation.height
                            let moved = TileFit.dragged(
                                start, divider: divider.index, by: delta, length: divider.length, minimums: minimumFractions
                            )
                            liveFractions[divider.path] = moved
                            #if os(macOS)
                            pointer.dragged(to: directions(moved), isHorizontal: isHorizontal)
                            #endif
                        }
                        .onEnded { _ in
                            pressed = false
                            if let fractions = liveFractions[divider.path] { onCommit(fractions, minimumShare) }
                            liveFractions[divider.path] = nil
                            dragStart = nil
                            #if os(macOS)
                            pointer.ended()
                            #endif
                        }
                )
        }
        .zIndex(zIndex)
        .focusable(interactions: .activate)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: isHorizontal ? [.leftArrow, .rightArrow] : [.upArrow, .downArrow]) { press in
            step(later: press.key == .rightArrow || press.key == .downArrow)
            return .handled
        }
        .accessibilityRepresentation {
            Slider(
                value: Binding(
                    get: { position * 100 },
                    set: { new in if abs(new - position * 100) > 0.5 { step(later: new > position * 100) } }
                ),
                in: 0...100,
                step: Self.step * 100
            ) {
                Text("Divider between \(names.before) and \(names.after)")
            }
        }
        .accessibilityValue("\(Int((position * 100).rounded())) percent")
        // Where it's drawn while the tiles move with a drag.
        .tileDividerDragShape(divider, target: target)
        .helpUnlessHeld("Drag to resize \(names.before) and \(names.after)")
    }

    /// Moves it a `step` toward the end of its split (right or down), or
    /// back, and saves at once.
    private func step(later: Bool) {
        let points = CGFloat(Self.step) * divider.length * (later ? 1 : -1)
        let new = TileFit.dragged(divider.fractions, divider: divider.index, by: points, length: divider.length, minimums: minimumFractions)
        if new != divider.fractions { onCommit(new, minimumShare) }
    }
}

#if os(macOS)
/// A divider's pointer: the system's two-way arrow for a divider, or, at
/// a limit, a one-way arrow pointing the way it can still move, as a split
/// view shows (with no room either way, the two-way one). On hover it
/// follows the saved shares (`style(for:isHorizontal:)`). During a drag
/// the pointer soon leaves the divider's target, which stays where it's
/// laid out, so the arrow is set as the drag reaches a limit or leaves it.
@MainActor
final class TileDividerPointer {
    /// The ways the arrow shows during a drag.
    private var shown: TileDividerDirections?

    static func style(for directions: TileDividerDirections, isHorizontal: Bool) -> PointerStyle {
        let start = directions.contains(.towardStart)
        let end = directions.contains(.towardEnd)
        if isHorizontal {
            return start == end ? .columnResize : .columnResize(directions: start ? .leading : .trailing)
        }
        return start == end ? .rowResize : .rowResize(directions: start ? .up : .down)
    }

    static func cursor(for directions: TileDividerDirections, isHorizontal: Bool) -> NSCursor {
        let start = directions.contains(.towardStart)
        let end = directions.contains(.towardEnd)
        if isHorizontal {
            return start == end ? .columnResize : .columnResize(directions: start ? .left : .right)
        }
        return start == end ? .rowResize : .rowResize(directions: start ? .up : .down)
    }

    func began(_ directions: TileDividerDirections) {
        shown = directions
    }

    func dragged(to directions: TileDividerDirections, isHorizontal: Bool) {
        guard directions != shown else { return }
        shown = directions
        Self.cursor(for: directions, isHorizontal: isHorizontal).set()
    }

    func ended() {
        shown = nil
    }
}
#endif
