// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
import VelaTestKit
@testable import VelaUI

/// An automation run in the background (`--demo --no-activate`) never asks
/// for attention, so Vela Dev's Dock icon never bounces while someone works
/// (#230). Once on, it stays on for the rest of the test run, which only
/// keeps the run quieter.
@MainActor
@Suite("Automation runs never ask for attention")
struct AttentionRequestsTests {
    @Test func suppressingActivationDropsAttentionRequests() {
        AppActivation.suppress()
        // A second time leaves it on, rather than swapping AppKit's back.
        AttentionRequests.drop()
        #expect(AppActivation.isSuppressed)
        #expect(AttentionRequests.isDropping)

        let dropped = AttentionRequests.dropped
        #expect(NSApplication.shared.requestUserAttention(.criticalRequest) == 0)
        #expect(AttentionRequests.dropped == dropped + 1)
    }
}

extension LinkSelectionTests {
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Automation runs never ask for attention, hosted", .serialized)
    struct AttentionRequestsHostedTests {
        /// AppKit asks for attention itself when a sheet opens in a window
        /// of an app in the background, as Quick Connect does in
        /// `--link-self-test`. That request is dropped too.
        @Test func aSheetInTheBackgroundAsksForNothing() async throws {
            AttentionRequests.drop()
            let window = NSWindow(
                contentRect: NSRect(x: -10_000, y: -10_000, width: 400, height: 300),
                styleMask: [.titled], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            defer { window.close() }
            // On screen (offscreen, never activated): a sheet needs a window that shows.
            window.orderFrontRegardless()
            let sheet = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                styleMask: [.titled], backing: .buffered, defer: false
            )
            sheet.isReleasedWhenClosed = false
            let dropped = AttentionRequests.dropped
            let wasActive = NSApp.isActive
            window.beginSheet(sheet, completionHandler: nil)
            defer { window.endSheet(sheet) }
            #expect(await RunningDeadline.wait(timeout: .seconds(30)) { window.attachedSheet === sheet })
            // An active app isn't asked about (`swift test` never activates it).
            #expect(wasActive || AttentionRequests.dropped > dropped)
        }
    }
}
