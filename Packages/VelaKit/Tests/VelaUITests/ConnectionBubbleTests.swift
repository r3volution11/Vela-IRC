// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIRC
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// The bubble for a network that stopped at a login it turned down,
    /// hosted offscreen and read as VoiceOver would.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Connection bubble, hosted", .serialized)
    struct ConnectionBubbleHostedTests {
        /// Every accessibility element under `window`, with VoiceOver's
        /// view of SwiftUI turned on while it looks.
        private func elements(in window: NSWindow) -> [AnyObject] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found: [AnyObject] = []
            func walk(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                found.append(object)
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    walk(child as AnyObject, depth: depth + 1)
                }
            }
            walk(window, depth: 0)
            return found
        }

        /// The labels and values VoiceOver reads, in order.
        private func labels(in window: NSWindow) -> [String] {
            elements(in: window).flatMap { object -> [String] in
                let label = (object.accessibilityLabel?() ?? nil) ?? ""
                let raw: Any?? = object.accessibilityValue?()
                let value = (raw ?? nil) as? String ?? ""
                return [label, value].filter { !$0.isEmpty }
            }
        }

        @Test func aLoginTurnedDownSaysSoWithEditNetwork() async throws {
            let app = AppModel.demo()
            await app.ready()
            let session = try #require(app.sessions.first)
            // As the server's events come: logins offered, the login turned
            // down, then the connection it ends.
            session.handle(.capabilitiesChanged(["sasl"]))
            session.handle(.saslFinished(success: false, account: nil, message: "Invalid account credentials"))
            session.handle(.disconnected(reason: "SASL authentication failed: Invalid account credentials"))
            #expect(session.stoppedAtLogin != nil)

            let uiState = UIState()
            let size = CGSize(width: 520, height: 120)
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let content = ConnectionBubble(session: session)
                .velaEnvironment(
                    app: app,
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: uiState,
                    services: SceneServices(intelligence: .demo(), updates: AppUpdates(updater: DemoUpdater())),
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }
            try await Task.sleep(for: .milliseconds(300))
            window.contentView?.layoutSubtreeIfNeeded()

            let all = labels(in: window)
            #expect(all.contains("\(session.displayName) didn't accept your login"), "\(all)")
            #expect(all.contains("Edit Network…"))
            #expect(!all.contains("Reconnect"), "Edit Network… in its place")
            let edit = try #require(elements(in: window).first { ($0.accessibilityLabel?() ?? nil) == "Edit Network…" })
            #expect(edit.accessibilityPerformPress?() == true)
            #expect(uiState.networkEditor == .existing(session.id), "opens the network's editor")
        }
    }
}

/// The bubble over the messages that says the open conversation's network
/// is connecting, offline or back.
@Suite("Connection bubble")
struct ConnectionBubbleTests {
    @Test func aConnectedNetworkShowsNothing() {
        var model = ConnectionBubbleModel()
        model.observe(.connected)
        #expect(model.kind == nil)
    }

    @Test func connectingThenBackSaysSoForAMoment() {
        var model = ConnectionBubbleModel()
        model.observe(.connecting)
        #expect(model.kind == .connecting)
        model.observe(.registering)
        #expect(model.kind == .connecting)
        model.observe(.connected)
        #expect(model.kind == .connected)
        model.connectedShown()
        #expect(model.kind == nil)
    }

    @Test func offlineStaysUntilClosedAndComesBackAfterTheNextTry() {
        var model = ConnectionBubbleModel()
        model.observe(.connected)
        model.observe(.disconnected)
        #expect(model.kind == .offline)
        model.close()
        #expect(model.kind == nil)
        // Still offline: it stays closed.
        model.observe(.disconnected)
        #expect(model.kind == nil)
        // A try that fails shows it again.
        model.observe(.connecting)
        #expect(model.kind == .connecting)
        model.observe(.disconnected)
        #expect(model.kind == .offline)
    }

    @Test func connectingCantBeClosedAway() {
        var model = ConnectionBubbleModel()
        model.observe(.connecting)
        model.close()
        model.observe(.registering)
        #expect(model.kind == .connecting)
    }

    @Test func connectedShownLeavesOtherStatesAlone() {
        var model = ConnectionBubbleModel()
        model.observe(.disconnected)
        model.connectedShown()
        #expect(model.kind == .offline)
    }
}
