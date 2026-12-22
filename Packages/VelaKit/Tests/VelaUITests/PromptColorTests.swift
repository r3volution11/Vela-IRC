// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// An empty text field's prompt is drawn in the color its `prompt:`
    /// text is given, with the keyboard in the field and without
    /// (`promptColor`). macOS 26 drew it in the system's gray, whatever the
    /// theme said (#60); macOS 27 draws it in the color by itself.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Prompt colors, hosted", .serialized)
    struct PromptColorHostedTests {
        /// No system gray comes near it.
        private static let color = Color(red: 1, green: 0, blue: 1)
        private static let prompt = "Prompt in magenta"

        /// The kinds of field Vela gives a colored prompt: plain (most),
        /// growing as you type (the topic editor), with the system's
        /// border (Quick Connect) and secure (its password).
        enum Kind: String, CaseIterable, Sendable {
            case plain, vertical, bordered, secure
        }

        private struct Field: View {
            let kind: Kind
            @State private var text = ""

            var body: some View {
                Group {
                    switch kind {
                    case .plain:
                        TextField("Name", text: $text, prompt: prompt)
                            .promptColor(PromptColorHostedTests.prompt, PromptColorHostedTests.color)
                            .textFieldStyle(.plain)
                    case .vertical:
                        TextField("Name", text: $text, prompt: prompt, axis: .vertical)
                            .promptColor(PromptColorHostedTests.prompt, PromptColorHostedTests.color)
                            .lineLimit(1...4)
                            .textFieldStyle(.plain)
                    case .bordered:
                        TextField("Name", text: $text, prompt: prompt)
                            .promptColor(PromptColorHostedTests.prompt, PromptColorHostedTests.color)
                    case .secure:
                        SecureField("Name", text: $text, prompt: prompt)
                            .promptColor(PromptColorHostedTests.prompt, PromptColorHostedTests.color)
                    }
                }
                .font(.system(size: 20))
                .frame(width: 280)
                .padding(30)
            }

            private var prompt: Text {
                Text(PromptColorHostedTests.prompt).foregroundStyle(PromptColorHostedTests.color)
            }
        }

        /// How many of the window's pixels, as it draws, are the prompt's
        /// magenta (or near it, at the letters' edges).
        private func magentaPixels(in hosted: KeyboardHostedWindow) -> Int {
            let view = hosted.host
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return 0 }
            view.cacheDisplay(in: view.bounds, to: rep)
            var count = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let pixel = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    if pixel.redComponent > 0.75, pixel.greenComponent < 0.35, pixel.blueComponent > 0.75 { count += 1 }
                }
            }
            return count
        }

        private func field(in hosted: KeyboardHostedWindow) -> NSTextField? {
            KeyboardHostedWindow.findAll(in: hosted.host) { view in
                guard let field = view as? NSTextField else { return false }
                return (field.placeholderAttributedString?.string ?? field.placeholderString) == Self.prompt
            }.first as? NSTextField
        }

        @Test(arguments: Kind.allCases)
        func anEmptyFieldsPromptIsInItsColorWithAndWithoutTheKeyboard(_ kind: Kind) async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 360, height: 140), actsAsKey: true, content: { AnyView(Field(kind: kind)) }
            )
            defer { hosted.close() }
            hosted.window.makeFirstResponder(nil)
            let drawn = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                magentaPixels(in: hosted) > 20
            }
            #expect(drawn, "the prompt in its color, without the keyboard")

            let field = try #require(field(in: hosted))
            #expect(hosted.window.makeFirstResponder(field))
            let editing = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                field.currentEditor() != nil && magentaPixels(in: hosted) > 20
            }
            #expect(editing, "the prompt in its color, with the keyboard")
            // And it stays so: the field editor drew its own gray copy.
            try await hosted.settle()
            #expect(field.currentEditor() != nil)
            #expect(magentaPixels(in: hosted) > 20, "still in its color")
        }
    }
}
