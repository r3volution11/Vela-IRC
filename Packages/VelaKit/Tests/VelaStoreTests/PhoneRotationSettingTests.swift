// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// `navigation.rotation`: Settings → Layout → Rotate on iPhone, which keeps
/// Vela upright or sideways however the iPhone is held.
@Suite("Phone rotation setting")
struct PhoneRotationSettingTests {
    let key = SettingKey.navigationRotation

    @Test func turnsWithTheIPhoneByDefault() {
        #expect(key.key == "navigation.rotation")
        #expect(key.defaultValue == .withDevice)
        #expect(key.value(from: nil) == .withDevice)
        #expect(key.defaultJSONValue == .string("withDevice"))
    }

    @Test func decodesEveryChoiceAndFallsBackOnBadValues() {
        #expect(key.value(from: .string("withDevice")) == .withDevice)
        #expect(key.value(from: .string("upright")) == .upright)
        #expect(key.value(from: .string("sideways")) == .sideways)
        // Wrong values fall back to the default: Vela turns as it always did.
        #expect(key.value(from: .string("Upright")) == .withDevice)
        #expect(key.value(from: .string("portrait")) == .withDevice)
        #expect(key.value(from: .bool(true)) == .withDevice)
        #expect(key.value(from: .number(1)) == .withDevice)
        for choice in PhoneRotation.allCases {
            #expect(key.value(from: key.jsonValue(for: choice)) == choice)
        }
    }

    @Test func isDocumentedUnderLayout() throws {
        let descriptor = try #require(SettingsCatalog.descriptor(forKey: "navigation.rotation"))
        #expect(descriptor.defaultValue == .string("withDevice"))
        #expect(descriptor.enumValues == ["withDevice", "upright", "sideways"])
        #expect(descriptor.settingsCategory == .layout)
        #expect(descriptor.settingsCategory?.paneID == "layout")
        #expect(descriptor.title == "Navigation: Rotate on iPhone")
        #expect(descriptor.summary.contains("iPad and the Mac ignore it"))
        // The settings editor's labels match Settings → Layout.
        #expect(descriptor.enumValues?.map(SettingsMetadata.enumLabel) == ["With the iPhone", "Upright Only", "Sideways Only"])
        // Listed first among the iPhone's, as Settings → Layout shows it.
        let keys = SettingsCatalog.all.map(\.key)
        let index = try #require(keys.firstIndex(of: "navigation.rotation"))
        #expect(keys[index - 1] == "navigation.style")
        #expect(keys[index + 1] == "sidebar.compactStyle")
        #expect(SettingsCatalog.jsonSchema()["properties"]?["navigation.rotation"]?["enum"]
            == .array(["withDevice", "upright", "sideways"]))
        #expect(SettingsCatalog.defaultSettingsDocument().contains("\"navigation.rotation\": \"withDevice\""))
    }

    /// Each iPhone keeps its own lock: the Layout group stays on the device
    /// unless a person syncs it.
    @Test func staysOnEachDeviceWithTheLayout() {
        #expect(SyncGroup.group(forKey: "navigation.rotation") == .layout)
        #expect(SyncGroup.deviceOnlyByDefault.contains(.layout))
        #expect(!SyncScope().syncs("navigation.rotation"))
        #expect(SyncScope(deviceOnlyGroups: []).syncs("navigation.rotation"))
    }

    /// What each choice allows on an iPhone: never upside down, as the
    /// iPhone's Info.plist never allows; Sideways Only either way round.
    @Test func mapsEachChoiceToTheOrientationsAnIPhoneAllows() {
        #expect(PhoneRotation.withDevice.orientations(onPhone: true) == [.portrait, .landscapeLeft, .landscapeRight])
        #expect(PhoneRotation.upright.orientations(onPhone: true) == [.portrait])
        #expect(PhoneRotation.sideways.orientations(onPhone: true) == [.landscapeLeft, .landscapeRight])
        for choice in PhoneRotation.allCases {
            #expect(!choice.orientations(onPhone: true).contains(.portraitUpsideDown), "\(choice)")
            #expect(!choice.orientations(onPhone: true).isEmpty, "\(choice)")
        }
        #expect(!PhoneRotation.withDevice.locks)
        #expect(PhoneRotation.upright.locks)
        #expect(PhoneRotation.sideways.locks)
    }

    /// An iPad window can't lock its rotation: every way round, whatever
    /// the setting says.
    @Test func leavesAnIPadEveryOrientation() {
        for choice in PhoneRotation.allCases {
            #expect(choice.orientations(onPhone: false) == Set(PhoneRotation.Orientation.allCases), "\(choice)")
        }
    }

    @MainActor
    @Test func readsAndWritesThroughTheStore() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = SettingsStore(fileURL: directory.file("settings.json"), watchForChanges: false)
        #expect(store[.navigationRotation] == .withDevice)
        #expect(!store.isSet(.navigationRotation))
        store[.navigationRotation] = .upright
        #expect(store.value(forKey: "navigation.rotation") == .string("upright"))
        store.setValue(.string("sideways"), forKey: "navigation.rotation")
        #expect(store[.navigationRotation] == .sideways)
        store.reset(.navigationRotation)
        #expect(store[.navigationRotation] == .withDevice)
    }
}
