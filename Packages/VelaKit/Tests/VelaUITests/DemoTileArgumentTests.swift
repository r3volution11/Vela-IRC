// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaCore
@testable import VelaUI

/// The demo's tiles, as the site's screenshots open them
/// (`website/scripts/screenshots.sh`): `--tile` for each, arranged, or laid
/// out split by split with `--tile-splits`.
@MainActor
struct DemoTileArgumentTests {
    /// #vela on the left, and #swift over #vela-offtopic on its right: the
    /// home page hero's three tiles.
    @Test func tileSplitsLayTheTilesOutAsSplitRightAndSplitDownWould() throws {
        let app = AppModel.demo()
        DemoArguments.applyTiles(from: [
            "Vela", "--demo", "--tile", "#vela", "--tile", "#swift", "--tile", "#vela-offtopic",
            "--tile-splits", "trailing,bottom", "--active-tile", "1",
        ], to: app)
        let vela = try #require(DemoArguments.buffer(named: "#vela", in: app))
        let swift = try #require(DemoArguments.buffer(named: "#swift", in: app))
        let offtopic = try #require(DemoArguments.buffer(named: "#vela-offtopic", in: app))
        let layout = try #require(app.tileGroup?.layout)
        guard case .split(let row) = layout.root else {
            Issue.record("one tile, not a split")
            return
        }
        #expect(row.axis == .horizontal)
        #expect(row.children.count == 2)
        #expect(row.children.first?.tiles.map(\.bufferID) == [vela.id], "#vela alone on the left")
        guard case .split(let column)? = row.children.last else {
            Issue.record("the right isn't split")
            return
        }
        #expect(column.axis == .vertical)
        #expect(column.children.flatMap(\.tiles).map(\.bufferID) == [swift.id, offtopic.id], "#swift over #vela-offtopic")
        #expect(layout.activeTile.bufferID == vela.id)
        #expect(app.selectedBufferID == vela.id)
    }

    /// Without `--tile-splits` the tiles are arranged, side by side for
    /// fewer than four; an arrangement named wins over splits given.
    @Test func otherwiseTheTilesAreArranged() throws {
        let tiles = ["Vela", "--demo", "--tile", "#vela", "--tile", "#swift", "--tile", "#vela-offtopic"]
        for arguments in [tiles, tiles + ["--tile-splits", "trailing,bottom", "--tile-arrangement", "sideBySide"]] {
            let app = AppModel.demo()
            DemoArguments.applyTiles(from: arguments, to: app)
            let layout = try #require(app.tileGroup?.layout)
            guard case .split(let row) = layout.root else {
                Issue.record("one tile, not a split")
                continue
            }
            #expect(row.axis == .horizontal)
            #expect(row.children.count == 3, "three side by side")
        }
    }
}
