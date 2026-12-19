// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// The one-time offer of the line, when dragging a divider runs slowly. Its
// look isn't settled: the maintainer wants one way to show notices like it
// across the Mac, iPhone and iPad first. Until then, it's a banner across
// the top of the tiles.

/// When to offer the line: a drag of at least 0.4 s is slow when it ran
/// under 30 frames a second, or more than a third of its frames took over
/// 50 ms. Three slow drags of the last five, and it's offered, once.
struct TileDragSlowness {
    private(set) var recent: [Bool] = []

    /// Notes a drag; returns whether to offer the line now.
    mutating func noteDrag(seconds: Double, frames: Int, longFrames: Int) -> Bool {
        guard seconds >= 0.4, frames > 0 else { return false }
        let slow = Double(frames) / seconds < 30 || Double(longFrames) / Double(frames) > 1.0 / 3
        recent = Array((recent + [slow]).suffix(5))
        return recent.filter { $0 }.count >= 3
    }

    /// The device remembers it was offered, whatever the answer.
    static let offeredKey = "tiles.lineOffered"
}

/// The offer: a bar across the top of the tiles, there until it's
/// answered. VoiceOver hears it as it comes.
struct TileDragOfferView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast

    private static let title = "Show a Line While Dragging?"

    var body: some View {
        banner
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Self.title)
            .onAppear {
                StatusAnnouncement.post("\(Self.title) Moving the tiles was slow on this Mac.")
            }
    }

    private var banner: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.split.2x1")
                .font(.ui(size: 15, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accent])
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title)
                    .font(.ui(size: 13, weight: .semibold))
                Text("Moving the tiles was slow on this Mac. A line can show where the divider goes, and the tiles move when you let go.")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            keepButton("Keep Moving Tiles")
            lineButton
        }
        .foregroundStyle(theme[ThemeKey.popoverForeground])
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(theme[ThemeKey.popoverBackground])
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast))
        }
    }

    private var lineButton: some View {
        Button("Show a Line") {
            app.settings[.navigationTileDividerDrag] = .showLine
            uiState.tileFractions.offerShown = false
        }
        .buttonStyle(OfferButtonStyle(prominent: true))
    }

    private func keepButton(_ title: String) -> some View {
        Button(title) { uiState.tileFractions.offerShown = false }
            .buttonStyle(OfferButtonStyle(prominent: false))
    }
}

/// The offer's buttons, in the theme's button colors.
private struct OfferButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(size: 12, weight: prominent ? .semibold : .regular))
            .foregroundStyle(theme[prominent ? ThemeKey.accentForeground : ThemeKey.buttonSecondaryForeground])
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                theme[prominent ? ThemeKey.accent : ThemeKey.buttonSecondaryBackground].opacity(configuration.isPressed ? 0.8 : 1),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
    }
}
