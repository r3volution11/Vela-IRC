// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaIntelligence

/// Demo mode's AI providers (`--ai-providers`, for the App Store's
/// screenshots of AI Providers and AI Privacy): listed as set up, Apple
/// still the default, and nothing ever sent anywhere.
@MainActor
@Suite("Demo providers")
struct DemoProvidersTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "vela-demo-providers-\(UUID().uuidString)")

    /// The services and their settings, which the caller keeps alive: the
    /// models hold their settings weakly, as the app's do.
    private func services(onMac: Bool) -> (IntelligenceServices, SettingsStore) {
        let settings = SettingsStore(fileURL: directory.appending(path: "settings.json"), watchForChanges: false)
        return (IntelligenceServices.demo(providersIn: settings, onMac: onMac), settings)
    }

    @Test func listsTheProvidersAsSetUp() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let (intelligence, settings) = services(onMac: true)
        let models = intelligence.models
        #expect(models.providers.map(\.kind) == [.openAI, .anthropic, .gemini, .openAICompatible])
        #expect(settings[.intelligenceProviders] == models.providers)
        #expect(models.canAddProviders)
        // Keys for the hosted ones (stand-ins, in memory), so none says "No key".
        for entry in models.providers where entry.kind.requiresKey {
            #expect(models.keys.hasKey(for: entry.id), "\(entry.name)")
        }
        // Allowed, but for Gemini, which asks first.
        #expect(models.providers.filter(\.consented).map(\.id) == ["openai", "anthropic", "ollama"])
        // Model lists as if just fetched, so nothing is fetched.
        for entry in models.providers {
            #expect(!models.catalog.models(for: entry).isEmpty, "\(entry.name)")
            #expect(!models.catalog.isStale(entry), "\(entry.name)")
        }
        // Apple Intelligence stays the default, and the summaries canned.
        #expect(models.modelSettings.defaultModel.isApple)
        #expect(intelligence.summarizer is CannedSummarizer)
    }

    /// The server is Ollama on this Mac; on iPhone and iPad, a server on
    /// the network, since neither runs one.
    @Test func theServerFitsThePlatform() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let mac = DemoProviders.entries(onMac: true).first { $0.kind == .openAICompatible }!
        #expect(LocalModelServer.ollama.isConnected(as: mac))
        let mobile = DemoProviders.entries(onMac: false)
        #expect(mobile.map(\.id) == ["openai", "anthropic", "home-server", "gemini"])
        let server = mobile.first { $0.kind == .openAICompatible }!
        #expect(LocalModelServer.allCases.allSatisfy { !$0.isConnected(as: server) })
        let (intelligence, settings) = services(onMac: false)
        withExtendedLifetime(settings) {
            #expect(intelligence.models.providers == mobile)
        }
    }

    @Test func neverGoesOnline() async {
        defer { try? FileManager.default.removeItem(at: directory) }
        let (intelligence, settings) = services(onMac: true)
        defer { withExtendedLifetime(settings) {} }
        let models = intelligence.models
        #expect(models.providers.count == 4)
        // A refresh (Test, or a stale list) fails on the device, offline.
        for entry in models.providers {
            let result = await models.refreshModels(entry.id)
            guard case .failure(let failure) = result else {
                Issue.record("\(entry.name) answered: \(result)")
                continue
            }
            #expect([.offline, .unreachable].contains(failure.reason), "\(entry.name): \(failure.reason)")
        }
        // Ollama and LM Studio are found by a canned answer, not by looking.
        let found = await models.detectLocalServers()
        #expect(found == DemoProviders.localServers)
        #expect(found.values.allSatisfy { $0.isRunning })
    }
}
