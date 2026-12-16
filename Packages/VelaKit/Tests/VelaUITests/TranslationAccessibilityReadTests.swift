// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaIntelligence
import VelaTestKit
@testable import VelaUI

/// The demo's canned translations, held back until the test lets them
/// through, so they land after an accessibility app has read the window.
private final class HeldTranslator: MessageTranslator {
    private let canned = CannedTranslator(translations: CannedTranslator.demoTranslations)
    private var isHeld = true
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Lets every translation asked for, and any asked for later, finish.
    func release() {
        isHeld = false
        let waiting = waiting
        self.waiting = []
        for continuation in waiting { continuation.resume() }
    }

    func status(from source: Locale.Language, to target: Locale.Language) async -> TranslationPairStatus {
        await canned.status(from: source, to: target)
    }

    func translate(_ texts: [String], from source: Locale.Language, to target: Locale.Language) async throws -> [String] {
        if isHeld { await withCheckedContinuation { waiting.append($0) } }
        return try await canned.translate(texts, from: source, to: target)
    }

    func supportedLanguages() async -> [Locale.Language] {
        await canned.supportedLanguages()
    }
}

/// Voice Control, Switch Control, Accessibility Inspector and automation
/// tools read the whole window, and read it again as it changes. On
/// macOS 27, a selectable `Text` with a label of its own that appears after
/// such a read sent SwiftUI recursing through its text interaction view
/// until the stack overflowed, on the next read: Vela 2.0 crashed as
/// #vela-offtopic's translations landed. The translated text is its own
/// accessibility element now. Without that, this test takes the test
/// process down rather than failing. (macOS 26 draws selectable text
/// another way, which never recursed, so there it passes either way.)
@MainActor
@Suite("Translations: accessibility apps reading the window", .serialized)
struct TranslationAccessibilityReadTests {
    /// Every label and value in the window's accessibility tree, as an
    /// accessibility app sees it with enhanced accessibility on.
    private func readTree(_ window: NSWindow) -> [String] {
        var texts: [String] = []
        func visit(_ object: AnyObject) {
            if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { texts.append(label) }
            if let value = Self.value(of: object), !value.isEmpty { texts.append(value) }
            for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
        }
        visit(window)
        return texts
    }

    /// The element's value as text, as `accessibilityValue()` gives it.
    private static func value(of object: AnyObject) -> String? {
        let selector = NSSelectorFromString("accessibilityValue")
        guard let object = object as? NSObject, object.responds(to: selector) else { return nil }
        let value = object.perform(selector)?.takeUnretainedValue()
        return value as? String ?? (value as? NSAttributedString)?.string
    }

    @Test func aTranslationThatLandsAfterAReadIsReadSafely() async throws {
        let translator = HeldTranslator()
        defer { translator.release() }
        let translations = TranslationStore(translator: translator)
        let hosted = try await KeyboardHostedWindow.show(
            size: CGSize(width: 1100, height: 600),
            configure: { app in
                // The demo translates #vela-offtopic by itself.
                if let offtopic = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela-offtopic") {
                    app.select(offtopic)
                }
            },
            content: { AnyView(MainWindowView().environment(translations)) }
        )
        defer { hosted.close() }
        let buffer = try #require(hosted.app.selectedBuffer)
        try #require(buffer.name == "#vela-offtopic")
        let spanishLine = try #require(buffer.lines.first { $0.nick == "marisol" && $0.text.hasPrefix("¡Qué envidia!") })
        let japaneseLine = try #require(buffer.lines.first { $0.nick == "kenji" })
        let spanish = Locale.Language(identifier: "es").translationDisplayName()

        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }

        // The first read: the translations are on their way.
        let before = readTree(hosted.window)
        #expect(before.contains("Translating from \(spanish)"))

        // They land, and the window settles.
        translator.release()
        let landed = await RunningDeadline.wait(timeout: .seconds(45)) {
            [spanishLine, japaneseLine].allSatisfy {
                if case .translated = translations.state(for: $0.id) { true } else { false }
            }
        }
        try #require(landed, "the translations never landed")
        try await hosted.settle()

        // The second read, until the translation shows in it: before the
        // fix, it never returned.
        let translated = "So jealous! Here in Madrid the sky was clear, but you couldn't see a thing."
        var after: [String] = []
        let read = await RunningDeadline.wait(timeout: .seconds(45), every: .milliseconds(100)) {
            after = readTree(hosted.window)
            return after.contains("Translated from \(spanish): \(translated)")
        }
        #expect(read, "the translation's label never reached the accessibility tree")

        // The message, as VoiceOver reads it, still has its translation
        // after the text ("…, translated from Spanish: So jealous! …, 2:20 PM").
        #expect(after.contains { $0.hasPrefix("marisol, ¡Qué envidia!") && $0.contains(", translated from \(spanish): \(translated)") })
    }
}
