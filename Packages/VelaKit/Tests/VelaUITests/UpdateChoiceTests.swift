// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
@testable import VelaUI

/// The version offered from the feed: the highest build, but never an older
/// version than the one running.
@Suite("Choosing an update")
struct UpdateChoiceTests {
    private struct Item: Equatable {
        var version: String
        var build: String
    }

    private func best(_ items: [Item], running: String) -> Item? {
        UpdateChoice.best(items, running: running, version: \.version, build: \.build)
    }

    @Test func theHighestBuildOfThisVersionOrNewer() {
        let items = [Item(version: "1.6.1", build: "6"), Item(version: "1.7.0 Beta 1", build: "7"), Item(version: "1.7.0 Beta 2", build: "8")]
        #expect(best(items, running: "1.6.1") == items[2])
        // Up to date: the updater sees build 6 isn't newer and offers nothing.
        #expect(best([items[0]], running: "1.6.1") == items[0])
    }

    @Test func aStableFixDuringABetaIsntOfferedToTheBeta() {
        let beta = Item(version: "1.7.0 Beta 2", build: "8")
        let fix = Item(version: "1.6.2", build: "9")
        // On the beta: the fix is an older version, though a higher build.
        #expect(best([beta, fix], running: "1.7.0") == beta)
        #expect(best([fix], running: "1.7.0") == nil)
        // From 1.6.1 with betas on, both are newer versions; the fix has the
        // higher build. The next beta comes after it.
        #expect(best([beta, fix], running: "1.6.1") == fix)
        // The next beta, with a higher build, passes the fix.
        let beta3 = Item(version: "1.7.0 Beta 3", build: "10")
        #expect(best([beta, fix, beta3], running: "1.7.0") == beta3)
    }

    @Test func theFinalReleaseFollowsItsBetas() {
        let items = [Item(version: "1.7.0 Beta 2", build: "8"), Item(version: "1.7.0", build: "11")]
        #expect(best(items, running: "1.7.0") == items[1])
    }

    @Test func versionsCompareByNumber() {
        #expect(best([Item(version: "1.10.0", build: "20")], running: "1.9.0") != nil)
        #expect(best([Item(version: "1.9.0", build: "20")], running: "1.10.0") == nil)
        #expect(UpdateChoice.compare("100", "99") == .orderedDescending)
        #expect(UpdateChoice.number(of: "1.7.0 Beta 2") == "1.7.0")
        #expect(UpdateChoice.number(of: "1.7.0") == "1.7.0")
    }
}
