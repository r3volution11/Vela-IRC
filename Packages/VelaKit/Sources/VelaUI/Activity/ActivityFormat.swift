// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// What the Activity bell and list say: the badge, each row's message with
// the words that put it there in the mention style, and its time. Plain
// functions of an entry, so the list makes each row once (`ActivityRowCache`)
// and the tests can check them.

/// Activity's Unread / All filter (`UIState.activityFilter`).
enum ActivityFilter: String, CaseIterable, Hashable {
    case unread
    case all

    var title: String {
        switch self {
        case .unread: "Unread"
        case .all: "All"
        }
    }
}

nonisolated enum ActivityFormat {
    // MARK: The bell

    /// The bell's badge: the unread count, "99+" past 99, nothing at 0.
    static func badgeText(for unread: Int) -> String? {
        guard unread > 0 else { return nil }
        return unread > 99 ? "99+" : "\(unread)"
    }

    /// What VoiceOver says for the bell: "Activity, 3 unread".
    static func buttonAccessibilityLabel(unread: Int) -> String {
        unread > 0 ? "Activity, \(unread) unread" : "Activity"
    }

    // MARK: A row's message

    /// Starts a reply's message: the arrow, then "Replied:".
    static let replyPrefix = "↩\u{FE0E} Replied: "

    /// The message on one line (a multiline message's lines run together),
    /// and an action as "• nick text".
    static func body(of entry: ActivityEntry) -> String {
        let text = flattened(entry.text)
        return entry.isAction ? "• \(entry.nick) \(text)" : text
    }

    /// What Copy Message copies: the text, and an action as "* nick text",
    /// as a message's Copy Text does.
    static func copiedText(of entry: ActivityEntry) -> String {
        entry.isAction ? "* \(entry.nick) \(entry.text)" : entry.text
    }

    /// The words of `body` to draw in the mention style: your nick
    /// (`selfNick`, your current nick on that network) for a mention, the
    /// highlight word as the line wrote it for a highlight word, every time
    /// it's there as a word of its own. Nothing for a reply. An action's
    /// "• nick " is never matched.
    static func emphasisRanges(in body: String, for entry: ActivityEntry, selfNick: String?) -> [Range<String.Index>] {
        let term: String? = switch entry.reason {
        case .nick: selfNick
        case .word: entry.matchedWord
        case .reply: nil
        }
        guard let term = term?.trimmingCharacters(in: .whitespaces), !term.isEmpty else { return [] }
        // An action starts with "• nick ": search after it.
        let start = entry.isAction ? body.index(body.startIndex, offsetBy: min(body.count, entry.nick.count + 3)) : body.startIndex
        let text = String(body[start...])
        var ranges = MessageTextRenderer.mentionRanges(of: term, in: text).map { range in
            let lower = body.index(start, offsetBy: text.distance(from: text.startIndex, to: range.lowerBound))
            return lower..<body.index(lower, offsetBy: text.distance(from: range.lowerBound, to: range.upperBound))
        }
        // A highlight word inside a longer word ("deploys"): the server
        // side matched it, so show where.
        if ranges.isEmpty, entry.reason == .word, let found = body.range(of: term, options: .caseInsensitive, range: start..<body.endIndex) {
            ranges = [found]
        }
        return ranges
    }

    /// The colors and font a row's message is drawn with.
    struct MessageStyle {
        /// The mention's color (`chat.mention`).
        var emphasis: Color
        /// The reply prefix's color (`chat.secondaryForeground`).
        var secondary: Color
        /// The message's size; the mention is the same size, semibold.
        var fontSize: CGFloat
    }

    /// A row's message: a reply's prefix, then the message with the
    /// mention (or highlight word) semibold in `style.emphasis`.
    static func message(for entry: ActivityEntry, selfNick: String?, style: MessageStyle) -> AttributedString {
        let body = body(of: entry)
        var message = AttributedString(body)
        for range in emphasisRanges(in: body, for: entry, selfNick: selfNick) {
            guard let attributed = Range(range, in: message) else { continue }
            message[attributed].foregroundColor = style.emphasis
            message[attributed].font = .system(size: style.fontSize, weight: .semibold)
        }
        guard entry.reason == .reply else { return message }
        var prefix = AttributedString(replyPrefix)
        prefix.foregroundColor = style.secondary
        return prefix + message
    }

    // MARK: Time

    /// Which day a time is on, from where the list is opened.
    enum Day: Equatable {
        case today
        case yesterday
        /// Earlier this year, or (`sameYear` false) before it.
        case earlier(sameYear: Bool)
    }

    static func day(of date: Date, now: Date, calendar: Calendar) -> Day {
        // A server clock a little ahead still reads as today.
        if date >= now || calendar.isDate(date, inSameDayAs: now) { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return .yesterday
        }
        return .earlier(sameYear: calendar.component(.year, from: date) == calendar.component(.year, from: now))
    }

    /// A row's time: today's in the chosen clock (`time`, from `chat.clock`),
    /// "Yesterday", or a short date ("Nov 27", and the year before this one's).
    static func timeLabel(for date: Date, now: Date, calendar: Calendar, locale: Locale, time: DateFormatter) -> String {
        switch day(of: date, now: now, calendar: calendar) {
        case .today:
            return time.string(from: date)
        case .yesterday:
            return "Yesterday"
        case .earlier(let sameYear):
            var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.abbreviated).day()
            if !sameYear { style = style.year() }
            return date.formatted(style)
        }
    }

    /// Why the entry is there, for VoiceOver: "mentioned you".
    static func reasonPhrase(_ entry: ActivityEntry) -> String {
        switch entry.reason {
        case .nick: "mentioned you"
        case .word: entry.matchedWord.map { "said “\($0)”" } ?? "said a highlight word"
        case .reply: "replied to you"
        }
    }

    private static func flattened(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}

/// What one Activity row shows, made once per entry while the list is open.
struct ActivityRowModel: Equatable {
    let nick: String
    let nickColor: Color
    /// "#vela · Libera.Chat".
    let place: String
    let time: String
    let message: AttributedString
    /// Everything but whether it's read: "wren mentioned you in #vela on
    /// Libera.Chat, 2:14 PM: doug, can you review…"
    let accessibilityLabel: String
}

/// Makes rows from entries, with what the list knows when it opens: the
/// time, your nick on each network, the networks' names and nick colors.
struct ActivityRowFormatter {
    var now: Date
    var calendar: Calendar = .autoupdatingCurrent
    var locale: Locale = .autoupdatingCurrent
    var time: DateFormatter
    var style: ActivityFormat.MessageStyle
    /// Your current nick on a network.
    var selfNick: (UUID) -> String?
    /// The network's name now, or the one the entry was saved with.
    var networkName: (ActivityEntry) -> String
    var nickColor: (ActivityEntry) -> Color

    func model(for entry: ActivityEntry) -> ActivityRowModel {
        let network = networkName(entry)
        let time = ActivityFormat.timeLabel(for: entry.time, now: now, calendar: calendar, locale: locale, time: time)
        let label = "\(entry.nick) \(ActivityFormat.reasonPhrase(entry)) in \(entry.channel) on \(network), \(time): \(ActivityFormat.body(of: entry))"
        return ActivityRowModel(
            nick: entry.nick,
            nickColor: nickColor(entry),
            place: "\(entry.channel) · \(network)",
            time: time,
            message: ActivityFormat.message(for: entry, selfNick: selfNick(entry.bufferID.networkID), style: style),
            accessibilityLabel: label
        )
    }
}

/// The list's rows, made as they first scroll into view and kept while it's
/// open (the list exists only then), so a row's text isn't laid out again
/// on every update: a new entry arriving, hover, the keyboard selection.
/// Starts over when what rows are made from changes (`Context`).
final class ActivityRowCache {
    /// What every row depends on besides its entry.
    struct Context: Equatable {
        var theme: ResolvedTheme
        var colorNicks: Bool
        var timePattern: String
    }

    private var context: Context?
    private var models: [UUID: ActivityRowModel] = [:]
    private var pattern: (clock: TimestampClock, pattern: String)?
    private var formatter: (pattern: String, formatter: DateFormatter)?

    /// Today's times: `chat.clock`, without seconds (and not a custom
    /// `chat.timestampFormat`, which is made for the conversation).
    func timePattern(clock: TimestampClock) -> String {
        if let pattern, pattern.clock == clock { return pattern.pattern }
        let made = TimestampFormat.pattern(clock: clock, seconds: false, locale: .autoupdatingCurrent)
        pattern = (clock, made)
        return made
    }

    /// Forgets the rows if `context` isn't what they were made with.
    func prepare(_ context: Context) {
        guard context != self.context else { return }
        self.context = context
        models.removeAll(keepingCapacity: true)
    }

    func model(for entry: ActivityEntry, formatter: ActivityRowFormatter) -> ActivityRowModel {
        if let model = models[entry.id] { return model }
        let model = formatter.model(for: entry)
        models[entry.id] = model
        return model
    }

    /// A formatter for the time pattern, made once.
    func timeFormatter(pattern: String) -> DateFormatter {
        if let formatter, formatter.pattern == pattern { return formatter.formatter }
        let made = TimestampFormat.formatter(pattern: pattern, locale: .autoupdatingCurrent)
        formatter = (pattern, made)
        return made
    }
}
