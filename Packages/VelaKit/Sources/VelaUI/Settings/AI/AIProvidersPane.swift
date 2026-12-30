// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme
import VelaFoundation

/// Settings → AI Providers: where Catch Me Up and Recap's models come
/// from. Apple Intelligence's status, the default model, your providers
/// (added with the setup sheet, or filled in on their rows), and Ollama or
/// LM Studio on this Mac, found when the pane appears and connected in one
/// click. Each feature's own model is in Intelligence; what each provider
/// is sent, and whether it may be, is in AI Privacy.
/// Demo mode's `--add-provider` opens the setup sheet as AI Providers
/// first appears, for screenshots and the App Store's videos:
/// `scripts/run-ios.sh --demo -- --settings-pane aiProviders --add-provider`.
@MainActor
enum AIProviderSetupDemo {
    private static var pending = ProcessInfo.processInfo.arguments.contains("--add-provider")

    /// True once, in demo mode with `--add-provider`.
    static func takeLaunchRequest(isDemo: Bool) -> Bool {
        guard isDemo, pending else { return false }
        pending = false
        return true
    }
}

struct AIProvidersPane: View {
    @Environment(AppModel.self) private var app
    @Environment(IntelligenceServices.self) private var intelligence
    let navigate: (SettingsPane) -> Void

    @State private var setup: AIProviderSetupRequest?
    @State private var finder = LocalModelsFinder()

    static let subtitle = Platform.isMac
        ? "Where Catch Me Up and Recap's models come from: Apple Intelligence, a model running on this Mac, or OpenAI, Anthropic or Google Gemini with your own key."
        : "Where Catch Me Up and Recap's models come from: Apple Intelligence, or OpenAI, Anthropic or Google Gemini with your own key."

    var body: some View {
        let models = intelligence.models
        SettingsPage("AI Providers", subtitle: Self.subtitle, pane: .aiProviders) {
            appleIntelligence
            SettingsSection("Default Model") {
                AIModelSettingRow(
                    title: "Default model",
                    detail: "For Catch Me Up and Recap. Each can choose its own in Intelligence.",
                    key: .intelligenceModel
                )
            }
            AIProvidersSection(navigate: navigate) { setup = AIProviderSetupRequest(start: $0) }
            // Ollama and LM Studio on this Mac, found at its loopback
            // address: nothing an iPhone or iPad runs.
            #if os(macOS)
            LocalModelsSection(finder: finder) { entry in
                setup = AIProviderSetupRequest(start: .connected(providerID: entry.id))
            }
            #endif
        }
        #if os(macOS)
        .onAppear { finder.look(with: models) }
        .onDisappear { finder.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: Platform.didBecomeActiveNotification)) { _ in
            finder.look(with: models)
        }
        #endif
        .onAppear {
            if AIProviderSetupDemo.takeLaunchRequest(isDemo: app.isDemo) {
                setup = AIProviderSetupRequest(start: .choose)
            }
        }
        .sheet(item: $setup) { request in
            AIProviderSetupSheet(request: request, defaultIsApple: models.modelSettings.defaultModel.isApple)
                .sheetCorners()
                .takesKeysFromBehind()
        }
    }

    /// Apple Intelligence's status: ready, or what it needs.
    @ViewBuilder
    private var appleIntelligence: some View {
        let status = intelligence.availability.status
        if status.isAvailable {
            SettingsCallout(.success, status.title, message: Self.appleReady)
        } else {
            SettingsCallout(.info, status.title, message: "\(status.detail) \(Self.appleUnavailable)") {
                if let url = status.settingsURL {
                    Button("Open \(DeviceWords.settingsApp)") { Platform.open(url) }
                        .buttonStyle(ThemedButtonStyle())
                }
            }
        }
    }

    static let appleReady = "Built into \(DeviceWords.system), with nothing to set up or pay for. It's the default for Catch Me Up and Recap until you choose another model."

    static let appleUnavailable = Platform.isMac
        ? "You can use a model of your own instead: one on this Mac, or from OpenAI, Anthropic or Google Gemini."
        : "You can use a model of your own instead, from OpenAI, Anthropic or Google Gemini."
}
