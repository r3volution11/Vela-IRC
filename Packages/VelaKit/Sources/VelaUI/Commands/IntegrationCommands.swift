// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Mac-only: Settings → Integrations (Alfred, Raycast, AppleScript).
#if os(macOS)

import SwiftUI
import VelaCore

extension VelaCommandCatalog {
    /// Settings → Integrations in the palette: "Settings: Integrations",
    /// "Integrations: Install Alfred Workflow…" and, once the extension is
    /// in the Raycast Store, "Integrations: Open in Raycast Store". Building
    /// them looks nothing up; running one does.
    var integrationCommands: [VelaCommand] {
        let context = context
        return Self.integrationCommands(
            showPane: {
                context.uiState.settingsEditor.requestedPane = .integrations
                context.openSettings()
            },
            installWorkflow: { alfred in AlfredWorkflow.install(with: alfred) },
            openRaycastStore: RaycastExtension.openStore
        )
    }

    /// Static, so tests can build them. "Install Alfred Workflow…" opens the
    /// workflow in Alfred when Alfred 5 or later is installed, and shows
    /// Settings → Integrations (with Get Alfred) otherwise. The Mac App
    /// Store edition, which doesn't carry the workflow, has "Download Alfred
    /// Workflow" instead (``AlfredWorkflow/Offer``).
    static func integrationCommands(
        workflowOffer: AlfredWorkflow.Offer = AlfredWorkflow.offer(),
        isWorkflowBundled: Bool = AlfredWorkflow.bundledURL != nil,
        isRaycastInStore: Bool = RaycastExtension.isInStore,
        findAlfred: @escaping @MainActor () -> InstalledApp? = { InstalledApp.find(AlfredWorkflow.bundleID) },
        showPane: @escaping @MainActor () -> Void,
        installWorkflow: @escaping @MainActor (InstalledApp) -> Void,
        downloadWorkflow: @escaping @MainActor () -> Void = { Platform.open(AlfredWorkflow.downloadURL) },
        openRaycastStore: @escaping @MainActor () -> Void
    ) -> [VelaCommand] {
        let workflow: VelaCommand = switch workflowOffer {
        case .install:
            VelaCommand(
                id: "integrations.installAlfredWorkflow", category: .integrations, title: "Install Alfred Workflow…",
                summary: "Adds Vela's workflow to Alfred, or shows how to get Alfred",
                keywords: ["alfred", "workflow", "powerpack", "launcher", "import"],
                isEnabled: isWorkflowBundled
            ) {
                if let alfred = findAlfred(), AlfredWorkflow.supports(alfred) {
                    installWorkflow(alfred)
                } else {
                    showPane()
                }
            }
        case .download:
            VelaCommand(
                id: "integrations.downloadAlfredWorkflow", category: .integrations, title: "Download Alfred Workflow",
                summary: "Downloads Vela's Alfred workflow; open the download to add it",
                keywords: ["alfred", "workflow", "powerpack", "launcher", "import", "install", "download"]
            ) {
                downloadWorkflow()
            }
        }
        var commands = [
            VelaCommand(
                id: "settings.integrations", category: .settings, title: "Integrations",
                summary: "Sets up Alfred, Raycast, Siri, Shortcuts and Spotlight",
                keywords: ["alfred", "raycast", "shortcuts", "siri", "spotlight", "applescript", "links", "vela://", "extensions", "workflow", "automation", "irc://", "ircs://", "default app"]
            ) {
                showPane()
            },
            workflow,
        ]
        if isRaycastInStore {
            commands.append(VelaCommand(
                id: "integrations.openRaycastStore", category: .integrations, title: "Open in Raycast Store",
                summary: "Opens Vela's extension in the Raycast Store to install it",
                keywords: ["raycast", "extension", "store", "launcher", "install"]
            ) {
                openRaycastStore()
            })
        }
        return commands
    }
}

#endif
