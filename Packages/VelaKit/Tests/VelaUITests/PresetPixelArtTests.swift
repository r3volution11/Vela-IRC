// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaStore
@testable import VelaUI

/// The 8-bit pictures of the preset choices (Settings → Presets and the rows
/// at the top of Appearance).
@MainActor
struct PresetPixelArtTests {
    private static let choices = PresetAxis.allCases.flatMap(\.choices)

    @Test func everyChoiceHasAWholeSprite() throws {
        #expect(PresetPixelArt.sprites.count == Self.choices.count, "a sprite for each choice, and no others")
        let inks = Set(PresetPixelArt.Ink.allCases.map(\.rawValue))
        for choice in Self.choices {
            let sprite = try #require(PresetPixelArt.sprites[choice.id], "\(choice.name)")
            #expect(sprite.count == PresetPixelArt.rows, "\(choice.name)")
            for (row, line) in sprite.enumerated() {
                #expect(line.count == PresetPixelArt.columns, "\(choice.name), row \(row)")
                #expect(Set(line).isSubset(of: inks), "\(choice.name), row \(row): \(Set(line).subtracting(inks))")
            }
        }
    }

    /// The runs drawn cover every pixel once, in the sprite's inks.
    @Test func runsCoverEveryPixel() throws {
        for choice in Self.choices {
            let sprite = try #require(PresetPixelArt.sprites[choice.id])
            let runs = PresetPixelArt.runs(for: choice)
            for row in 0..<PresetPixelArt.rows {
                let line = runs.filter { $0.row == row }.sorted { $0.column < $1.column }
                #expect(line.map(\.length).reduce(0, +) == PresetPixelArt.columns, "\(choice.name), row \(row)")
                let redrawn = String(line.flatMap { Array(repeating: $0.ink.rawValue, count: $0.length) })
                #expect(redrawn == sprite[row], "\(choice.name), row \(row)")
            }
        }
    }

    /// Within a row of choices, no two pictures are the same.
    @Test func choicesInARowLookDifferent() {
        for axis in PresetAxis.allCases {
            let sprites = axis.choices.compactMap { PresetPixelArt.sprites[$0.id] }
            #expect(Set(sprites).count == axis.choices.count, "\(axis.title)")
        }
    }

    /// Only the window layouts are whole windows, with the window buttons.
    @Test func windowLayoutsAreWindowsAndTheRestAreMessages() throws {
        for choice in Self.choices {
            let pixels = try #require(PresetPixelArt.sprites[choice.id]).joined()
            let isWindow = PresetAxis.windowLayout.choices.contains(choice)
            #expect(pixels.contains("r") == isWindow, "\(choice.name)")
            #expect(pixels.contains("w"), "\(choice.name) shows messages")
        }
    }
}
