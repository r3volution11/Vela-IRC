// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import Testing
import VelaCore
@testable import VelaUI

@Suite("Vela's own symbols")
struct VelaSymbolTests {
    /// The asset catalog has it, as a template that takes a menu's color.
    @Test func recapsSymbolLoads() throws {
        let image = try #require(VelaSymbol.nsImage(UserMenu.recapSymbol))
        #expect(image.isTemplate)
        #expect(image.size.width > 8)
        #expect(VelaSymbol.nsImage("trash") != nil)
    }
}
#endif
