// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore

/// Vela's own symbols, for what SF Symbols has no good picture of, and SF
/// Symbols by their names. Vela's are custom symbols in `Symbols.xcassets`
/// (drawn by `design/symbols`), so they follow the text's size and the
/// menu's color as SF Symbols do.
enum VelaSymbol {
    /// The image named `name`: one of Vela's own (`UserMenu.recapSymbol`)
    /// or an SF Symbol.
    static func image(_ name: String) -> Image {
        name == UserMenu.recapSymbol ? Image(name, bundle: .module) : Image(systemName: name)
    }

    #if os(macOS)
    /// For an `NSMenu`.
    static func nsImage(_ name: String) -> NSImage? {
        name == UserMenu.recapSymbol
            ? NSImage(symbolName: name, bundle: .module, variableValue: 0)
            : NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
    #endif
}
