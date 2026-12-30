// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI

/// The label of a menu that AppKit draws for SwiftUI on the Mac (a `Menu`
/// with `.menuStyle(.borderlessButton)`, or `.menuStyle(.button)` in the
/// default button style): words and an SF Symbol, with a name for VoiceOver
/// that isn't the words, such as "Network presets" for "Presets" (#220).
///
/// The menu's own `.accessibilityLabel` doesn't reach every name AppKit's
/// menu button has. Once its window has been in the background, on macOS 26
/// and 27, its title is the label's words, which VoiceOver reads first:
/// "Presets, menu button". And on macOS 27 a borderless menu's description
/// is its image's ("List" for `list.bullet`, "add" for `plus`). This names
/// the label with `accessibilityName`, which keeps the title, and for a
/// borderless menu describes its image with it too. Keep the menu's
/// `.accessibilityLabel` as well, with the same name. On iPhone and iPad,
/// where that alone names the menu, it's a plain `Label`.
///
/// Nothing drawn changes. The image is the same symbol, and the title stays
/// a localized key: a `Text` of a `String` is drawn a little differently in
/// the menu button (a few pixels of each letter).
struct NamedMenuLabel: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let accessibilityName: String
    private let describesImage: Bool

    /// `describesImage`: whether the image says `accessibilityName` too,
    /// for a borderless menu, whose image AppKit draws. A
    /// `.menuStyle(.button)` menu passes `false`: macOS 27 draws that
    /// label itself, where the described image comes out two points wider,
    /// and neither macOS describes that menu by its image.
    init(_ title: LocalizedStringKey, systemImage: String, accessibilityName: String, describesImage: Bool = true) {
        self.title = title
        self.systemImage = systemImage
        self.accessibilityName = accessibilityName
        self.describesImage = describesImage
    }

    var body: some View {
        #if os(macOS)
        if describesImage {
            Label {
                Text(title)
            } icon: {
                Self.image(systemImage, describedAs: accessibilityName)
            }
            .accessibilityLabel(accessibilityName)
        } else {
            Label(title, systemImage: systemImage)
                .accessibilityLabel(accessibilityName)
        }
        #else
        Label(title, systemImage: systemImage)
        #endif
    }

    #if os(macOS)
    /// The symbol, describing itself as `description`. A SwiftUI
    /// `Image(systemName:)` comes to AppKit with the symbol's own
    /// description, whatever its accessibility label.
    static func image(_ systemName: String, describedAs description: String) -> Image {
        guard let image = NSImage(systemSymbolName: systemName, accessibilityDescription: description) else {
            return Image(systemName: systemName)
        }
        return Image(nsImage: image)
    }
    #endif
}
