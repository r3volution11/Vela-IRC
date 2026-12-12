// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaIntelligence
import VelaStore
@testable import VelaUI

/// `--ai-providers`: demo mode's AI providers in Settings → AI Providers
/// and AI Privacy (the App Store's screenshots), only when asked for.
@MainActor
@Suite("--ai-providers")
struct DemoProvidersArgumentTests {
    private func settings(in directory: URL) -> SettingsStore {
        SettingsStore(fileURL: directory.appending(path: "settings.json"), watchForChanges: false)
    }

    @Test func listsTheDemoProviders() {
        let directory = FileManager.default.temporaryDirectory.appending(path: "vela-demo-ai-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = settings(in: directory)
        let intelligence = DemoArguments.intelligence(for: ["Vela", "--demo", "--ai-providers"], settings: settings)
        #expect(intelligence.models.providers == DemoProviders.entries(onMac: Platform.isMac))
        #expect(settings[.intelligenceProviders] == intelligence.models.providers)
        #expect(intelligence.models.modelSettings.defaultModel.isApple)
    }

    /// Without it, the demo is Apple Intelligence's alone, as always:
    /// no providers, and none can be added.
    @Test func otherwiseAppleAlone() {
        let directory = FileManager.default.temporaryDirectory.appending(path: "vela-demo-ai-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = settings(in: directory)
        let intelligence = DemoArguments.intelligence(for: ["Vela", "--demo", "--settings-pane", "aiProviders"], settings: settings)
        #expect(intelligence.models.providers.isEmpty)
        #expect(!intelligence.models.canAddProviders)
        #expect(settings[.intelligenceProviders].isEmpty)
    }
}
