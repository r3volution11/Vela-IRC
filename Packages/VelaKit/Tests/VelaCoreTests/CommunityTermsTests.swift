// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaCore
import VelaFoundation

/// The Community Terms at first launch: App Store builds show them once per
/// device until Agree; the direct download never does.
@MainActor
@Suite("Community Terms")
struct CommunityTermsTests {
    /// A throwaway user defaults domain, so nothing touches the real app's
    /// (other test runs share `UserDefaults.standard`).
    private func defaults() -> (UserDefaults, String) {
        let name = "VelaCommunityTermsTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    // MARK: Who sees them

    @Test func appStoreBuildsAskUntilAgreed() {
        #expect(CommunityTerms.isRequired(edition: .appStore, agreedVersion: 0, isForced: false, isAutomated: false))
        #expect(!CommunityTerms.isRequired(edition: .appStore, agreedVersion: CommunityTerms.version, isForced: false, isAutomated: false))
        // Terms that changed since (a higher version) ask again.
        #expect(CommunityTerms.isRequired(edition: .appStore, agreedVersion: CommunityTerms.version - 1, isForced: false, isAutomated: false))
    }

    @Test func theDirectDownloadNeverAsks() {
        #expect(!CommunityTerms.isRequired(edition: .direct, agreedVersion: 0, isForced: false, isAutomated: false))
        #expect(!CommunityTerms.isRequired(edition: .direct, agreedVersion: 0, isForced: false, isAutomated: true))
    }

    @Test func demoAndTestRunsSkipThemUnlessAsked() {
        #expect(!CommunityTerms.isRequired(edition: .appStore, agreedVersion: 0, isForced: false, isAutomated: true))
        // --community-terms: screenshots and UI tests, whatever the edition
        // or the record.
        #expect(CommunityTerms.isRequired(edition: .appStore, agreedVersion: 0, isForced: true, isAutomated: true))
        #expect(CommunityTerms.isRequired(edition: .direct, agreedVersion: CommunityTerms.version, isForced: true, isAutomated: true))
    }

    // MARK: The gate

    @Test func agreeHidesThemAndIsRememberedOnThisDevice() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let first = CommunityTermsGate.launch(edition: .appStore, arguments: ["Vela"], isAutomated: false, defaults: defaults)
        #expect(first.isShowing)
        first.agree()
        #expect(!first.isShowing)
        #expect(defaults.integer(forKey: CommunityTerms.agreedVersionKey) == CommunityTerms.version)

        let next = CommunityTermsGate.launch(edition: .appStore, arguments: ["Vela"], isAutomated: false, defaults: defaults)
        #expect(!next.isShowing)
    }

    @Test func theDirectDownloadsGateIsOpen() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let gate = CommunityTermsGate.launch(edition: .direct, arguments: ["Vela"], isAutomated: false, defaults: defaults)
        #expect(!gate.isShowing)
        // Nothing is recorded for the direct download, so switching to the
        // App Store edition later asks once.
        #expect(defaults.object(forKey: CommunityTerms.agreedVersionKey) == nil)
    }

    @Test func aForcedDemoRunNeverRemembersAgree() {
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let gate = CommunityTermsGate.launch(
            edition: .appStore, arguments: ["Vela", "--demo", CommunityTerms.showArgument], isAutomated: true, defaults: defaults
        )
        #expect(gate.isShowing)
        gate.agree()
        #expect(!gate.isShowing)
        #expect(defaults.object(forKey: CommunityTerms.agreedVersionKey) == nil)
        // A real launch afterwards still asks.
        #expect(CommunityTermsGate.launch(edition: .appStore, arguments: ["Vela"], isAutomated: false, defaults: defaults).isShowing)
    }

    @Test func velaStartsOnceTheyreAgreedTo() async {
        let gate = CommunityTermsGate(isShowing: true, savesAgreement: false)
        var started = false
        let waiting = Task { @MainActor in
            started = await gate.waitUntilAgreed()
        }
        // Let the task reach its wait.
        for _ in 0..<20 { await Task.yield() }
        #expect(!started)
        gate.agree()
        await waiting.value
        #expect(started)
        // Afterwards, and where they never showed, nothing waits.
        #expect(await gate.waitUntilAgreed())
        #expect(await CommunityTermsGate(isShowing: false, savesAgreement: false).waitUntilAgreed())
    }

    @Test func aClosedWindowStopsWaiting() async {
        let gate = CommunityTermsGate(isShowing: true, savesAgreement: false)
        let waiting = Task { @MainActor in await gate.waitUntilAgreed() }
        for _ in 0..<20 { await Task.yield() }
        waiting.cancel()
        #expect(await waiting.value == false)
        #expect(gate.isShowing)
    }

    // MARK: The text

    @Test func theTermsSayWhatTheDraftSays() {
        #expect(CommunityTerms.title == "Community Terms")
        #expect(CommunityTerms.paragraphs.count == 2)
        #expect(CommunityTerms.paragraphs[0].hasPrefix("Vela connects you to IRC networks that other people run."))
        #expect(CommunityTerms.paragraphs[1].hasPrefix("There's no tolerance for objectionable content or abusive people."))
        #expect(CommunityTerms.agreeTitle == "Agree")
        #expect(CommunityTerms.readTitle == "Read the Community Terms")
        #expect(CommunityTerms.url.absoluteString == "https://velairc.app/terms")
    }

    /// velairc.app/terms has the same paragraphs, word for word.
    @Test func theWebsiteHasTheSameTerms() throws {
        let page = try String(contentsOf: Self.repositoryRoot.appending(path: "website/terms.md"), encoding: .utf8)
        for paragraph in CommunityTerms.paragraphs {
            #expect(page.contains(paragraph), "website/terms.md doesn't have: \(paragraph)")
        }
    }

    static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // CommunityTermsTests.swift
        .deletingLastPathComponent() // VelaCoreTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // VelaKit
        .deletingLastPathComponent() // Packages
}
