// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaFoundation
@testable import VelaStore

@Suite("Menu icons setting")
struct MenuIconsSettingTests {
    let key = SettingKey.appearanceMenuIcons

    @Test func defaultsToTheMainActions() {
        #expect(key.key == "appearance.menuIcons")
        #expect(key.value(from: nil) == .main)
        #expect(key.value(from: .string("some")) == .main)
        for icons in MenuIcons.allCases {
            #expect(key.value(from: key.jsonValue(for: icons)) == icons)
        }
    }

    @Test func isDocumentedUnderAppearance() throws {
        let descriptor = try #require(SettingsCatalog.descriptor(forKey: "appearance.menuIcons"))
        #expect(descriptor.settingsCategory == .appearance)
        #expect(descriptor.enumValues?.map(SettingsMetadata.enumLabel) == ["None", "Main actions", "All"])
    }
}
