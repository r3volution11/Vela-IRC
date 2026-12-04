// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaCore
import VelaStore
@testable import VelaUI

@MainActor
@Suite("Updates: channel and version label", .serialized)
struct UpdateChannelTests {
    private func makeSettings(_ json: String = "{}") throws -> (SettingsStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaUpdateChannelTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("settings.json")
        try Data(json.utf8).write(to: url)
        return (SettingsStore(fileURL: url, watchForChanges: false), directory)
    }

    private func settle(until condition: () -> Bool) async {
        for _ in 0..<400 where !condition() {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    // MARK: Settings → updater

    @Test func betaAppliesBeforeTheUpdaterStarts() throws {
        let (settings, directory) = try makeSettings(#"{ "updates.channel": "beta" }"#)
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        AppUpdates(updater: updater).start(settings: settings)
        // Before the first check can run.
        #expect(updater.events == ["channels=beta", "start"])
        #expect(updater.allowedChannels == ["beta"])
    }

    @Test func stableOffersOnlyTheDefaultChannel() throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        AppUpdates(updater: updater).start(settings: settings)
        #expect(settings[.updatesChannel] == .stable)
        #expect(updater.allowedChannels.isEmpty)
        #expect(updater.events == ["start"])
    }

    /// Without a relaunch: the setting changes in the settings editor or
    /// the file, and the updater follows.
    @Test func followsChannelChanges() async throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)

        settings[.updatesChannel] = .beta
        await settle { updater.allowedChannels == ["beta"] }
        #expect(updater.allowedChannels == ["beta"])

        settings[.updatesChannel] = .stable
        await settle { updater.allowedChannels.isEmpty }
        #expect(updater.allowedChannels.isEmpty)
        #expect(updater.events.filter { $0 == "start" }.count == 1)
    }

    /// Settings → Updates, the palette and the history alert switch at
    /// once, so a check right after sees the new channel.
    @Test func switchingAppliesAtOnce() throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)

        updates.setChannel(.beta, in: settings)
        #expect(updater.allowedChannels == ["beta"])
        #expect(settings[.updatesChannel] == .beta)
        #expect(settings.isSet(.updatesChannel))
        settings.flush()
        let written = try String(contentsOf: directory.appendingPathComponent("settings.json"), encoding: .utf8)
        #expect(written.contains(#""updates.channel""#))
        #expect(written.contains(#""beta""#))
    }

    @Test func switchToBetaChecksWithTheBetaChannel() async throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)

        await updates.switchToBetaAndCheck(in: settings)
        #expect(updater.events == ["start", "channels=beta", "check"])
    }

    /// At launch the updater may not be able to check yet.
    @Test func switchToBetaWaitsForTheUpdater() async throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater()
        updater.canCheckForUpdates = false
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)

        Task {
            try? await Task.sleep(for: .milliseconds(150))
            updater.canCheckForUpdates = true
        }
        await updates.switchToBetaAndCheck(in: settings)
        #expect(updater.events.last == "check")
    }

    @Test func disabledUpdatersKeepTheSettingButNeverCheck() async throws {
        let (settings, directory) = try makeSettings()
        defer { try? FileManager.default.removeItem(at: directory) }
        let updater = FakeUpdater(reason: .developmentBuild)
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)

        await updates.switchToBetaAndCheck(in: settings)
        #expect(settings[.updatesChannel] == .beta)
        #expect(updater.events.isEmpty)
    }

    @Test func sparkleChannels() {
        #expect(UpdateChannel.stable.allowedChannels.isEmpty)
        #expect(UpdateChannel.beta.allowedChannels == ["beta"])
        #expect(UpdateChannel.allCases.map(\.title) == ["Stable", "Beta"])
    }

    // MARK: Version label

    @Test func versionLabels() {
        #expect(AppVersion(number: "1.6.1").display == "1.6.1")
        #expect(!AppVersion(number: "1.6.1").isPrerelease)
        let beta = AppVersion(number: "1.6.1", label: "Beta 2", build: "7")
        #expect(beta.display == "1.6.1 Beta 2")
        #expect(beta.isPrerelease)
        // An empty build setting is no label: exactly today's display.
        for empty in ["", "  ", "$(VELA_VERSION_LABEL)"] {
            let version = AppVersion(infoDictionary: ["CFBundleShortVersionString": "1.6.1", "VelaVersionLabel": empty])
            #expect(version.display == "1.6.1")
            #expect(!version.isPrerelease)
        }
        let fromPlist = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "1.6.1", "VelaVersionLabel": "Beta 2", "CFBundleVersion": "7",
        ])
        #expect(fromPlist == beta)
    }

    @Test func aboutShowsTheChannel() {
        let stable = AppVersion(number: "1.6.0", build: "5")
        let beta = AppVersion(number: "1.6.1", label: "Beta 2", build: "7")
        // A stable version on the stable channel reads as it always has.
        #expect(AboutInfo.versionLine(stable, channel: .stable) == "Version 1.6.0 (5)")
        #expect(AboutInfo.versionLine(stable, channel: nil) == "Version 1.6.0 (5)")
        #expect(AboutInfo.versionLine(stable, channel: .beta) == "Version 1.6.0 (5) · Beta channel")
        #expect(AboutInfo.versionLine(beta, channel: .beta) == "Version 1.6.1 Beta 2 (7) · Beta channel")
        #expect(AboutInfo.versionLine(beta, channel: .stable) == "Version 1.6.1 Beta 2 (7) · Stable channel")
        // Vela Dev doesn't update, so no channel.
        #expect(AboutInfo.versionLine(beta, channel: nil) == "Version 1.6.1 Beta 2 (7)")
    }

    @Test func onABetaStableExplainsItStays() {
        let updates = AppUpdates(updater: FakeUpdater())
        updates.version = AppVersion(number: "1.6.1", label: "Beta 2")
        #expect(updates.staysOnBeta(.stable))
        #expect(!updates.staysOnBeta(.beta))
        updates.version = AppVersion(number: "1.6.1")
        #expect(!updates.staysOnBeta(.stable))
        #expect(UpdateChannelLinks.stableDownloadURL.absoluteString == "https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg")
        #expect(UpdateChannelLinks.betaGuideURL.absoluteString == "https://velairc.app/guide/beta")
    }

    @Test func whatsNewFindsItsNotesByTheBareVersion() {
        let content = WhatsNewContent.load(version: AppVersion(number: "1.6.1", label: "Beta 2"))
        #expect(content.version == "1.6.1")
        #expect(content.displayVersion == "1.6.1 Beta 2")
        #expect(WhatsNewContent.make(version: "1.2.0", changelog: nil).displayVersion == "1.2.0")
    }

    // MARK: Palette

    @Test func paletteOffersTheOtherChannel() throws {
        var switched: [UpdateChannel] = []
        let onStable = VelaCommandCatalog.updateChannelCommands(channel: .stable, isAvailable: true) { switched.append($0) }
        #expect(onStable.map(\.paletteTitle) == ["Updates: Switch to Beta"])
        try #require(onStable.first).perform()
        #expect(switched == [.beta])

        let onBeta = VelaCommandCatalog.updateChannelCommands(channel: .beta, isAvailable: true) { switched.append($0) }
        #expect(onBeta.map(\.paletteTitle) == ["Updates: Switch to Stable"])
        try #require(onBeta.first).perform()
        #expect(switched == [.beta, .stable])

        // Vela Dev never updates.
        #expect(VelaCommandCatalog.updateChannelCommands(channel: .stable, isAvailable: false) { _ in }.isEmpty)
        #expect(Set(onStable.map(\.id) + onBeta.map(\.id)).count == 2)
        #expect(onStable.first?.keywords.contains("beta") == true)
    }

    /// Beta always asks first (its warning); Stable only on a beta, which
    /// stays for now.
    @Test func whichSwitchesAsk() {
        #expect(UpdateChannelSwitch.asks(switchingTo: .beta, isPrerelease: false))
        #expect(UpdateChannelSwitch.asks(switchingTo: .beta, isPrerelease: true))
        #expect(UpdateChannelSwitch.asks(switchingTo: .stable, isPrerelease: true))
        #expect(!UpdateChannelSwitch.asks(switchingTo: .stable, isPrerelease: false))
    }

    @Test func explanationsSayWhatMatters() {
        #expect(UpdateChannelText.warning.contains("older stable version can't read"))
        #expect(UpdateChannelText.staysOnBeta.contains("never installs an older version"))
        #expect(UpdateChannelText.betaQuestion.contains(UpdateChannelText.warning))
        #expect(NewerHistoryText.message.contains("Switch to Beta"))
    }
}
