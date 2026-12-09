// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaStore
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// The App Store edition's windows, hosted offscreen and read as
    /// VoiceOver would: the Community Terms in place of a window's content
    /// until Agree, and About and Settings without Vela's own updates.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("App Store edition, hosted", .serialized)
    struct AppStoreEditionHostedTests {
        private final class Hosted {
            let window: NSWindow
            init(window: NSWindow) { self.window = window }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private func host(
            _ view: some View,
            updater: any AppUpdater = DisabledUpdater(reason: .appStore),
            terms: CommunityTermsGate = CommunityTermsGate(isShowing: false, savesAgreement: false),
            size: CGSize
        ) async throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let services = SceneServices(intelligence: .demo(), updates: AppUpdates(updater: updater), communityTerms: terms)
            let content = view
                .velaEnvironment(
                    app: AppModel.demo(),
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: UIState(),
                    services: services,
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            try await settle(window)
            return Hosted(window: window)
        }

        private func settle(_ window: NSWindow) async throws {
            try await Task.sleep(for: .milliseconds(150))
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }

        /// Every accessibility element under `window`, in VoiceOver's order,
        /// with VoiceOver's view of SwiftUI turned on while it looks.
        private func elements(in window: NSWindow) -> [AnyObject] {
            let enhancedInterface = NSSelectorFromString("accessibilitySetEnhancedUserInterfaceAttribute:")
            NSApplication.shared.perform(enhancedInterface, with: NSNumber(value: true))
            defer { NSApplication.shared.perform(enhancedInterface, with: NSNumber(value: false)) }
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

        /// What VoiceOver reads, in order: labels and values.
        private func texts(in window: NSWindow) -> [String] {
            elements(in: window).flatMap { object -> [String] in
                let label = (object.accessibilityLabel?() ?? nil) ?? ""
                let raw: Any?? = object.accessibilityValue?()
                let value = (raw ?? nil) as? String ?? ((raw ?? nil) as? NSAttributedString)?.string ?? ""
                return [label, value].filter { !$0.isEmpty }
            }
        }

        private func element(labeled label: String, in window: NSWindow) -> AnyObject? {
            elements(in: window).first { ($0.accessibilityLabel?() ?? nil) == label }
        }

        // MARK: Community Terms

        @Test func theTermsReadInOrderAndAgreeOpensTheWindow() async throws {
            let terms = CommunityTermsGate(isShowing: true, savesAgreement: false)
            let hosted = try await host(Text("Behind the terms").communityTermsGate(), terms: terms, size: CGSize(width: 900, height: 640))
            defer { hosted.close() }

            let read = texts(in: hosted.window)
            #expect(!read.contains("Behind the terms"))
            let order = [CommunityTerms.title] + CommunityTerms.paragraphs + [CommunityTerms.readTitle, CommunityTerms.agreeTitle]
            let positions = order.map { text in read.firstIndex(of: text) }
            #expect(!positions.contains(nil), "\(read)")
            let found = positions.compactMap { $0 }
            #expect(found == found.sorted(), "VoiceOver reads them in order: \(read)")

            let agree = try #require(element(labeled: CommunityTerms.agreeTitle, in: hosted.window))
            #expect(agree.accessibilityPerformPress?() == true)
            try await settle(hosted.window)
            #expect(!terms.isShowing)
            #expect(texts(in: hosted.window).contains("Behind the terms"))
            #expect(!texts(in: hosted.window).contains(CommunityTerms.title))
        }

        @Test func returnAgrees() async throws {
            let terms = CommunityTermsGate(isShowing: true, savesAgreement: false)
            let hosted = try await host(Text("Behind the terms").communityTermsGate(), terms: terms, size: CGSize(width: 900, height: 640))
            defer { hosted.close() }
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: hosted.window.windowNumber, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
            ))
            _ = hosted.window.performKeyEquivalent(with: event)
            try await settle(hosted.window)
            #expect(!terms.isShowing)
        }

        // MARK: Updates

        @Test func aboutHasNoUpdatesInTheAppStoreEdition() async throws {
            let hosted = try await host(AboutView(), size: CGSize(width: 440, height: 620))
            defer { hosted.close() }
            #expect(element(labeled: "Check for Updates", in: hosted.window) == nil)
            #expect(element(labeled: "Check for updates automatically", in: hosted.window) == nil)
            #expect(texts(in: hosted.window).contains("Vela was made with the help of AI."))
        }

        @Test func settingsHasNoUpdatesPaneInTheAppStoreEdition() async throws {
            let key = "Vela.settingsPane"
            let saved = UserDefaults.standard.string(forKey: key)
            defer { UserDefaults.standard.set(saved, forKey: key) }
            // Updates, chosen in the direct download on this Mac (they share
            // their preferences), opens Presets instead.
            let hosted = try await host(SettingsRootView(initialPane: .updates), size: CGSize(width: 820, height: 600))
            defer { hosted.close() }
            let read = texts(in: hosted.window)
            #expect(!read.contains("Updates"), "\(read)")
            #expect(read.contains("Presets"))
            #expect(!read.contains { $0.contains("Check for Updates") })
        }
    }
}
