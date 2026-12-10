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

/// Increase Contrast in the interface as well as the theme: when it's on
/// (`\.increasesContrast`), and what it strengthens (`ContrastStrength`).
/// Also the tabs' italic for parted channels and offline networks with
/// Differentiate Without Color.
@MainActor
@Suite("Increase Contrast in the interface")
struct IncreasedContrastTests {
    private static func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    // MARK: The rule

    @Test func dimmedTextAndStatesAreDimmedHalfAsMuch() {
        typealias Strength = ContrastStrength
        #expect(Strength.secondaryOpacity(0.6, increasesContrast: false) == 0.6)
        #expect(Self.close(Strength.secondaryOpacity(0.6, increasesContrast: true), 0.8))
        #expect(Self.close(Strength.secondaryOpacity(0.5, increasesContrast: true), 0.75))
        #expect(Strength.secondaryOpacity(1, increasesContrast: true) == 1)
        // What was dimmer stays dimmer, and nothing dimmed becomes opaque,
        // so a dimmed state still shows.
        let bases = [0.4, 0.5, 0.55, 0.6, 0.62, 0.65, 0.7, 0.75, 0.8, 0.85]
        let raised = bases.map { Strength.secondaryOpacity($0, increasesContrast: true) }
        #expect(raised == raised.sorted())
        #expect(zip(bases, raised).allSatisfy { base, raised in raised > base && raised < 1 })
    }

    @Test func bordersDrawAtFullStrength() {
        #expect(ContrastStrength.borderOpacity(0.6, increasesContrast: false) == 0.6)
        #expect(ContrastStrength.borderOpacity(0.5, increasesContrast: true) == 1)
    }

    @Test func focusRingsAndDividersAreAPointThicker() {
        #expect(ContrastStrength.lineWidth(2, increasesContrast: false) == 2)
        #expect(ContrastStrength.lineWidth(2, increasesContrast: true) == 3)
        #expect(ContrastStrength.lineWidth(1, increasesContrast: true) == 2)
    }

    // MARK: When it's on

    private func store(_ settings: ThemeSettings) -> (ThemeStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: "VelaContrastTests-\(UUID().uuidString)")
        let store = ThemeStore(userThemesDirectory: directory, settings: settings, systemAppearance: .dark)
        store.reload()
        return (store, directory)
    }

    @Test func onWithAHighContrastThemeOrTheSystemsIncreaseContrast() {
        let (store, directory) = store(ThemeSettings(themeName: "Vela Twilight", highContrast: .never))
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!AccessibilityPreferences.increasesContrast(themeStore: store))

        // The system's Increase Contrast, with the theme left alone
        // (`appearance.increaseContrast` never): the interface still
        // strengthens.
        store.updateSystemIncreasesContrast(true)
        #expect(store.currentInfo?.isHighContrast == false)
        #expect(AccessibilityPreferences.increasesContrast(themeStore: store))
        store.updateSystemIncreasesContrast(false)

        // A high-contrast theme standing in…
        store.settings.highContrast = .always
        #expect(store.currentInfo?.isHighContrast == true)
        #expect(AccessibilityPreferences.increasesContrast(themeStore: store))

        // …or picked.
        store.settings.highContrast = .never
        store.settings.themeName = "Vela Night High Contrast"
        #expect(AccessibilityPreferences.increasesContrast(themeStore: store))
        store.settings.themeName = "Vela Twilight"
        #expect(!AccessibilityPreferences.increasesContrast(themeStore: store))
    }

    @Test func aHighContrastDraftInTheThemeEditorCounts() {
        let (store, directory) = store(ThemeSettings(themeName: "Vela Twilight", highContrast: .never))
        defer { try? FileManager.default.removeItem(at: directory) }
        store.draft = ThemeDefinition(name: "Mine", type: .dark, include: "Vela Night High Contrast", highContrast: true)
        #expect(AccessibilityPreferences.increasesContrast(themeStore: store))
        store.draft = ThemeDefinition(name: "Mine", type: .dark, include: "Vela Night High Contrast")
        #expect(!AccessibilityPreferences.increasesContrast(themeStore: store))
    }

    @Test func preferencesCarryIt() {
        #expect(AccessibilityPreferences(increasesContrast: true).increasesContrast)
        #expect(!AccessibilityPreferences().increasesContrast)
    }

    /// Settings' subtitles, footers and row details: at full strength with
    /// Increase Contrast on the Mac, whose 1x screens draw small text too
    /// thin for its secondary color (Apple's audit failed it on CI's
    /// runner); secondary otherwise, and on iPhone and iPad.
    @Test func settingsNotesAreAtFullStrengthOnTheMac() {
        typealias Note = SettingsNoteForeground
        #expect(Note.colorKey(increasesContrast: true, isMac: true) == ThemeKey.settingsForeground)
        #expect(Note.colorKey(increasesContrast: false, isMac: true) == ThemeKey.settingsSecondaryForeground)
        #expect(Note.colorKey(increasesContrast: true, isMac: false) == ThemeKey.settingsSecondaryForeground)
        #expect(Note.colorKey(increasesContrast: false, isMac: false) == ThemeKey.settingsSecondaryForeground)
    }

    // MARK: Tabs

    @Test func inactiveTabsAreItalicOnlyWithDifferentiateWithoutColor() {
        #expect(TabInactiveMark.isItalic(isInactive: true, differentiatesWithoutColor: true))
        #expect(!TabInactiveMark.isItalic(isInactive: true, differentiatesWithoutColor: false))
        #expect(!TabInactiveMark.isItalic(isInactive: false, differentiatesWithoutColor: true))
    }

    @Test func anItalicTitleHasRoomForItsLean() {
        let widths = TabTextWidths()
        for size in [10.5, 12, 15] as [CGFloat] {
            let lean = widths.italicLean(size: size)
            #expect(lean >= 1 && lean <= (size * 0.3).rounded(.up), "\(size): \(lean)")
            #expect(widths.italicLean(size: size) == lean)
        }
        func width(italic: Bool) -> CGFloat {
            let title = TabTitle(text: "vela-dev", fontSize: 12, weight: .semibold, color: .white, maxWidth: 300, fadeLength: 14, italic: italic)
            return NSHostingView(rootView: title.fixedSize()).fittingSize.width
        }
        #expect(abs(width(italic: true) - width(italic: false) - TabTextWidths.shared.italicLean(size: 12)) <= 0.5)
    }
}

extension LinkSelectionTests {
    /// `VelaEnvironmentModifier` hands views `\.increasesContrast` from the
    /// theme store, in an offscreen window.
    @MainActor
    @Suite("Increase Contrast reaches views", .serialized)
    struct IncreasedContrastHostedTests {
        private final class Seen {
            var increasesContrast: Bool?
        }

        private struct Probe: View {
            @Environment(\.increasesContrast) private var increasesContrast
            let seen: Seen

            var body: some View {
                Color.clear.onChange(of: increasesContrast, initial: true) { _, value in
                    seen.increasesContrast = value
                }
            }
        }

        private func settle(_ window: NSWindow) async throws {
            for _ in 0..<3 {
                try await Task.sleep(for: .milliseconds(60))
                window.contentView?.layoutSubtreeIfNeeded()
            }
        }

        @Test func aHighContrastThemeTurnsItOn() async throws {
            let directory = FileManager.default.temporaryDirectory.appending(path: "VelaContrastHosted-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: directory) }
            let app = AppModel.demo()
            app.settings[.appearanceSwitching] = .fixed
            app.settings[.appearanceTheme] = "Vela Twilight"
            app.settings[.appearanceIncreaseContrast] = .always
            let themeStore = ThemeStore(userThemesDirectory: directory, settings: ThemeSettings(settings: app.settings))
            themeStore.reload()
            let seen = Seen()
            let window = NSWindow(
                contentRect: CGRect(x: -9000, y: -9000, width: 120, height: 80),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }
            window.contentView = NSHostingView(rootView: Probe(seen: seen)
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(width: 120, height: 80))
            try await settle(window)
            #expect(seen.increasesContrast == true)

            // Back to the chosen theme: only the system's setting is left.
            app.settings[.appearanceIncreaseContrast] = .never
            try await settle(window)
            #expect(themeStore.currentInfo?.isHighContrast == false)
            #expect(seen.increasesContrast == SystemContrast.isIncreased)
        }
    }
}
