// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
import VelaStore
@testable import VelaUI

/// `navigation.rotation` in the command palette: "Layout: Rotate on
/// iPhone…" with Settings → Layout's three choices, on iPhone only. The
/// rotation itself is iOS's (`RotationLock`), checked by the iPhone UI
/// test `RotationLockTests`.
@MainActor
@Suite("Phone rotation in the palette")
struct PhoneRotationPaletteTests {
    @Test func isMarkedForIPhoneOnly() {
        #expect(SettingCommands.phoneOnly.contains("navigation.rotation"))
        for list in [SettingCommands.macOnly, SettingCommands.touchOnly, SettingCommands.padOnly, SettingCommands.macAndPad] {
            #expect(list.isDisjoint(with: SettingCommands.phoneOnly))
        }
        #expect(SettingCommands.summaries["navigation.rotation"] != nil, "said in the palette")
        #if os(macOS)
        #expect(!SettingCommands.offers("navigation.rotation"), "not on the Mac")
        #else
        #expect(SettingCommands.offers("navigation.rotation") == Platform.isPhone, "on iPhone, not iPad")
        #endif
    }

    /// The palette names the choices as Settings → Layout does, with
    /// "iPhone"'s small i kept.
    @Test func namesTheChoicesAsSettingsDoes() throws {
        let descriptor = try #require(SettingsCatalog.descriptor(forKey: "navigation.rotation"))
        guard case .choice(let choices) = SettingCommands.Kind(descriptor) else {
            Issue.record("a choice of three")
            return
        }
        #expect(choices.map(\.title) == ["With the iPhone", "Upright Only", "Sideways Only"])
        #expect(choices.map(\.value) == [.string("withDevice"), .string("upright"), .string("sideways")])
        #expect(descriptor.name == "Rotate on iPhone")
    }
}
