// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaFoundation

/// A nick's color comes from its name alone, so it's the same in every
/// conversation and on every device with the same theme.
@Suite("Nick colors")
struct NickColorsTests {
    /// `count` colors evenly around a wheel, one step apart from their
    /// neighbors.
    private func wheel(_ count: Int, similar: Double = 2, reserved: Set<Int> = []) -> NickPaletteGeometry {
        NickPaletteGeometry(distances: (0..<count).map { i in
            (0..<count).map { j in Double(min(abs(i - j), count - abs(i - j))) }
        }, similar: similar, reserved: reserved)
    }

    @Test func aStableCaseInsensitiveHash() {
        #expect(NickColors.preferredIndex(for: "alice", paletteSize: 12) == NickColors.preferredIndex(for: "ALICE", paletteSize: 12))
        #expect(NickColors.preferredIndex(for: "nick[away]", paletteSize: 12) == NickColors.preferredIndex(for: "nick{away}", paletteSize: 12))
        // FNV-1a: the same on every device and across launches.
        #expect(NickColors.preferredIndex(for: "", paletteSize: 12) == Int(2_166_136_261 % 12))
        #expect(NickColors.preferredIndex(for: "kenji", paletteSize: 16) == NickColors.preferredIndex(for: "kenji", paletteSize: 16))
    }

    /// Nothing about the conversation counts: who spoke, or in what order.
    @Test func aNickHasOneColor() {
        let palette = wheel(12)
        let first = NickColors.index(for: "kenji", palette: palette)
        for _ in 0..<3 {
            #expect(NickColors.index(for: "kenji", palette: palette) == first)
            #expect(NickColors.index(for: "KENJI", palette: palette) == first)
        }
        #expect(first == NickColors.preferredIndex(for: "kenji", paletteSize: 12))
    }

    /// 0 is your nick's color and 1 and 11 look like it.
    @Test func nobodyElseGetsYourColor() {
        let palette = wheel(12, reserved: [0, 1, 11])
        // A nick hashed onto a kept-back color gets the nearest one that isn't.
        #expect(palette.usualIndex(0) == 2 || palette.usualIndex(0) == 10)
        #expect(palette.usualIndex(1) == 2)
        #expect(palette.usualIndex(11) == 10)
        #expect(palette.usualIndex(5) == 5)
        for nick in (0..<60).map({ "user\($0)" }) + ["lurker", "r3volution11", "Templarian"] {
            #expect(![0, 1, 11].contains(NickColors.index(for: nick, palette: palette)), "\(nick)")
        }
    }

    /// Something is always left to give out.
    @Test func reservingEverythingReservesNothing() {
        let palette = wheel(4, reserved: [0, 1, 2, 3])
        #expect(palette.reserved.isEmpty)
        #expect(palette.available == [0, 1, 2, 3])
    }
}
