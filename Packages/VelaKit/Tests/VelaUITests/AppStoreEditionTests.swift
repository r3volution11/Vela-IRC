// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme
@testable import VelaUI

/// What each edition has: the direct download updates itself (Settings →
/// Updates, Check for Updates…, the Beta channel) and installs the Alfred
/// workflow it carries; App Store builds (iPhone, iPad and the Mac App
/// Store edition) have none of the updates and download the workflow.
@MainActor
@Suite("Editions: the direct download and the App Store's")
struct AppStoreEditionTests {
    // MARK: Settings panes

    @Test func theDirectDownloadHasEveryPane() {
        #expect(SettingsPane.groups(for: .direct) == SettingsPane.groups)
        #expect(SettingsPane.groups(for: .direct).flatMap { $0 } == SettingsPane.allCases)
        #expect(SettingsPane.updates.isOffered(showsUpdates: true))
    }

    @Test func appStoreBuildsHaveNoUpdatesPane() {
        let panes = SettingsPane.groups(for: .appStore).flatMap { $0 }
        #expect(!panes.contains(.updates))
        // Everything else, in the same order.
        #expect(panes == SettingsPane.allCases.filter { $0 != .updates })
        // iCloud Sync and Advanced stay together where Updates was.
        #expect(SettingsPane.groups(for: .appStore).last == [.sync, .advanced])
        #expect(!SettingsPane.updates.isOffered(showsUpdates: false))
        #expect(SettingsPane.allCases.filter { $0 != .updates }.allSatisfy { $0.isOffered(showsUpdates: false) })
    }

    @Test func theSettingsEditorHidesUpdatesInAppStoreBuilds() {
        let values: [String: JSONValue] = [
            "updates.channel": .string("beta"),
            "chat.fontSize": .number(14),
            "updates.somethingNew": .bool(true),
        ]
        let hidden = SettingsCategory.hidden(showsUpdates: false)
        #expect(hidden == [.updates])
        #expect(SettingsCategory.hidden(showsUpdates: true).isEmpty)

        let store = SettingsEditorEntry.all(catalog: SettingsCatalog.all, values: values, hiding: hidden)
        #expect(!store.contains { $0.category == .updates })
        #expect(!store.contains { $0.key == "updates.channel" })
        #expect(store.contains { $0.key == "chat.fontSize" && $0.isModified })
        // A key Vela doesn't know stays, as an unknown one.
        #expect(store.contains { $0.key == "updates.somethingNew" && $0.isUnknown })

        let direct = SettingsEditorEntry.all(catalog: SettingsCatalog.all, values: values, hiding: [])
        #expect(direct == SettingsEditorEntry.all(catalog: SettingsCatalog.all, values: values))
        #expect(direct.contains { $0.key == "updates.channel" && $0.isModified })
    }

    // MARK: Updates

    @Test func appStoreBuildsOfferNoUpdatesOfTheirOwn() {
        let store = AppUpdates(updater: DisabledUpdater(reason: .appStore))
        #expect(!store.isOffered)
        #expect(!store.isAvailable)
        #expect(!store.canCheck)
        // Vela Dev shows its updates, disabled, with the reason; a release
        // of the direct download offers them.
        #expect(AppUpdates(updater: DisabledUpdater(reason: .developmentBuild)).isOffered)
        #expect(AppUpdates(updater: DisabledUpdater(reason: .notConfigured)).isOffered)
        #expect(AppUpdates(updater: FakeUpdater()).isOffered)
    }

    @Test func appStoreBuildsNeverStartAnUpdater() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "VelaEditionUpdates-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings = SettingsStore(fileURL: url, watchForChanges: false)
        let updater = FakeUpdater(reason: .appStore)
        let updates = AppUpdates(updater: updater)
        updates.start(settings: settings)
        updates.checkForUpdates()
        #expect(updater.events.isEmpty)
    }

    @Test func aboutCreditsSparkleOnlyInTheDirectDownload() {
        #expect(AboutInfo.credits(edition: .direct).contains { $0.contains("Sparkle") })
        #expect(!AboutInfo.credits(edition: .appStore).contains { $0.contains("Sparkle") })
        #expect(AboutInfo.credits(edition: .appStore).contains("Vela was made with the help of AI."))
    }

    @Test func theNewerHistoryAlertOffersBetaOnlyWhereThereIsOne() {
        #expect(NewerHistoryText.message(offersBeta: true).contains("Switch to Beta"))
        #expect(!NewerHistoryText.message(offersBeta: false).contains("Beta"))
        #expect(NewerHistoryText.message(offersBeta: false).contains("App Store"))
        #expect(!AppModel.newerHistoryExplanation(for: .appStore).contains("Settings → Updates"))
        #expect(AppModel.newerHistoryExplanation(for: .direct).contains("Settings → Updates"))
    }

    // MARK: The command palette

    private func commands(updater: any AppUpdater) -> [VelaCommand] {
        let app = AppModel.demo()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaEditionCommands-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings,
            updates: AppUpdates(updater: updater)
        ))
        return catalog.all
    }

    @Test func thePaletteHasNoUpdateCommandsInAppStoreBuilds() {
        let ids = Set(commands(updater: DisabledUpdater(reason: .appStore)).map(\.id))
        #expect(ids.contains("help.about"))
        #expect(!ids.contains("help.checkForUpdates"))
        #expect(!ids.contains { $0.hasPrefix("updates.") })
        #expect(!ids.contains { $0.hasPrefix("setting.updates.") })
    }

    @Test func theDirectDownloadsPaletteHasThem() {
        let ids = Set(commands(updater: FakeUpdater()).map(\.id))
        #expect(ids.contains("help.checkForUpdates"))
        #expect(ids.contains("updates.switchToBeta"))
        #expect(ids.contains("setting.updates.checkAutomatically"))
        // Vela Dev: Check for Updates… shows, disabled, and nothing else.
        let dev = commands(updater: DisabledUpdater(reason: .developmentBuild))
        #expect(dev.first { $0.id == "help.checkForUpdates" }?.isEnabled == false)
        #expect(!dev.contains { $0.id.hasPrefix("updates.") })
    }

    // MARK: Alfred

    @Test func theAlfredWorkflowIsADownloadInAppStoreBuilds() throws {
        #expect(AlfredWorkflow.offer(for: .direct) == .install)
        #expect(AlfredWorkflow.offer(for: .appStore) == .download)
        #expect(AlfredWorkflow.downloadURL.absoluteString == "https://github.com/r3volution11/vela-alfred-workflow/releases/latest/download/Vela.alfredworkflow")

        var downloads = 0
        let store = VelaCommandCatalog.integrationCommands(
            workflowOffer: .download, isWorkflowBundled: false,
            showPane: {}, installWorkflow: { _ in Issue.record("nothing to install") },
            downloadWorkflow: { downloads += 1 }, openRaycastStore: {}
        )
        #expect(store.map(\.paletteTitle) == ["Settings: Integrations", "Integrations: Download Alfred Workflow"])
        let download = try #require(store.last)
        #expect(download.isEnabled)
        download.perform()
        #expect(downloads == 1)

        let direct = VelaCommandCatalog.integrationCommands(workflowOffer: .install, showPane: {}, installWorkflow: { _ in }, openRaycastStore: {})
        #expect(direct.map(\.id).contains("integrations.installAlfredWorkflow"))
    }

    @Test func theAlfredCardSaysWhereTheWorkflowComesFrom() {
        let alfred = InstalledApp(url: URL(fileURLWithPath: "/Applications/Alfred 5.app"), version: "5.5")
        let store = AlfredWorkflow.status(alfred: alfred, workflowVersion: nil, isBundled: false, offer: .download)
        #expect(store.detail == "Download the workflow from GitHub")
        #expect(store.kind == .ready)
        let direct = AlfredWorkflow.status(alfred: alfred, workflowVersion: "1.0.0", isBundled: true)
        #expect(direct.detail == "Workflow 1.0.0 included")
    }

    // MARK: Community Terms

    @Test func theTermsLinkToTheWebsite() {
        #expect(CommunityTerms.url.host() == "velairc.app")
        #expect(CommunityTermsView.agreeIdentifier == "communityTermsAgree")
    }
}
