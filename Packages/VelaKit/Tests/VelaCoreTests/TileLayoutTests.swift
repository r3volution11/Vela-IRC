// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore

/// Tile layouts as values: every operation, the rules each keeps, the
/// arrangements, and what's saved and read back.
@Suite("Tile layouts")
struct TileLayoutTests {
    private static let network = UUID()

    private func buffer(_ name: String) -> BufferID {
        BufferID(networkID: Self.network, foldedName: name)
    }

    private func tile(_ name: String?) -> Tile {
        Tile(bufferID: name.map(buffer))
    }

    /// The tiles' conversations, in reading order (empty tiles as "-").
    private func names(_ layout: TileLayout) -> [String] {
        layout.tiles.map { $0.bufferID?.foldedName ?? "-" }
    }

    private func isValid(_ layout: TileLayout, limit: Int? = nil) -> Bool {
        (try? layout.validate(limit: limit)) != nil
    }

    /// A row of `names`, side by side, the last one active.
    private func row(_ names: [String]) -> TileLayout {
        var layout = TileLayout(solo: tile(names[0]))
        for name in names.dropFirst() {
            let last = layout.tiles.last!.id
            #expect(layout.split(last, edge: .trailing, adding: tile(name), limit: 6) == true)
        }
        return layout
    }

    private func split(_ layout: TileLayout) -> TileSplit? {
        if case .split(let split) = layout.root { return split }
        return nil
    }

    // MARK: Splitting

    @Test func oneTileIsValid() {
        let solo = tile("#vela")
        let layout = TileLayout(solo: solo)
        #expect(isValid(layout, limit: 1))
        #expect(layout.count == 1)
        #expect(layout.activeTileID == solo.id)
        #expect(layout.activationOrder == [solo.id])
        #expect(layout.bufferIDs == [buffer("#vela")])
    }

    @Test func splittingPutsTheNewTileOnThatSideAndActivatesIt() {
        let first = tile("#a")
        var layout = TileLayout(solo: first)
        let right = tile("#b")
        #expect(layout.split(first.id, edge: .trailing, adding: right, limit: 6) == true)
        #expect(names(layout) == ["#a", "#b"])
        #expect(layout.activeTileID == right.id)
        #expect(layout.activationOrder == [right.id, first.id])
        #expect(split(layout)?.axis == .horizontal)
        #expect(split(layout)?.fractions == [0.5, 0.5])

        let left = tile("#c")
        #expect(layout.split(first.id, edge: .leading, adding: left, limit: 6) == true)
        #expect(names(layout) == ["#c", "#a", "#b"], "joins the row: no row inside a row")
        #expect(split(layout)?.fractions == [0.25, 0.25, 0.5], "the two share the tile's half")
        #expect(isValid(layout))
    }

    @Test func splittingTheOtherWayNestsASplit() throws {
        let first = tile("#a")
        var layout = TileLayout(solo: first)
        layout.split(first.id, edge: .trailing, adding: tile("#b"), limit: 6)
        let below = tile("#c")
        #expect(layout.split(first.id, edge: .bottom, adding: below, limit: 6) == true)
        #expect(names(layout) == ["#a", "#c", "#b"])
        let outer = try #require(split(layout))
        #expect(outer.axis == .horizontal)
        guard case .split(let inner) = outer.children[0] else {
            Issue.record("a column in the row")
            return
        }
        #expect(inner.axis == .vertical)
        #expect(inner.fractions == [0.5, 0.5])
        let above = tile("#d")
        #expect(layout.split(below.id, edge: .top, adding: above, limit: 6) == true)
        #expect(names(layout) == ["#a", "#d", "#c", "#b"])
        #expect(isValid(layout))
    }

    @Test func splittingStopsAtTheLimit() {
        var layout = row(["#a", "#b", "#c"])
        #expect(layout.split(layout.activeTileID, edge: .trailing, adding: tile("#d"), limit: 3) == false)
        #expect(layout.count == 3)
        #expect(layout.split(layout.activeTileID, edge: .bottom, adding: tile("#d"), limit: 1) == false)
        #expect(isValid(layout, limit: 3))
    }

    @Test func aConversationGoesInOneTileOnly() {
        var layout = row(["#a", "#b"])
        #expect(layout.split(layout.activeTileID, edge: .trailing, adding: tile("#a"), limit: 6) == false)
        #expect(layout.show(buffer("#a"), in: layout.activeTileID) == false)
        #expect(names(layout) == ["#a", "#b"])
        // Empty tiles are fine, any number of them.
        #expect(layout.split(layout.activeTileID, edge: .trailing, adding: tile(nil), limit: 6) == true)
        #expect(layout.split(layout.activeTileID, edge: .trailing, adding: tile(nil), limit: 6) == true)
        #expect(names(layout) == ["#a", "#b", "-", "-"])
        #expect(isValid(layout))
    }

    @Test func showingReplacesATilesConversation() {
        var layout = row(["#a", "#b"])
        let active = layout.activeTileID
        #expect(layout.show(buffer("#c"), in: active) == true)
        #expect(names(layout) == ["#a", "#c"])
        #expect(layout.activeTileID == active, "the tile stays")
        #expect(layout.show(nil, in: active) == true)
        #expect(names(layout) == ["#a", "-"])
        #expect(layout.show(buffer("#d"), in: TileID()) == false)
    }

    // MARK: Removing and putting back

    @Test func removingGivesTheRoomBackAndActivatesTheOneBefore() throws {
        var layout = row(["#a", "#b", "#c"])
        let ids = layout.tiles.map(\.id)
        layout.activate(ids[0])
        layout.activate(ids[2])
        let removed1 = layout.remove(ids[2])
        let reinsertion = try #require(removed1)
        #expect(names(layout) == ["#a", "#b"])
        #expect(layout.activeTileID == ids[0], "the tile active before it")
        // [½, ¼, ¼] less the last quarter: the rest keep their proportions.
        let fractions = try #require(split(layout)?.fractions)
        #expect(abs(fractions[0] - 2.0 / 3) < 1e-9 && abs(fractions[1] - 1.0 / 3) < 1e-9)
        #expect(reinsertion.wasActive)
        #expect(isValid(layout))
    }

    @Test func theLastTileStays() {
        var layout = TileLayout(solo: tile("#a"))
        #expect(layout.remove(layout.activeTileID) == nil)
        #expect(layout.count == 1)
    }

    @Test func removingFromTwoCollapsesTheSplit() throws {
        var layout = row(["#a", "#b"])
        let ids = layout.tiles.map(\.id)
        let removed2 = layout.remove(ids[1])
        _ = try #require(removed2)
        #expect(layout.root == .tile(layout.tiles[0]))
        #expect(isValid(layout))
    }

    @Test func removingAColumnsLastButOneFlattensIntoTheRow() throws {
        // [#a | (#b / #c) | #d]: removing #c leaves #b in the row.
        var layout = row(["#a", "#b", "#d"])
        let b = layout.tiles[1].id
        layout.split(b, edge: .bottom, adding: tile("#c"), limit: 6)
        let c = layout.activeTileID
        let removed3 = layout.remove(c)
        _ = try #require(removed3)
        #expect(names(layout) == ["#a", "#b", "#d"])
        #expect(split(layout)?.axis == .horizontal)
        #expect(split(layout)?.children.count == 3)
        #expect(isValid(layout))
    }

    @Test func reinsertingPutsATileBackExactly() throws {
        for count in 2...6 {
            for index in 0..<count {
                var layout = row((0..<count).map { "#\($0)" })
                layout.setFractions((1...count).map(Double.init), at: [])
                let before = layout
                let id = layout.tiles[index].id
                let removed4 = layout.remove(id)
                let reinsertion = try #require(removed4)
                #expect(layout.reinsert(reinsertion, limit: 6) == true)
                #expect(names(layout) == names(before), "\(index) of \(count)")
                let fractions = try #require(split(layout)?.fractions)
                let expected = try #require(split(before)?.fractions)
                #expect(zip(fractions, expected).allSatisfy { abs($0 - $1) < 1e-9 }, "\(index) of \(count)")
                #expect(isValid(layout))
            }
        }
    }

    @Test func reinsertingBesideASplitNeighbor() throws {
        // [(#a / #b) | #c]: #c's neighbor is the column.
        var layout = row(["#a", "#c"])
        let a = layout.tiles[0].id
        layout.split(a, edge: .bottom, adding: tile("#b"), limit: 6)
        let before = layout
        let c = layout.tiles[2].id
        let removed5 = layout.remove(c)
        let reinsertion = try #require(removed5)
        #expect(names(layout) == ["#a", "#b"])
        #expect(layout.reinsert(reinsertion, limit: 6) == true)
        #expect(layout.root == before.root)
        #expect(isValid(layout))
    }

    @Test func reinsertingAfterTheNeighborWentFallsBackToTheActiveTile() throws {
        var layout = row(["#a", "#b", "#c"])
        let ids = layout.tiles.map(\.id)
        let removed6 = layout.remove(ids[1])
        let reinsertion = try #require(removed6)
        let removed7 = layout.remove(ids[0])
        _ = try #require(removed7)
        #expect(layout.reinsert(reinsertion, limit: 6) == true)
        #expect(names(layout).sorted() == ["#b", "#c"])
        #expect(isValid(layout))
    }

    @Test func reinsertingRespectsTheRules() throws {
        var layout = row(["#a", "#b", "#c"])
        let removed8 = layout.remove(layout.tiles[0].id)
        let reinsertion = try #require(removed8)
        #expect(layout.reinsert(reinsertion, limit: 2) == false, "at the limit")
        #expect(layout.show(buffer("#a"), in: layout.tiles[0].id) == true)
        #expect(layout.reinsert(reinsertion, limit: 6) == false, "its conversation is in another tile")
        #expect(names(layout) == ["#a", "#c"])
    }

    // MARK: Moving

    @Test func swappingKeepsEachTilesIdentity() {
        var layout = row(["#a", "#b", "#c"])
        let ids = layout.tiles.map(\.id)
        #expect(layout.swap(ids[0], ids[2]) == true)
        #expect(names(layout) == ["#c", "#b", "#a"])
        #expect(layout.tiles.map(\.id) == [ids[2], ids[1], ids[0]])
        #expect(layout.swap(ids[0], ids[0]) == false)
        #expect(isValid(layout))
    }

    @Test func movingATileToAnotherTilesEdge() throws {
        var layout = row(["#a", "#b", "#c"])
        let ids = layout.tiles.map(\.id)
        #expect(layout.move(ids[0], to: .bottom, of: ids[2]) == true)
        #expect(names(layout) == ["#b", "#c", "#a"])
        let outer = try #require(split(layout))
        #expect(outer.axis == .horizontal)
        #expect(outer.children.count == 2)
        #expect(layout.tile(ids[0]) != nil, "the same tile")
        #expect(layout.move(ids[1], to: .top, of: ids[1]) == false)
        #expect(isValid(layout))
    }

    // MARK: Sizes

    @Test func fractionsAddUpToOneAndKeepTheMinimum() throws {
        var layout = row(["#a", "#b", "#c"])
        #expect(layout.setFractions([2, 1, 1], at: []) == true)
        #expect(split(layout)?.fractions == [0.5, 0.25, 0.25])
        #expect(layout.setFractions([0.98, 0.01, 0.01], at: [], minimum: 0.2) == true)
        let fractions = try #require(split(layout)?.fractions)
        #expect(abs(fractions.reduce(0, +) - 1) < 1e-9)
        #expect(fractions.allSatisfy { $0 >= 0.2 - 1e-9 })
        #expect(abs(fractions[0] - 0.6) < 1e-9)
        // No room for every minimum: equal shares.
        #expect(layout.setFractions([1, 1, 1], at: [], minimum: 0.5) == true)
        let third = 1.0 / 3
        #expect(split(layout)?.fractions == [third, third, third])
        // Wrong count, a zero, or no split there.
        #expect(layout.setFractions([1, 1], at: []) == false)
        #expect(layout.setFractions([1, 0, 1], at: []) == false)
        #expect(layout.setFractions([1, 1], at: [0]) == false)
        #expect(isValid(layout))
    }

    // MARK: Arrangements

    @Test(arguments: 2...6)
    func arrangementsLayEveryTileOutEqually(count: Int) throws {
        let names = (0..<count).map { "#\($0)" }
        var layout = row(names)
        let ids = layout.tiles.map(\.id)
        let active = layout.activeTileID
        // Nested first, so the arrangement has something to undo.
        layout.split(ids[0], edge: .bottom, adding: tile("#x"), limit: 7)
        layout.remove(layout.activeTileID)
        layout.activate(active)

        layout.arrange(.stacked)
        var outer = try #require(split(layout))
        #expect(outer.axis == .vertical)
        #expect(outer.children.count == count)
        #expect(outer.fractions.allSatisfy { abs($0 - 1 / Double(count)) < 1e-9 })
        #expect(self.names(layout) == names, "reading order kept")

        layout.arrange(.sideBySide)
        outer = try #require(split(layout))
        #expect(outer.axis == .horizontal)
        #expect(outer.children.count == count)

        layout.arrange(.grid)
        #expect(self.names(layout) == names)
        #expect(layout.tiles.map(\.id) == ids, "the same tiles")
        #expect(layout.activeTileID == active)
        #expect(isValid(layout, limit: 6))
        let columns = Int(Double(count).squareRoot().rounded(.up))
        let rows = (count + columns - 1) / columns
        if rows == 1 {
            #expect(split(layout)?.axis == .horizontal)
            #expect(split(layout)?.children.count == count)
        } else {
            outer = try #require(split(layout))
            #expect(outer.axis == .vertical)
            #expect(outer.children.count == rows)
            for (index, child) in outer.children.enumerated() {
                let inRow = index == rows - 1 ? count - columns * (rows - 1) : columns
                if inRow == 1 {
                    guard case .tile = child else {
                        Issue.record("a lone tile in the last row stretches")
                        continue
                    }
                } else {
                    guard case .split(let row) = child else {
                        Issue.record("a row")
                        continue
                    }
                    #expect(row.axis == .horizontal)
                    #expect(row.children.count == inRow, "the last row's tiles stretch")
                    #expect(row.fractions.allSatisfy { abs($0 - 1 / Double(inRow)) < 1e-9 })
                }
            }
        }
    }

    @Test func gridShapes() {
        func shape(_ count: Int) -> [Int] {
            var layout = row((0..<count).map { "#\($0)" })
            layout.arrange(.grid)
            guard case .split(let outer) = layout.root else { return [1] }
            if outer.axis == .horizontal { return [outer.children.count] }
            return outer.children.map { $0.tiles.count }
        }
        #expect(shape(2) == [2])
        #expect(shape(3) == [2, 1])
        #expect(shape(4) == [2, 2])
        #expect(shape(5) == [3, 2])
        #expect(shape(6) == [3, 3])
    }

    // MARK: Activating, adjacent, pruning

    @Test func activatingAndGoingRound() {
        var layout = row(["#a", "#b", "#c"])
        let ids = layout.tiles.map(\.id)
        #expect(layout.activate(ids[1]) == true)
        #expect(layout.activationOrder.first == ids[1])
        #expect(layout.activate(TileID()) == false)
        #expect(layout.adjacent(to: ids[2], forward: true) == ids[0])
        #expect(layout.adjacent(to: ids[0], forward: false) == ids[2])
        #expect(layout.adjacent(to: ids[0], forward: true) == ids[1])
        #expect(TileLayout(solo: tile("#a")).adjacent(to: ids[0], forward: true) == nil)
    }

    @Test func pruningTakesOutGoneConversations() {
        var layout = row(["#a", "#b", "#c"])
        let removed = layout.prune { $0.foldedName != "#b" }
        #expect(removed.count == 1)
        #expect(names(layout) == ["#a", "#c"])
        layout.prune { _ in false }
        #expect(names(layout) == ["-"], "one tile stays, empty")
        #expect(isValid(layout))
    }

    @Test func trimmingDropsTheTilesActiveLongestAgo() {
        var layout = row(["#a", "#b", "#c", "#d"])
        let ids = layout.tiles.map(\.id)
        layout.activate(ids[0])
        layout.trim(to: 2)
        #expect(names(layout) == ["#a", "#d"])
        #expect(isValid(layout, limit: 2))
    }

    // MARK: The rules

    @Test func validationCatchesEveryBrokenRule() {
        let a = tile("#a")
        let b = tile("#b")
        func layout(_ root: TileNode, active: TileID? = nil, order: [TileID]? = nil) -> TileLayout {
            let ids = root.tiles.map(\.id)
            return TileLayout(root: root, activeTileID: active ?? ids[0], activationOrder: order ?? ids)
        }
        func problem(_ layout: TileLayout, limit: Int? = nil) -> TileLayout.Problem? {
            do {
                try layout.validate(limit: limit)
                return nil
            } catch {
                return error
            }
        }
        let good = layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a), .tile(b)])))
        #expect(problem(good) == nil)
        #expect(problem(good, limit: 1) == .overLimit)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a), .tile(a)])))) == .repeatedTile)
        let sameBuffer = Tile(bufferID: a.bufferID)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a), .tile(sameBuffer)])))) == .repeatedConversation)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a)])))) == .splitWithOneChild)
        let nested = TileNode.split(TileSplit(axis: .horizontal, equal: [.tile(b), .tile(tile("#c"))]))
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a), nested])))) == .sameAxisNested)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, children: [.tile(a), .tile(b)], fractions: [0.5, 0.6])))) == .badFractions)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, children: [.tile(a), .tile(b)], fractions: [1, 0])))) == .badFractions)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, children: [.tile(a), .tile(b)], fractions: [1])))) == .badFractions)
        #expect(problem(layout(.tile(a), active: b.id)) == .badActivation)
        #expect(problem(layout(.tile(a), order: [a.id, b.id])) == .badActivation)
        #expect(problem(layout(.split(TileSplit(axis: .horizontal, equal: [.tile(a), .tile(b)])), active: a.id, order: [b.id, a.id])) == .badActivation)
    }

    @Test func randomOperationsKeepTheRules() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            var layout = TileLayout(solo: tile("#0"))
            var next = 1
            for _ in 0..<40 {
                let ids = layout.tiles.map(\.id)
                let pick = ids.randomElement(using: &rng)!
                switch Int.random(in: 0..<8, using: &rng) {
                case 0, 1:
                    layout.split(pick, edge: TileEdge.allCases.randomElement(using: &rng)!, adding: tile("#\(next)"), limit: 6)
                    next += 1
                case 2:
                    if let reinsertion = layout.remove(pick), Bool.random(using: &rng) { layout.reinsert(reinsertion, limit: 6) }
                case 3: layout.swap(pick, ids.randomElement(using: &rng)!)
                case 4: layout.move(pick, to: TileEdge.allCases.randomElement(using: &rng)!, of: ids.randomElement(using: &rng)!)
                case 5: layout.arrange(TileArrangement.allCases.randomElement(using: &rng)!)
                case 6: layout.activate(pick)
                default:
                    if case .split(let split) = layout.root {
                        layout.setFractions(split.fractions.map { _ in Double.random(in: 0.01...1, using: &rng) }, at: [], minimum: 0.1)
                    }
                }
                #expect(isValid(layout, limit: 6))
                if !isValid(layout, limit: 6) { return }
            }
        }
    }

    // MARK: Saving

    @Test func roundTripsThroughJSON() throws {
        var layout = row(["#a", "#b", "#c"])
        layout.split(layout.tiles[0].id, edge: .bottom, adding: tile(nil), limit: 6)
        layout.setFractions([3, 1], at: [0])
        let group = TileGroup(layout: layout, isShown: false)
        let json = try #require(TileRecord(group: group).encoded())
        let read = try #require(TileRecord.decode(json))
        #expect(read.group == group)
        #expect(read.version == TileRecord.currentVersion)
    }

    @Test func badJSONIsNotRead() throws {
        #expect(TileRecord.decode("") == nil)
        #expect(TileRecord.decode("{") == nil)
        #expect(TileRecord.decode(#"{"version":1}"#) == nil)
        let layout = row(["#a", "#b"])
        let good = try #require(TileRecord(group: TileGroup(layout: layout)).encoded())
        #expect(TileRecord.decode(good) != nil)
        // Another version.
        #expect(TileRecord.decode(good.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)) == nil)
        // A rule broken: the same conversation twice.
        let twice = good.replacingOccurrences(of: "#b", with: "#a")
        #expect(twice != good)
        #expect(TileRecord.decode(twice) == nil)
        // Fractions that don't add up.
        let fractions = good.replacingOccurrences(of: "0.5", with: "0.7")
        #expect(fractions != good)
        #expect(TileRecord.decode(fractions) == nil)
        // A node that's neither a tile nor a split.
        #expect(TileRecord.decode(good.replacingOccurrences(of: #""split":"#, with: #""other":"#)) == nil)
    }
}
