// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaFoundation

/// Which edition Vela is (Info.plist's `VelaEdition`): the Mac's direct
/// download, or the App Store's (iPhone, iPad and the Mac App Store
/// edition).
@Suite("App edition")
struct AppEditionTests {
    @Test func aMacWithoutTheKeyIsTheDirectDownload() {
        #expect(AppEdition.parse(nil, isMac: true) == .direct)
        // As every Mac build before 2.0, and the Vela target's today.
        #expect(AppEdition.parse("", isMac: true) == .direct)
    }

    @Test func theMacAppStoreEditionSaysSo() {
        for value in ["appStore", "AppStore", "appstore", "app-store", "App Store", " appStore "] {
            #expect(AppEdition.parse(value, isMac: true) == .appStore, "\(value)")
        }
        #expect(AppEdition.parse("direct", isMac: true) == .direct)
        #expect(AppEdition.parse("Direct", isMac: true) == .direct)
    }

    @Test func anythingElseOnTheMacIsTheDirectDownload() {
        #expect(AppEdition.parse("testflight", isMac: true) == .direct)
        #expect(AppEdition.parse(1, isMac: true) == .direct)
        #expect(AppEdition.parse(true, isMac: true) == .direct)
    }

    @Test func iPhoneAndIPadAreAlwaysTheAppStores() {
        #expect(AppEdition.parse(nil, isMac: false) == .appStore)
        #expect(AppEdition.parse("direct", isMac: false) == .appStore)
        #expect(AppEdition.parse("appStore", isMac: false) == .appStore)
    }

    @Test func aDemoRunCanPickAnEditionOnTheMac() {
        #expect(AppEdition.demoOverride(in: ["Vela", "--demo", "--edition", "app-store"], isMac: true) == .appStore)
        #expect(AppEdition.demoOverride(in: ["Vela", "--edition", "appStore", "--demo"], isMac: true) == .appStore)
        #expect(AppEdition.demoOverride(in: ["Vela", "--demo", "--edition", "direct"], isMac: true) == .direct)
        // Only in demo mode, with a value it knows, and never on iOS.
        #expect(AppEdition.demoOverride(in: ["Vela", "--edition", "app-store"], isMac: true) == nil)
        #expect(AppEdition.demoOverride(in: ["Vela", "--demo", "--edition"], isMac: true) == nil)
        #expect(AppEdition.demoOverride(in: ["Vela", "--demo", "--edition", "beta"], isMac: true) == nil)
        #expect(AppEdition.demoOverride(in: ["Vela", "--demo", "--edition", "direct"], isMac: false) == nil)
    }

    @Test func theDemoOverrideWinsOverInfoPlist() {
        let demo = ["Vela", "--demo", "--edition", "app-store"]
        #expect(AppEdition.resolve(infoValue: nil, arguments: demo, isMac: true) == .appStore)
        #expect(AppEdition.resolve(infoValue: "appStore", arguments: ["Vela", "--demo", "--edition", "direct"], isMac: true) == .direct)
        #expect(AppEdition.resolve(infoValue: "appStore", arguments: ["Vela"], isMac: true) == .appStore)
        #expect(AppEdition.resolve(infoValue: nil, arguments: ["Vela"], isMac: true) == .direct)
        #expect(AppEdition.resolve(infoValue: nil, arguments: demo, isMac: false) == .appStore)
    }

    @Test func onlyTheDirectDownloadUpdatesItself() {
        #expect(AppEdition.direct.updatesItself)
        #expect(!AppEdition.appStore.updatesItself)
    }

    /// `swift test` runs outside an app bundle, with no `VelaEdition`.
    @Test func thisTestRunIsTheDirectDownloadOnTheMac() {
        #if os(macOS)
        #expect(AppEdition.current == .direct)
        #else
        #expect(AppEdition.current == .appStore)
        #endif
    }
}
