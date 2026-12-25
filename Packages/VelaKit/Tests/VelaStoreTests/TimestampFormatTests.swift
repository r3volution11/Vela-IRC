// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

@Suite struct TimestampFormatTests {
    private let us = Locale(identifier: "en_US")
    private let gb = Locale(identifier: "en_GB")
    private let de = Locale(identifier: "de_DE")

    @Test func systemFollowsTheLocalesHourCycle() {
        #expect(TimestampFormat.pattern(clock: .system, seconds: false, locale: us) == "h:mm a")
        #expect(TimestampFormat.pattern(clock: .system, seconds: true, locale: us) == "h:mm:ss a")
        #expect(TimestampFormat.pattern(clock: .system, seconds: false, locale: gb) == "HH:mm")
        #expect(TimestampFormat.pattern(clock: .system, seconds: false, locale: de) == "HH:mm")
        #expect(TimestampFormat.pattern(clock: .system, seconds: true, locale: de) == "HH:mm:ss")
    }

    /// The Mac's 24-hour time switch reaches the locale as an hour-cycle
    /// preference, which a locale keyword stands in for here.
    @Test func systemHonorsAnHourCycleOverride() {
        let us24 = Locale(identifier: "en_US@hours=h23")
        let gb12 = Locale(identifier: "en_GB@hours=h12")
        #expect(TimestampFormat.pattern(clock: .system, seconds: false, locale: us24) == "HH:mm")
        #expect(TimestampFormat.pattern(clock: .system, seconds: true, locale: gb12) == "h:mm:ss a")
    }

    @Test func explicitClocksIgnoreTheLocale() {
        for locale in [us, gb, de] {
            #expect(TimestampFormat.pattern(clock: .twelveHour, seconds: false, locale: locale) == "h:mm a")
            #expect(TimestampFormat.pattern(clock: .twelveHour, seconds: true, locale: locale) == "h:mm:ss a")
            #expect(TimestampFormat.pattern(clock: .twentyFourHour, seconds: false, locale: locale) == "HH:mm")
            #expect(TimestampFormat.pattern(clock: .twentyFourHour, seconds: true, locale: locale) == "HH:mm:ss")
        }
    }

    @Test func customPatternWins() {
        #expect(TimestampFormat.pattern(clock: .twelveHour, seconds: true, custom: "HH.mm", locale: us) == "HH.mm")
        #expect(TimestampFormat.pattern(clock: .system, seconds: false, custom: "EEE HH:mm", locale: gb) == "EEE HH:mm")
    }

    @Test func blankCustomPatternIsIgnored() {
        #expect(TimestampFormat.pattern(clock: .twentyFourHour, seconds: false, custom: "", locale: us) == "HH:mm")
        #expect(TimestampFormat.pattern(clock: .twelveHour, seconds: false, custom: "  ", locale: gb) == "h:mm a")
    }

    @Test func formatterWritesFixedPatternsAsGiven() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 14, minute: 47, second: 9)))
        let us24 = Locale(identifier: "en_US@hours=h23")
        let gb12 = Locale(identifier: "en_GB@hours=h12")
        #expect(TimestampFormat.formatter(pattern: "h:mm a", locale: us24).string(from: date) == "2:47 PM")
        #expect(TimestampFormat.formatter(pattern: "HH:mm:ss", locale: gb12).string(from: date) == "14:47:09")
        #expect(TimestampFormat.formatter(pattern: TimestampFormat.pattern(clock: .system, seconds: false, locale: us), locale: us)
            .string(from: date) == "2:47 PM")
    }

    @Test func settingKeys() {
        #expect(SettingKey.chatClock.defaultValue == .system)
        #expect(SettingKey.chatTimestampSeconds.defaultValue == false)
        #expect(SettingKey.chatTimestampFormat.defaultValue == "")
        #expect(SettingKey.chatClock.value(from: .string("12h")) == .twelveHour)
        #expect(SettingKey.chatClock.value(from: .string("24h")) == .twentyFourHour)
        #expect(SettingKey.chatClock.value(from: .string("25h")) == .system)
        #expect(SettingKey.chatClock.jsonValue(for: .twentyFourHour) == .string("24h"))
    }

    /// Classic's brackets: a format with its own isn't bracketed twice.
    @Test func bracketsOnlyATimeWithoutItsOwn() {
        #expect(TimestampFormat.bracketed("14:47") == "[14:47]")
        #expect(TimestampFormat.bracketed("[14:47:09]") == "[14:47:09]")
        #expect(TimestampFormat.bracketed(" [14:47:09] ") == " [14:47:09] ")
        #expect(TimestampFormat.bracketed("[14:47") == "[[14:47]")
        #expect(TimestampFormat.bracketed("14:47]") == "[14:47]]")
        #expect(TimestampFormat.bracketed("(14:47)") == "[(14:47)]")
        #expect(TimestampFormat.bracketed("") == "[]")
        #expect(TimestampFormat.isBracketed("[2:47 PM]"))
        #expect(!TimestampFormat.isBracketed("2:47 PM"))
        let pattern = TimestampFormat.pattern(clock: .twelveHour, seconds: false, custom: "[HH:mm:ss]", locale: Locale(identifier: "en_US"))
        let written = TimestampFormat.formatter(pattern: pattern, locale: Locale(identifier: "en_US_POSIX")).string(from: Date(timeIntervalSince1970: 0))
        #expect(TimestampFormat.isBracketed(written), "\(written)")
        #expect(TimestampFormat.bracketed(written) == written)
    }

    /// Columns' shorter times on small screens: the seconds go, then the
    /// AM/PM, each with its separator, and the hour field never changes.
    @Test(arguments: [
        ("h:mm:ss a", "h:mm a", "h:mm"),
        ("HH:mm:ss", "HH:mm", "HH:mm"),
        ("[HH:mm:ss]", "[HH:mm]", "[HH:mm]"),
        ("(h:mm:ss a)", "(h:mm a)", "(h:mm)"),
        ("h:mm a", "h:mm a", "h:mm"),
        ("a h:mm", "a h:mm", "h:mm"),
        ("ah:mm", "ah:mm", "h:mm"),
        ("B h:mm", "B h:mm", "h:mm"),
        ("HH:mm:ss.SSS", "HH:mm", "HH:mm"),
        ("H.mm.ss", "H.mm", "H.mm"),
        ("EEE HH:mm:ss", "EEE HH:mm", "EEE HH:mm"),
        ("H 'h' mm", "H 'h' mm", "H 'h' mm"),
        ("K:mm:ss a 'z''s'", "K:mm a 'z''s'", "K:mm 'z''s'"),
    ])
    func compactsTheSecondsThenTheDayPeriod(pattern: String, noSeconds: String, noDayPeriod: String) {
        let first = TimestampFormat.compact(pattern, dropping: .seconds)
        #expect(first == noSeconds)
        #expect(TimestampFormat.compact(first, dropping: .dayPeriod) == noDayPeriod)
        // The hour field is the one it had: 12-hour stays 12-hour.
        func hours(_ pattern: String) -> String { pattern.filter { "hHkK".contains($0) } }
        #expect(hours(noDayPeriod) == hours(pattern))
    }

    /// A custom format that wouldn't still be a time (an hour and minutes)
    /// is left as it is.
    @Test(arguments: ["mm:ss", "ss", "h a", "'at' ss", "HH"])
    func leavesAFormatThatWouldntBeATime(pattern: String) {
        #expect(TimestampFormat.compact(pattern, dropping: .seconds) == pattern)
        #expect(TimestampFormat.compact(pattern, dropping: .dayPeriod) == pattern)
    }

    /// The default patterns in other languages lose only what they should.
    @Test func compactsOtherLanguagesClocks() {
        for identifier in ["en_US", "en_GB", "de_DE", "ja_JP", "ko_KR", "zh_CN", "ar_EG", "fr_FR"] {
            let locale = Locale(identifier: identifier)
            let pattern = TimestampFormat.pattern(clock: .system, seconds: true, locale: locale)
            let compact = TimestampFormat.compact(TimestampFormat.compact(pattern, dropping: .seconds), dropping: .dayPeriod)
            #expect(!compact.contains("s") && !compact.contains("a"), "\(identifier): \(pattern) → \(compact)")
            #expect(compact.filter { "hHkK".contains($0) } == pattern.filter { "hHkK".contains($0) }, "\(identifier)")
            #expect(compact.contains("m"), "\(identifier)")
        }
    }
}
