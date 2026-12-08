// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore

extension VelaCommandCatalog {
    /// "Settings: Intelligence", "Settings: AI Providers" and "Settings: AI
    /// Privacy", each opening its pane.
    var aiSettingsCommands: [VelaCommand] {
        let context = context
        return Self.aiSettingsCommands { pane in
            context.uiState.settingsEditor.requestedPane = pane
            context.openSettings()
        }
    }

    /// Static, so tests can build them.
    static func aiSettingsCommands(showPane: @escaping (SettingsPane) -> Void) -> [VelaCommand] {
        [
            VelaCommand(
                id: "settings.intelligence", category: .settings, title: SettingsPane.intelligence.title,
                summary: "Sets up Catch Me Up, Recap, translation and Writing Tools",
                keywords: ["catch me up", "recap", "summary", "translate", "translation", "writing tools", "apple intelligence"]
            ) {
                showPane(.intelligence)
            },
            VelaCommand(
                id: "settings.aiProviders", category: .settings, title: SettingsPane.aiProviders.title,
                summary: "Sets up your own AI providers, keys and local models",
                keywords: ["models", "api key", "openai", "anthropic", "claude", "gemini", "ollama", "lm studio", "local", "apple intelligence", "byok"]
            ) {
                showPane(.aiProviders)
            },
            VelaCommand(
                id: "settings.aiPrivacy", category: .settings, title: SettingsPane.aiPrivacy.title,
                summary: "Shows what Vela sends to AI models, and where",
                keywords: ["privacy", "consent", "permission", "withdraw", "what's sent", "data", "openai", "anthropic", "claude", "gemini"]
            ) {
                showPane(.aiPrivacy)
            },
        ]
    }

    /// Your own AI models in the palette: "AI: Set Default Model…" and
    /// "AI: Manage Providers…" (Settings → AI Providers), and, where there's another model to
    /// choose, "Buffer: Catch Me Up With…" and "Buffer: Recap With…".
    var aiModelCommands: [VelaCommand] {
        guard let intelligence = context.intelligence else { return [] }
        let context = context
        return Self.aiModelCommands(
            app: context.app,
            intelligence: intelligence,
            openPalette: { Self.togglePalette(.models($0), uiState: context.uiState, openWindow: context.openWindow) },
            manageProviders: { AIModelActions.openSettings(uiState: context.uiState, openSettings: context.openSettings) }
        )
    }

    /// Static, so tests can build them; `openPalette` opens the palette's
    /// model list for a purpose.
    static func aiModelCommands(
        app: AppModel,
        intelligence: IntelligenceServices,
        openPalette: @escaping (AIModelPickerPurpose) -> Void,
        manageProviders: @escaping () -> Void
    ) -> [VelaCommand] {
        let models = intelligence.models
        var commands = [
            VelaCommand(
                id: "ai.setDefaultModel", category: .ai, title: "Set Default Model…",
                summary: "Picks the model Catch Me Up and Recap use by default",
                keywords: ["model", "openai", "anthropic", "claude", "gemini", "ollama", "apple intelligence", "provider", "llm"],
                detail: models.title(for: models.modelSettings.defaultModel)
            ) {
                openPalette(.defaultModel)
            },
            VelaCommand(
                id: "ai.manageProviders", category: .ai, title: "Manage Providers…",
                summary: "Opens Settings to add or change AI providers and their models",
                keywords: ["api key", "openai", "anthropic", "claude", "gemini", "ollama", "lm studio", "models", "byok"]
            ) {
                manageProviders()
            },
        ]
        guard models.hasChoices, let buffer = app.selectedBuffer else { return commands }
        if app.settings[.intelligenceCatchUp], buffer.kind != .server {
            commands.append(VelaCommand(
                id: "buffer.catchUpWith", category: .buffer, title: "Catch Me Up With…",
                summary: "Picks a model, then summarizes what you missed in this channel",
                keywords: ["summary", "summarize", "model", "openai", "anthropic", "claude", "gemini", "ollama", "unread"]
            ) {
                openPalette(.catchUp(buffer.id))
            })
        }
        if RecapActions.isOffered(app.settings) {
            var scope = RecapActions.scope(for: buffer, intelligence: intelligence)
            scope.output = .summary
            commands.append(VelaCommand(
                id: "buffer.recapWith", category: .buffer, title: "Recap With…",
                summary: "Picks a model, then sums up what you missed in this channel",
                keywords: ["recap", "summary", "report", "model", "openai", "anthropic", "claude", "gemini", "ollama"]
            ) {
                openPalette(.recap(scope))
            })
        }
        return commands
    }
}
