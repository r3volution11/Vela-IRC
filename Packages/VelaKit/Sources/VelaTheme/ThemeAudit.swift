// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Contrast checks for a resolved theme, used by `vela-theme-tool check`,
/// the tests, the theme editor and the accent picker.
///
/// Every token that carries text is checked against what it's drawn on,
/// and so are the graphics that carry meaning (focus rings, the mention
/// bar, status dots), each at the contrast its `Role` needs. A
/// high-contrast theme (`ResolvedTheme.isHighContrast`) is held to the
/// higher `Level.highContrast`: WCAG AAA's 7:1 for text.
///
/// Left out on purpose, as decoration that carries nothing a person needs
/// to read or find: the `decorative` tokens. The message field's border is
/// checked only in a high-contrast theme: a field is told by its fill, its
/// placeholder and its place, so its border may be as soft as a theme
/// likes. Text over a hover wash isn't checked apart from the surface
/// under it, nor are a mention's links and timestamp on its tinted band.
///
/// Links get a check of their own (`linkFinding(_:)`): they're told from
/// the text around them by color, not contrast.
///
/// Built-in themes look as their authors made them. A contrast fix moves a
/// color only subtly (`subtleLightnessChange`); where a theme falls further
/// short by design, the pair is listed in `asDesigned` with its reason,
/// and reported as a warning rather than a failure. High-contrast themes
/// are never listed: they exist to pass.
public enum ThemeAudit {
    /// What a pair carries, which sets the contrast it needs (see
    /// `Check.minimum(at:)`).
    public enum Role: String, Sendable, Hashable, CaseIterable {
        /// Text people read: messages, names, labels. WCAG AA's 4.5:1;
        /// AAA's 7:1 in a high-contrast theme.
        case text
        /// Secondary text (hostnames, events, headers, the topic) and the
        /// counts on badges: 3:1, or 4.5:1 in a high-contrast theme.
        case secondaryText
        /// Text that's dim on purpose: timestamps, the placeholder, away
        /// members, offline networks and parted channels. 2.5:1, or 4.5:1
        /// in a high-contrast theme.
        case dimText
        /// Graphics that carry meaning: focus rings, the mention bar, the
        /// selected item's indicator, status dots, the composer's icons.
        /// WCAG's 3:1 for non-text contrast at both levels.
        case graphic
        /// The edge that marks out a control, checked only in a
        /// high-contrast theme (3:1): elsewhere a control is told by its
        /// fill and place.
        case boundary
    }

    /// How much contrast a theme is held to.
    public enum Level: String, Sendable, Hashable {
        case standard
        /// For high-contrast themes, made for people with low vision.
        case highContrast

        /// The level `theme` is held to: `highContrast` for a theme whose
        /// file says it's high-contrast.
        public init(_ theme: ResolvedTheme) {
            self = theme.isHighContrast ? .highContrast : .standard
        }
    }

    public struct Check: Sendable, Hashable {
        public let foreground: String
        public let background: String
        public let role: Role

        public init(foreground: String, background: String, role: Role) {
            self.foreground = foreground
            self.background = background
            self.role = role
        }

        /// The contrast this pair needs at `level`; `nil` when it isn't
        /// checked at that level.
        public func minimum(at level: Level) -> Double? {
            switch (role, level) {
            case (.text, .standard): 4.5
            case (.text, .highContrast): 7
            case (.secondaryText, .standard): 3
            case (.secondaryText, .highContrast): 4.5
            case (.dimText, .standard): 2.5
            case (.dimText, .highContrast): 4.5
            case (.graphic, _): 3
            case (.boundary, .standard): nil
            case (.boundary, .highContrast): 3
            }
        }
    }

    public struct Finding: Sendable, Hashable, CustomStringConvertible {
        public let foreground: String
        public let background: String
        public let ratio: Double
        public let minimum: Double
        /// Set when the pair falls short in a built-in theme made that way
        /// (`ThemeAudit.asDesigned`): a warning, not a failure.
        public let asDesigned: AsDesigned?
        /// Whether the pair reaches its minimum.
        public var passes: Bool { ratio >= minimum }
        /// Whether the pair fails the audit: short of its minimum, and not
        /// a theme kept as designed.
        public var fails: Bool { !passes && asDesigned == nil }

        public init(foreground: String, background: String, ratio: Double, minimum: Double, asDesigned: AsDesigned? = nil) {
            self.foreground = foreground
            self.background = background
            self.ratio = ratio
            self.minimum = minimum
            self.asDesigned = asDesigned
        }

        public var description: String {
            String(format: "%@ on %@: %.2f:1 (needs %.1f)", foreground, background, ratio, minimum)
                + (asDesigned == nil ? "" : ", as designed")
        }
    }

    /// A pair a built-in theme falls short on because its author made it
    /// that way, and closing the gap would take more than a subtle change
    /// (`subtleLightnessChange`). The audit reports it as a warning, with
    /// the reason, instead of a failure.
    ///
    /// Whoever needs more contrast gets it from Increase Contrast (a
    /// high-contrast theme stands in) or another theme, not from
    /// recoloring the theme. The contrast offer (Settings → Appearance,
    /// and once in the main window) reads this list to suggest that.
    public struct AsDesigned: Sendable, Hashable {
        /// The built-in theme's id: its file name, such as `dracula`.
        public let theme: String
        public let foreground: String
        public let background: String
        /// Why, in words a person can read: "Dracula as designed: …".
        public let reason: String
        /// What's fainter, in plain words for the contrast offer's "Some of
        /// Dracula's text, like …, is fainter than Vela recommends":
        /// "offline networks' names on the tabs".
        public let inPlainWords: String

        public init(theme: String, foreground: String, background: String, reason: String, inPlainWords: String = "") {
            self.theme = theme
            self.foreground = foreground
            self.background = background
            self.reason = reason
            self.inPlainWords = inPlainWords
        }
    }

    /// Every pair, with what it carries. Backgrounds are where the
    /// foreground is drawn in the app (a tab's text on the tab strip and
    /// on the title bar, where tabs can sit; a focus ring on the sidebar
    /// and in Settings).
    public static let checks: [Check] = [
        // Window
        .init(foreground: ThemeKey.windowForeground, background: ThemeKey.windowBackground, role: .text),

        // Conversation
        .init(foreground: ThemeKey.chatForeground, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatForeground, background: ThemeKey.chatHighlightBackground, role: .text),
        .init(foreground: ThemeKey.chatForeground, background: ThemeKey.chatSelfMessageBackground, role: .text),
        .init(foreground: ThemeKey.chatSecondaryForeground, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatTimestamp, background: ThemeKey.chatBackground, role: .dimText),
        .init(foreground: ThemeKey.chatLink, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatSelfNick, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatSelfNick, background: ThemeKey.chatSelfMessageBackground, role: .text),
        .init(foreground: ThemeKey.chatMention, background: ThemeKey.chatHighlightBackground, role: .text),
        .init(foreground: ThemeKey.chatNotice, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatAction, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatError, background: ThemeKey.chatBackground, role: .text),
        .init(foreground: ThemeKey.chatEvent, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventJoin, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventPart, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventQuit, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventNick, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventMode, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatEventTopic, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatServerMessage, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatDayDividerForeground, background: ThemeKey.chatBackground, role: .secondaryText),
        // The line and its "New" label.
        .init(foreground: ThemeKey.chatUnreadMarker, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.chatCodeForeground, background: ThemeKey.chatCodeBackground, role: .text),
        .init(foreground: ThemeKey.chatHighlightBorder, background: ThemeKey.chatHighlightBackground, role: .graphic),
        .init(foreground: ThemeKey.accentText, background: ThemeKey.chatBackground, role: .text),

        // Title bar
        .init(foreground: ThemeKey.titleBarForeground, background: ThemeKey.titleBarBackground, role: .text),
        .init(foreground: ThemeKey.titleBarSecondaryForeground, background: ThemeKey.titleBarBackground, role: .secondaryText),
        // Find in Conversation: message text on a match, the current
        // match's own text, and on the bar, its count, its arrows and Done.
        .init(foreground: ThemeKey.chatForeground, background: ThemeKey.chatFindHighlightBackground, role: .text),
        .init(foreground: ThemeKey.chatFindCurrentMatchForeground, background: ThemeKey.chatFindCurrentMatchBackground, role: .text),
        .init(foreground: ThemeKey.titleBarSecondaryForeground, background: ThemeKey.chatFindBarBackground, role: .secondaryText),
        .init(foreground: ThemeKey.titleBarForeground, background: ThemeKey.chatFindBarBackground, role: .graphic),
        .init(foreground: ThemeKey.accentText, background: ThemeKey.chatFindBarBackground, role: .text),
        // The Search or Commands field.
        .init(foreground: ThemeKey.titleBarSearchForeground, background: ThemeKey.titleBarSearchBackground, role: .text),
        .init(foreground: ThemeKey.titleBarSearchPlaceholder, background: ThemeKey.titleBarSearchBackground, role: .dimText),
        .init(foreground: ThemeKey.titleBarSearchBorder, background: ThemeKey.titleBarSearchBackground, role: .boundary),
        .init(foreground: ThemeKey.focusBorder, background: ThemeKey.titleBarBackground, role: .graphic),

        // Sidebar and rail
        .init(foreground: ThemeKey.sidebarForeground, background: ThemeKey.sidebarBackground, role: .text),
        .init(foreground: ThemeKey.sidebarUnreadForeground, background: ThemeKey.sidebarBackground, role: .text),
        .init(foreground: ThemeKey.sidebarSecondaryForeground, background: ThemeKey.sidebarBackground, role: .secondaryText),
        .init(foreground: ThemeKey.sidebarHeaderForeground, background: ThemeKey.sidebarBackground, role: .secondaryText),
        .init(foreground: ThemeKey.sidebarHighlightForeground, background: ThemeKey.sidebarBackground, role: .text),
        .init(foreground: ThemeKey.sidebarDisconnectedForeground, background: ThemeKey.sidebarBackground, role: .dimText),
        .init(foreground: ThemeKey.sidebarActiveForeground, background: ThemeKey.sidebarActiveBackground, role: .text),
        .init(foreground: ThemeKey.sidebarBadgeForeground, background: ThemeKey.sidebarBadgeBackground, role: .secondaryText),
        .init(foreground: ThemeKey.sidebarHighlightBadgeForeground, background: ThemeKey.sidebarHighlightBadgeBackground, role: .secondaryText),
        .init(foreground: ThemeKey.railForeground, background: ThemeKey.railBackground, role: .secondaryText),
        .init(foreground: ThemeKey.railForeground, background: ThemeKey.railActiveBackground, role: .secondaryText),
        .init(foreground: ThemeKey.railInactiveForeground, background: ThemeKey.railBackground, role: .dimText),
        .init(foreground: ThemeKey.railBadgeForeground, background: ThemeKey.railBadgeBackground, role: .secondaryText),
        .init(foreground: ThemeKey.railActiveIndicator, background: ThemeKey.railBackground, role: .graphic),
        // Connection dots beside networks, in the sidebar and on tabs.
        .init(foreground: ThemeKey.statusSuccess, background: ThemeKey.sidebarBackground, role: .graphic),
        .init(foreground: ThemeKey.statusWarning, background: ThemeKey.sidebarBackground, role: .graphic),
        .init(foreground: ThemeKey.statusError, background: ThemeKey.sidebarBackground, role: .graphic),
        .init(foreground: ThemeKey.focusBorder, background: ThemeKey.sidebarBackground, role: .graphic),

        // Tabs, on the strip, in the server row and on the title bar
        .init(foreground: ThemeKey.tabForeground, background: ThemeKey.tabBarBackground, role: .text),
        .init(foreground: ThemeKey.tabUnreadForeground, background: ThemeKey.tabBarBackground, role: .text),
        .init(foreground: ThemeKey.tabHighlightForeground, background: ThemeKey.tabBarBackground, role: .text),
        .init(foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabBarBackground, role: .dimText),
        .init(foreground: ThemeKey.tabActiveForeground, background: ThemeKey.tabActiveBackground, role: .text),
        .init(foreground: ThemeKey.tabPillForeground, background: ThemeKey.tabPillBackground, role: .text),
        .init(foreground: ThemeKey.tabForeground, background: ThemeKey.tabServerBackground, role: .text),
        .init(foreground: ThemeKey.tabHighlightForeground, background: ThemeKey.tabServerBackground, role: .text),
        // An offline network's name in the server row.
        .init(foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabServerBackground, role: .dimText),
        .init(foreground: ThemeKey.tabPillForeground, background: ThemeKey.tabServerActiveBackground, role: .text),
        .init(foreground: ThemeKey.tabHighlightForeground, background: ThemeKey.titleBarBackground, role: .text),
        .init(foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.titleBarBackground, role: .dimText),
        // Networks in the title bar's segmented group, and an offline
        // one's name there.
        .init(foreground: ThemeKey.titleBarSecondaryForeground, background: ThemeKey.tabGroupBackground, role: .secondaryText),
        .init(foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabGroupBackground, role: .dimText),
        .init(foreground: ThemeKey.tabActiveIndicator, background: ThemeKey.tabActiveBackground, role: .graphic),

        // Composer
        .init(foreground: ThemeKey.inputForeground, background: ThemeKey.inputBackground, role: .text),
        .init(foreground: ThemeKey.inputPlaceholder, background: ThemeKey.inputBackground, role: .dimText),
        .init(foreground: ThemeKey.inputIconForeground, background: ThemeKey.inputBackground, role: .graphic),
        .init(foreground: ThemeKey.inputFocusBorder, background: ThemeKey.inputContainerBackground, role: .graphic),
        .init(foreground: ThemeKey.inputBorder, background: ThemeKey.inputBackground, role: .boundary),

        // Member list
        .init(foreground: ThemeKey.memberListForeground, background: ThemeKey.memberListBackground, role: .text),
        .init(foreground: ThemeKey.memberListHeaderForeground, background: ThemeKey.memberListBackground, role: .secondaryText),
        .init(foreground: ThemeKey.memberListPrefixForeground, background: ThemeKey.memberListBackground, role: .secondaryText),
        .init(foreground: ThemeKey.memberListAwayForeground, background: ThemeKey.memberListBackground, role: .dimText),

        // Embeds, reactions, replies, typing
        .init(foreground: ThemeKey.embedTitle, background: ThemeKey.embedBackground, role: .text),
        .init(foreground: ThemeKey.embedDescription, background: ThemeKey.embedBackground, role: .text),
        .init(foreground: ThemeKey.embedSiteName, background: ThemeKey.embedBackground, role: .secondaryText),
        .init(foreground: ThemeKey.reactionForeground, background: ThemeKey.reactionBackground, role: .text),
        .init(foreground: ThemeKey.reactionForeground, background: ThemeKey.reactionSelfBackground, role: .text),
        .init(foreground: ThemeKey.replyForeground, background: ThemeKey.chatBackground, role: .secondaryText),
        .init(foreground: ThemeKey.replyForeground, background: ThemeKey.replyBackground, role: .secondaryText),
        .init(foreground: ThemeKey.typingForeground, background: ThemeKey.chatBackground, role: .secondaryText),

        // Controls
        .init(foreground: ThemeKey.accentForeground, background: ThemeKey.accent, role: .text),
        .init(foreground: ThemeKey.buttonForeground, background: ThemeKey.buttonBackground, role: .text),
        .init(foreground: ThemeKey.buttonForeground, background: ThemeKey.buttonHoverBackground, role: .text),
        .init(foreground: ThemeKey.buttonSecondaryForeground, background: ThemeKey.buttonSecondaryBackground, role: .text),
        .init(foreground: ThemeKey.popoverForeground, background: ThemeKey.popoverBackground, role: .text),
        .init(foreground: ThemeKey.activityBadgeForeground, background: ThemeKey.activityBadgeBackground, role: .secondaryText),

        // Settings
        .init(foreground: ThemeKey.settingsForeground, background: ThemeKey.settingsBackground, role: .text),
        .init(foreground: ThemeKey.settingsForeground, background: ThemeKey.settingsSidebarBackground, role: .text),
        .init(foreground: ThemeKey.settingsForeground, background: ThemeKey.settingsControlBackground, role: .text),
        .init(foreground: ThemeKey.settingsSecondaryForeground, background: ThemeKey.settingsBackground, role: .secondaryText),
        .init(foreground: ThemeKey.accentText, background: ThemeKey.settingsBackground, role: .text),
        .init(foreground: ThemeKey.focusBorder, background: ThemeKey.settingsBackground, role: .graphic),
        // A form's problems are written in the error color, short and
        // beside the field and an icon: secondary text. Warnings get an
        // icon in the warning color.
        .init(foreground: ThemeKey.statusError, background: ThemeKey.settingsBackground, role: .secondaryText),
        .init(foreground: ThemeKey.statusWarning, background: ThemeKey.settingsBackground, role: .graphic),

        // What's New's headlines, on their band
        .init(foreground: ThemeKey.whatsNewTitle, background: ThemeKey.whatsNewBandBackground, role: .text),
        .init(foreground: ThemeKey.whatsNewText, background: ThemeKey.whatsNewBandBackground, role: .text),
    ]

    /// The tokens no check reads, because they carry nothing a person
    /// needs to read or find: lines between panes, tabs and days, outlines
    /// of cards, pills and popovers, the bars beside previews and quotes,
    /// hover and selection washes, scrollbars (drawn only while
    /// scrolling), the line under the find bar, and the reserved find-match
    /// fill (not drawn). Every other
    /// token is in `checks`, as text, graphic or surface; a test keeps it
    /// so as tokens are added.
    public static let decorative: Set<String> = [
        ThemeKey.windowBorder, ThemeKey.paneDivider, ThemeKey.titleBarBorder, ThemeKey.sidebarBorder,
        ThemeKey.railBorder, ThemeKey.memberListBorder, ThemeKey.tabBorder, ThemeKey.tabSeparator,
        ThemeKey.chatDayDivider, ThemeKey.embedBorder, ThemeKey.embedAccent, ThemeKey.embedPlaceholderBackground,
        ThemeKey.reactionBorder, ThemeKey.reactionSelfBorder, ThemeKey.replyQuoteBar, ThemeKey.popoverBorder,
        ThemeKey.settingsBorder, ThemeKey.sidebarHoverBackground, ThemeKey.tabHoverBackground,
        ThemeKey.memberListHoverBackground, ThemeKey.chatHoverBackground, ThemeKey.chatSelectionBackground,
        ThemeKey.chatFindMatchBackground, ThemeKey.chatFindBarBorder, ThemeKey.scrollbarThumb, ThemeKey.scrollbarThumbHover,
        ThemeKey.whatsNewBorder, ThemeKey.whatsNewMediaBorder,
    ]

    /// The checks made at `level`, with the contrast each needs there.
    public static func checks(at level: Level) -> [(check: Check, minimum: Double)] {
        checks.compactMap { check in check.minimum(at: level).map { (check, $0) } }
    }

    /// Minimum contrast for nick colors on `chat.background`.
    public static let nickMinimum = 3.0
    /// Minimum contrast for nick colors in a high-contrast theme: they're
    /// names people read, so text's 7:1.
    public static let highContrastNickMinimum = 7.0

    public static func nickMinimum(highContrast: Bool) -> Double {
        highContrast ? highContrastNickMinimum : nickMinimum
    }

    // MARK: Themes as designed

    /// The most a contrast fix may move a built-in theme's color: 0.035 of
    /// OKLab lightness (3.5%), with its hue and chroma kept. A gap that
    /// takes more stays as the theme's author made it, listed in
    /// `asDesigned`. `colorChanges(from:to:)` measures what a change moved.
    public static let subtleLightnessChange = 0.035

    /// The pairs built-in themes fall short on by design, each with its
    /// reason. `audit(_:level:)` reports them as warnings (a finding's
    /// `asDesigned`) instead of failures, at the standard level only.
    /// `asDesignedProblems(_:)` keeps the list honest: no high-contrast
    /// theme, no pair the audit doesn't check, no entry that's no longer
    /// needed.
    public static let asDesigned: [AsDesigned] = [
        // Dracula's offline networks keep the sidebar's dim #555E85 on the
        // tabs too. Its network row (#343746) is lighter than its sidebar,
        // and the title bar's group is a light wash: 2.5:1 on the row
        // takes #6A739C, 0.074 lighter.
        .init(
            theme: "dracula", foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabServerBackground,
            reason: "Dracula as designed: an offline network keeps the sidebar's dim color on the lighter network row.",
            inPlainWords: "offline networks' names on the tabs"
        ),
        .init(
            theme: "dracula", foreground: ThemeKey.tabInactiveForeground, background: ThemeKey.tabGroupBackground,
            reason: "Dracula as designed: an offline network keeps the sidebar's dim color in the title bar's network group.",
            inPlainWords: "offline networks' names on the tabs"
        ),
    ]

    /// The as-designed entries for the theme with this id.
    public static func asDesigned(forTheme id: String) -> [AsDesigned] {
        asDesigned.filter { $0.theme == id }
    }

    /// The as-designed entries of the built-in theme `builtInID`, carried
    /// over to `theme` (a copy of it, such as the theme editor's working
    /// copy, with an id of its own) for the pairs whose two colors are
    /// still the built-in's: those are short as its authors made them, not
    /// by a change. A pair with either color changed isn't carried.
    public static func asDesigned(carriedFrom builtInID: String, to theme: ResolvedTheme) -> [AsDesigned] {
        let entries = asDesigned(forTheme: builtInID)
        guard !entries.isEmpty, let definition = ThemeLoader.builtInDefinitions[builtInID],
              let original = try? ThemeResolver.resolve(definition, id: builtInID, includeLoader: { try ThemeLoader.builtInDefinition(named: $0) }, overrides: [:])
        else { return [] }
        return entries.compactMap { entry in
            guard theme.color(entry.foreground).hex == original.color(entry.foreground).hex,
                  theme.color(entry.background).hex == original.color(entry.background).hex else { return nil }
            return AsDesigned(theme: theme.id, foreground: entry.foreground, background: entry.background, reason: entry.reason, inPlainWords: entry.inPlainWords)
        }
    }

    /// What's fainter in the theme with this id, in plain words, each once,
    /// what people see most often first (`howOftenSeen`): "offline
    /// networks' names on the tabs". Empty for a theme with nothing kept as
    /// designed.
    public static func fainterInPlainWords(forTheme id: String) -> [String] {
        fainterInPlainWords(asDesigned(forTheme: id))
    }

    /// `entries`' plain words, each once, what people see most often first;
    /// entries seen as often keep their order.
    public static func fainterInPlainWords(_ entries: [AsDesigned]) -> [String] {
        var seen: Set<String> = []
        return entries.enumerated()
            .sorted { a, b in
                let (rankA, rankB) = (howOftenSeen(a.element), howOftenSeen(b.element))
                return rankA != rankB ? rankA < rankB : a.offset < b.offset
            }
            .map(\.element.inPlainWords)
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// How often people see an entry's text, for the contrast offer's
    /// examples, lowest first: the topic line under a conversation's name;
    /// link previews' site names; timestamps; the member list's secondary
    /// text; the rest of the conversation, the message box and the
    /// sidebar; then offline networks and anything on the tabs, which many
    /// layouts never show.
    public static func howOftenSeen(_ entry: AsDesigned) -> Int {
        let (foreground, background) = (entry.foreground, entry.background)
        // On the tabs, or an offline network: only some layouts and
        // moments show them.
        if foreground.hasPrefix("tab.") || background.hasPrefix("tab.")
            || foreground == ThemeKey.sidebarDisconnectedForeground || foreground == ThemeKey.railInactiveForeground {
            return 6
        }
        switch foreground {
        case ThemeKey.titleBarSecondaryForeground: return 0
        case ThemeKey.embedSiteName: return 1
        case ThemeKey.chatTimestamp: return 2
        case _ where foreground.hasPrefix("memberList."): return 3
        case _ where ["chat.", "embed.", "reply.", "typing.", "reaction.", "input.", "sidebar."].contains(where: foreground.hasPrefix): return 4
        default: return 5
        }
    }

    /// What's wrong with an as-designed list, as messages; empty when
    /// nothing is. An entry must name a built-in theme that isn't
    /// high-contrast, a pair the audit checks and a reason, appear once,
    /// and still be needed: its pair falls short in the theme as it ships.
    public static func asDesignedProblems(_ entries: [AsDesigned] = asDesigned) -> [String] {
        var problems: [String] = []
        var seen: Set<String> = []
        for entry in entries {
            let pair = "\(entry.foreground) on \(entry.background)"
            guard let definition = ThemeLoader.builtInDefinitions[entry.theme] else {
                problems.append("“\(entry.theme)” isn't a built-in theme, so it can't be kept as designed (\(pair)).")
                continue
            }
            if definition.highContrast == true {
                problems.append("\(definition.name) is a high-contrast theme: it must pass every check, so \(pair) can't be kept as designed.")
                continue
            }
            if !checks.contains(where: { $0.foreground == entry.foreground && $0.background == entry.background }) {
                problems.append("\(definition.name): the audit doesn't check \(pair).")
                continue
            }
            if entry.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                problems.append("\(definition.name): \(pair) needs a reason.")
            }
            if !seen.insert("\(entry.theme) \(pair)").inserted {
                problems.append("\(definition.name): \(pair) is listed twice.")
            }
            let theme = try? ThemeResolver.resolve(definition, id: entry.theme, includeLoader: { try ThemeLoader.builtInDefinition(named: $0) }, overrides: [:])
            if let theme, let finding = audit(theme, asDesigned: []).first(where: { $0.foreground == entry.foreground && $0.background == entry.background }), finding.passes {
                problems.append("\(definition.name): \(pair) passes now (\(String(format: "%.2f:1", finding.ratio))), so it no longer needs to be kept as designed.")
            }
            if entry.inPlainWords.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                problems.append("\(definition.name): \(pair) needs plain words for the contrast offer (what's fainter).")
            }
        }
        return problems
    }

    /// Runs every check at `level` (by default the theme's own:
    /// `Level(theme)`). Translucent backgrounds are composited over the
    /// surface they're drawn on (chat, sidebar, member list, tab strip…).
    /// With vibrancy, a surface on a material is measured as its tint over
    /// `ThemeVibrancy.materialStandIn(for:)`, the least favorable desktop.
    ///
    /// A pair that falls short where `asDesigned` lists it for this theme
    /// carries that entry, at the standard level and never in a
    /// high-contrast theme.
    public static func audit(_ theme: ResolvedTheme, level: Level? = nil, asDesigned entries: [AsDesigned] = asDesigned) -> [Finding] {
        let level = level ?? Level(theme)
        let designed = level == .standard && !theme.isHighContrast ? entries.filter { $0.theme == theme.id } : []
        var findings = checks(at: level).map { check, minimum in
            let background = surface(check.background, in: theme)
            let ratio = theme.color(check.foreground).contrastRatio(against: background)
            let exception = ratio < minimum
                ? designed.first { $0.foreground == check.foreground && $0.background == check.background }
                : nil
            return Finding(foreground: check.foreground, background: check.background, ratio: ratio, minimum: minimum, asDesigned: exception)
        }
        let chat = surface(ThemeKey.chatBackground, in: theme)
        for (index, color) in theme.nickColors.enumerated() {
            findings.append(Finding(
                foreground: "nickColors[\(index)]",
                background: ThemeKey.chatBackground,
                ratio: color.contrastRatio(against: chat),
                minimum: nickMinimum(highContrast: level == .highContrast)
            ))
        }
        return findings
    }

    // MARK: Links

    /// How different links must look from the message text around them
    /// (OKLab ΔE): plainly another color at a glance, about four times the
    /// smallest difference people notice side by side.
    ///
    /// WCAG asks a link told only by its color to have 3:1 contrast against
    /// the text around it. That can't be had with both at their own
    /// minimums: on a dark theme, body text at 4.5:1 or more leaves no
    /// room for a link 3:1 darker that still reads at 4.5:1 itself, and a
    /// light or high-contrast theme runs out of room the same way. So Vela
    /// tells links by color, which this checks, and by an underline for
    /// whoever turns on `accessibility.underlineLinks`: WCAG's sufficient
    /// technique for links, which needs no contrast between the two.
    public static let linkMinimumDifference = 0.08

    /// The difference between `chat.link` and `chat.foreground`, as a
    /// finding whose "ratio" is the OKLab ΔE and whose minimum is
    /// `linkMinimumDifference`.
    public static func linkFinding(_ theme: ResolvedTheme) -> Finding {
        let text = theme.color(ThemeKey.chatForeground).composited(over: surface(ThemeKey.chatBackground, in: theme))
        let link = theme.color(ThemeKey.chatLink).composited(over: surface(ThemeKey.chatBackground, in: theme))
        return Finding(
            foreground: ThemeKey.chatLink,
            background: ThemeKey.chatForeground,
            ratio: link.distance(to: text),
            minimum: linkMinimumDifference
        )
    }

    // MARK: What a change moved

    /// A color that differs between two versions of a theme.
    public struct ColorChange: Sendable, Hashable {
        /// A token, or `nickColors[i]` or `ircColors[i]`.
        public let key: String
        public let old: ThemeColor
        public let new: ThemeColor
        /// New minus old OKLab lightness, each as drawn: a translucent
        /// color over the surface under it.
        public let lightness: Double
        /// Whether the color moved no more than a contrast fix may
        /// (`subtleLightnessChange`).
        public var isSubtle: Bool { abs(lightness) <= ThemeAudit.subtleLightnessChange }
    }

    /// Every color that differs between two versions of a theme, in token
    /// order, then nick colors and IRC colors 0–15: to spot a change that
    /// moves a built-in theme more than `subtleLightnessChange`
    /// (`vela-theme-tool changes`).
    public static func colorChanges(from old: ResolvedTheme, to new: ResolvedTheme) -> [ColorChange] {
        func change(_ key: String, _ before: ThemeColor, _ after: ThemeColor, drawnBefore: ThemeColor, drawnAfter: ThemeColor) -> ColorChange? {
            guard before.hex != after.hex else { return nil }
            return ColorChange(key: key, old: before, new: after, lightness: drawnAfter.oklab.l - drawnBefore.oklab.l)
        }
        var changes = ThemeRegistry.tokens.compactMap { token in
            change(token.key, old.color(token.key), new.color(token.key),
                   drawnBefore: surface(token.key, in: old), drawnAfter: surface(token.key, in: new))
        }
        let chatBefore = surface(ThemeKey.chatBackground, in: old), chatAfter = surface(ThemeKey.chatBackground, in: new)
        let palettes = zip(old.nickColors, new.nickColors).enumerated().map { ("nickColors[\($0)]", $1.0, $1.1) }
            + (0..<16).map { ("ircColors[\($0)]", old.ircColors[$0], new.ircColors[$0]) }
        for (key, before, after) in palettes {
            if let found = change(key, before, after, drawnBefore: before.composited(over: chatBefore), drawnAfter: after.composited(over: chatAfter)) {
                changes.append(found)
            }
        }
        return changes
    }

    /// The opaque color a (possibly translucent) background token produces.
    static func surface(_ key: String, in theme: ResolvedTheme) -> ThemeColor {
        let color = theme.color(key)
        if let material = materialSurface(key, in: theme) {
            return material
        }
        if let base = ThemeVibrancy.rowTokens[key], let material = materialSurface(base, in: theme) {
            return ThemeVibrancy.tint(color).composited(over: material)
        }
        guard color.alpha < 1 else { return color }
        let base: String = switch key {
        case _ where key.hasPrefix("sidebar."): ThemeKey.sidebarBackground
        case _ where key.hasPrefix("memberList."): ThemeKey.memberListBackground
        case _ where key.hasPrefix("rail."): ThemeKey.railBackground
        case _ where key.hasPrefix("input."): ThemeKey.inputContainerBackground
        case _ where key.hasPrefix("settings."): ThemeKey.settingsBackground
        // The title bar's segmented network group sits on the title bar;
        // other tab fills on the tab strip.
        case ThemeKey.tabGroupBackground: ThemeKey.titleBarBackground
        case _ where key.hasPrefix("tab."): ThemeKey.tabBarBackground
        default: ThemeKey.chatBackground
        }
        if let material = materialSurface(base, in: theme) {
            return color.composited(over: material)
        }
        let window = theme.color(ThemeKey.windowBackground)
        // A translucent surface (sidebar.background, say) is drawn over the window.
        guard base != key else { return color.composited(over: window) }
        let baseColor = theme.color(base)
        return color.composited(over: baseColor.alpha < 1 ? baseColor.composited(over: window) : baseColor)
    }

    /// A surface token that the theme's vibrancy puts on a material, as it
    /// looks over the stand-in for the material; `nil` for anything else.
    private static func materialSurface(_ key: String, in theme: ResolvedTheme) -> ThemeColor? {
        guard let surface = ThemeVibrancy.surfaceTokens[key], theme.vibrancy.material(for: surface) != nil else { return nil }
        return ThemeVibrancy.tint(theme.color(key)).composited(over: ThemeVibrancy.materialStandIn(for: theme.kind))
    }
}
