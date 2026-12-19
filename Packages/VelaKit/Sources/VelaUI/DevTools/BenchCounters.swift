// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if VELA_BENCH

import Foundation
import SwiftUI

/// Counts for `SidebarAndTabsBenchmark`: how often the sidebar's rows and
/// the tabs are built and laid out. Only in a build made with
/// `-Xswiftc -DVELA_BENCH`, never in Vela or Vela Dev.
///
/// The bodies and the tab labels' layouts are counted where they run, one
/// addition each. The sidebar's names are counted by wrapping them in
/// `BenchCountingLayout`, which adds a layout to every row, so only a run
/// with `VELA_BENCH_COUNT=1` wraps them; a timing run leaves the rows as
/// they are.
nonisolated enum BenchCounters {
    nonisolated(unsafe) static var isCounting = ProcessInfo.processInfo.environment["VELA_BENCH_COUNT"] == "1"

    /// `SidebarBufferRow.body`.
    nonisolated(unsafe) static var sidebarRowBodies = 0
    /// Sizes asked of a sidebar row's name, and its placements.
    nonisolated(unsafe) static var sidebarNameSizings = 0
    nonisolated(unsafe) static var sidebarNamePlacements = 0
    /// `ChannelTab.body`.
    nonisolated(unsafe) static var channelTabBodies = 0
    /// `TabLabelLayout.sizeThatFits` and `placeSubviews`.
    nonisolated(unsafe) static var tabLabelSizings = 0
    nonisolated(unsafe) static var tabLabelPlacements = 0

    struct Snapshot: Equatable {
        var sidebarRowBodies = 0
        var sidebarNameSizings = 0
        var sidebarNamePlacements = 0
        var channelTabBodies = 0
        var tabLabelSizings = 0
        var tabLabelPlacements = 0

        static func - (lhs: Snapshot, rhs: Snapshot) -> Snapshot {
            Snapshot(
                sidebarRowBodies: lhs.sidebarRowBodies - rhs.sidebarRowBodies,
                sidebarNameSizings: lhs.sidebarNameSizings - rhs.sidebarNameSizings,
                sidebarNamePlacements: lhs.sidebarNamePlacements - rhs.sidebarNamePlacements,
                channelTabBodies: lhs.channelTabBodies - rhs.channelTabBodies,
                tabLabelSizings: lhs.tabLabelSizings - rhs.tabLabelSizings,
                tabLabelPlacements: lhs.tabLabelPlacements - rhs.tabLabelPlacements
            )
        }
    }

    static var snapshot: Snapshot {
        Snapshot(
            sidebarRowBodies: sidebarRowBodies,
            sidebarNameSizings: sidebarNameSizings,
            sidebarNamePlacements: sidebarNamePlacements,
            channelTabBodies: channelTabBodies,
            tabLabelSizings: tabLabelSizings,
            tabLabelPlacements: tabLabelPlacements
        )
    }
}

/// Passes its one subview's size through, counting what's asked of it.
nonisolated struct BenchCountingLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        BenchCounters.sidebarNameSizings += 1
        return subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        BenchCounters.sidebarNamePlacements += 1
        subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
}

extension View {
    /// The view, counted by `BenchCountingLayout` in a counting run.
    @ViewBuilder
    func benchCounted() -> some View {
        if BenchCounters.isCounting {
            BenchCountingLayout { self }
        } else {
            self
        }
    }
}

#endif
