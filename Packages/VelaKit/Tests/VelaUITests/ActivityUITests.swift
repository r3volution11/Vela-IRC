// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntents
import VelaStore
import VelaTheme
@testable import VelaUI

private func entry(
    _ text: String,
    nick: String = "wren",
    reason: ActivityReason = .nick,
    matchedWord: String? = nil,
    isAction: Bool = false,
    time: Date = Date(timeIntervalSince1970: 1_800_000_000),
    bufferID: BufferID = BufferID(networkID: UUID(), foldedName: "#vela"),
    msgid: String? = nil,
    isRead: Bool = false
) -> ActivityEntry {
    ActivityEntry(
        id: UUID(), bufferID: bufferID, channel: "#vela", networkName: "Libera.Chat", msgid: msgid, time: time,
        nick: nick, text: text, isAction: isAction, reason: reason, matchedWord: matchedWord, isRead: isRead
    )
}

// MARK: - The bell and the rows

@MainActor
@Suite("Activity: the bell and its rows")
struct ActivityFormatTests {
    private let style = ActivityFormat.MessageStyle(emphasis: .red, secondary: .gray, fontSize: 12.5)

    /// The parts of `message` in the emphasis color.
    private func emphasized(_ message: AttributedString) -> [String] {
        message.runs.filter { $0.foregroundColor == style.emphasis }.map { String(message[$0.range].characters) }
    }

    @Test func theBadgeCountsUpTo99() {
        #expect(ActivityFormat.badgeText(for: 0) == nil)
        #expect(ActivityFormat.badgeText(for: -1) == nil)
        #expect(ActivityFormat.badgeText(for: 1) == "1")
        #expect(ActivityFormat.badgeText(for: 99) == "99")
        #expect(ActivityFormat.badgeText(for: 100) == "99+")
        #expect(ActivityFormat.badgeText(for: 4_000) == "99+")
        #expect(ActivityFormat.buttonAccessibilityLabel(unread: 0) == "Activity")
        #expect(ActivityFormat.buttonAccessibilityLabel(unread: 3) == "Activity, 3 unread")
        // VoiceOver hears the real count.
        #expect(ActivityFormat.buttonAccessibilityLabel(unread: 140) == "Activity, 140 unread")
        #expect(ActivityButton.help == "Activity (⇧⌘A)")
    }

    /// The count hangs past the bell's top-trailing corner where the row
    /// has room after the bell (the Mac's and a regular iPad's header, 12
    /// points), and is pulled in where the bell ends the iPhone's header,
    /// 4 points from the edge of the screen, which cut it off (#104).
    @Test func theBadgeStaysOnScreenWhereTheBellEndsTheHeader() {
        let hanging = CGSize(width: ActivityBadge.overhang.width, height: -ActivityBadge.overhang.height)
        #expect(ActivityBadge.offset(trailingRoom: nil) == hanging)
        #expect(ActivityBadge.offset(trailingRoom: ChatHeaderView.trailingPadding) == hanging)

        let room = ChatHeaderView.compactTrailingPadding
        let pulledIn = ActivityBadge.offset(trailingRoom: room)
        // The count's trailing edge keeps the margin from the screen's…
        #expect(room - pulledIn.width >= ActivityBadge.edgeMargin)
        // …moved in no further than that needs, and no lower.
        #expect(room - pulledIn.width == ActivityBadge.edgeMargin || pulledIn == hanging)
        #expect(pulledIn.height == hanging.height)
    }

    @Test func aMentionEmphasizesYourNickAsAWord() {
        let mention = entry("doug: can you review dougie's sidebar, Doug?")
        let message = ActivityFormat.message(for: mention, selfNick: "doug", style: style)
        #expect(String(message.characters) == "doug: can you review dougie's sidebar, Doug?")
        #expect(emphasized(message) == ["doug", "Doug"])
        // Semibold, at the message's size.
        let run = message.runs.first { $0.foregroundColor == style.emphasis }
        #expect(run?.font == .system(size: 12.5, weight: .semibold))
        // A nick you no longer have, or a network that's gone: no emphasis.
        #expect(emphasized(ActivityFormat.message(for: mention, selfNick: nil, style: style)).isEmpty)
        #expect(emphasized(ActivityFormat.message(for: mention, selfNick: "kai", style: style)).isEmpty)
    }

    @Test func aHighlightWordIsEmphasizedAsTheLineWroteIt() {
        let word = entry("anyone tried the new Deploy script? deploy all the things", reason: .word, matchedWord: "Deploy")
        let message = ActivityFormat.message(for: word, selfNick: "doug", style: style)
        #expect(emphasized(message) == ["Deploy", "deploy"])
        // Inside a longer word, where the server side found it.
        let inside = entry("redeploys are slow", reason: .word, matchedWord: "deploy")
        #expect(emphasized(ActivityFormat.message(for: inside, selfNick: "doug", style: style)) == ["deploy"])
        // Your nick isn't the reason, so it isn't emphasized.
        let both = entry("doug, deploy please", reason: .word, matchedWord: "deploy")
        #expect(emphasized(ActivityFormat.message(for: both, selfNick: "doug", style: style)) == ["deploy"])
    }

    @Test func aReplySaysSo() {
        let reply = entry("nice, that fixed it", nick: "kai", reason: .reply)
        let message = ActivityFormat.message(for: reply, selfNick: "doug", style: style)
        #expect(String(message.characters) == "↩\u{FE0E} Replied: nice, that fixed it")
        #expect(String(message.characters).hasPrefix(ActivityFormat.replyPrefix))
        let prefix = message.runs.first
        #expect(prefix?.foregroundColor == style.secondary)
        #expect(prefix.map { String(message[$0.range].characters) } == ActivityFormat.replyPrefix)
        #expect(emphasized(message).isEmpty)
        #expect(ActivityFormat.reasonPhrase(reply) == "replied to you")
    }

    @Test func anActionReadsNickThenText() {
        let action = entry("waves at doug", nick: "doug_bot", isAction: true)
        #expect(ActivityFormat.body(of: action) == "• doug_bot waves at doug")
        let message = ActivityFormat.message(for: action, selfNick: "doug", style: style)
        #expect(String(message.characters) == "• doug_bot waves at doug")
        // Only the text's mention, never the "• nick " before it.
        let runs = message.runs.filter { $0.foregroundColor == style.emphasis }
        #expect(runs.count == 1)
        #expect(runs.first.map { message.characters.distance(from: message.startIndex, to: $0.range.lowerBound) } == 20)
        // An action whose nick is the word.
        let named = entry("doug says hi", nick: "doug", reason: .word, matchedWord: "doug", isAction: true)
        let namedRuns = ActivityFormat.message(for: named, selfNick: "x", style: style).runs.filter { $0.foregroundColor == style.emphasis }
        #expect(namedRuns.count == 1)
        // Copied as the message list copies an action.
        #expect(ActivityFormat.copiedText(of: action) == "* doug_bot waves at doug")
        #expect(ActivityFormat.copiedText(of: entry("hello doug")) == "hello doug")
    }

    @Test func aMultilineMessageRunsTogether() {
        #expect(ActivityFormat.body(of: entry("one\ntwo\n\nthree")) == "one two three")
    }

    @Test func timesAreTodayYesterdayOrADate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let locale = Locale(identifier: "en_US")
        let time = TimestampFormat.formatter(pattern: "h:mm a", locale: locale)
        time.timeZone = calendar.timeZone
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 16, minute: 5)))
        func label(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int, year: Int = 2026) throws -> String {
            let date = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
            return ActivityFormat.timeLabel(for: date, now: now, calendar: calendar, locale: locale, time: time)
        }
        #expect(try label(11, 29, 14, 14) == "2:14 PM")
        #expect(try label(11, 29, 0, 1) == "12:01 AM")
        // A server clock a little ahead.
        #expect(try label(11, 29, 16, 7) == "4:07 PM")
        #expect(try label(11, 28, 23, 59) == "Yesterday")
        #expect(try label(11, 28, 0, 0) == "Yesterday")
        #expect(try label(11, 27, 23, 59) == "Nov 27")
        #expect(try label(1, 2, 9, 0) == "Jan 2")
        #expect(try label(12, 30, 9, 0, year: 2025) == "Dec 30, 2025")
        // The 24-hour clock.
        let clock = TimestampFormat.formatter(pattern: "HH:mm", locale: locale)
        clock.timeZone = calendar.timeZone
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 14, minute: 14)))
        #expect(ActivityFormat.timeLabel(for: date, now: now, calendar: calendar, locale: locale, time: clock) == "14:14")
    }

    @Test func aRowSaysWhoWhereAndWhen() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let networkID = UUID()
        let mention = entry("doug: ping", time: Date(timeIntervalSince1970: 1_800_000_000), bufferID: BufferID(networkID: networkID, foldedName: "#vela"))
        let time = TimestampFormat.formatter(pattern: "h:mm a", locale: Locale(identifier: "en_US"))
        time.timeZone = calendar.timeZone
        var formatter = ActivityRowFormatter(
            now: mention.time.addingTimeInterval(60), calendar: calendar, locale: Locale(identifier: "en_US"), time: time, style: style,
            selfNick: { $0 == networkID ? "doug" : nil },
            networkName: { _ in "Libera" },
            nickColor: { _ in .blue }
        )
        let model = formatter.model(for: mention)
        #expect(model.nick == "wren")
        #expect(model.nickColor == .blue)
        #expect(model.place == "#vela · Libera")
        #expect(model.time == time.string(from: mention.time))
        #expect(emphasized(model.message) == ["doug"])
        #expect(model.accessibilityLabel == "wren mentioned you in #vela on Libera, \(model.time): doug: ping")
        // The saved network name when the network is gone.
        formatter.networkName = { $0.networkName }
        #expect(formatter.model(for: mention).place == "#vela · Libera.Chat")
        #expect(ActivityFormat.reasonPhrase(entry("x", reason: .word, matchedWord: "deploy")) == "said “deploy”")
    }

    @Test func rowsAreMadeOncePerEntryUntilTheirLookChanges() {
        let cache = ActivityRowCache()
        var made = 0
        let formatter = ActivityRowFormatter(
            now: Date(), time: DateFormatter(), style: style, selfNick: { _ in nil }, networkName: { _ in "Libera" },
            nickColor: { _ in made += 1; return .blue }
        )
        let one = entry("one")
        let context = ActivityRowCache.Context(theme: .fallbackLight, colorNicks: true, timePattern: "h:mm a")
        cache.prepare(context)
        _ = cache.model(for: one, formatter: formatter)
        _ = cache.model(for: one, formatter: formatter)
        // Read or unread, it's the same row.
        var read = one
        read.isRead = true
        _ = cache.model(for: read, formatter: formatter)
        #expect(made == 1)
        cache.prepare(context)
        _ = cache.model(for: one, formatter: formatter)
        #expect(made == 1)
        // Another theme: made again.
        cache.prepare(ActivityRowCache.Context(theme: .fallbackDark, colorNicks: true, timePattern: "h:mm a"))
        _ = cache.model(for: one, formatter: formatter)
        #expect(made == 2)
        #expect(cache.timeFormatter(pattern: "HH:mm") === cache.timeFormatter(pattern: "HH:mm"))
        #expect(cache.timePattern(clock: .twentyFourHour) == "HH:mm")
        #expect(cache.timePattern(clock: .twelveHour) == "h:mm a")
    }
}

// MARK: - The list

@MainActor
@Suite("Activity: the list's filter and selection")
struct ActivityListTests {
    @Test func theUnreadFilterKeepsUnreadEntries() {
        let entries = [entry("a"), entry("b", isRead: true), entry("c")]
        #expect(ActivityListView.shown(entries, filter: .all).map(\.text) == ["a", "b", "c"])
        #expect(ActivityListView.shown(entries, filter: .unread).map(\.text) == ["a", "c"])
        #expect(UIState().activityFilter == .all)
        #expect(ActivityFilter.allCases.map(\.title) == ["Unread", "All"])
    }

    @Test func theKeyboardMovesTheSelection() {
        let ids = (0..<10).map { _ in UUID() }
        #expect(ActivitySelection.moved(nil, .down, in: ids) == ids[0])
        #expect(ActivitySelection.moved(nil, .up, in: ids) == ids[0])
        #expect(ActivitySelection.moved(nil, .down, in: []) == nil)
        #expect(ActivitySelection.moved(ids[0], .down, in: ids) == ids[1])
        #expect(ActivitySelection.moved(ids[0], .up, in: ids) == ids[0])
        #expect(ActivitySelection.moved(ids[9], .down, in: ids) == ids[9])
        #expect(ActivitySelection.moved(ids[1], .pageDown, in: ids) == ids[7])
        #expect(ActivitySelection.moved(ids[8], .pageDown, in: ids) == ids[9])
        #expect(ActivitySelection.moved(ids[3], .pageUp, in: ids) == ids[0])
        #expect(ActivitySelection.moved(ids[4], .end, in: ids) == ids[9])
        #expect(ActivitySelection.moved(ids[4], .home, in: ids) == ids[0])
        // A selection filtered out starts over at the top.
        #expect(ActivitySelection.moved(UUID(), .down, in: ids) == ids[0])
    }

    @Test func removingMovesTheSelectionToTheNextEntry() {
        let ids = (0..<3).map { _ in UUID() }
        #expect(ActivitySelection.afterRemoving(ids[0], from: ids) == ids[1])
        #expect(ActivitySelection.afterRemoving(ids[2], from: ids) == ids[1])
        #expect(ActivitySelection.afterRemoving(ids[0], from: [ids[0]]) == nil)
        #expect(ActivitySelection.afterRemoving(UUID(), from: ids) == nil)
    }

    @Test func keysForTheList() throws {
        func key(_ keyCode: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags = []) throws -> ActivityKey? {
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ))
            return ActivityKey(event)
        }
        let up = String(Character(UnicodeScalar(UInt32(NSUpArrowFunctionKey))!))
        #expect(try key(126, up, modifiers: [.function, .numericPad]) == .up)
        #expect(try key(36, "\r") == .open)
        #expect(try key(76, "\u{3}") == .open)
        #expect(try key(51, "\u{7f}") == .remove)
        #expect(try key(51, "\u{7f}", modifiers: .command) == .remove)
        #expect(try key(117, "\u{F728}") == .remove)
        #expect(try key(53, "\u{1b}") == .close)
        // Undo and redo go to the main window's stack.
        #expect(try key(6, "z", modifiers: .command) == .undo)
        #expect(try key(6, "Z", modifiers: [.command, .shift]) == .redo)
        #expect(try key(6, "z") == nil)
        // ⇧↑ and ⌥↩ are someone else's.
        #expect(try key(126, up, modifiers: [.function, .numericPad, .shift]) == nil)
        #expect(try key(36, "\r", modifiers: .option) == nil)
        #expect(try key(0, "a") == nil)
    }

    /// The same keys from a keyboard on iPad and iPhone, by USB HID usage,
    /// as UIKit sends them (`ActivityKeyUIView`).
    @Test func keysForTheListFromAnIPadKeyboard() {
        func key(_ usage: Int, _ modifiers: NavigationModifiers = []) -> ActivityKey? {
            ActivityKey(hidUsage: usage, modifiers: modifiers)
        }
        #expect(key(0x52) == .up)
        #expect(key(0x51) == .down)
        #expect(key(0x4B) == .pageUp)
        #expect(key(0x4E) == .pageDown)
        #expect(key(0x4A) == .home)
        #expect(key(0x4D) == .end)
        #expect(key(0x28) == .open)
        #expect(key(0x58) == .open)
        #expect(key(0x2A) == .remove)
        #expect(key(0x2A, .command) == .remove)
        #expect(key(0x4C) == .remove)
        #expect(key(0x29) == .close)
        #expect(key(0x1D, .command) == .undo)
        #expect(key(0x1D, [.command, .shift]) == .redo)
        // A plain Z types nothing here; ⇧↑ and ⌥Return are someone else's.
        #expect(key(0x1D) == nil)
        #expect(key(0x52, .shift) == nil)
        #expect(key(0x28, .option) == nil)
        #expect(key(0x04) == nil)
    }
}

/// iPhone and iPad's Undo notice (`UndoNotice`): how long it stays, and
/// what VoiceOver says. The notice itself is checked by the iOS UI tests
/// (UndoTouchTests).
@MainActor
@Suite("Undo notice")
struct UndoNoticeTimerTests {
    @Test func itStaysLongerWithVoiceOverAndNotWhileHeld() {
        #expect(UndoNoticeTimer.wait(isHeld: false, wasHeld: false, voiceOver: false) == .seconds(5))
        #expect(UndoNoticeTimer.wait(isHeld: false, wasHeld: false, voiceOver: true) == .seconds(10))
        // VoiceOver's cursor or the pointer on it: it waits.
        #expect(UndoNoticeTimer.wait(isHeld: true, wasHeld: false, voiceOver: true) == nil)
        #expect(UndoNoticeTimer.wait(isHeld: true, wasHeld: true, voiceOver: false) == nil)
        // Let go: a moment more, not the whole time again.
        #expect(UndoNoticeTimer.wait(isHeld: false, wasHeld: true, voiceOver: true) == .seconds(3))
    }

    @Test func voiceOverSaysWhatHappenedAndThatItCanBeUndone() {
        #expect(UndoNoticeTimer.announcement("Left #vela") == "Left #vela. Undo available.")
    }
}

// MARK: - Commands

@MainActor
@Suite("Activity: commands")
struct ActivityCommandTests {
    private func catalog(app: AppModel = .demo(), uiState: UIState = UIState()) -> (VelaCommandCatalog, URL) {
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaActivityTests-\(UUID().uuidString)")
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: uiState,
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        return (catalog, themes)
    }

    @Test func goActivityTogglesTheList() {
        let uiState = UIState()
        var broughtForward = 0
        let command = VelaCommandCatalog.activity(uiState: uiState) { broughtForward += 1 }
        #expect(command.id == "go.activity")
        #expect(command.paletteTitle == "Go: Activity")
        #expect(command.resolvedMenuTitle == "Activity")
        #expect(command.shortcut == VelaCommandCatalog.Shortcuts.activity)
        #expect(ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.activity) == "⇧⌘A")
        #expect(command.keywords.contains("mentions") && command.keywords.contains("bell"))

        uiState.commandPalette = .commands
        uiState.commandField = CommandFieldModel(text: "x")
        command.perform()
        #expect(uiState.isActivityShown)
        // It takes the palette's and search's place, in the main window.
        #expect(uiState.commandPalette == nil)
        #expect(uiState.commandField == nil)
        #expect(broughtForward == 1)
        command.perform()
        #expect(!uiState.isActivityShown)
        #expect(broughtForward == 1)
    }

    @Test func thePaletteClosesTheList() {
        let uiState = UIState()
        uiState.isActivityShown = true
        VelaCommandCatalog.togglePalette(.commands, uiState: uiState, openWindow: EnvironmentValues().openWindow)
        #expect(!uiState.isActivityShown)
        #expect(uiState.commandPalette == .commands)
    }

    @Test func showActivityButtonSwitchesTheSetting() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "VelaActivityTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = SettingsStore(fileURL: root.appending(path: "settings.json"))
        let command = VelaCommandCatalog.toggleActivityButton(settings)
        #expect(command.paletteTitle == "View: Show Activity Button")
        #expect(command.isChecked == true)
        command.perform()
        #expect(settings[.activityShowButton] == false)
        #expect(VelaCommandCatalog.toggleActivityButton(settings).isChecked == false)
        VelaCommandCatalog.toggleActivityButton(settings).perform()
        #expect(settings[.activityShowButton] == true)
    }

    @Test func markAllReadAndClear() async {
        let app = AppModel.demo()
        await app.ready()
        let store = app.activity
        store.removeAll()
        var commands = VelaCommandCatalog.activityCommands(app: app)
        #expect(commands.map(\.paletteTitle) == ["Notifications: Mark All Activity as Read", "Notifications: Clear Activity"])
        // Nothing to do: out of the palette.
        #expect(commands.allSatisfy { !$0.isEnabled })

        store.record(entry("one"))
        store.record(entry("two", isRead: true))
        commands = VelaCommandCatalog.activityCommands(app: app)
        #expect(commands.allSatisfy { $0.isEnabled })
        commands[0].perform()
        #expect(store.unreadCount == 0)
        #expect(store.entries.count == 2)
        commands = VelaCommandCatalog.activityCommands(app: app)
        #expect(!commands[0].isEnabled)
        #expect(commands[1].isEnabled)
        commands[1].perform()
        #expect(store.entries.isEmpty)
    }

    @Test func theCommandsAreInThePaletteOnceAndTheShortcutIsFree() async throws {
        let app = AppModel.demo()
        await app.ready()
        app.activity.removeAll()
        app.activity.record(entry("one"))
        let (catalog, themes) = catalog(app: app)
        defer { try? FileManager.default.removeItem(at: themes) }
        let all = catalog.all
        for id in ["go.activity", "view.toggleActivityButton", "activity.markAllRead", "activity.clear"] {
            #expect(all.filter { $0.id == id }.count == 1, "\(id)")
        }
        // ⇧⌘A is bound once in the menus, and nowhere else.
        let shortcuts = all.compactMap(\.shortcut).map(ShortcutGlyphs.string(for:))
        #expect(shortcuts.filter { $0 == "⇧⌘A" }.count == 1)
        // Bound outside the catalog: AlternateShortcuts (⌘K, ⌥⌘3, ⌃Tab,
        // ⌃⇧Tab), ⌘1–⌘9 (tabs), and the windows' own.
        let elsewhere = ["⌘K", "⌥⌘3", "⌃⇥", "⌃⇧⇥", "⌘[", "⌘]", "⌘F", "⌘S", "⌘.", "⌘R", "⌘W", "⌘C", "⌘:", "⌘;"]
            + (1...9).map { "⌘\($0)" }
        #expect(!elsewhere.contains("⇧⌘A"))
        // Standard macOS: ⌘A is Select All; ⇧⌘A has no standard meaning in
        // AppKit's text views.
        #expect(VelaCommandCatalog.Shortcuts.activity != KeyboardShortcut("a", modifiers: .command))
    }
}

// MARK: - Jumping

@MainActor
@Suite("Activity: an entry's message")
struct ActivityEntryLineTests {
    /// The jump finds the line by its msgid when its id isn't there
    /// (`MessageJumpTests`).
    @Test func anActivityEntryCarriesItsMsgid() {
        let mention = entry("doug: hi", msgid: "abc")
        #expect(mention.line == LineReference(id: mention.id, time: mention.time, msgid: "abc"))
    }
}

// MARK: - Hosted

extension LinkSelectionTests {
    /// The bell in the chat header and its popover, hosted in the chat
    /// column (`PickerHost`) in an offscreen window: opened by pressing the
    /// bell, driven with key events.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that send events to offscreen windows.
    @MainActor
    @Suite("Activity popover", .serialized)
    struct ActivityPopoverTests {
        private func host() async throws -> PickerHost {
            let hosted = try PickerHost()
            hosted.app.activity.removeAll()
            try await hosted.settle(500)
            return hosted
        }

        /// The popover's window, once it's open.
        private func popover(_ hosted: PickerHost) -> NSWindow? {
            NSApp.windows.first { window in
                window !== hosted.window && window.isVisible
                    && window.contentView.map { !PickerHost.findAll(in: $0) { $0 is ActivityKeyView }.isEmpty } == true
            }
        }

        private func close(_ hosted: PickerHost) async throws {
            hosted.uiState.isActivityShown = false
            _ = try await hosted.wait { popover(hosted) == nil }
            popover(hosted)?.orderOut(nil)
            hosted.close()
        }

        /// Mentions in the hosted channel, oldest first, a minute apart.
        private func record(_ hosted: PickerHost, _ texts: [String]) -> [ActivityEntry] {
            let now = Date()
            let entries = texts.enumerated().map { index, text in
                entry(text, time: now.addingTimeInterval(Double(index - texts.count) * 60), bufferID: hosted.buffer.id)
            }
            for entry in entries { hosted.app.activity.record(entry) }
            return entries
        }

        private func element(_ label: String, prefix: Bool = false, in window: NSWindow?) -> AnyObject? {
            window?.contentView.flatMap { PickerHost.element(labeled: label, prefix: prefix, in: $0) }
        }

        @Test func theBellCountsAndOpensTheList() async throws {
            let hosted = try await host()
            #expect(try await hosted.shows("Activity"))
            let entries = record(hosted, ["doug: first", "doug: second"])
            #expect(try await hosted.shows("Activity, 2 unread"))
            #expect(popover(hosted) == nil)

            try await hosted.press("Activity, 2 unread")
            #expect(try await hosted.wait { popover(hosted) != nil }, "pressing the bell didn't open the list")
            #expect(hosted.uiState.isActivityShown)
            let window = try #require(popover(hosted))
            #expect(try await hosted.wait { element("Unread, wren mentioned you in #vela on Libera.Chat", prefix: true, in: window) != nil })
            #expect(element("Mark All Read", in: window) != nil)

            // ↓ selects the newest, ↓ again the older one, Return shows it.
            try await hosted.press(.down, in: window)
            try await hosted.press(.down, in: window)
            try await hosted.press(.returnKey, in: window)
            #expect(try await hosted.wait { !hosted.uiState.isActivityShown }, "Return didn't close the list")
            #expect(hosted.app.showRequest?.bufferID == hosted.buffer.id)
            #expect(hosted.app.showRequest?.line?.id == entries[0].id)
            #expect(hosted.app.activity.entry(id: entries[0].id)?.isRead == true)
            #expect(hosted.app.activity.entry(id: entries[1].id)?.isRead == false)
            #expect(try await hosted.shows("Activity, 1 unread"))
            try await close(hosted)
        }

        @Test func deleteRemovesAndEscapeCloses() async throws {
            let hosted = try await host()
            let entries = record(hosted, ["doug: one", "doug: two", "doug: three"])
            hosted.uiState.isActivityShown = true
            #expect(try await hosted.wait { popover(hosted) != nil }, "⇧⌘A's state didn't open the list")
            let window = try #require(popover(hosted))
            try await hosted.settle(300)

            // The newest is selected and removed; the next one is selected.
            try await hosted.press(.down, in: window)
            try await hosted.press(.delete, in: window)
            #expect(hosted.app.activity.entries.map(\.id) == [entries[1].id, entries[0].id])
            try await hosted.press(.delete, in: window)
            #expect(hosted.app.activity.entries.map(\.id) == [entries[0].id])
            #expect(try await hosted.shows("Activity, 1 unread"))

            try await hosted.press(.escape, in: window)
            #expect(try await hosted.wait { !hosted.uiState.isActivityShown }, "Esc didn't close the list")
            #expect(hosted.app.showRequest == nil)
            try await close(hosted)
        }

        @Test func theFilterAndTheFooter() async throws {
            let hosted = try await host()
            let entries = record(hosted, ["doug: one", "doug: two"])
            hosted.app.activity.markRead(entries[0].id)
            hosted.uiState.activityFilter = .unread
            hosted.uiState.isActivityShown = true
            #expect(try await hosted.wait { popover(hosted) != nil })
            let window = popover(hosted)
            #expect(try await hosted.wait { element("Unread, wren", prefix: true, in: window) != nil })
            // Only the unread one.
            let labels = window?.contentView.map { PickerHost.labels(in: $0) } ?? []
            #expect(labels.filter { $0.contains("wren mentioned you") }.count == 1)

            _ = element("Mark All Read", in: window)?.accessibilityPerformPress?()
            #expect(try await hosted.wait { hosted.app.activity.unreadCount == 0 })
            #expect(try await hosted.wait { element("You're All Caught Up", prefix: true, in: window) != nil })

            // Clear All asks once more, then clears.
            hosted.uiState.activityFilter = .all
            #expect(try await hosted.wait { element("Clear All", in: window) != nil })
            _ = element("Clear All", in: window)?.accessibilityPerformPress?()
            #expect(try await hosted.wait { element("Clear All?", in: window) != nil })
            #expect(hosted.app.activity.entries.count == 2)
            let undoManager = UndoManager()
            hosted.app.undoManager = undoManager
            _ = element("Clear All?", in: window)?.accessibilityPerformPress?()
            #expect(try await hosted.wait { hosted.app.activity.entries.isEmpty })
            #expect(try await hosted.wait { element("No Activity Yet", prefix: true, in: window) != nil })

            // ⌘Z in the list undoes on the main window's stack: every entry
            // is back, read as it was. ⇧⌘Z clears again.
            let list = try #require(window)
            try await hosted.press(.undo, in: list)
            #expect(try await hosted.wait { hosted.app.activity.entries.map(\.id) == [entries[1].id, entries[0].id] })
            #expect(hosted.app.activity.unreadCount == 0)
            #expect(try await hosted.wait { element("Unread, wren", prefix: true, in: window) == nil && element("No Activity Yet", prefix: true, in: window) == nil })
            try await hosted.press(.redo, in: list)
            #expect(try await hosted.wait { hosted.app.activity.entries.isEmpty })
            hosted.app.undoManager = nil
            try await close(hosted)
        }

        @Test func fiveHundredEntriesStayLazy() async throws {
            let hosted = try await host()
            _ = record(hosted, (0..<ActivityStore.limit).map { "doug: number \($0)" })
            #expect(hosted.app.activity.entries.count == ActivityStore.limit)
            let start = ContinuousClock.now
            hosted.uiState.isActivityShown = true
            #expect(try await hosted.wait { popover(hosted) != nil })
            let window = popover(hosted)
            #expect(try await hosted.wait { element("Unread, wren", prefix: true, in: window) != nil })
            let opened = ContinuousClock.now - start
            // Only the rows in view (and a few past it) are made.
            let rows = (window?.contentView.map { PickerHost.labels(in: $0) } ?? []).filter { $0.hasPrefix("Unread, wren") }
            #expect(rows.count > 3 && rows.count < 40, "\(rows.count) rows made")
            #expect(opened < .seconds(2), "opening took \(opened)")
            try await close(hosted)
        }

        @Test func turnedOffTheBellIsGone() async throws {
            let hosted = try await host()
            _ = record(hosted, ["doug: one"])
            #expect(try await hosted.shows("Activity, 1 unread"))
            hosted.app.settings[.activityShowButton] = false
            #expect(try await hosted.hides("Activity, 1 unread"))
            // ⇧⌘A then opens the window's panel (MainWindowView), not a popover.
            hosted.uiState.isActivityShown = true
            try await hosted.settle(400)
            #expect(popover(hosted) == nil)
            hosted.app.settings[.activityShowButton] = true
            try await close(hosted)
        }
    }
}
