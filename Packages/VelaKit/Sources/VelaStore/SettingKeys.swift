// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// How chat lines are laid out.
public enum ChatLayout: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// One line per message: `[time] <nick> text`.
    case classic
    /// Consecutive messages from one sender grouped under a header.
    case grouped
    /// Fixed-width time / nick columns, text aligned in a third column.
    case columns
    /// Each message drawn from a template (`chat.customFormat`): one of
    /// Vela's formats, or your own (`chat.messageTemplate`).
    case custom
}

/// What to do with join/part/quit/nick noise.
public enum JoinPartDisplay: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case show
    /// Consecutive events folded into one summary line.
    case collapse
    case hide
}

/// Where a channel opens when it has messages you haven't read.
public enum ChatOpenPosition: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// At the New line, where you stopped reading.
    case firstUnread
    /// At the bottom, with the newest messages in view.
    case newest
}

/// Which clock timestamps use, unless `chat.timestampFormat` sets a
/// custom pattern.
public enum TimestampClock: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Follow the Mac's 24-hour time setting (and the region's convention).
    case system
    case twelveHour = "12h"
    case twentyFourHour = "24h"
}

/// Where message times are drawn. Each layout keeps its own
/// (`chat.timestampPosition.classic`, `.grouped` and `.columns`).
public enum TimestampPosition: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Before the message: the time column in classic and columns, the
    /// margin beside the text in grouped.
    case left
    /// At the right edge, level with the message's first line.
    case right
    /// Above the message; in grouped, beside the name.
    case top
    /// Below the message.
    case bottom
}

/// How much a link preview shows.
public enum LinkPreviewSize: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// One line: site, title and a small thumbnail.
    case minimal
    /// Title, a short description and a medium thumbnail beside them.
    case standard
    /// The full card: a longer description and a large image below.
    case large
}

/// How video links (YouTube, Vimeo, Twitch, Streamable, video files) show.
public enum VideoEmbedStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// A large thumbnail with ▶; the player loads in place when pressed.
    case player
    /// One line; ▶ opens the player under it.
    case compact
    /// No player: the link shows as a link preview.
    case off
}

/// How inline images show.
public enum InlineImageSize: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Up to `media.maxImageHeight` tall.
    case full
    /// A small thumbnail; click to open the viewer.
    case thumbnail
}

/// How the message box's border is drawn. Its color is the theme's
/// `input.border` (and `input.focusBorder`), which Settings → Appearance can
/// change per theme.
public enum MessageBoxBorder: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// No border, just the field's background.
    case none
    /// A quiet 1 pt line that stays the same while you type.
    case subtle
    /// The quiet line, turning the accent color while the field has focus.
    case accent
}

/// Which items show an icon in the menus of channels, networks, messages and
/// people.
public enum MenuIcons: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Only words.
    case none
    /// The most used items, and the ones to be sure of, such as Remove
    /// Channel.
    case main
    /// Every item that has one.
    case all
}

/// The icon Vela shows in the Dock and the app switcher while it's open.
/// Finder, Spotlight and the Apps list always show the standard icon, which
/// follows the Mac's Icon & widget style; macOS has no way for an app to
/// change those.
public enum AppIcon: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// The standard icon: navy with a cyan V.
    case vela
    /// Near-black, with a pale ice V.
    case midnight
    /// Charcoal, with a silver V.
    case graphite
    /// Deep plum, with a peach-to-coral V and a warm star.
    case sunrise
    /// White, with a deep blue V.
    case paper
    /// Bright blue, with a white V.
    case vivid
}

/// A kind of unread message the Dock badge counts (`dock.badgeCounts`).
/// The badge shows the total of the kinds chosen, counting each message
/// once: a mention in a channel counts once even with both `mentions` and
/// `channels` chosen. Muted channels and conversations never count.
public enum DockBadgeCount: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Messages in channels that mention your nick or a highlight word.
    case mentions
    /// Messages in private conversations.
    case privateMessages
    /// Every message in channels, mentions included.
    case channels
}

/// How the Dock badge shows its count (`dock.badgeStyle`).
public enum DockBadgeStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// The number, up to 99; more shows as "99+".
    case capped
    /// The exact number.
    case exact
    /// A dot (•) instead of a number.
    case dot
}

/// How long an Activity entry stays: a read one from when it was read
/// (`activity.keepRead`), an unread one from when it arrived
/// (`activity.keepUnread`).
public enum ActivityLifetime: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case hour = "1h"
    case day = "1d"
    case threeDays = "3d"
    case week = "7d"
    case month = "30d"
    case forever

    /// How long, or nil for forever.
    public var duration: TimeInterval? {
        switch self {
        case .hour: 3_600
        case .day: 86_400
        case .threeDays: 3 * 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        case .forever: nil
        }
    }
}

/// Whether and how long the Dock icon bounces for new messages while
/// Vela is in the background (`dock.bounce`).
public enum DockBounceStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case off
    /// Bounce once for each message.
    case once
    /// Keep bouncing until you switch to Vela.
    case untilActive
}

/// A kind of message that bounces the Dock icon (`dock.bounceFor`).
public enum DockBounceTrigger: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Messages in channels that mention your nick or a highlight word.
    case mentions
    /// Messages in private conversations.
    case privateMessages
}

/// The service the message box's GIF picker searches (`gifs.provider`).
public enum GIFService: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// KLIPY, with the key built into Vela or your own.
    case klipy
    /// GIPHY, with your own key.
    case giphy
}

/// The most explicit GIFs the picker shows (`gifs.rating`), as film
/// ratings: G for everyone up to R for adults.
public enum GIFRating: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    case g
    case pg
    case pg13 = "pg-13"
    case r
}

/// The mask Ban, Kick + Ban, Quiet and `/ban` use for someone, built from
/// their `nick!user@host` (`moderation.banMask`). Written in settings.json
/// as the mask's shape.
public enum BanMaskStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Anyone from their host, whatever their nick or user name.
    case host = "*!*@host"
    /// Their user name at their host.
    case userHost = "*!user@host"
    /// Their nick, from anywhere.
    case nick = "nick!*@*"
}

/// Where nick colors come from (`chat.nickColorSource`).
public enum NickColorSource: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Only the theme's own nick colors, even when two people in a channel
    /// land on the same one.
    case theme
    /// The theme's colors, and shades of them for people in a channel who
    /// land on the same one.
    case themeAndShades
}

/// Which versions Vela updates to (`updates.channel`). A release's appcast
/// item names its channel (`<sparkle:channel>`); one without a channel is
/// stable and reaches everyone.
public enum UpdateChannel: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Finished versions, for everyday use.
    case stable
    /// Stable versions, and betas of the next version before it's finished.
    case beta
}

/// A switch that follows a macOS setting until it's changed in Vela, such
/// as autocorrect following System Settings → Keyboard → Text Input.
///
/// In settings.json it's `true` or `false` once set; a missing key (or
/// `"system"`) follows macOS. `on`/`off` never appear in the file.
public enum SystemFollowingBool: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Follow the macOS setting.
    case system
    case on
    case off

    public init?(settingJSON: JSONValue) {
        if let value = settingJSON.boolValue {
            self = value ? .on : .off
        } else if settingJSON.stringValue == Self.system.rawValue {
            self = .system
        } else {
            return nil
        }
    }

    public var settingJSON: JSONValue {
        switch self {
        case .system: .string(Self.system.rawValue)
        case .on: .bool(true)
        case .off: .bool(false)
        }
    }

    public static var settingSchema: JSONValue {
        .object(["oneOf": .array([
            .object(["type": "boolean"]),
            .object(["type": "string", "enum": .array([.string(Self.system.rawValue)])]),
        ])])
    }

    /// The effective value, given what macOS currently says.
    public func resolved(system: Bool) -> Bool {
        switch self {
        case .system: system
        case .on: true
        case .off: false
        }
    }

    /// The explicit value for `enabled`.
    public init(_ enabled: Bool) {
        self = enabled ? .on : .off
    }
}

// MARK: Finding channels

extension SettingKey where Value == Bool {
    public static var discoverOtherNetworks: SettingKey<Bool> {
        .init("discover.otherNetworks", default: true,
              summary: "Find Channels and Discover also search networks you haven't added, through erkstats.info. Only what you type is sent to it, never your nick, networks or messages.")
    }
    public static var discoverShowAdultChannels: SettingKey<Bool> {
        .init("discover.showAdultChannels", default: false,
              summary: "Show channels whose names or topics are for adults in Find Channels and Discover. Off, they're hidden. Changed on a Mac; it applies to every device that syncs.")
    }
}

extension SettingKey where Value == Int {
    public static var discoverMinimumPeople: SettingKey<Int> {
        .init("discover.minimumPeople", default: 3,
              summary: "Find Channels and Discover leave out channels with fewer people than this. 0 shows them all.")
    }
}

extension SettingKey where Value == [String] {
    public static var discoverHiddenChannels: SettingKey<[String]> {
        .init("discover.hiddenChannels", default: [],
              summary: "Channels you hid from Find Channels and Discover, as \"network/#channel\" (the network's address, in lowercase).")
    }
}

// MARK: Appearance

/// How Vela chooses between the day and night themes
/// (`appearance.switching`).
public enum ThemeSwitching: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// One theme, `appearance.theme`, whatever the system or the time.
    case fixed
    /// The day theme in Light Mode, the night theme in Dark Mode.
    case system
    /// The day theme from sunrise to sunset where you are, each moved by
    /// its offset.
    case sun
    /// The day theme from `appearance.dayStarts` to `appearance.nightStarts`.
    case times
}

/// When Vela uses a high-contrast theme (`appearance.increaseContrast`).
public enum IncreaseContrast: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// When Increase Contrast is on in the system's accessibility settings.
    case system
    case always
    case never
}

extension SettingKey where Value == String {
    public static var appearanceTheme: SettingKey<String> {
        .init("appearance.theme", default: "Vela Night",
              summary: "The theme, when appearance.switching is fixed.")
    }
    public static var appearanceDayTheme: SettingKey<String> {
        .init("appearance.dayTheme", default: "Vela Day",
              summary: "The theme by day, or in Light Mode, when appearance.switching isn't fixed.")
    }
    public static var appearanceNightTheme: SettingKey<String> {
        .init("appearance.nightTheme", default: "Vela Night",
              summary: "The theme at night, or in Dark Mode, when appearance.switching isn't fixed.")
    }
    public static var appearanceDayStarts: SettingKey<String> {
        .init("appearance.dayStarts", default: "07:00",
              summary: "With appearance.switching set to times, when the day theme starts, as 24-hour HH:MM.")
    }
    public static var appearanceNightStarts: SettingKey<String> {
        .init("appearance.nightStarts", default: "19:00",
              summary: "With appearance.switching set to times, when the night theme starts, as 24-hour HH:MM.")
    }
}

extension SettingKey where Value == ThemeSwitching {
    public static var appearanceSwitching: SettingKey<ThemeSwitching> {
        .init("appearance.switching", default: .fixed,
              summary: "How the theme changes: fixed (always appearance.theme), system (the day theme in Light Mode, the night theme in Dark Mode), sun (the day theme from sunrise to sunset where you are), or times (from appearance.dayStarts to appearance.nightStarts).")
    }
}

extension SettingKey where Value == Int {
    public static var appearanceSunriseOffset: SettingKey<Int> {
        .init("appearance.sunriseOffset", default: 0,
              summary: "With appearance.switching set to sun, minutes to move the switch to the day theme: negative is before sunrise, positive after.")
    }
    public static var appearanceSunsetOffset: SettingKey<Int> {
        .init("appearance.sunsetOffset", default: 0,
              summary: "With appearance.switching set to sun, minutes to move the switch to the night theme: negative is before sunset, positive after (60 waits until it's truly dark).")
    }
}

// MARK: Accessibility (Settings → Accessibility)

extension SettingKey where Value == SystemFollowingBool {
    public static var accessibilityReduceMotion: SettingKey<SystemFollowingBool> {
        .init("accessibility.reduceMotion", default: .system,
              summary: "Calm Vela's motion: panels, lists and themes change without sliding or fading, and GIFs and What's New's clips wait for you to play them. true or false, or \"system\" to follow Reduce Motion in the system's accessibility settings.")
    }
    public static var accessibilityDifferentiateWithoutColor: SettingKey<SystemFollowingBool> {
        .init("accessibility.differentiateWithoutColor", default: .system,
              summary: "Show what's new, what mentions you and what's connected with shapes and symbols as well as color, and underline links. true or false, or \"system\" to follow Differentiate Without Color in the system's accessibility settings.")
    }
}

extension SettingKey where Value == Bool {
    public static var accessibilityUnderlineLinks: SettingKey<Bool> {
        .init("accessibility.underlineLinks", default: false,
              summary: "Underline links in messages. They're underlined with accessibility.differentiateWithoutColor too.")
    }
    public static var accessibilityColorBlindNickColors: SettingKey<Bool> {
        .init("accessibility.colorBlindNickColors", default: false,
              summary: "Color nicks from a palette made for color blindness, in place of the theme's nick colors: its colors stay apart with red-green and blue-yellow color blindness. Works with every theme.")
    }
    public static var accessibilityAnnounceMentions: SettingKey<Bool> {
        .init("accessibility.announceMentions", default: false,
              summary: "While VoiceOver is running, speak each new mention in a conversation on screen as it arrives.")
    }
}

extension SettingKey where Value == IncreaseContrast {
    public static var appearanceIncreaseContrast: SettingKey<IncreaseContrast> {
        .init("appearance.increaseContrast", default: .system,
              summary: "When to use a high-contrast theme in place of the chosen one (Vela Night High Contrast for dark themes, Vela Day High Contrast for light): system (while Increase Contrast is on in the system's accessibility settings), always, or never.")
    }
}

extension SettingKey where Value == [String: JSONValue] {
    public static var appearanceColorCustomizations: SettingKey<[String: JSONValue]> {
        .init("appearance.colorCustomizations", default: [:],
              summary: "Overrides for theme color tokens, for every theme or for one (\"[Palenight]\": {…}), e.g. {\"chat.background\": \"#1e1e2e\"}. The accent color and message box border color pickers in Settings → Appearance save their choices here too.")
    }
}

extension SettingKey where Value == MessageBoxBorder {
    public static var appearanceMessageBoxBorder: SettingKey<MessageBoxBorder> {
        .init("appearance.messageBoxBorder", default: .subtle,
              summary: "Border around the message box: none (just its background), subtle (a quiet line that stays the same while you type) or accent (the line turns the accent color while you type). Settings → Appearance also sets its color per theme.")
    }
}

extension SettingKey where Value == MenuIcons {
    public static var appearanceMenuIcons: SettingKey<MenuIcons> {
        .init("appearance.menuIcons", default: .main,
              summary: "Icons in the menus of channels, networks, messages and people: none (only words), main (the most used items, and the ones to be sure of, such as Remove Channel) or all.")
    }
}

extension SettingKey where Value == Bool {
    public static var appearanceCelebrateHolidays: SettingKey<Bool> {
        .init("appearance.celebrateHolidays", default: true,
              summary: "Snow and Santa on the welcome scene in December, and other small touches on holidays. Vela works them out on this device, from its own date and region.")
    }
}

extension SettingKey where Value == AppIcon {
    public static var appearanceAppIcon: SettingKey<AppIcon> {
        .init("appearance.appIcon", default: .vela,
              summary: "The app icon: vela (the standard icon), midnight, graphite, sunrise, paper or vivid. On the Mac it's the icon in the Dock and app switcher while Vela is open; Finder and Spotlight always show the standard icon, which follows your Icon & widget style. On iPhone and iPad it's the Home Screen icon.")
    }
}

// MARK: Chat

extension SettingKey where Value == ChatLayout {
    public static var chatLayout: SettingKey<ChatLayout> {
        .init("chat.layout", default: .grouped,
              summary: "Message layout: classic, grouped, columns or custom (each message drawn from a format of its own: see chat.customFormat).")
    }
}

extension SettingKey where Value == CustomMessageFormat {
    public static var chatCustomFormat: SettingKey<CustomMessageFormat> {
        .init("chat.customFormat", default: .nameAbove,
              summary: "The message format in the custom layout: nameAbove (<nick> [time], then the message on the line below), instantMessage ((time) nick: message), timeAfter (<nick> message, then the time), logFile ([date and time] <nick> message) or custom (your own: chat.messageTemplate, chat.actionTemplate and chat.noticeTemplate).")
    }
}

extension SettingKey where Value == JoinPartDisplay {
    public static var chatShowJoinPart: SettingKey<JoinPartDisplay> {
        .init("chat.showJoinPart", default: .collapse,
              summary: "How join, part, quit and nick changes are shown: show, collapse or hide.")
    }
}

extension SettingKey where Value == ChatOpenPosition {
    public static var chatOpenAt: SettingKey<ChatOpenPosition> {
        .init("chat.openAt", default: .firstUnread,
              summary: "Where channels with unread messages open: firstUnread (at the New line, where you stopped reading) or newest (at the bottom, so there's nothing to scroll down to). With newest, coming back to Vela also shows the newest messages.")
    }
}

extension SettingKey where Value == TimestampClock {
    public static var chatClock: SettingKey<TimestampClock> {
        .init("chat.clock", default: .system,
              summary: "Timestamp clock: system (follow the device's 24-hour time setting), 12h or 24h. Ignored when chat.timestampFormat is set.")
    }
}

extension SettingKey where Value == TimestampPosition {
    public static var chatTimestampPositionClassic: SettingKey<TimestampPosition> {
        .init("chat.timestampPosition.classic", default: .left,
              summary: "Where times go in the classic layout: left (before the nick), right (at the right edge, level with the first line), top (on a small line above each message) or bottom (on a small line below it).")
    }
    public static var chatTimestampPositionGrouped: SettingKey<TimestampPosition> {
        .init("chat.timestampPosition.grouped", default: .top,
              summary: "Where times go in the grouped layout: top (beside the name), left (in the margin beside the text), right (at the right edge of the name line) or bottom (below the group's first message). Only a group's first message shows its time; hover the others to see theirs.")
    }
    public static var chatTimestampPositionColumns: SettingKey<TimestampPosition> {
        .init("chat.timestampPosition.columns", default: .left,
              summary: "Where times go in the columns layout: left (the time column before the nicks), right (a time column at the right edge), top (on a small line above the text) or bottom (on a small line below it).")
    }

    /// The timestamp position key for `layout`; nil for the custom
    /// layout, whose format says where the time goes.
    public static func chatTimestampPosition(for layout: ChatLayout) -> SettingKey<TimestampPosition>? {
        switch layout {
        case .classic: .chatTimestampPositionClassic
        case .grouped: .chatTimestampPositionGrouped
        case .columns: .chatTimestampPositionColumns
        case .custom: nil
        }
    }
}

extension SettingKey where Value == String {
    public static var chatFontFamily: SettingKey<String> {
        .init("chat.fontFamily", default: "",
              summary: "Chat font family. Empty uses the system font.")
    }
    public static var chatMonospaceFontFamily: SettingKey<String> {
        .init("chat.monospaceFontFamily", default: "SF Mono",
              summary: "Font for code spans and the columns layout's fixed-width parts.")
    }
    public static var chatTimestampFormat: SettingKey<String> {
        .init("chat.timestampFormat", default: "",
              summary: "Custom timestamp format (Unicode date pattern, e.g. \"HH:mm:ss\"). Empty uses chat.clock and chat.timestampSeconds. Classic and custom formats with [{time}] put the time in square brackets; one that has its own, such as \"[HH:mm:ss]\", isn't bracketed twice.")
    }
    /// Its default is Name Above's (`CustomMessageFormat.nameAbove`),
    /// written out for the website's generated reference.
    public static var chatMessageTemplate: SettingKey<String> {
        .init("chat.messageTemplate", default: "<{nick}> [{time}]<br>{text}",
              summary: "Your own message format, for the custom layout with chat.customFormat custom. Fields: {nick}, {nick:10} (the nick in a column 10 characters wide, from 1 to 40, so the text after it lines up; one per template, before {text} on its line), {mode} (their status in the channel: @, + and the like), {account} (the account they're logged in to, when known), {time} (in the timestamp format), {time:HH:mm:ss} (a date pattern of its own) and {text}, once. Markdown: **bold**, *italic*, `code`. HTML: <br>, <b>, <i>, <u>, <small> and <span class=\"…\"> with a theme color (foreground, secondary, timestamp, nick, accent, link, highlight, action, notice, event). Anything else is text. A format with a problem draws nameAbove's instead.")
    }
    public static var chatActionTemplate: SettingKey<String> {
        .init("chat.actionTemplate", default: "",
              summary: "Your own format for /me actions, written like chat.messageTemplate. Empty uses chat.messageTemplate.")
    }
    public static var chatNoticeTemplate: SettingKey<String> {
        .init("chat.noticeTemplate", default: "",
              summary: "Your own format for notices, written like chat.messageTemplate. Empty uses chat.messageTemplate.")
    }
}

extension SettingKey where Value == Double {
    public static var chatFontSize: SettingKey<Double> {
        .init("chat.fontSize", default: 13, summary: "Chat font size in points.")
    }
    public static var chatLineSpacing: SettingKey<Double> {
        .init("chat.lineSpacing", default: 3, summary: "Extra spacing between the lines of one message, when it wraps, in points.")
    }
    public static var chatMessageSpacing: SettingKey<Double> {
        .init("chat.messageSpacing", default: 10, summary: "Spacing above a message that starts a group, in points: a message from someone else, or from the same person after chat.groupingInterval. The same in every layout, and outside a message's highlight and hover colors.")
    }
    public static var chatGroupedMessageSpacing: SettingKey<Double> {
        .init("chat.groupedMessageSpacing", default: 0, summary: "Spacing between the messages of one group, in points: one person's messages sent within chat.groupingInterval of each other. 0, the default, keeps a group together like one message. Outside a message's highlight and hover colors.")
    }
    public static var chatGroupingInterval: SettingKey<Double> {
        .init("chat.groupingInterval", default: 300,
              summary: "Messages from the same sender within this many seconds are grouped.")
    }
    public static var chatColumnsNickWidth: SettingKey<Double> {
        .init("chat.columnsNickWidth", default: 120, summary: "The widest the nick column gets in the Columns layout, in points. In a narrow conversation it gives way to make room for the messages: first down to 9 characters, then down to 6.")
    }
}

extension SettingKey where Value == Bool {
    public static var chatShowTimestamps: SettingKey<Bool> {
        .init("chat.showTimestamps", default: true, summary: "Show message timestamps.")
    }
    public static var chatTimestampSeconds: SettingKey<Bool> {
        .init("chat.timestampSeconds", default: false,
              summary: "Include seconds in timestamps. Ignored when chat.timestampFormat is set.")
    }
    public static var chatColorNicks: SettingKey<Bool> {
        .init("chat.colorNicks", default: true, summary: "Color nicks from the theme's nick palette, each nick getting the color its name points to (see chat.nickColorSource).")
    }
    public static var chatColorNicksInText: SettingKey<Bool> {
        .init("chat.colorNicksInText", default: true, summary: "Color the nicks of people in the channel (or the conversation) where messages mention them, as they're colored everywhere else. Needs chat.colorNicks.")
    }
    public static var chatShowAvatars: SettingKey<Bool> {
        .init("chat.showAvatars", default: false, summary: "Show initials avatars next to message groups in the grouped layout, beside each message in the custom layout, and in the member list.")
    }
    public static var chatRenderFormatting: SettingKey<Bool> {
        .init("chat.renderFormatting", default: true,
              summary: "Render mIRC formatting (colors, bold, italics). Off strips it.")
    }
    public static var chatLargeEmoji: SettingKey<Bool> {
        .init("chat.largeEmoji", default: true, summary: "Show emoji-only messages larger.")
    }
    public static var chatShowUnreadMarker: SettingKey<Bool> {
        .init("chat.showUnreadMarker", default: true,
              summary: "Draw the New line above the first message you haven't read. Off shows messages just as they came in. Unread counts still work, and Catch Me Up is still in a channel's right-click menu and the command palette.")
    }
}

extension SettingKey where Value == [String] {
    public static var chatHiddenWords: SettingKey<[String]> {
        .init("chat.hiddenWords", default: [],
              summary: "Words and phrases that hide a message from someone else in channels and private conversations, matched as whole words, ignoring case and accents. A hidden message shows as one line you can open; it doesn't notify, count as unread, show in Activity, load link previews or go to Catch Me Up, Recap or an AI provider. Empty hides nothing.")
    }
}

extension SettingKey where Value == Int {
    public static var chatScrollbackInMemory: SettingKey<Int> {
        .init("chat.scrollbackInMemory", default: 1000,
              summary: "Messages kept in memory per buffer; older ones are paged from disk.")
    }
}

// MARK: Sidebar & panes

extension SettingKey where Value == Bool {
    public static var sidebarCollapsed: SettingKey<Bool> {
        .init("sidebar.collapsed", default: false, summary: "Hide the buffer sidebar.")
    }
    public static var sidebarShowUnreadCounts: SettingKey<Bool> {
        .init("sidebar.showUnreadCounts", default: true, summary: "Show unread message counts in the sidebar.")
    }
    public static var memberListVisible: SettingKey<Bool> {
        .init("memberList.visible", default: true,
              summary: "Show the channel member list. Until you show or hide it, it starts hidden where navigation.whenNoRoom is makeRoom and the window has no room for it beside the sidebar and a readable conversation.")
    }
}

extension SettingKey where Value == Double {
    public static var sidebarWidth: SettingKey<Double> {
        .init("sidebar.width", default: 200,
              summary: "Sidebar width in points. Until you drag it, the sidebar on iPad at the accessibility text sizes, with navigation.whenNoRoom set to makeRoom, takes the room of a hidden member list too, up to 40% of the window and 360 points.")
    }
    public static var sidebarRowHeight: SettingKey<Double> {
        .init("sidebar.rowHeight", default: 22, summary: "The height of the sidebar's and member list's rows on the Mac, in points. iPhone and iPad use sidebar.touchRowHeight.")
    }
    /// iPhone's and iPad's rows: touch points, not the Mac's
    /// (`sidebar.rowHeight`), so a Mac and an iPad that sync their layout
    /// each keep their own.
    public static var sidebarTouchRowHeight: SettingKey<Double> {
        .init("sidebar.touchRowHeight", default: 32, summary: "On iPhone and iPad: the height of the sidebar's and member list's rows, in points, from 32 to 60. 32, the default, fits the most on the screen; 44 is Apple's guideline for something you tap, if rows are hard to hit. Rows still grow with the larger text sizes. The Mac uses sidebar.rowHeight.")
    }
    public static var sidebarFontSize: SettingKey<Double> {
        .init("sidebar.fontSize", default: 12, summary: "Sidebar font size in points.")
    }
    public static var memberListWidth: SettingKey<Double> {
        .init("memberList.width", default: 170, summary: "Member list width in points.")
    }
}

// MARK: Media

extension SettingKey where Value == Bool {
    public static var mediaAutoLoad: SettingKey<Bool> {
        .init("media.autoLoad", default: true,
              summary: "Fetch previews (link cards, images, video thumbnails) automatically. Off shows a button to load each one.")
    }
    public static var mediaBrowserFallback: SettingKey<Bool> {
        .init("media.browserFallback", default: true,
              summary: "When a site answers with a bot check instead of the page, load it in a private Safari engine session (WebKit, thrown away afterwards; the page's scripts run) to read its title, description and image.")
    }
    public static var mediaShowLinkCards: SettingKey<Bool> {
        .init("media.showLinkCards", default: true, summary: "Show preview cards for links.")
    }
    public static var mediaRestrictToAllowed: SettingKey<Bool> {
        .init("media.restrictToAllowed", default: false,
              summary: "Only show previews from sites with an allow or textOnly rule in media.siteRules.")
    }
    public static var mediaFilterAdultSites: SettingKey<Bool> {
        .init("media.filterAdultSites", default: true,
              summary: "Hide previews from adult sites (a list bundled with Vela) and pages that label themselves adult. Links stay clickable.")
    }
    public static var mediaBlurImages: SettingKey<Bool> {
        .init("media.blurImages", default: false,
              summary: "Blur images, GIFs, thumbnails and video posters until clicked, everywhere.")
    }
}

extension SettingKey where Value == LinkPreviewSize {
    public static var mediaLinkPreviewSize: SettingKey<LinkPreviewSize> {
        .init("media.linkPreviewSize", default: .standard,
              summary: "Link preview size: minimal (one line), standard (title, description and a thumbnail) or large (full card with a large image).")
    }
}

extension SettingKey where Value == VideoEmbedStyle {
    public static var mediaVideos: SettingKey<VideoEmbedStyle> {
        .init("media.videos", default: .player,
              summary: "Video links: player (a large thumbnail that plays in place), compact (one line) or off (shown as a link preview).")
    }
}

extension SettingKey where Value == InlineImageSize {
    public static var mediaImageSize: SettingKey<InlineImageSize> {
        .init("media.imageSize", default: .full,
              summary: "Inline images and GIFs: full (up to media.maxImageHeight) or thumbnail.")
    }
}

extension SettingKey where Value == [String: JSONValue] {
    public static var mediaSiteRules: SettingKey<[String: JSONValue]> {
        .init("media.siteRules", default: [:],
              summary: "Per-site preview rules: domain to \"allow\", \"textOnly\" or \"block\". The most specific domain wins.")
    }
}

extension SettingKey where Value == [String] {
    public static var mediaDisabledBuffers: SettingKey<[String]> {
        .init("media.disabledBuffers", default: [],
              summary: "Buffers without inline media: \"<networkUUID>/<foldedName>\" or \"<networkUUID>/*\".")
    }
    public static var mediaBlurredBuffers: SettingKey<[String]> {
        .init("media.blurredBuffers", default: [],
              summary: "Buffers whose images, GIFs, thumbnails and video posters stay blurred until clicked: \"<networkUUID>/<foldedName>\" or \"<networkUUID>/*\".")
    }
}

extension SettingKey where Value == Double {
    public static var mediaMaxImageSizeMB: SettingKey<Double> {
        .init("media.maxImageSizeMB", default: 10, summary: "Skip auto-loading images and GIFs larger than this many megabytes.")
    }
    public static var mediaMaxImageHeight: SettingKey<Double> {
        .init("media.maxImageHeight", default: 320, summary: "Maximum height of inline images and GIFs, in points.")
    }
}

// MARK: GIFs

extension SettingKey where Value == Bool {
    public static var gifsEnabled: SettingKey<Bool> {
        .init("gifs.enabled", default: true,
              summary: "Show the GIFs tab in the message box's emoji picker (⇧⌘E) and search GIFs there. Nothing is sent to the GIF service until you open the tab. Off hides the tab, and Vela never contacts a GIF service.")
    }
    public static var gifsAnimatePreviews: SettingKey<Bool> {
        .init("gifs.animatePreviews", default: true,
              summary: "Play the GIFs in the picker while they're in view. Off shows still images (so does Reduce Motion).")
    }
}

extension SettingKey where Value == GIFService {
    public static var gifsProvider: SettingKey<GIFService> {
        .init("gifs.provider", default: .klipy,
              summary: "Where GIF search looks: klipy (with the key built into Vela, or your own) or giphy (needs your own key). Keys you enter in Settings → Media are kept in your Keychain, never in this file.")
    }
}

extension SettingKey where Value == GIFRating {
    public static var gifsRating: SettingKey<GIFRating> {
        .init("gifs.rating", default: .r,
              summary: "The most explicit GIFs search shows, as film ratings: g, pg, pg-13 or r (the loosest).")
    }
}

// MARK: Notifications & behavior

extension SettingKey where Value == Bool {
    public static var notifyHighlights: SettingKey<Bool> {
        .init("notifications.highlights", default: true, summary: "Notify when you are mentioned or a highlight word matches.")
    }
    public static var notifyPrivateMessages: SettingKey<Bool> {
        .init("notifications.privateMessages", default: true, summary: "Notify on private messages.")
    }
    public static var notifySound: SettingKey<Bool> {
        .init("notifications.sound", default: true, summary: "Play a sound with notifications.")
    }
    public static var inputShowSendButton: SettingKey<Bool> {
        .init("input.showSendButton", default: true,
              summary: "Show a send button at the end of the message box. Return sends either way.")
    }
    public static var inputSendTypingIndicators: SettingKey<Bool> {
        .init("input.sendTypingIndicators", default: true, summary: "Let others see when you are typing (+typing).")
    }
    public static var inputSpellCheck: SettingKey<Bool> {
        .init("input.spellCheck", default: true, summary: "Check spelling while typing.")
    }
    public static var inputGrammarCheck: SettingKey<Bool> {
        .init("input.grammarCheck", default: false, summary: "Check grammar while typing (underlines only; nothing is changed for you).")
    }
    public static var inputWritingTools: SettingKey<Bool> {
        .init("input.writingTools", default: true,
              summary: "Offer Apple Intelligence Writing Tools (Proofread, Rewrite) in the message box, where Apple Intelligence is available.")
    }
    public static var connectionAutoReconnect: SettingKey<Bool> {
        .init("connection.autoReconnect", default: true, summary: "Reconnect automatically after a dropped connection.")
    }
    /// iPhone and iPad: whether Vela's connections stay open when iOS
    /// suspends it, or Vela quits every network first.
    public static var connectionKeepOpenInBackground: SettingKey<Bool> {
        .init("connection.keepOpenInBackground", default: true,
              summary: "On iPhone and iPad: keep your networks connected while Vela is suspended in the background, from about 25 seconds after you leave it, and check each connection as soon as you come back. What was said meanwhile comes in without a reconnect, and Vela reconnects only a network whose connection died. While Vela is suspended, people see you as still there; if you're away long enough for the server to notice, usually a few minutes, they see you leave with a ping timeout instead of your quit message. Through a bouncer they see neither. Off, Vela quits every network politely after 25 seconds (\"Vela went to the background\") and reconnects when you come back. The Mac ignores it.")
    }
    public static var channelsConfirmLeave: SettingKey<Bool> {
        .init("channels.confirmLeave", default: true,
              summary: "Ask before leaving a channel from its menu or the command palette, or from its tab through a bouncer. A channel you leave stays in the list so you can join it again; through a bouncer (ZNC or soju), the bouncer stays in it and keeps its history. /part never asks.")
    }
    public static var channelsConfirmRemove: SettingKey<Bool> {
        .init("channels.confirmRemove", default: true,
              summary: "Ask before removing a channel from its tab, its menu or the command palette. Removing leaves it and takes it out of the list and off its network's auto-join list, and a bouncer forgets it too; File → Recently Closed brings it back. /close never asks.")
    }
    public static var channelsBouncerCloseRemoves: SettingKey<Bool> {
        .init("channels.bouncerCloseRemoves", default: false,
              summary: "Through a bouncer (ZNC or soju), make a channel tab's × and middle-click remove the channel, so the bouncer leaves and forgets it too. Off, they leave the channel only in Vela: the bouncer stays in it, detached, and keeps its history.")
    }
}

// MARK: Your identity

extension SettingKey where Value == String {
    public static var identityNick: SettingKey<String> {
        .init("identity.nick", default: "",
              summary: "Your nickname, on every network that doesn't set its own (each network's editor can). Empty: a new network asks for one.")
    }
    public static var identityUsername: SettingKey<String> {
        .init("identity.username", default: "",
              summary: "The username (ident) networks see, where a network doesn't set its own. Empty: made from your nickname.")
    }
    public static var identityRealName: SettingKey<String> {
        .init("identity.realName", default: "",
              summary: "The real name networks show in /whois, where a network doesn't set its own. Empty: your nickname.")
    }
}

extension SettingKey where Value == [String] {
    public static var identityAlternateNicks: SettingKey<[String]> {
        .init("identity.alternateNicks", default: [],
              summary: "Backup nicknames, tried in order when your nickname is taken as Vela connects. When they're all taken too, Vela asks you for another, offering your nickname with \"_\" added.")
    }
}

// MARK: Moderation

extension SettingKey where Value == BanMaskStyle {
    public static var moderationBanMask: SettingKey<BanMaskStyle> {
        .init("moderation.banMask", default: .host,
              summary: "The mask Ban, Kick + Ban, Quiet and /ban use for a nick: \"*!*@host\" (anyone from their host), \"*!user@host\" (their user name at their host) or \"nick!*@*\" (their nick, from anywhere). When Vela doesn't know someone's host it asks the server, and uses nick!*@* if it can't find out.")
    }
}

extension SettingKey where Value == String {
    public static var moderationKickReason: SettingKey<String> {
        .init("moderation.kickReason", default: "",
              summary: "The reason Kick and Kick + Ban give, and /kick and /kickban when you don't type one. Empty gives none, and most servers then show your nick as the reason.")
    }
}

// MARK: Dock

extension SettingKey where Value == Bool {
    public static var dockShowBadge: SettingKey<Bool> {
        .init("dock.showBadge", default: true,
              summary: "Show a badge on the Dock icon (on iPhone and iPad, the app icon) counting unread messages; dock.badgeCounts chooses which.")
    }
    public static var dockShowOffline: SettingKey<Bool> {
        .init("dock.showOffline", default: true,
              summary: "Draw a small offline mark on the Dock icon while a network Vela should be connected to has been disconnected for more than about 10 seconds. Networks you disconnect yourself don't count.")
    }
}

extension SettingKey where Value == [DockBadgeCount] {
    public static var dockBadgeCounts: SettingKey<[DockBadgeCount]> {
        .init("dock.badgeCounts", default: [.mentions, .privateMessages],
              summary: "What the Dock badge (and the app icon's on iPhone and iPad) counts, in any combination: mentions (unread channel messages with your nick or a highlight word), privateMessages (unread messages in private conversations) and channels (every unread channel message). Each message counts once, and muted channels and conversations never count.")
    }
}

extension SettingKey where Value == DockBadgeStyle {
    public static var dockBadgeStyle: SettingKey<DockBadgeStyle> {
        .init("dock.badgeStyle", default: .capped,
              summary: "How the Dock badge shows its count: capped (the number, with 99+ for more), exact (the exact number) or dot (a dot instead of a number). iPhone and iPad always show the number on the app icon.")
    }
}

extension SettingKey where Value == DockBounceStyle {
    public static var dockBounce: SettingKey<DockBounceStyle> {
        .init("dock.bounce", default: .off,
              summary: "Bounce the Dock icon for the messages in dock.bounceFor while Vela is in the background: off, once (once for each message) or untilActive (until you switch to Vela). Muted channels and conversations never bounce it.")
    }
}

extension SettingKey where Value == [DockBounceTrigger] {
    public static var dockBounceFor: SettingKey<[DockBounceTrigger]> {
        .init("dock.bounceFor", default: [.mentions, .privateMessages],
              summary: "Which messages bounce the Dock icon when dock.bounce is on: mentions (your nick or a highlight word in a channel) and privateMessages.")
    }
}

extension SettingKey where Value == [String] {
    public static var highlightWords: SettingKey<[String]> {
        .init("highlight.words", default: [],
              summary: "Extra words that count as highlights on every network (your nick always does).")
    }
}

extension SettingKey where Value == Bool {
    public static var highlightReplies: SettingKey<Bool> {
        .init("highlight.replies", default: true,
              summary: "Count a reply to one of your messages (IRCv3 replies) as a mention even when it doesn't say your nick: it notifies, adds to mention badges and shows in Activity.")
    }
    public static var activityShowButton: SettingKey<Bool> {
        .init("activity.showButton", default: true,
              summary: "Show the Activity bell beside the channel buttons, with a count of unread mentions. Go → Activity opens the list either way.")
    }
}

extension SettingKey where Value == ActivityLifetime {
    public static var activityKeepRead: SettingKey<ActivityLifetime> {
        .init("activity.keepRead", default: .threeDays,
              summary: "How long a mention stays in Activity after you've read it, counted from when you read it: 1h, 1d, 3d, 7d, 30d or forever.")
    }
    public static var activityKeepUnread: SettingKey<ActivityLifetime> {
        .init("activity.keepUnread", default: .month,
              summary: "How long a mention you haven't read stays in Activity, counted from when it was said: 1h, 1d, 3d, 7d, 30d or forever.")
    }
}

extension SettingKey where Value == Bool {
    public static var historySave: SettingKey<Bool> {
        .init("history.save", default: false,
              summary: "Save messages, reactions and link previews on this device, so they're still there after Vela restarts. Off, they're kept in memory only while Vela is open; your channels, read positions and channel settings are still saved. Macs with history from before this setting existed keep saving it.")
    }
}

extension SettingKey where Value == Int {
    public static var historyRetentionDays: SettingKey<Int> {
        .init("history.retentionDays", default: 0,
              summary: "Delete saved messages older than this many days when Vela starts. 0 keeps saved history forever.")
    }
}

// MARK: Chat logs

extension SettingKey where Value == Bool {
    public static var loggingEnabled: SettingKey<Bool> {
        .init("logging.enabled", default: false,
              summary: "Save plain-text chat logs: one folder per network, one file per channel or conversation, holding only what was written (no previews, embeds or translations). The folder is chosen in Settings → Messages → Chat logs.")
    }
    public static var loggingIncludeEvents: SettingKey<Bool> {
        .init("logging.includeEvents", default: true,
              summary: "Also log joins, parts, quits, nick changes, kicks, topic changes and mode changes.")
    }
    public static var loggingIncludeServer: SettingKey<Bool> {
        .init("logging.includeServer", default: false,
              summary: "Also log each network's server messages (connection messages, the MOTD, notices from services) in server.log.")
    }
}

extension SettingKey where Value == Int {
    public static var loggingMaxFileSizeMB: SettingKey<Int> {
        .init("logging.maxFileSizeMB", default: 10,
              summary: "Start a new log file when one reaches this many megabytes. The full file is renamed with the dates it covers.")
    }
    public static var loggingKeepFiles: SettingKey<Int> {
        .init("logging.keepFiles", default: 5,
              summary: "Log files to keep per channel or conversation, counting the current one; older ones are deleted when a new file starts. 0 keeps every file.")
    }
}

extension SettingKey where Value == [String] {
    public static var loggingExcludedBuffers: SettingKey<[String]> {
        .init("logging.excludedBuffers", default: [],
              summary: "Buffers that are never logged: \"<networkUUID>/<foldedName>\" or \"<networkUUID>/*\".")
    }
}

// MARK: Typing (follow macOS)

extension SettingKey where Value == SystemFollowingBool {
    public static var inputAutocorrect: SettingKey<SystemFollowingBool> {
        .init("input.autocorrect", default: .system,
              summary: "Correct spelling automatically. true or false, or \"system\" to follow the system's keyboard settings. Commands, nicks, channel names, links and code are never changed.")
    }
    public static var inputTextReplacements: SettingKey<SystemFollowingBool> {
        .init("input.textReplacements", default: .system,
              summary: "Use your system text replacements. true or false, or \"system\" to follow the system's keyboard settings.")
    }
    public static var inputSmartPunctuation: SettingKey<SystemFollowingBool> {
        .init("input.smartPunctuation", default: .system,
              summary: "Use smart quotes and dashes. true or false, or \"system\" to follow the system's keyboard settings. Commands and code are never changed.")
    }
}

// MARK: Apple Intelligence & translation

extension SettingKey where Value == Bool {
    public static var intelligenceCatchUp: SettingKey<Bool> {
        .init("intelligence.catchUp", default: true,
              summary: "Offer \"Catch Me Up\": a summary of what you missed in a busy channel, by Apple Intelligence on your device or the model you choose (intelligence.catchUpModel). Off hides it everywhere: the button on the New line, the right-click menu, the command palette and Siri; links and scripts say it's off.")
    }
    public static var intelligenceRecap: SettingKey<Bool> {
        .init("intelligence.recap", default: true,
              summary: "Offer Recap: a report of what was said in a channel, on a network or everywhere, by anyone or one person, since your first unread message or over a span you pick, written by Apple Intelligence on your device or the model you choose (intelligence.recapModel), or shown as a log. Reports are kept only while their window is open. Off hides it everywhere: the menus, the command palette, the Catch Me Up card and Siri; links and scripts say it's off.")
    }
    public static var intelligencePrivateCloudCompute: SettingKey<Bool> {
        .init("intelligence.privateCloudCompute", default: false,
              summary: "On macOS 27 or later, send long catch-ups (too long for one pass of the model on your device) to Apple's Private Cloud Compute: encrypted, never stored, and not readable by Apple. Short catch-ups, translation and everything else stay on your Mac. If Private Cloud Compute isn't available or its daily limit is reached, the summary is made on your Mac. Development builds only for now.")
    }
    public static var intelligenceSpotlightChannels: SettingKey<Bool> {
        .init("intelligence.spotlightChannels", default: true,
              summary: "List your channels and conversations in Spotlight's results. Names only, never messages. Siri finds them by name either way.")
    }
    public static var intelligenceSpotlightMessages: SettingKey<Bool> {
        .init("intelligence.spotlightMessages", default: false,
              summary: "Let Spotlight search your saved messages: the newest 5,000 of each network when you turn it on, then each new one as it's saved. Needs history.save. Turning it off, turning off history.save, deleting saved history, or removing a channel, conversation or network takes those messages out of Spotlight.")
    }
}

extension SettingKey where Value == Int {
    public static var intelligenceCatchUpThreshold: SettingKey<Int> {
        .init("intelligence.catchUpThreshold", default: 25,
              summary: "Show the Catch Me Up button when a channel has at least this many new messages.")
    }
}

extension SettingKey where Value == String {
    public static var intelligenceModel: SettingKey<String> {
        .init("intelligence.model", default: "apple",
              summary: "The model Catch Me Up and Recap use unless their own setting picks another. \"apple\" is Automatic (Apple): Apple Intelligence on your device, with Private Cloud Compute for long ones where it's on. \"apple/on-device\" always uses your Mac. Or one of your providers' models, as \"<provider id>/<model id>\", such as \"anthropic/claude-opus-5-5\" (see intelligence.providers).")
    }
    public static var intelligenceCatchUpModel: SettingKey<String> {
        .init("intelligence.catchUpModel", default: "",
              summary: "The model Catch Me Up uses, written like intelligence.model. Empty uses intelligence.model.")
    }
    public static var intelligenceRecapModel: SettingKey<String> {
        .init("intelligence.recapModel", default: "",
              summary: "The model Recap uses, written like intelligence.model. Empty uses intelligence.model.")
    }
}

extension SettingKey where Value == [AIProviderEntry] {
    public static var intelligenceProviders: SettingKey<[AIProviderEntry]> {
        .init("intelligence.providers", default: [],
              summary: "Your own AI providers for Catch Me Up and Recap, set up in Settings → AI Providers. Each is an object: \"id\" (used in model choices, such as \"anthropic\"), \"kind\" (\"openai\", \"anthropic\", \"gemini\" or \"openAICompatible\" for a server such as Ollama or LM Studio), \"name\", \"baseURL\" (custom servers, such as `http://localhost:11434/v1`), \"enabled\", \"consent\" (you agreed to send it messages; withdrawn in Settings → AI Privacy) and \"contextTokens\" (how much a custom server reads at once). API keys are never stored here: they're in your Keychain.")
    }
}

extension SettingKey where Value == String {
    public static var translationLanguage: SettingKey<String> {
        .init("translation.language", default: "",
              summary: "Language to translate messages into, as a language code such as \"en\" or \"pt-BR\". Empty uses your device's language.")
    }
}

extension SettingKey where Value == [String] {
    public static var translationAutoTranslate: SettingKey<[String]> {
        .init("translation.autoTranslate", default: [],
              summary: "Buffers whose messages in other languages are translated automatically: \"<networkUUID>/<foldedName>\" or \"<networkUUID>/*\".")
    }
}

// MARK: Updates

extension SettingKey where Value == Bool {
    public static var updatesCheckAutomatically: SettingKey<Bool> {
        .init("updates.checkAutomatically", default: true,
              summary: "Check velairc.app for a new version of Vela once a day. Vela offers a new version when you open it or come back to your Mac after a while, not while you're chatting; the About window and Settings → Updates show it too. A check sends only Vela's version. Development builds never check.")
    }
    public static var updatesInstallAutomatically: SettingKey<Bool> {
        .init("updates.installAutomatically", default: false,
              summary: "Download new versions in the background and install them the next time you quit Vela, without asking. Needs updates.checkAutomatically.")
    }
}

extension SettingKey where Value == NickColorSource {
    public static var chatNickColorSource: SettingKey<NickColorSource> {
        .init("chat.nickColorSource", default: .theme,
              summary: "Where nick colors come from. theme: only your theme's nick colors, each nick getting the one its name points to, so two people in a channel can share one. themeAndShades: the same, but when two people in a channel land on the same color, the one later in alphabetical order gets a lighter or darker shade of it, made from the theme's colors. Either way a nick's color depends only on its name and who's in the channel, so it's the same on every device with the same theme.")
    }
}

extension SettingKey where Value == UpdateChannel {
    public static var updatesChannel: SettingKey<UpdateChannel> {
        .init("updates.channel", default: .stable,
              summary: "Which versions Vela updates to: stable (finished versions, for everyday use) or beta (also betas of the next version before it's finished, which can have bugs). A beta can change your message history in ways an older stable version can't read. Back on stable, Vela keeps the beta it has until a stable version newer than it comes out. Development builds never update.")
    }
}

// MARK: Catalog

extension SettingKey where Value == JSONValue {
    /// Documentation for every setting Vela knows about, in display order.
    public static var allKnownKeys: [SettingDescriptor] { SettingsCatalog.all }
}

/// The list of known settings plus helpers that render it as documentation.
public enum SettingsCatalog {
    public static var all: [SettingDescriptor] {
        // Private Cloud Compute is only in development builds for now
        // (PrivateCloudComputeAvailability). website/scripts/generate.mjs
        // reads the list below up to its first closing bracket, so keep the
        // filter after it.
        let privateCloudComputeBuiltIn = PrivateCloudComputeAvailability.isBuiltIn
        let privateCloudComputeKey = SettingKey.intelligencePrivateCloudCompute.key
        return ([
            SettingKey.appearanceTheme.descriptor,
            SettingKey.appearanceSwitching.descriptor,
            SettingKey.appearanceDayTheme.descriptor,
            SettingKey.appearanceNightTheme.descriptor,
            SettingKey.appearanceSunriseOffset.descriptor,
            SettingKey.appearanceSunsetOffset.descriptor,
            SettingKey.appearanceDayStarts.descriptor,
            SettingKey.appearanceNightStarts.descriptor,
            SettingKey.appearanceIncreaseContrast.descriptor,
            SettingKey.appearanceColorCustomizations.descriptor,
            SettingKey.appearanceMessageBoxBorder.descriptor,
            SettingKey.appearanceMenuIcons.descriptor,
            SettingKey.appearanceAppIcon.descriptor,
            SettingKey.appearanceCelebrateHolidays.descriptor,

            SettingKey.accessibilityReduceMotion.descriptor,
            SettingKey.accessibilityDifferentiateWithoutColor.descriptor,
            SettingKey.accessibilityUnderlineLinks.descriptor,
            SettingKey.accessibilityColorBlindNickColors.descriptor,
            SettingKey.accessibilityAnnounceMentions.descriptor,

            SettingKey.chatLayout.descriptor,
            SettingKey.chatCustomFormat.descriptor,
            SettingKey.chatMessageTemplate.descriptor,
            SettingKey.chatActionTemplate.descriptor,
            SettingKey.chatNoticeTemplate.descriptor,
            SettingKey.chatFontFamily.descriptor,
            SettingKey.chatFontSize.descriptor,
            SettingKey.chatMonospaceFontFamily.descriptor,
            SettingKey.chatLineSpacing.descriptor,
            SettingKey.chatMessageSpacing.descriptor,
            SettingKey.chatGroupedMessageSpacing.descriptor,
            SettingKey.chatShowTimestamps.descriptor,
            SettingKey.chatClock.descriptor,
            SettingKey.chatTimestampSeconds.descriptor,
            SettingKey.chatTimestampFormat.descriptor,
            SettingKey.chatTimestampPositionClassic.descriptor,
            SettingKey.chatTimestampPositionGrouped.descriptor,
            SettingKey.chatTimestampPositionColumns.descriptor,
            SettingKey.chatShowJoinPart.descriptor,
            SettingKey.chatColorNicks.descriptor,
            SettingKey.chatColorNicksInText.descriptor,
            SettingKey.chatNickColorSource.descriptor,
            SettingKey.chatShowAvatars.descriptor,
            SettingKey.chatGroupingInterval.descriptor,
            SettingKey.chatColumnsNickWidth.descriptor,
            SettingKey.chatRenderFormatting.descriptor,
            SettingKey.chatLargeEmoji.descriptor,
            SettingKey.chatOpenAt.descriptor,
            SettingKey.chatShowUnreadMarker.descriptor,
            SettingKey.chatHiddenWords.descriptor,
            SettingKey.chatScrollbackInMemory.descriptor,

            SettingKey.sidebarCollapsed.descriptor,
            SettingKey.sidebarWidth.descriptor,
            SettingKey.sidebarRowHeight.descriptor,
            SettingKey.sidebarTouchRowHeight.descriptor,
            SettingKey.sidebarFontSize.descriptor,
            SettingKey.sidebarShowUnreadCounts.descriptor,
            SettingKey.memberListVisible.descriptor,
            SettingKey.memberListWidth.descriptor,

            SettingKey.mediaAutoLoad.descriptor,
            SettingKey.mediaBrowserFallback.descriptor,
            SettingKey.mediaShowLinkCards.descriptor,
            SettingKey.mediaLinkPreviewSize.descriptor,
            SettingKey.mediaVideos.descriptor,
            SettingKey.mediaImageSize.descriptor,
            SettingKey.mediaRestrictToAllowed.descriptor,
            SettingKey.mediaFilterAdultSites.descriptor,
            SettingKey.mediaBlurImages.descriptor,
            SettingKey.mediaSiteRules.descriptor,
            SettingKey.mediaMaxImageSizeMB.descriptor,
            SettingKey.mediaMaxImageHeight.descriptor,
            SettingKey.mediaDisabledBuffers.descriptor,
            SettingKey.mediaBlurredBuffers.descriptor,

            SettingKey.gifsEnabled.descriptor,
            SettingKey.gifsProvider.descriptor,
            SettingKey.gifsRating.descriptor,
            SettingKey.gifsAnimatePreviews.descriptor,

            SettingKey.notifyHighlights.descriptor,
            SettingKey.notifyPrivateMessages.descriptor,
            SettingKey.notifySound.descriptor,
            SettingKey.dockShowBadge.descriptor,
            SettingKey.dockBadgeCounts.descriptor,
            SettingKey.dockBadgeStyle.descriptor,
            SettingKey.dockShowOffline.descriptor,
            SettingKey.dockBounce.descriptor,
            SettingKey.dockBounceFor.descriptor,
            SettingKey.highlightWords.descriptor,
            SettingKey.highlightReplies.descriptor,
            SettingKey.activityShowButton.descriptor,
            SettingKey.activityKeepRead.descriptor,
            SettingKey.activityKeepUnread.descriptor,
            SettingKey.inputShowSendButton.descriptor,
            SettingKey.inputSendTypingIndicators.descriptor,
            SettingKey.inputSpellCheck.descriptor,
            SettingKey.inputGrammarCheck.descriptor,
            SettingKey.inputAutocorrect.descriptor,
            SettingKey.inputTextReplacements.descriptor,
            SettingKey.inputSmartPunctuation.descriptor,
            SettingKey.inputWritingTools.descriptor,
            SettingKey.identityNick.descriptor,
            SettingKey.identityAlternateNicks.descriptor,
            SettingKey.identityUsername.descriptor,
            SettingKey.identityRealName.descriptor,
            SettingKey.connectionAutoReconnect.descriptor,
            SettingKey.connectionKeepOpenInBackground.descriptor,
            SettingKey.channelsConfirmLeave.descriptor,
            SettingKey.channelsConfirmRemove.descriptor,
            SettingKey.channelsBouncerCloseRemoves.descriptor,
            SettingKey.discoverOtherNetworks.descriptor,
            SettingKey.discoverShowAdultChannels.descriptor,
            SettingKey.discoverMinimumPeople.descriptor,
            SettingKey.discoverHiddenChannels.descriptor,
            SettingKey.moderationBanMask.descriptor,
            SettingKey.moderationKickReason.descriptor,
            SettingKey.historySave.descriptor,
            SettingKey.historyRetentionDays.descriptor,
            SettingKey.loggingEnabled.descriptor,
            SettingKey.loggingMaxFileSizeMB.descriptor,
            SettingKey.loggingKeepFiles.descriptor,
            SettingKey.loggingIncludeEvents.descriptor,
            SettingKey.loggingIncludeServer.descriptor,
            SettingKey.loggingExcludedBuffers.descriptor,

            SettingKey.intelligenceCatchUp.descriptor,
            SettingKey.intelligenceCatchUpThreshold.descriptor,
            SettingKey.intelligenceRecap.descriptor,
            SettingKey.intelligencePrivateCloudCompute.descriptor,
            SettingKey.intelligenceModel.descriptor,
            SettingKey.intelligenceCatchUpModel.descriptor,
            SettingKey.intelligenceRecapModel.descriptor,
            SettingKey.intelligenceProviders.descriptor,
            SettingKey.intelligenceSpotlightChannels.descriptor,
            SettingKey.intelligenceSpotlightMessages.descriptor,
            SettingKey.translationLanguage.descriptor,
            SettingKey.translationAutoTranslate.descriptor,

            SettingKey.updatesCheckAutomatically.descriptor,
            SettingKey.updatesInstallAutomatically.descriptor,
            SettingKey.updatesChannel.descriptor,
        ] + NavigationSettingsCatalog.descriptors + SyncSettingsCatalog.descriptors
            // Tiling's, only while it's being built (TileSettings.swift).
            + TileSettingsCatalog.descriptors
            // The window sizes', only while they're on (WindowSizeSettings.swift).
            + WindowSizeSettingsCatalog.descriptors).filter { descriptor in
            privateCloudComputeBuiltIn || descriptor.key != privateCloudComputeKey
        }
    }

    public static func descriptor(forKey key: String) -> SettingDescriptor? {
        all.first { $0.key == key }
    }

    /// A JSON Schema (draft-07) describing settings.json, suitable for
    /// writing next to the file so editors offer completion and validation.
    public static func jsonSchema() -> JSONValue {
        var properties: [String: JSONValue] = [:]
        for descriptor in all {
            var property = descriptor.schema.objectValue ?? [:]
            property["default"] = descriptor.defaultValue
            if !descriptor.summary.isEmpty {
                property["description"] = .string(descriptor.summary)
            }
            properties[descriptor.key] = .object(property)
        }
        return .object([
            "$schema": .string("http://json-schema.org/draft-07/schema#"),
            "title": .string("Vela settings"),
            "type": .string("object"),
            "properties": .object(properties),
            "additionalProperties": .bool(true),
        ])
    }

    /// Writes ``jsonSchema()`` (pretty-printed) to `url`, e.g.
    /// `root/settings.schema.json`, atomically.
    public static func writeJSONSchema(to url: URL) throws {
        var data = try jsonSchema().prettyPrinted()
        data.append(0x0A)
        try FileSupport.writeAtomically(data, to: url)
    }

    /// A commented JSONC document listing every setting with its default,
    /// grouped by category (like VS Code's "Default Settings" view).
    public static func defaultSettingsDocument() -> String {
        var lines = ["// Vela default settings. Copy entries into settings.json to change them.", "{"]
        var lastCategory: String?
        let descriptors = all
        for (index, descriptor) in descriptors.enumerated() {
            if descriptor.category != lastCategory {
                if lastCategory != nil { lines.append("") }
                lines.append("    // \(descriptor.category)")
                lastCategory = descriptor.category
            }
            if !descriptor.summary.isEmpty {
                lines.append("    // \(descriptor.summary)")
            }
            let value = compactJSON(descriptor.defaultValue)
            let separator = index == descriptors.count - 1 ? "" : ","
            lines.append("    \(compactJSON(.string(descriptor.key))): \(value)\(separator)")
        }
        lines.append("}")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func compactJSON(_ value: JSONValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }
}
