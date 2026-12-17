// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaFoundation
@testable import VelaStore

/// `navigation.liveTileResize`, a switch while tiling was being built,
/// became the choice `navigation.tileDividerDrag`.
@Suite struct TileDividerDragMigrationTests {
    private let old = SettingsMigration.LegacyKey.liveTileResize
    private let new = SettingKey<TileDividerDrag>.navigationTileDividerDrag.key

    @Test func theSwitchBecomesTheChoice() {
        var on: [String: JSONValue] = [old: .bool(true)]
        SettingsMigration.Rule.tileDividerDragChoice.apply(to: &on)
        #expect(on == [new: .string("moveTiles")])

        var off: [String: JSONValue] = [old: .bool(false)]
        SettingsMigration.Rule.tileDividerDragChoice.apply(to: &off)
        #expect(off == [new: .string("showLine")])
        // Run again, it changes nothing.
        let once = off
        SettingsMigration.Rule.tileDividerDragChoice.apply(to: &off)
        #expect(off == once)
    }

    @Test func aChoiceAlreadyMadeStays() {
        var values: [String: JSONValue] = [old: .bool(false), new: .string("moveTiles")]
        SettingsMigration.Rule.tileDividerDragChoice.apply(to: &values)
        #expect(values == [new: .string("moveTiles")])
    }

    @Test func nothingToMigrateChangesNothing() {
        let values: [String: JSONValue] = ["navigation.tileGap": .number(8)]
        #expect(SettingsMigration.changes(for: values).isEmpty)
        #expect(SettingsMigration.changes(for: [old: .bool(true)]) == [
            .remove(key: old), .set(key: new, value: .string("moveTiles")),
        ])
    }
}
