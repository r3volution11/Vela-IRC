// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaStore

/// Every user-tunable aspect of how chat renders, resolved from settings.json.
/// Views read it from `@Environment(\.chatStyle)`.
public struct ChatStyle: Equatable {
    public var layout: ChatLayout = .grouped
    public var fontFamily: String = ""
    public var fontSize: Double = 13
    public var monospaceFontFamily: String = "SF Mono"
    public var lineSpacing: Double = 2
    public var messageSpacing: Double = 6
    /// Between the messages of one sender's run (`chat.groupedMessageSpacing`).
    public var groupedMessageSpacing: Double = 0
    public var showTimestamps = true
    /// The Unicode date pattern timestamps are drawn with: the custom
    /// `chat.timestampFormat`, or one derived from `chat.clock` and
    /// `chat.timestampSeconds` (see ``TimestampFormat``).
    public var timestampPattern = TimestampFormat.pattern(clock: .system, seconds: false, locale: .autoupdatingCurrent)
    /// Language and region timestamps are written in (AM/PM symbols).
    public var timestampLocaleIdentifier = Locale.autoupdatingCurrent.identifier
    /// Where each layout draws times (`chat.timestampPosition.*`).
    public var classicTimestampPosition: TimestampPosition = .left
    public var groupedTimestampPosition: TimestampPosition = .top
    public var columnsTimestampPosition: TimestampPosition = .left
    /// What the custom layout draws each message with (`chat.customFormat`
    /// and, for your own, `chat.messageTemplate`, `chat.actionTemplate`
    /// and `chat.noticeTemplate`), parsed once: in a conversation's rows
    /// (`CustomTemplatesStyle`) and Settings' previews only. The style the
    /// windows hand every view leaves it at the fallback's (`init(settings:)`),
    /// so a keystroke in the format editor, or a Nick width step, runs what
    /// shows the templates and nothing else (#217); see
    /// ``withCustomTemplates(from:)``.
    public var customTemplates: MessageTemplateSet = .fallback
    public var joinPart: JoinPartDisplay = .collapse
    public var colorNicks = true
    /// Color the nicks of people here where messages mention them
    /// (`chat.colorNicksInText`); only with `colorNicks`.
    public var colorNicksInText = true
    public var showAvatars = false
    public var groupingInterval: TimeInterval = 300
    /// The widest Columns' name column gets (`chat.columnsNickWidth`).
    public var columnsNickWidth: Double = 120
    /// What Columns has given up to fit the conversation's width, worked
    /// out once for the list (`ColumnsFitting`, from `ColumnsFit.layout`)
    /// and read by its rows; nil while nothing has. Rows read it through
    /// `activeColumnsFit`, which is nil in the other layouts.
    var columnsFit: ColumnsFit?
    public var renderFormatting = true
    public var largeEmoji = true
    public var maxImageHeight: Double = 320
    public var sidebarRowHeight: Double = 22
    public var sidebarFontSize: Double = 12
    public var sidebarShowUnreadCounts = true
    /// Render chat text in the monospace font (Classic preset).
    public var monospace = false
    /// Where a channel with unread messages opens (`chat.openAt`).
    public var openAt: ChatOpenPosition = .firstUnread
    /// Draw the New line above the first unread message (`chat.showUnreadMarker`).
    public var showUnreadMarker = true

    // Window sizes (`WindowSizeFeature`; empty while off)
    /// The person's own choices for each window size (`chat.layoutBySize.*`,
    /// `chat.densityBySize.short`, `navigation.layoutBySize.*`).
    public var bySize = BySizeChoices()
    /// The density of Settings → Presets the spacing matches
    /// (`PresetChoice.id`), or nil when it's set by hand.
    public var densityChoice: PresetChoice.ID?
    /// How much bigger than the settings say the spacing is drawn: 1 on the
    /// Mac; on iPhone and iPad, the text's scale (`touchTextScale(for:)`).
    public var spacingScale: Double = 1
    /// The person's own message style and spacing, when the tile's size
    /// changed them (`applyingWindowSize(_:)`); nil when it shows their own.
    public var ownShape: MessageShape?

    // Navigation
    public var navigationStyle: NavigationStyle = .sidebar
    public var tabPlacement: TabStackPlacement = .top
    public var tabRoundness: Double = 0.35
    public var tabHeight: Double = 28
    public var serverTabRow: ServerTabRowMode = .auto
    public var tabsShowUnreadBadges = true
    public var tabsShowCloseButtons = true
    /// Sidebar rows and tabs drop a channel's # or a private chat's
    /// picture when the name doesn't fit (`navigation.hidePrefixWhenCut`).
    public var hidesPrefixWhenCut = true

    /// How much of a row's padding goes under its text rather than over it
    /// for the two to look the same: a font has more room over its lowercase
    /// letters (ascender above the x-height) than under its baseline
    /// (descender), so equal padding looks low. Half the difference, from
    /// `bodyNSFont`; set with the fonts (`init(settings:)`).
    public var rowOpticalShift: CGFloat = ChatStyle.opticalShift(for: .systemFont(ofSize: 13))

    public init() {}

    static func opticalShift(for font: PlatformFont) -> CGFloat {
        let above = font.ascender - font.xHeight
        let below = -font.descender
        return max(0, (above - below) / 2)
    }

    /// Corner radius for a tab of `height`, from square (0) to pill (1).
    public func tabCornerRadius(forHeight height: Double) -> Double {
        max(0, min(1, tabRoundness)) * height / 2
    }

    /// `locale` resolves the System clock; with the default, a new style
    /// picks up changes to the Mac's 24-hour time setting.
    ///
    /// `textScale` multiplies the settings' sizes on iPhone and iPad (see
    /// ``touchTextScale(for:)``); the Mac ignores it.
    ///
    /// `windowSizes`: whether the layouts fit the window. A window passes
    /// its own (`WindowSizes.isActive`), so the style changes in the same
    /// pass as the window's sizes; nil is the run's and the person's
    /// (`WindowSizeFeature.fits(in:)`); tests pass false for a run with
    /// `--window-sizes off`. Off, the style reads none of the choices for
    /// each size.
    @MainActor
    public init(settings: SettingsStore, locale: Locale = .autoupdatingCurrent, textScale: Double = 1, windowSizes: Bool? = nil) {
        layout = settings[.chatLayout]
        fontFamily = settings[.chatFontFamily]
        fontSize = settings[.chatFontSize]
        monospaceFontFamily = settings[.chatMonospaceFontFamily]
        lineSpacing = settings[.chatLineSpacing]
        messageSpacing = settings[.chatMessageSpacing]
        groupedMessageSpacing = settings[.chatGroupedMessageSpacing]
        showTimestamps = settings[.chatShowTimestamps]
        timestampPattern = TimestampFormat.pattern(
            clock: settings[.chatClock],
            seconds: settings[.chatTimestampSeconds],
            custom: settings[.chatTimestampFormat],
            locale: locale
        )
        timestampLocaleIdentifier = locale.identifier
        classicTimestampPosition = settings[.chatTimestampPositionClassic]
        groupedTimestampPosition = settings[.chatTimestampPositionGrouped]
        columnsTimestampPosition = settings[.chatTimestampPositionColumns]
        joinPart = settings[.chatShowJoinPart]
        colorNicks = settings[.chatColorNicks]
        colorNicksInText = settings[.chatColorNicksInText]
        showAvatars = settings[.chatShowAvatars]
        groupingInterval = settings[.chatGroupingInterval]
        columnsNickWidth = settings[.chatColumnsNickWidth]
        renderFormatting = settings[.chatRenderFormatting]
        largeEmoji = settings[.chatLargeEmoji]
        maxImageHeight = settings[.mediaMaxImageHeight]
        sidebarRowHeight = settings[.sidebarRowHeight]
        sidebarFontSize = settings[.sidebarFontSize]
        sidebarShowUnreadCounts = settings[.sidebarShowUnreadCounts]
        monospace = settings[.chatMonospace]
        openAt = settings[.chatOpenAt]
        showUnreadMarker = settings[.chatShowUnreadMarker]
        navigationStyle = settings[.navigationStyle]
        tabPlacement = settings[.tabsPlacement]
        tabRoundness = settings[.tabsRoundness]
        tabHeight = settings[.tabsHeight]
        serverTabRow = settings[.tabsServerRow]
        tabsShowUnreadBadges = settings[.tabsShowUnreadBadges]
        tabsShowCloseButtons = settings[.tabsShowCloseButtons]
        hidesPrefixWhenCut = settings[.navigationHidePrefixWhenCut]
        if windowSizes ?? WindowSizeFeature.fits(in: settings) {
            bySize = BySizeChoices(settings: settings)
            densityChoice = settings.currentChoice(for: .density)?.id
        }
        #if !os(macOS)
        applyTouchSizes(textScale: textScale, padRowHeight: settings[.sidebarTouchRowHeight])
        spacingScale = textScale
        #endif
        rowOpticalShift = Self.opticalShift(for: bodyPlatformFont)
    }

    /// Apple's guideline for something a finger taps: the rows when no
    /// `sidebar.touchRowHeight` is given (its own default is 32).
    static let touchRowHeight: Double = 44
    /// What `sidebar.touchRowHeight` can be: from 32 points, its default
    /// and under the guideline, to 60.
    static let padRowHeightRange: ClosedRange<Double> = 32...60

    /// The sidebar's and member list's rows on iPhone and iPad: at least
    /// `padRowHeight` (`sidebar.touchRowHeight`, kept in its range; 44
    /// points when nil), and taller when the Mac's `rowHeight` grown by
    /// `textScale` is, at the larger text sizes.
    static func touchSidebarRowHeight(rowHeight: Double, padRowHeight: Double?, textScale: Double) -> Double {
        let least = padRowHeight.map { min(padRowHeightRange.upperBound, max(padRowHeightRange.lowerBound, $0)) } ?? touchRowHeight
        return max(least, rowHeight * textScale)
    }

    #if !os(macOS)
    /// The smallest tab: tabs sit in a strip, close to the 44-point guideline.
    static let touchTabHeight: Double = 36

    /// How much bigger iPhone and iPad draw text than the settings say.
    /// Settings hold the Mac's sizes (13-point messages by default), which
    /// read small on a screen held closer, at a higher density: iOS
    /// multiplies them by 16/13 at the default text size and follows
    /// Dynamic Type from there.
    static func touchTextScale(for size: DynamicTypeSize) -> Double {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let dynamicType = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: traits) / 17
        return 16.0 / 13.0 * dynamicType
    }

    /// Text and spacing grow by `textScale`; rows and tabs also stay big
    /// enough to tap, or on iPad as tall as `padRowHeight`.
    private mutating func applyTouchSizes(textScale: Double, padRowHeight: Double?) {
        fontSize *= textScale
        sidebarFontSize *= textScale
        lineSpacing *= textScale
        messageSpacing *= textScale
        groupedMessageSpacing *= textScale
        columnsNickWidth *= textScale
        sidebarRowHeight = Self.touchSidebarRowHeight(rowHeight: sidebarRowHeight, padRowHeight: padRowHeight, textScale: textScale)
        tabHeight = max(Self.touchTabHeight, tabHeight * textScale)
    }
    #endif

    // MARK: Window sizes

    /// What a restyle changes of the messages: their style and spacing.
    public struct MessageShape: Equatable, Sendable {
        public var layout: ChatLayout
        public var lineSpacing: Double
        public var messageSpacing: Double
    }

    /// The messages' style and spacing as drawn.
    public var shape: MessageShape {
        MessageShape(layout: layout, lineSpacing: lineSpacing, messageSpacing: messageSpacing)
    }

    /// The style in a tile `tile` big (`WindowSizes`): the message style and
    /// the density Vela picks for its size, or the person's own choice for
    /// that size (`WindowSizeRules`, `bySize`). Unchanged for nil, as while
    /// the window sizes are off or before the tile is measured. Arithmetic,
    /// once a tile at each commit, never per row.
    ///
    /// Classic chosen for a size changes the layout only: the text keeps
    /// its font, since `chat.monospace` belongs to the Classic preset, not
    /// to the layout.
    public func applyingWindowSize(_ tile: TileSize?) -> ChatStyle {
        guard let tile else { return self }
        var style = self
        style.layout = WindowSizeRules.messageStyle(own: layout, at: tile, chosen: bySize.messageStyle)
        let own = densityChoice.flatMap { id in PresetAxis.density.choices.first { $0.id == id } }
        if let density = WindowSizeRules.density(own: own, at: tile.size, chosen: bySize.shortDensity), density != own {
            if let spacing = density.values[SettingKey<Double>.chatLineSpacing.key]?.doubleValue {
                style.lineSpacing = spacing * spacingScale
            }
            if let spacing = density.values[SettingKey<Double>.chatMessageSpacing.key]?.doubleValue {
                style.messageSpacing = spacing * spacingScale
            }
        }
        if style.shape != shape { style.ownShape = shape }
        return style
    }

    // MARK: Fonts

    /// The main chat font (system font when `fontFamily` is empty).
    public var bodyFont: Font { font(size: fontSize) }

    public func font(size: Double, weight: Font.Weight = .regular) -> Font {
        if monospace {
            return monospaceFont(size: size).weight(weight)
        }
        if fontFamily.isEmpty {
            return .system(size: size, weight: weight)
        }
        return .custom(fontFamily, size: size).weight(weight)
    }

    public var monospaceFont: Font { monospaceFont(size: fontSize) }

    public func monospaceFont(size: Double) -> Font {
        if monospaceFontFamily.isEmpty || monospaceFontFamily == "SF Mono" {
            return .system(size: size, design: .monospaced)
        }
        return .custom(monospaceFontFamily, size: size)
    }

    public var nickFont: Font { font(size: fontSize, weight: .semibold) }
    public var metaFont: Font { font(size: max(9, fontSize - 2)) }
    public var timestampFont: Font { .system(size: max(9, fontSize - 2)).monospacedDigit() }

    #if os(macOS)
    /// AppKit font matching `bodyFont`, for text views and measurements.
    public var bodyNSFont: NSFont {
        if monospace {
            if monospaceFontFamily.isEmpty || monospaceFontFamily == "SF Mono" {
                return .monospacedSystemFont(ofSize: fontSize, weight: .regular)
            }
            if let font = NSFont(name: monospaceFontFamily, size: fontSize) { return font }
        }
        if !fontFamily.isEmpty, let font = NSFont(name: fontFamily, size: fontSize) { return font }
        return .systemFont(ofSize: fontSize)
    }
    #else
    /// UIKit font matching `bodyFont`, for text views and measurements.
    public var bodyUIFont: UIFont {
        if monospace {
            if monospaceFontFamily.isEmpty || monospaceFontFamily == "SF Mono" {
                return .monospacedSystemFont(ofSize: fontSize, weight: .regular)
            }
            if let font = UIFont(name: monospaceFontFamily, size: fontSize) { return font }
        }
        if !fontFamily.isEmpty, let font = UIFont(name: fontFamily, size: fontSize) { return font }
        return .systemFont(ofSize: fontSize)
    }
    #endif

    // MARK: Timestamps

    /// Where `layout` draws times. The custom layout has no position of
    /// its own: its format puts the time in the message, and events show
    /// theirs after their text (`TimestampPlacement`), so it reads Top.
    public func timestampPosition(for layout: ChatLayout) -> TimestampPosition {
        switch layout {
        case .classic: classicTimestampPosition
        case .grouped: groupedTimestampPosition
        case .columns: columnsTimestampPosition
        case .custom: .top
        }
    }

    // MARK: Custom layout

    /// The custom layout's templates as `settings` have them: the format's
    /// own (`chat.customFormat`), or for your own, `chat.messageTemplate`,
    /// `chat.actionTemplate` and `chat.noticeTemplate`, which only then are
    /// read (and observed).
    @MainActor
    public static func customTemplates(in settings: SettingsStore) -> MessageTemplateSet {
        let format = settings[.chatCustomFormat]
        guard format == .custom else {
            return customTemplates(format: format, custom: MessageTemplateSources(message: ""))
        }
        return customTemplates(format: format, custom: MessageTemplateSources(
            message: settings[.chatMessageTemplate],
            action: settings[.chatActionTemplate],
            notice: settings[.chatNoticeTemplate]
        ))
    }

    /// The style with the custom layout's templates from `settings`, in the
    /// custom layout; as it is in the others, whose rows never read them,
    /// so then nothing about the templates is observed.
    @MainActor
    public func withCustomTemplates(from settings: SettingsStore) -> ChatStyle {
        guard layout == .custom else { return self }
        var style = self
        style.customTemplates = Self.customTemplates(in: settings)
        return style
    }

    /// The templates last parsed, and what they came from: each conversation
    /// and preview asks for them, and they only parse again when one of
    /// theirs changes.
    @MainActor private static var templateMemo: (format: CustomMessageFormat, custom: MessageTemplateSources, templates: MessageTemplateSet)?

    @MainActor
    static func customTemplates(format: CustomMessageFormat, custom: MessageTemplateSources) -> MessageTemplateSet {
        if let memo = templateMemo, memo.format == format, format != .custom || memo.custom == custom {
            return memo.templates
        }
        let templates = MessageTemplateSet(format: format, custom: custom)
        templateMemo = (format, custom, templates)
        return templates
    }

    /// Where the current layout draws times.
    public var timestampPosition: TimestampPosition { timestampPosition(for: layout) }

    public func timestamp(_ date: Date) -> String {
        Self.formatter(pattern: timestampPattern, localeIdentifier: timestampLocaleIdentifier).string(from: date)
    }

    /// `date` in another `pattern` (Columns' shorter time), in the
    /// timestamps' language and region.
    func timestamp(_ date: Date, pattern: String) -> String {
        Self.timestamp(date, pattern: pattern, localeIdentifier: timestampLocaleIdentifier)
    }

    /// `date` in `pattern`, in `localeIdentifier`'s language and region.
    @MainActor
    static func timestamp(_ date: Date, pattern: String, localeIdentifier: String) -> String {
        formatter(pattern: pattern, localeIdentifier: localeIdentifier).string(from: date)
    }

    /// The time as Classic writes it, in square brackets (`[14:47]`),
    /// unless the timestamp format already has its own (`[HH:mm:ss]`), so
    /// it never reads `[[14:47:09]]`.
    public func bracketedTimestamp(_ date: Date) -> String {
        TimestampFormat.bracketed(timestamp(date))
    }

    private struct FormatterKey: Hashable {
        var pattern: String
        var localeIdentifier: String
    }

    /// Keyed by locale and pattern, so a changed clock or 24-hour setting
    /// gets a fresh formatter instead of reusing the old one.
    @MainActor private static var formatters: [FormatterKey: DateFormatter] = [:]
    /// The last one used: rows ask for times several at a time, nearly
    /// always in the same format.
    @MainActor private static var lastFormatter: (key: FormatterKey, formatter: DateFormatter)?

    @MainActor
    private static func formatter(pattern: String, localeIdentifier: String) -> DateFormatter {
        let key = FormatterKey(pattern: pattern, localeIdentifier: localeIdentifier)
        if let lastFormatter, lastFormatter.key == key { return lastFormatter.formatter }
        let formatter: DateFormatter
        if let cached = formatters[key] {
            formatter = cached
        } else {
            // Typing a custom pattern creates one per keystroke; don't keep them all.
            if formatters.count >= 16 { formatters.removeAll() }
            formatter = TimestampFormat.formatter(pattern: pattern, locale: Locale(identifier: localeIdentifier))
            formatters[key] = formatter
        }
        lastFormatter = (key, formatter)
        return formatter
    }
}
