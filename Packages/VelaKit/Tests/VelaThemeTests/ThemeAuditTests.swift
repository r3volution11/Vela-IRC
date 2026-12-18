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
            ThemeAudit.audit(theme).filter { $0.fails && $0.foreground == ThemeKey.tabInactiveForeground }.map(\.background)
        }
        #expect(failing(try resolve(definition)) == [ThemeKey.tabServerBackground, ThemeKey.tabGroupBackground])
        definition.colors[ThemeKey.tabInactiveForeground] = "#6A739C"
        #expect(failing(try resolve(definition)).isEmpty)
    }

    // MARK: Themes as designed

    private func builtIn(_ id: String, overrides: [String: String] = [:]) throws -> ResolvedTheme {
        let definition = try #require(ThemeLoader.builtInDefinitions[id])
        return try ThemeResolver.resolve(definition, id: id, includeLoader: { _ in nil }, overrides: overrides)
    }

    /// The list names built-in themes that aren't high-contrast, pairs the
    /// audit checks, and reasons, once each, and every entry is still
    /// needed.
    @Test func asDesignedListIsValid() {
        #expect(ThemeAudit.asDesignedProblems().isEmpty, "\(ThemeAudit.asDesignedProblems())")
        for entry in ThemeAudit.asDesigned {
            #expect(entry.reason.hasPrefix("\(ThemeLoader.builtInDefinitions[entry.theme]?.name ?? entry.theme) as designed"), "\(entry)")
        }
    }

    /// Dracula keeps its offline networks' dim color on the network row
    /// and in the title bar's group: the audit reports both as designed, a
    /// warning, and fails them without the list or in another theme with
    /// the same colors.
    @Test func asDesignedPairsAreWarnings() throws {
        let dracula = try builtIn("dracula")
        let pairs = [ThemeKey.tabServerBackground, ThemeKey.tabGroupBackground]
        let designed = ThemeAudit.audit(dracula).filter { !$0.passes }
        #expect(designed.map(\.background) == pairs)
        #expect(designed.allSatisfy { $0.foreground == ThemeKey.tabInactiveForeground && !$0.fails && $0.asDesigned != nil })
        #expect(designed.first?.description.hasSuffix(", as designed") == true)
        #expect(ThemeAudit.asDesigned(forTheme: "dracula").count == 2)

        #expect(ThemeAudit.audit(dracula, asDesigned: []).filter(\.fails).map(\.background) == pairs)
        let definition = try #require(ThemeLoader.builtInDefinitions["dracula"])
        let copy = try ThemeResolver.resolve(definition, id: "my-dracula", includeLoader: { _ in nil }, overrides: [:])
        #expect(ThemeAudit.audit(copy).filter(\.fails).map(\.background) == pairs)
    }

    /// High-contrast themes exist to pass, so they can never be kept as
    /// designed: the list rejects them, and the audit fails the pair
    /// anyway, at either level.
    @Test func highContrastThemesAreNeverExcepted() throws {
        let ids = ThemeLoader.builtInDefinitions.filter { $0.value.highContrast == true }.keys.sorted()
        #expect(ids.count == 2)
        for id in ids {
            let entry = ThemeAudit.AsDesigned(
                theme: id, foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabGroupBackground, reason: "As designed"
            )
            let problems = ThemeAudit.asDesignedProblems([entry])
            #expect(problems.count == 1 && problems[0].contains("high-contrast"), "\(id): \(problems)")
            #expect(!ThemeAudit.asDesigned.contains { $0.theme == id })

            // Far too dim for the group, and listed: still a failure.
            let faint = ThemeLoader.builtInDefinitions[id]?.type == .dark ? "#262A38" : "#DDE2E8"
            let dim = try builtIn(id, overrides: [ThemeKey.tabInactiveForeground: faint])
            for level in [ThemeAudit.Level.highContrast, .standard] {
                let finding = try #require(ThemeAudit.audit(dim, level: level, asDesigned: [entry]).first {
                    $0.foreground == ThemeKey.tabInactiveForeground && $0.background == ThemeKey.tabGroupBackground
                })
                #expect(finding.fails && finding.asDesigned == nil, "\(id) at \(level): \(finding)")
            }
        }
    }

    /// Entries the audit couldn't use, or no longer needs, are reported.
    @Test func asDesignedProblemsAreReported() {
        func problems(_ theme: String, _ foreground: String, _ background: String, reason: String = "Why") -> [String] {
            ThemeAudit.asDesignedProblems([.init(theme: theme, foreground: foreground, background: background, reason: reason)])
        }
        #expect(problems("no-such-theme", ThemeKey.chatForeground, ThemeKey.chatBackground).count == 1)
        #expect(problems("dracula", ThemeKey.chatForeground, ThemeKey.sidebarBackground).first?.contains("doesn't check") == true)
        #expect(problems("dracula", ThemeKey.chatForeground, ThemeKey.chatBackground).first?.contains("passes now") == true)
        #expect(problems("dracula", ThemeKey.tabInactiveForeground, ThemeKey.tabServerBackground, reason: " ").first?.contains("reason") == true)
        let entry = ThemeAudit.AsDesigned(theme: "dracula", foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabServerBackground, reason: "Why")
        #expect(ThemeAudit.asDesignedProblems([entry, entry]).contains { $0.contains("twice") })
    }

    /// A change that moves a color more than a subtle contrast fix may
    /// stands out; the title bar's fixes are subtle.
    @Test func colorChangesMeasureLightness() throws {
        let dracula = try builtIn("dracula")
        let lighter = try builtIn("dracula", overrides: [ThemeKey.tabInactiveForeground: "#6A739C"])
        let changes = ThemeAudit.colorChanges(from: dracula, to: lighter)
        #expect(changes.map(\.key) == [ThemeKey.tabInactiveForeground])
        let change = try #require(changes.first)
        #expect(abs(change.lightness - 0.074) < 0.001, "\(change.lightness)")
        #expect(!change.isSubtle)
        #expect(ThemeAudit.colorChanges(from: dracula, to: dracula).isEmpty)

        let night = try builtIn("vela-night")
        let before = try builtIn("vela-night", overrides: [ThemeKey.tabInactiveForeground: "#606C90"])
        let fix = try #require(ThemeAudit.colorChanges(from: before, to: night).first)
        #expect(fix.key == ThemeKey.tabInactiveForeground && fix.isSubtle && fix.lightness > 0)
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

    // MARK: The contrast offer

    /// What the offer says is fainter comes from the list, in plain words,
    /// each once: Dracula's two tab pairs are one thing to a person.
    @Test func fainterInPlainWords() {
        #expect(ThemeAudit.fainterInPlainWords(forTheme: "dracula") == ["offline networks' names on the tabs"])
        #expect(ThemeAudit.fainterInPlainWords(forTheme: "vela-night").isEmpty)
        #expect(ThemeAudit.asDesigned.allSatisfy { !$0.inPlainWords.isEmpty })
    }

    /// The offer's examples start with what people see most often: the
    /// topic line, link previews' site names, timestamps and the member
    /// list before anything only the tabs or an offline network show,
    /// whatever order the list has them in.
    @Test func fainterWordsListWhatPeopleSeeMostFirst() {
        func entry(_ foreground: String, _ background: String, _ words: String) -> ThemeAudit.AsDesigned {
            .init(theme: "example", foreground: foreground, background: background, reason: "Why", inPlainWords: words)
        }
        let entries = [
            entry(ThemeKey.tabInactiveForeground, ThemeKey.tabServerBackground, "offline networks' names on the tabs"),
            entry(ThemeKey.titleBarSecondaryForeground, ThemeKey.tabGroupBackground, "networks' names in the title bar"),
            entry(ThemeKey.sidebarDisconnectedForeground, ThemeKey.sidebarBackground, "offline networks in the sidebar"),
            entry(ThemeKey.memberListAwayForeground, ThemeKey.memberListBackground, "away people in the member list"),
            entry(ThemeKey.chatTimestamp, ThemeKey.chatBackground, "timestamps"),
            entry(ThemeKey.embedSiteName, ThemeKey.embedBackground, "the site names on link previews"),
            entry(ThemeKey.titleBarSecondaryForeground, ThemeKey.titleBarBackground, "the topic under a conversation's name"),
            entry(ThemeKey.chatEvent, ThemeKey.chatBackground, "joins and parts"),
        ]
        #expect(ThemeAudit.fainterInPlainWords(entries) == [
            "the topic under a conversation's name",
            "the site names on link previews",
            "timestamps",
            "away people in the member list",
            "joins and parts",
            // Tabs and offline networks last, in the list's order.
            "offline networks' names on the tabs",
            "networks' names in the title bar",
            "offline networks in the sidebar",
        ])
    }

    @Test func anEntryNeedsPlainWords() {
        let entry = ThemeAudit.AsDesigned(theme: "dracula", foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabServerBackground, reason: "Why")
        #expect(ThemeAudit.asDesignedProblems([entry]).contains { $0.contains("plain words") })
    }

    /// The theme editor's copy of Dracula keeps its pairs as designed while
    /// their colors are Dracula's; a pair with a color changed is the
    /// editor's to fix.
    @Test func asDesignedCarriesToACopyWhileItsColorsAreTheSame() throws {
        let definition = try #require(ThemeLoader.builtInDefinitions["dracula"])
        let copy = try ThemeResolver.resolve(definition, id: "draft-dracula-custom", includeLoader: { try ThemeLoader.builtInDefinition(named: $0) }, overrides: [:])
        let carried = ThemeAudit.asDesigned(carriedFrom: "dracula", to: copy)
        #expect(carried.count == 2)
        #expect(carried.allSatisfy { $0.theme == "draft-dracula-custom" })
        #expect(ThemeAudit.audit(copy, asDesigned: carried).filter(\.fails).isEmpty, "\(ThemeAudit.audit(copy, asDesigned: carried).filter(\.fails))")

        let changed = try ThemeResolver.resolve(
            definition, id: "draft-dracula-custom", includeLoader: { try ThemeLoader.builtInDefinition(named: $0) },
            overrides: [ThemeKey.tabServerBackground: "#4A4D60"]
        )
        let kept = ThemeAudit.asDesigned(carriedFrom: "dracula", to: changed)
        #expect(kept.map(\.background) == [ThemeKey.tabGroupBackground])
        #expect(ThemeAudit.asDesigned(carriedFrom: "vela-night", to: copy).isEmpty)
    }
}
