// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

/// The member list's and the sidebar's defaults at the accessibility text
/// sizes on iPad (`PaneDefaults`): the list starts hidden and the sidebar
/// takes its room, unless someone chose.
@MainActor
@Suite("Pane defaults")
struct PaneDefaultsTests {
    private func width(
        dragged: Double? = nil, memberListShown: Bool = false, roomForNames: Bool = true,
        window: Double? = 834, beside: Double = 0
    ) -> Double {
        PaneDefaults.sidebarWidth(
            dragged: dragged, standard: 200, memberListWidth: 170, memberListShown: memberListShown,
            roomForNames: roomForNames, windowWidth: window, beside: beside
        )
    }

    @Test func theMemberListStartsHiddenOnlyWhereNamesNeedTheRoom() {
        #expect(PaneDefaults.memberListShown(chosen: nil, roomForNames: false))
        #expect(!PaneDefaults.memberListShown(chosen: nil, roomForNames: true))
    }

    @Test func aChoiceWinsAtEveryTextSize() {
        for room in [false, true] {
            #expect(PaneDefaults.memberListShown(chosen: true, roomForNames: room))
            #expect(!PaneDefaults.memberListShown(chosen: false, roomForNames: room))
        }
    }

    @Test func theSidebarTakesTheMemberListsRoomUpToItsShareOfTheWindow() {
        // An 11-inch iPad upright: 40% of 834 points.
        #expect(width(window: 834) == 334)
        // A 13-inch: the sidebar and the member list's widths together, up
        // to 360 points.
        #expect(width(window: 1032) == 360)
        // An iPad mini upright.
        #expect(width(window: 744) == 298)
        // Never narrower than it'd be anyway.
        #expect(width(window: 400) == 200)
        // The rail beside a network's channels counts toward the share.
        #expect(width(window: 834, beside: 60) == 274)
    }

    @Test func theSidebarKeepsItsWidthWhereNoRoomIsTaken() {
        // At other text sizes, on the Mac and on iPhone.
        #expect(width(roomForNames: false) == 200)
        // With the member list shown, there's no room to take.
        #expect(width(memberListShown: true) == 200)
        // Before the window is measured.
        #expect(width(window: nil) == 200)
    }

    @Test func aDraggedWidthWins() {
        #expect(width(dragged: 150) == 150)
        #expect(width(dragged: 150, roomForNames: false) == 150)
    }

    /// Showing or hiding the list records the choice, even the default's
    /// value, so it holds once the defaults change.
    @Test func showingOrHidingTheListIsRemembered() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "VelaPaneDefaults-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "settings.json")
        let settings = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(!settings.isSet(.memberListVisible))
        #expect(settings.memberListShown, "shown on the Mac, by default")
        settings.memberListShown.toggle()
        #expect(settings.isSet(.memberListVisible))
        #expect(!settings.memberListShown)
        settings.memberListShown = true
        #expect(settings.isSet(.memberListVisible), "the default's value, chosen")
        #expect(settings[.memberListVisible])
        // The Mac's sidebar keeps its width.
        #expect(settings.sidebarWidth(inWindow: 834) == 200)
        settings[.sidebarWidth] = 240
        #expect(settings.sidebarWidth(inWindow: 834) == 240)
    }
}
