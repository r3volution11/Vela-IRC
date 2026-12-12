// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaStore
import VelaTheme
@testable import VelaUI

// Debug builds only: they count the scene's draws.
#if DEBUG
extension LinkSelectionTests {
    /// Find Your People makes room for results without drawing the welcome
    /// scene again frame by frame: collapsing it only shows less of it.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Find Your People: searching", .serialized)
    struct FindYourPeopleTests {
        struct Host: View {
            let model: ChannelSearchModel
            let results: SetupGuideDesign.Results
            @AccessibilityFocusState private var titleFocused: Bool

            var body: some View {
                FindYourPeopleView(
                    model: model, header: .hero, title: "Welcome to Vela",
                    subtitle: "Find a channel to start, or bring your own network.",
                    titleFocus: $titleFocused, results: results
                ) {
                    EmptyView()
                } below: {
                    EmptyView()
                } footer: {
                    Text("Add a Network or Bouncer…")
                }
            }
        }

        @Test(arguments: SetupGuideDesign.Results.allCases)
        func searchingNeverRedrawsTheSceneFrameByFrame(_ results: SetupGuideDesign.Results) async throws {
            let app = AppModel.demo(networks: false)
            await app.ready()
            let model = ChannelSearchModel(discovery: app.discovery, waitsToBeAsked: true)
            let host = NSHostingView(rootView: Host(model: model, results: results)
                .environment(app)
                .environment(UIState())
                .environment(\.theme, ResolvedTheme.fallbackDark)
                .background(ResolvedTheme.fallbackDark[ThemeKey.chatBackground]))
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: 1000, height: 860), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }
            func settle(_ milliseconds: Int = 150) async throws {
                try await Task.sleep(for: .milliseconds(milliseconds))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
            }

            try await settle()
            try await settle()
            let shown = WelcomeSceneView.drawCount

            // A topic: the scene makes room (a spring of about 0.35 s),
            // and the results come in where the topics were.
            model.topic = DiscoveryTopic.all.first { $0.id == "programming" }
            for _ in 0..<6 { try await settle(100) }
            let searching = WelcomeSceneView.drawCount
            // R3 draws its backdrop once; the scene itself never again.
            #expect(searching - shown <= (results == .r3 ? 1 : 0), "\(results): drew \(searching - shown) times while making room")

            // Cleared: the scene comes back, still without redrawing.
            model.topic = nil
            for _ in 0..<6 { try await settle(100) }
            #expect(WelcomeSceneView.drawCount == searching, "\(results): redrew coming back")
        }
    }
}
#endif
