// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaIRC
@testable import VelaUI

/// The bubble over the messages that says the open conversation's network
/// is connecting, offline or back.
@Suite("Connection bubble")
struct ConnectionBubbleTests {
    @Test func aConnectedNetworkShowsNothing() {
        var model = ConnectionBubbleModel()
        model.observe(.connected)
        #expect(model.kind == nil)
    }

    @Test func connectingThenBackSaysSoForAMoment() {
        var model = ConnectionBubbleModel()
        model.observe(.connecting)
        #expect(model.kind == .connecting)
        model.observe(.registering)
        #expect(model.kind == .connecting)
        model.observe(.connected)
        #expect(model.kind == .connected)
        model.connectedShown()
        #expect(model.kind == nil)
    }

    @Test func offlineStaysUntilClosedAndComesBackAfterTheNextTry() {
        var model = ConnectionBubbleModel()
        model.observe(.connected)
        model.observe(.disconnected)
        #expect(model.kind == .offline)
        model.close()
        #expect(model.kind == nil)
        // Still offline: it stays closed.
        model.observe(.disconnected)
        #expect(model.kind == nil)
        // A try that fails shows it again.
        model.observe(.connecting)
        #expect(model.kind == .connecting)
        model.observe(.disconnected)
        #expect(model.kind == .offline)
    }

    @Test func connectingCantBeClosedAway() {
        var model = ConnectionBubbleModel()
        model.observe(.connecting)
        model.close()
        model.observe(.registering)
        #expect(model.kind == .connecting)
    }

    @Test func connectedShownLeavesOtherStatesAlone() {
        var model = ConnectionBubbleModel()
        model.observe(.disconnected)
        model.connectedShown()
        #expect(model.kind == .offline)
    }
}
