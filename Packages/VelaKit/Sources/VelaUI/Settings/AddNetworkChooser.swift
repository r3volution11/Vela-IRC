// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// iPhone and iPad: what Add Network asks first.
#if os(iOS)

import SwiftUI
import VelaCore
import VelaTheme

/// Add Network on iPhone and iPad: a choice first, then the form for it.
/// Vela leaves IRC while it's in the background there, so a bouncer, which
/// stays in your channels and keeps what you miss, comes first and says
/// why; connecting directly is the other choice. Each form has Back to
/// return here. (The Mac, which stays connected, opens the full form.)
struct AddNetworkSheet: View {
    enum Choice {
        case bouncer, direct
    }

    @State private var choice: Choice?

    init(choice: Choice? = nil) {
        _choice = State(initialValue: choice)
    }

    var body: some View {
        switch choice {
        case nil:
            AddNetworkChooser { choice = $0 }
        case .bouncer:
            NetworkEditorView(target: .newBouncer) { choice = nil }
        case .direct:
            NetworkEditorView(target: .new) { choice = nil }
        }
    }
}

/// The two ways in, as cards, and what a bouncer is.
struct AddNetworkChooser: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let choose: (AddNetworkSheet.Choice) -> Void

    /// The guide's page on bouncers: why one helps on a phone, running
    /// your own, and hosted ones.
    static let guideURL = URL(string: "https://velairc.app/guide/bouncers#why-a-bouncer")!

    var body: some View {
        VStack(spacing: 0) {
            header
            SettingsHairline()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    card(
                        .bouncer,
                        systemImage: "server.rack",
                        title: "Through a Bouncer",
                        badge: "Recommended",
                        text: "A bouncer stays in your channels while Vela is closed, and keeps what's said for you. When you come back, you catch up on everything you missed. Use soju or ZNC, your own or a hosted one."
                    )
                    card(
                        .direct,
                        systemImage: "network",
                        title: "Directly to a Network",
                        badge: nil,
                        text: "Simpler to set up. You're in your channels only while Vela is open: messages sent while it's closed, or after a while in the background, are missed."
                    )
                    Button {
                        openURL(Self.guideURL)
                    } label: {
                        HStack(spacing: 4) {
                            Text("What's a bouncer?")
                            Image(systemName: "arrow.up.right")
                                .font(.ui(size: 10, weight: .bold))
                        }
                        .font(.ui(size: 13, weight: .medium))
                        .foregroundStyle(theme[ThemeKey.accentText])
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isLink)
                    .padding(.horizontal, 4)
                }
                .padding(20)
            }
            SettingsHairline()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(ThemedButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(theme[ThemeKey.settingsSidebarBackground])
        }
        .presentationWidth(560)
        .sheetBackground(theme[ThemeKey.settingsBackground])
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "plus")
                .font(.ui(size: 18, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentForeground])
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme[ThemeKey.accent]))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Add a Network")
                    .font(.ui(size: 16, weight: .bold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                Text("How should Vela connect?")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            }
            Spacer(minLength: 0)
        }
        .padding(20)
    }

    private func card(_ choice: AddNetworkSheet.Choice, systemImage: String, title: String, badge: String?, text: String) -> some View {
        let recommended = badge != nil
        return Button {
            choose(choice)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.ui(size: 17, weight: .medium))
                    .foregroundStyle(recommended ? theme[ThemeKey.accentForeground] : theme[ThemeKey.accentText])
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(recommended ? theme[ThemeKey.accent] : theme[ThemeKey.accent].opacity(0.12))
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.ui(size: 15, weight: .semibold))
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                        if let badge {
                            Text(badge)
                                .font(.ui(size: 10.5, weight: .semibold))
                                .foregroundStyle(theme[ThemeKey.accentForeground])
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(theme[ThemeKey.accent]))
                        }
                    }
                    Text(text)
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .padding(.top, 10)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme[ThemeKey.settingsControlBackground])
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(recommended ? theme[ThemeKey.accent] : theme[ThemeKey.settingsBorder], lineWidth: recommended ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(text)
    }
}

#endif
