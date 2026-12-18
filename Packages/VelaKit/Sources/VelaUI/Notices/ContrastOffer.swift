// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The offer for a theme kept as its authors designed it, with lower
/// contrast than Vela recommends in places (`ThemeAudit.asDesigned`: Dracula
/// today). Vela doesn't recolor the theme; it offers another one, or Increase
/// Contrast where the theme has a high-contrast version of its own.
///
/// It shows at the top of Settings → Appearance's Theme section, beside the
/// theme, until it's answered; and once in the main window, as a card, when
/// the theme arrived another way (the palette, sync, a file). Any answer
/// keeps it away for that theme, on this device (`WindowNotices`). Never
/// while Increase Contrast is on, which already shows a high-contrast theme.
@MainActor
enum ContrastOffer {
    /// Settings → Appearance's Theme section, for `SettingsReveal`.
    static let themeSectionID = "theme"

    /// The theme in use, when the offer is about it: built in, with pairs
    /// kept as designed, and no high-contrast theme in its place.
    static func theme(themeStore: ThemeStore, increasesContrast: Bool) -> ThemeInfo? {
        guard !increasesContrast, !themeStore.usesHighContrast, themeStore.draft == nil,
              let info = themeStore.currentInfo, info.source == .builtIn, !info.isHighContrast,
              !ThemeAudit.fainterInPlainWords(forTheme: info.id).isEmpty else { return nil }
        return info
    }

    /// The theme's own high-contrast version, when Increase Contrast would
    /// show it ("Vela Night High Contrast" for Vela Night): Turn On Increase
    /// Contrast is then the offer. Otherwise Increase Contrast shows another
    /// theme, and Choose a Theme… is the honest offer.
    static func ownHighContrastVersion(of info: ThemeInfo, themeStore: ThemeStore) -> ThemeInfo? {
        guard let partner = themeStore.highContrastPartner(for: info.kind), partner.source == .builtIn,
              partner.name.caseInsensitiveCompare("\(info.name) High Contrast") == .orderedSame else { return nil }
        return partner
    }

    /// What it says, in plain words from the theme check. All of it in the
    /// foreground color: a notice about faint text mustn't be written in it.
    static func words(themeID: String, themeStore: ThemeStore, inSettings: Bool) -> NoticeWords {
        let info = themeStore.themes.first { $0.id == themeID }
        let name = info?.name ?? "This theme"
        // Two examples at most, what people see most often first.
        let fainter = Array(ThemeAudit.fainterInPlainWords(forTheme: themeID).prefix(2))
        let like = fainter.isEmpty ? "" : ", like \(listed(fainter)),"
        let ownVersion = info.flatMap { ownHighContrastVersion(of: $0, themeStore: themeStore) } != nil
        let way = ownVersion
            ? "so its high-contrast version is the way to more contrast."
            : "so another theme is the way to more contrast."
        return NoticeWords(
            symbol: "circle.lefthalf.filled",
            title: "\(name) Has Lower Contrast in Places",
            message: "Some of \(name)'s text\(like) is fainter than Vela recommends. Vela shows themes as their authors made them, \(way)",
            shortMessage: "Some of its text\(like) is fainter than Vela recommends. Vela shows themes as their authors made them.",
            footnote: inSettings ? nil : "You can choose themes in Settings → Appearance.",
            writesInForeground: true,
            spokenKind: "An offer"
        )
    }

    /// The safe choice: keeps the theme as it is, and answers the offer
    /// for good for that theme on this device. Named for the theme ("Keep
    /// Dracula"), so it says what stays.
    static func keepButton(themeName: String, action: @escaping @MainActor () -> Void) -> NoticeButton {
        NoticeButton("Keep \(themeName)", hint: "Keeps \(themeName) as it is. This isn't offered again for it.", action: action)
    }

    /// "a", "a and b", "a, b and c".
    static func listed(_ items: [String]) -> String {
        guard items.count > 1, let last = items.last else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }
}

/// The contrast offer in Settings → Appearance, at the top of the Theme
/// section: inline, beside the theme it's about (Settings is a form, so
/// nothing floats over its controls; the themes move down to make room).
/// At the accessibility text sizes on iPhone and iPad, a sheet over
/// Settings instead, which any answer, a swipe down too, puts away for
/// good.
struct ContrastOfferInline: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.increasesContrast) private var increasesContrast
    @LargeText private var largeText
    /// Shows the high-contrast themes (Choose a Theme…).
    let showHighContrastThemes: () -> Void

    var body: some View {
        let notices = app.notices
        let _ = notices.answers
        if let info = ContrastOffer.theme(themeStore: themeStore, increasesContrast: increasesContrast),
           !notices.isAnswered(.contrastOffer(themeID: info.id)) {
            let notice = WindowNotice.contrastOffer(themeID: info.id)
            let words = ContrastOffer.words(themeID: info.id, themeStore: themeStore, inSettings: true)
            Group {
                if largeText {
                    #if os(iOS)
                    Color.clear.frame(height: 0)
                        .sheet(isPresented: Binding(get: { !notices.isAnswered(notice) }, set: { if !$0 { notices.answer(notice) } })) {
                            NoticeTouchSheet(words: words, inSettings: true) {
                                NoticeButtons(primary: primary(info, notice), secondary: secondary(info, notice), shape: .sheet)
                            }
                            .sheetCorners()
                        }
                    #endif
                } else {
                    NoticeCard(words: words, docked: true, inSettings: true) {
                        // On iPhone one above the other, as wide as the
                        // section, as Settings' own buttons are.
                        NoticeButtons(primary: primary(info, notice), secondary: secondary(info, notice), shape: NoticeDevice.isPhone ? .card : .dock)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Inside the section's box, clear of its edges.
                    .padding(.horizontal, Platform.isMac ? 10 : 0)
                    .padding(.vertical, Platform.isMac ? 10 : 6)
                }
            }
            .onAppear { notices.contrastOfferShownInSettings(themeID: info.id) }
            .id(info.id)
        }
    }

    private func primary(_ info: ThemeInfo, _ notice: WindowNotice) -> NoticeButton {
        if ContrastOffer.ownHighContrastVersion(of: info, themeStore: themeStore) != nil {
            return NoticeButton("Turn On Increase Contrast", hint: "Shows \(info.name)'s high-contrast version in its place.") {
                app.notices.answer(notice)
                app.settings[.appearanceIncreaseContrast] = .always
            }
        }
        return NoticeButton("Choose a Theme…", hint: "Shows the high-contrast themes.") {
            app.notices.answer(notice)
            showHighContrastThemes()
        }
    }

    private func secondary(_ info: ThemeInfo, _ notice: WindowNotice) -> NoticeButton {
        ContrastOffer.keepButton(themeName: info.name) { app.notices.answer(notice) }
    }
}
