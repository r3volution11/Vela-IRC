// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// Demo mode's AI providers (`--ai-providers`), for screenshots of
/// Settings → AI Providers and AI Privacy with providers in them: OpenAI
/// and Anthropic, allowed; Google Gemini, which asks first; and a server of
/// your own (Ollama on this Mac, or a server on the network on iPhone and
/// iPad). On the Mac, looking for Ollama and LM Studio finds both running.
///
/// Nothing goes online: the keys are stand-ins kept in memory, the model
/// lists are Vela's picks (and a few local models) remembered as just
/// fetched, any request a provider would make fails at once on the device
/// (``OfflineURLProtocol``), and Ollama and LM Studio are "found" by a
/// canned answer, not by looking. Catch Me Up and Recap keep the demo's
/// canned summaries, and Apple Intelligence stays the default model.
public enum DemoProviders {
    /// The demo's providers, as `intelligence.providers` holds them. On
    /// iPhone and iPad the server comes before Gemini, so a phone's screen
    /// shows it under the hosted ones without scrolling (AI Providers is
    /// about a screen tall there).
    public static func entries(onMac: Bool) -> [AIProviderEntry] {
        let openAI = AIProviderEntry(id: "openai", kind: .openAI, name: AIProviderKind.openAI.defaultName, consented: true)
        let anthropic = AIProviderEntry(id: "anthropic", kind: .anthropic, name: AIProviderKind.anthropic.defaultName, consented: true)
        let gemini = AIProviderEntry(id: "gemini", kind: .gemini, name: AIProviderKind.gemini.defaultName)
        if onMac {
            let ollama = AIProviderEntry(
                id: "ollama", kind: .openAICompatible, name: LocalModelServer.ollama.name,
                baseURL: LocalModelServer.ollama.baseURL.absoluteString, consented: true
            )
            return [openAI, anthropic, gemini, ollama]
        }
        let server = AIProviderEntry(
            id: "home-server", kind: .openAICompatible, name: "Home Server",
            baseURL: "http://studio.local:11434/v1", consented: true
        )
        return [openAI, anthropic, server, gemini]
    }

    /// A local server's models, as Ollama lists them.
    static let localModels = [
        AIModelInfo(id: "gemma3:12b"),
        AIModelInfo(id: "llama3.2:3b"),
        AIModelInfo(id: "qwen3:8b"),
    ]

    /// What looking for servers on this Mac "finds": Ollama (connected as
    /// a provider) and LM Studio, both running.
    static let localServers: [LocalModelServer: LocalServerState] = [
        .ollama: .running(models: localModels),
        .lmStudio: .running(models: [AIModelInfo(id: "qwen/qwen3-8b"), AIModelInfo(id: "google/gemma-3-12b")]),
    ]

    /// The providers' models: Vela's picks for the hosted ones, the local
    /// models for a server.
    static func models(for entry: AIProviderEntry) -> [AIModelInfo] {
        entry.kind == .openAICompatible ? localModels : entry.kind.recommendedModels
    }
}

extension IntelligenceServices {
    /// Demo mode with ``DemoProviders``: puts them in `settings` (the
    /// demo's own) and lists them, never going online. Otherwise as
    /// ``demo()``: canned summaries, and Apple Intelligence available.
    public static func demo(providersIn settings: SettingsStore, onMac: Bool) -> IntelligenceServices {
        let entries = DemoProviders.entries(onMac: onMac)
        settings[.intelligenceProviders] = entries
        let keys = AIKeyStore(keychain: .inMemory())
        let catalog = AIModelCatalog()
        for entry in entries {
            if entry.kind.requiresKey { try? keys.setKey("demo-key-\(entry.id)", for: entry.id) }
            catalog.remember(DemoProviders.models(for: entry), for: entry)
        }
        let availability = IntelligenceAvailability.fixed(.available)
        let models = AIModels(
            settings: settings,
            keys: keys,
            catalog: catalog,
            availability: availability,
            factory: { AIProviderFactory.stubbed(configuration: OfflineURLProtocol.configuration) },
            localServers: { LocalModelDetector.canned(DemoProviders.localServers) }
        )
        return IntelligenceServices(availability: availability, summarizer: CannedSummarizer(), models: models)
    }
}

/// Answers every request with "not connected to the internet", on the
/// device: what demo mode's providers would send never leaves it.
nonisolated final class OfflineURLProtocol: URLProtocol, @unchecked Sendable {
    /// A session configuration whose every request this answers.
    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfflineURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}
