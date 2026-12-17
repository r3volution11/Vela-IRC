// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaTheme

/// The contrast audit itself: what it checks, at which level, and how a
/// theme gets its level. (Every built-in passing it is `BuiltInThemeTests`.)
@Suite("Theme audit")
struct ThemeAuditTests {
    private func resolve(_ definition: ThemeDefinition, includeLoader: (String) throws -> ThemeDefinition? = { _ in nil }) throws -> ResolvedTheme {
        try ThemeResolver.resolve(definition, id: "test", includeLoader: includeLoader, overrides: .none)
    }

    /// Every token is either checked (as text, a graphic or a surface) or
    /// listed as decoration, so a new token has to be placed.
    @Test func everyTokenIsCheckedOrDecorative() {
        let checked = Set(ThemeAudit.checks.flatMap { [$0.foreground, $0.background] })
        for token in ThemeRegistry.tokens {
            #expect(checked.contains(token.key) || ThemeAudit.decorative.contains(token.key), "\(token.key) is neither checked nor decorative")
        }
        #expect(checked.isDisjoint(with: ThemeAudit.decorative))
        for key in checked { #expect(ThemeRegistry.token(key) != nil, "\(key) isn't a token") }
    }

    /// Every token that carries text is checked as a foreground.
    @Test func everyTextTokenIsAForeground() {
        let foregrounds = Set(ThemeAudit.checks.map(\.foreground))
        let text = ThemeRegistry.tokens.map(\.key).filter { $0.lowercased().hasSuffix("foreground") } + [
            ThemeKey.chatTimestamp, ThemeKey.chatLink, ThemeKey.chatSelfNick, ThemeKey.chatMention, ThemeKey.chatNotice,
            ThemeKey.chatAction, ThemeKey.chatEvent, ThemeKey.chatEventJoin, ThemeKey.chatEventPart, ThemeKey.chatEventQuit,
            ThemeKey.chatEventNick, ThemeKey.chatEventMode, ThemeKey.chatEventTopic, ThemeKey.chatError, ThemeKey.chatServerMessage,
            ThemeKey.chatUnreadMarker, ThemeKey.inputPlaceholder, ThemeKey.embedTitle, ThemeKey.embedDescription,
            ThemeKey.embedSiteName, ThemeKey.accentText, ThemeKey.statusError,
        ]
        for key in text { #expect(foregrounds.contains(key), "\(key) carries text but isn't checked") }
    }

    @Test func noPairIsCheckedTwice() {
        let pairs = ThemeAudit.checks.map { "\($0.foreground) on \($0.background)" }
        #expect(Set(pairs).count == pairs.count)
    }

    @Test func levels() {
        func minimum(_ role: ThemeAudit.Role, _ level: ThemeAudit.Level) -> Double? {
            ThemeAudit.Check(foreground: "", background: "", role: role).minimum(at: level)
        }
        #expect(minimum(.text, .standard) == 4.5)
        #expect(minimum(.text, .highContrast) == 7)
        #expect(minimum(.secondaryText, .standard) == 3)
        #expect(minimum(.secondaryText, .highContrast) == 4.5)
        #expect(minimum(.dimText, .standard) == 2.5)
        #expect(minimum(.dimText, .highContrast) == 4.5)
        #expect(minimum(.graphic, .standard) == 3)
        #expect(minimum(.graphic, .highContrast) == 3)
        #expect(minimum(.boundary, .standard) == nil)
        #expect(minimum(.boundary, .highContrast) == 3)
        #expect(ThemeAudit.nickMinimum(highContrast: false) == 3)
        #expect(ThemeAudit.nickMinimum(highContrast: true) == 7)
    }

    /// A theme whose file says `highContrast` is resolved as one and
    /// audited at the high-contrast level, by default and in the editor
    /// and CLI (which pass the resolved theme).
    @Test func highContrastThemesAreAuditedAtTheirLevel() throws {
        var definition = ThemeDefinition(name: "Bright", type: .dark, colors: ["window.background": "#000000", "window.foreground": "#FFFFFF"])
        let standard = try resolve(definition)
        #expect(!standard.isHighContrast)
        #expect(ThemeAudit.Level(standard) == .standard)
        definition.highContrast = true
        let high = try resolve(definition)
        #expect(high.isHighContrast)
        #expect(ThemeAudit.Level(high) == .highContrast)
        #expect(high.nickMinimum == 7)

        func finding(_ theme: ResolvedTheme, _ foreground: String, _ background: String, level: ThemeAudit.Level? = nil) -> ThemeAudit.Finding? {
            ThemeAudit.audit(theme, level: level).first { $0.foreground == foreground && $0.background == background }
        }
        #expect(finding(standard, ThemeKey.chatForeground, ThemeKey.chatBackground)?.minimum == 4.5)
        #expect(finding(high, ThemeKey.chatForeground, ThemeKey.chatBackground)?.minimum == 7)
        #expect(finding(standard, ThemeKey.inputBorder, ThemeKey.inputBackground) == nil, "a soft field border is fine")
        #expect(finding(high, ThemeKey.inputBorder, ThemeKey.inputBackground)?.minimum == 3)
        #expect(finding(high, ThemeKey.chatForeground, ThemeKey.chatBackground, level: .standard)?.minimum == 4.5)
        #expect(ThemeAudit.audit(high).filter { $0.foreground.hasPrefix("nickColors[") }.allSatisfy { $0.minimum == 7 })
    }

    /// The flag is the theme's own: a theme built on a high-contrast one
    /// isn't held to its level unless it says so too.
    @Test func highContrastIsNotInherited() throws {
        let base = ThemeDefinition(name: "Base", type: .dark, highContrast: true)
        let child = ThemeDefinition(name: "Child", type: .dark, include: "Base")
        let theme = try resolve(child) { $0 == "Base" ? base : nil }
        #expect(!theme.isHighContrast)
    }

    /// High-contrast nick colors, and the shades made of them, keep 7:1.
    @Test func highContrastShadesKeepSevenToOne() throws {
        let url = ThemeLoader.builtInThemesDirectory.appendingPathComponent("vela-night-high-contrast.json")
        let theme = try resolve(ThemeLoader.load(contentsOf: url))
        let background = ThemeAudit.surface(ThemeKey.chatBackground, in: theme)
        for color in theme.nickPalette + theme.nickShades.flatMap({ $0 }) {
            #expect(color.contrastRatio(against: background) >= 7, "\(color.hex)")
        }
    }

    /// A translucent tab fill is measured over the tab strip; the title
    /// bar's network group over the title bar.
    @Test func tabFillsSitOnTheirStrip() throws {
        let theme = try resolve(ThemeDefinition(name: "Tabs", type: .dark, colors: [
            "chat.background": "#202020", "tab.barBackground": "#404040", "titleBar.background": "#606060",
            "tab.hoverBackground": "#FFFFFF00", "tab.groupBackground": "#FFFFFF00",
        ]))
        #expect(ThemeAudit.surface(ThemeKey.tabHoverBackground, in: theme).hex == "#404040")
        #expect(ThemeAudit.surface(ThemeKey.tabGroupBackground, in: theme).hex == "#606060")
    }

    /// An offline network's name in the tabs' network row, and in the
    /// title bar's network group, is dim text on what's under it: 2.5:1,
    /// and 4.5:1 in a high-contrast theme. The tab draws it in
    /// `tab.inactiveForeground` as it is, never faded further.
    @Test func offlineNetworkTabsAreCheckedOnTheirRowAndInTheTitleBar() throws {
        for background in [ThemeKey.tabServerBackground, ThemeKey.tabGroupBackground] {
            let check = try #require(ThemeAudit.checks.first {
                $0.foreground == ThemeKey.tabInactiveForeground && $0.background == background
            })
            #expect(check.minimum(at: .standard) == 2.5)
            #expect(check.minimum(at: .highContrast) == 4.5)
        }

        // Dracula's colors, in a theme of someone's own: fine on the strip
        // and the title bar, 1.87:1 on its lighter network row and 2.14:1
        // on the light wash of the title bar's group.
        var definition = ThemeDefinition(name: "Row", type: .dark, colors: [
            "titleBar.background": "#21222C", "sidebar.background": "#21222C", "rail.background": "#343746",
            "sidebar.foreground": "#C6C8D4", "sidebar.disconnectedForeground": "#555E85",
        ])
        func failing(_ theme: ResolvedTheme) -> [String] {
            ThemeAudit.audit(theme).filter { !$0.passes && $0.foreground == ThemeKey.tabInactiveForeground }.map(\.background)
        }
        #expect(failing(try resolve(definition)) == [ThemeKey.tabServerBackground, ThemeKey.tabGroupBackground])
        definition.colors[ThemeKey.tabInactiveForeground] = "#6A739C"
        #expect(failing(try resolve(definition)).isEmpty)
    }

    @Test func linksMustLookLikeAnotherColor() throws {
        let plain = try resolve(ThemeDefinition(name: "Plain", type: .dark, colors: [
            "chat.foreground": "#C0C0C0", "chat.link": "#C4C4C8",
        ]))
        #expect(!ThemeAudit.linkFinding(plain).passes)
        let blue = try resolve(ThemeDefinition(name: "Blue", type: .dark, colors: [
            "chat.foreground": "#C0C0C0", "chat.link": "#82AAFF",
        ]))
        #expect(ThemeAudit.linkFinding(blue).passes)
    }
}
