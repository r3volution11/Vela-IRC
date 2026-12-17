// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import Observation
import SwiftUI

/// Hover held still while a divider between tiles is dragged: from the
/// drag's start until it's let go and the pointer then moves. Rows (and
/// the media in them) the pointer passes over meanwhile don't show their
/// hover toolbar, highlight or controls, and a row that was showing them
/// puts them out; tooltips under the pointer wait too.
///
/// A row's hover goes through ``hovered(_:id:apply:)`` from its `onHover`
/// action, so no row's body reads ``isHolding``: only the few views that
/// change their tooltip with it do (`helpUnlessHeld`).
@MainActor
@Observable
final class HoverHold {
    static let shared = HoverHold()

    /// From a divider drag's start until the pointer moves after it's let
    /// go.
    private(set) var isHolding = false

    /// Views showing their hover now, by id: put out when a hold starts.
    @ObservationIgnored private var shown: [AnyHashable: (Bool) -> Void] = [:]
    /// Views the pointer is over that are waiting for the hold to end.
    @ObservationIgnored private var waiting: [AnyHashable: (Bool) -> Void] = [:]
    #if os(macOS)
    /// Watches the pointer, once a drag is let go, for its first move.
    @ObservationIgnored private var watch: Timer?
    #endif

    /// A divider drag started: whatever shows its hover puts it out.
    func dragStarted() {
        stopWatching()
        guard !isHolding else { return }
        isHolding = true
        for (id, apply) in shown {
            apply(false)
            // Still under the pointer, as far as hover goes: shown again
            // once the pointer moves, unless it leaves first.
            waiting[id] = apply
        }
        shown = [:]
    }

    /// The drag was let go: held until the pointer moves (a release changes
    /// nothing under a pointer that stays put).
    func dragEnded() {
        guard isHolding else { return }
        #if os(macOS)
        let start = NSEvent.mouseLocation
        let timer = Timer(timeInterval: 0.05, repeats: true) { _ in
            MainActor.assumeIsolated {
                let now = NSEvent.mouseLocation
                if abs(now.x - start.x) >= 1 || abs(now.y - start.y) >= 1 { HoverHold.shared.end() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
        #else
        end()
        #endif
    }

    /// The hold is over: what the pointer is over shows its hover.
    func end() {
        stopWatching()
        guard isHolding else { return }
        isHolding = false
        let ready = waiting
        waiting = [:]
        for (id, apply) in ready {
            shown[id] = apply
            apply(true)
        }
    }

    /// A view's hover changed: true if it's held (`apply` runs when the
    /// hold ends, unless the pointer leaves first); false to go on and
    /// apply it now. Leaving always applies.
    func hovered(_ hovering: Bool, id: AnyHashable, apply: @escaping (Bool) -> Void) -> Bool {
        guard hovering else {
            waiting[id] = nil
            shown[id] = nil
            return false
        }
        if isHolding {
            waiting[id] = apply
            return true
        }
        shown[id] = apply
        return false
    }

    private func stopWatching() {
        #if os(macOS)
        watch?.invalidate()
        watch = nil
        #endif
    }
}

extension View {
    /// `onHover`, held while a divider is dragged (``HoverHold``): for a
    /// view's own hover look (a GIF's pause button, a card's highlight).
    func onHoverUnlessHeld(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(HeldHover(action: action))
    }

    /// `help`, but none while a divider is dragged and until the pointer
    /// moves after (``HoverHold``). Reads the hold: for the few views
    /// that can sit under the pointer when a drag ends, not every row.
    func helpUnlessHeld(_ text: String) -> some View {
        modifier(HeldHelp(text: text))
    }
}

private struct HeldHover: ViewModifier {
    let action: (Bool) -> Void
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content.onHover { hovering in
            if !HoverHold.shared.hovered(hovering, id: id, apply: action) { action(hovering) }
        }
    }
}

private struct HeldHelp: ViewModifier {
    let text: String

    func body(content: Content) -> some View {
        content.help(HoverHold.shared.isHolding ? "" : text)
    }
}
