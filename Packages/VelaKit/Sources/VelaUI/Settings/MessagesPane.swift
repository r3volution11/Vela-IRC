// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme
import VelaFoundation

/// Message layout, typography, timestamps, conversation noise and typing.
struct MessagesPane: View {
    @Environment(AppModel.self) private var app
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style

    /// Keeps the custom pattern field open while it's empty.
    @State private var editsCustomTimestamp = false

    var body: some View {
        @Bindable var settings = app.settings

        SettingsPage("Messages", subtitle: "How conversations look and how you type: layout, timestamps, noise and spelling.", pane: .messages) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Layout")
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
                SettingsCardRow {
                    layoutCard(.classic, title: "Classic", subtitle: "One line per message, like a terminal client.")
                    layoutCard(.grouped, title: "Modern", subtitle: "Messages grouped under a name and avatar.")
                    layoutCard(.columns, title: "Columns", subtitle: "Time, name and text in aligned columns.")
                    layoutCard(.custom, title: "Custom", subtitle: "Each message in a format you pick or write.")
                }
                if settings[.chatLayout] == .custom {
                    CustomFormatRow()
                }
                // The message style for each size of window, and the
                // density in Short ones (Vela 2.7's window sizes).
                if WindowSizeFeature.isActive {
                    BySizeSection(axis: .messageStyle)
                        .padding(.top, 4)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Preview")
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.settingsForeground])
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("Updates as you change settings")
                        .font(.ui(size: 11))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
                .padding(.horizontal, 4)
                MessageSamplePreview()
            }

            SettingsSection("Text") {
                SettingsRow("Font", detail: "The typeface for chat messages.", labelsControl: true) {
                    fontPicker(selection: $settings[.chatFontFamily])
                }
                FontSizeRow(size: $settings[.chatFontSize])
                SettingsToggle(
                    "Use a monospace font",
                    detail: "Render all chat text in the monospace font, like irssi or WeeChat.",
                    isOn: $settings[.chatMonospace]
                )
                SettingsRow("Monospace font", detail: "Also used for code and the fixed-width parts of the Columns layout.", labelsControl: true) {
                    monospacePicker(selection: $settings[.chatMonospaceFontFamily])
                }
            }

            // The three spaces in a conversation, and what makes a group.
            SettingsSection("Spacing") {
                SettingsSliderRow(
                    title: "Line spacing",
                    detail: "Extra space between the lines of one message, when it wraps.",
                    value: $settings[.chatLineSpacing],
                    range: 0...10,
                    step: 0.5,
                    format: SettingsFormat.points
                )
                SettingsSliderRow(
                    title: "Message spacing",
                    detail: "Space above a message from someone else, or from the same person after a pause.",
                    value: $settings[.chatMessageSpacing],
                    range: 0...24,
                    format: SettingsFormat.points
                )
                SettingsSliderRow(
                    title: "Grouped message spacing",
                    detail: "Space between one person's messages sent close together. At 0, they read as one message.",
                    value: $settings[.chatGroupedMessageSpacing],
                    range: 0...12,
                    step: 0.5,
                    format: SettingsFormat.points
                )
                groupingRow
            }

            SettingsSection("Timestamps", footer: "Timestamps show as “\(timestampSample)”.") {
                SettingsToggle("Show timestamps", isOn: $settings[.chatShowTimestamps])
                TimestampPositionRows()
                SettingsSegmentedRow(
                    title: "Clock",
                    detail: "System follows your \(DeviceWords.device)'s 24-hour time setting.",
                    selection: $settings[.chatClock],
                    options: [(.system, "System"), (.twelveHour, "12-hour"), (.twentyFourHour, "24-hour")]
                )
                .themedDisabled(usesCustomTimestamp)
                SettingsToggle("Show seconds", isOn: $settings[.chatTimestampSeconds])
                    .themedDisabled(usesCustomTimestamp)
                SettingsToggle(
                    "Custom format",
                    detail: "Use your own Unicode date pattern, like HH:mm:ss or h:mm a.",
                    isOn: customTimestamp
                )
                if usesCustomTimestamp {
                    SettingsRow("Pattern", labelsControl: true) {
                        ThemedTextField("HH:mm", text: $settings[.chatTimestampFormat], monospaced: true, accessibilityName: "Custom timestamp format")
                            .frame(width: 140)
                    }
                }
            }
            .opacity(settings[.chatShowTimestamps] ? 1 : 0.85)

            SettingsSection("Conversation") {
                SettingsSegmentedRow(
                    title: "Joins and parts",
                    detail: "Joins, parts, quits and nick changes.",
                    selection: $settings[.chatShowJoinPart],
                    options: [(.show, "Show"), (.collapse, "Collapse"), (.hide, "Hide")]
                )
                SettingsToggle("Colored nicknames", detail: "Give everyone the color from the theme's nick palette that their name points to: the same in every channel and on every device with this theme.", isOn: $settings[.chatColorNicks])
                SettingsSegmentedRow(
                    title: "Nick colors",
                    detail: settings[.chatColorNicks]
                        ? "With shades, when two people in a channel land on the same theme color, one of them gets a lighter or darker shade of it, so they're told apart."
                        : "Needs Colored nicknames.",
                    selection: $settings[.chatNickColorSource],
                    options: [(.theme, "Theme's colors"), (.themeAndShades, "Plus shades")]
                )
                .themedDisabled(!settings[.chatColorNicks])
                SettingsToggle(
                    "Color nicks in messages",
                    detail: settings[.chatColorNicks]
                        ? "When a message mentions someone in the channel, their nick has their color there too."
                        : "Needs Colored nicknames.",
                    isOn: $settings[.chatColorNicksInText]
                )
                .themedDisabled(!settings[.chatColorNicks])
                SettingsToggle("Avatars", detail: "Show initials avatars next to message groups in the Modern layout, and beside each message in Custom.", isOn: $settings[.chatShowAvatars])
                SettingsSliderRow(
                    title: "Name column width",
                    detail: "Used by the Columns layout.",
                    value: $settings[.chatColumnsNickWidth],
                    range: 60...240,
                    step: 5,
                    format: SettingsFormat.points
                )
                SettingsToggle("mIRC formatting", detail: "Show colors, bold and italics sent by other clients. Off shows plain text.", isOn: $settings[.chatRenderFormatting])
                SettingsToggle("Large emoji", detail: "Show messages that are only emoji bigger.", isOn: $settings[.chatLargeEmoji])
            }

            SettingsSection(
                "Unread Messages",
                footer: "Show newest also applies when you come back to Vela. Unread counts in the sidebar and on tabs work the same either way."
            ) {
                SettingsSegmentedRow(
                    title: "When you open a channel",
                    detail: "Where you stopped reading, or the newest messages with nothing to scroll down to.",
                    selection: $settings[.chatOpenAt],
                    options: [(.firstUnread, "Jump to first unread"), (.newest, "Show newest")]
                )
                SettingsToggle(
                    "Show the New line",
                    detail: "A line above the first message you haven't read. Off, messages appear just as they came in.",
                    isOn: $settings[.chatShowUnreadMarker]
                )
            }

            hiddenWordsSection

            typingSection

            SettingsSection("Memory", footer: settings[.historySave]
                ? "Older messages stay on disk and load as you scroll up."
                : "Older messages load from the server as you scroll up, if it keeps history."
            ) {
                SettingsMenuRow(
                    title: "Messages kept in memory",
                    detail: "Per channel or conversation.",
                    selection: $settings[.chatScrollbackInMemory],
                    options: Self.options(
                        [500, 1000, 2000, 5000, 10000],
                        current: settings[.chatScrollbackInMemory],
                        label: { $0.formatted() }
                    )
                )
            }

            HistorySection()

            ChatLogsSection()
        }
    }

    // MARK: Hidden words

    /// The word filter (`chat.hiddenWords`): on the Mac a token field, on
    /// iPhone and iPad a list. Empty hides nothing.
    private var hiddenWordsSection: some View {
        @Bindable var settings = app.settings
        return SettingsSection(
            "Hidden Words",
            footer: "A message from someone else that says one of these shows as one line you can open, in channels and private conversations. It doesn't notify you, count as unread, show in Activity or load link previews, and isn't sent to Catch Me Up, Recap or an AI provider. Whole words and phrases, whatever their case or accents. A message's menu has Hide Messages Like This… too."
        ) {
            #if os(macOS)
            TokenField(
                values: settings[.chatHiddenWords],
                placeholder: "Add a word or phrase",
                accessibilityLabel: "Hidden words",
                resolve: { HiddenWordsFilter.normalized($0) },
                rejectionMessage: "Type a word or phrase.",
                showsSuggestionsOnFocus: false,
                onChange: { settings[.chatHiddenWords] = $0 }
            )
            .padding(10)
            #else
            StringListEditor(
                items: $settings[.chatHiddenWords],
                placeholder: "Add a word or phrase",
                itemName: "hidden word",
                emptyMessage: "No hidden words. Nothing is hidden.",
                monospaced: false,
                normalize: { HiddenWordsFilter.normalized($0) }
            )
            #endif
        }
        .id(SettingsReveal.hiddenWords.section)
    }

    // MARK: Typing

    /// The message box's spelling, substitutions and Writing Tools. Three
    /// of them follow macOS until they're changed here.
    private var typingSection: some View {
        @Bindable var settings = app.settings
        let system = SystemTextSettings.shared.values

        return SettingsSection("Typing", footer: "Commands, nicks, channel names, links and code are never corrected.") {
            SettingsToggle(
                "Check spelling while typing",
                detail: "Underline misspelled words in the message box.",
                isOn: $settings[.inputSpellCheck]
            )
            #if os(macOS)
            // iPhone and iPad's keyboard has no grammar check, and applies
            // text replacements itself: these two are the Mac's.
            SettingsToggle(
                "Check grammar",
                detail: "Underline grammar mistakes along with spelling.",
                isOn: $settings[.inputGrammarCheck]
            )
            #endif
            SystemFollowingToggleRow(
                "Correct spelling automatically",
                detail: "Fix misspelled words as you type.",
                value: $settings[.inputAutocorrect],
                system: system.autocorrect,
                reset: { settings.reset(.inputAutocorrect) }
            )
            #if os(macOS)
            SystemFollowingToggleRow(
                "Use text replacements",
                detail: "Expand the text replacements you set up in \(DeviceWords.system).",
                value: $settings[.inputTextReplacements],
                system: system.textReplacements,
                reset: { settings.reset(.inputTextReplacements) }
            ) {
                SettingsLinkButton("Edit Text Replacements…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .help("Open System Settings → Keyboard")
                .accessibilityHint("Opens Keyboard settings, where text replacements are edited.")
            }
            #endif
            SystemFollowingToggleRow(
                "Smart quotes and dashes",
                detail: "Use curly quotes, and turn double hyphens into dashes.",
                value: $settings[.inputSmartPunctuation],
                system: system.smartPunctuation,
                reset: { settings.reset(.inputSmartPunctuation) }
            )
            SettingsToggle("Writing Tools", detail: writingToolsDetail, isOn: $settings[.inputWritingTools])
            SettingsToggle(
                "Show the emoji button",
                detail: "The smiley at the end of the message box. \(Platform.isMac ? "⇧⌘E opens" : "Touch and hold in the message box to open") the picker either way.",
                isOn: $settings[.inputShowEmojiButton]
            )
            SettingsToggle(
                "Show the send button",
                detail: "A button at the end of the message box that sends, like Return.",
                isOn: $settings[.inputShowSendButton]
            )
            SettingsToggle(
                "Send typing indicators",
                detail: "Let others see when you're typing, on servers that support it.",
                isOn: $settings[.inputSendTypingIndicators]
            )
            SettingsToggle(
                "Show typing indicators",
                detail: "See when others are typing, above the message box.",
                isOn: $settings[.inputShowTypingIndicators]
            )
        }
    }

    private var writingToolsDetail: String {
        let base = "Proofread and rewrite your message with Apple Intelligence."
        let status = intelligence.availability.status
        return status.isAvailable ? base : "\(base) \(status.title)."
    }

    // MARK: Layout cards

    /// What makes a group: the same person, this close together.
    private var groupingRow: some View {
        @Bindable var settings = app.settings
        return SettingsMenuRow(
            title: "Group messages within",
            detail: "Messages from the same person this close together share one header, with Grouped message spacing between them.",
            selection: $settings[.chatGroupingInterval],
            options: Self.options(
                [60, 120, 300, 600, 900, 1800, 3600],
                current: settings[.chatGroupingInterval],
                label: Self.duration
            )
        )
    }

    private func layoutCard(_ layout: ChatLayout, title: String, subtitle: String) -> some View {
        var config = LayoutSchematicConfig(settings: app.settings)
        config.chatLayout = layout
        config.showMedia = false
        return SettingsChoiceCard(
            title,
            subtitle: subtitle,
            isSelected: app.settings[.chatLayout] == layout,
            // Not animated: every message in the main window lays out
            // again once, not on every frame of an animation.
            action: { app.settings[.chatLayout] = layout },
            preview: {
                LayoutSchematic(config: config, theme: theme, scope: .messages)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme[ThemeKey.settingsBorder])
                    )
            }
        )
    }

    // MARK: Fonts

    private func fontPicker(selection: Binding<String>) -> some View {
        let current = selection.wrappedValue
        let missing = !current.isEmpty && !FontCatalog.families.contains(current)
        let choice = current.isEmpty ? "System" : missing ? "\(current) (not installed)" : current
        return FontMenuPicker(title: "Chat font", choice: choice, selection: selection) {
            Text("System").tag("")
            Divider()
            if missing {
                Text("\(current) (not installed)").tag(current)
            }
            ForEach(FontCatalog.families, id: \.self) { family in
                Text(family).tag(family)
            }
        }
    }

    private func monospacePicker(selection: Binding<String>) -> some View {
        let current = selection.wrappedValue
        let families = FontCatalog.monospacedFamilies
        let missing = current != "SF Mono" && !current.isEmpty && !families.contains(current)
        let choice = current == "SF Mono" ? "SF Mono (System)" : missing ? "\(current) (not installed)" : current
        return FontMenuPicker(title: "Monospace font", choice: choice, selection: selection) {
            Text("SF Mono (System)").tag("SF Mono")
            Divider()
            if missing {
                Text("\(current) (not installed)").tag(current)
            }
            ForEach(families.filter { $0 != "SF Mono" }, id: \.self) { family in
                Text(family).tag(family)
            }
        }
    }

    // MARK: Timestamps

    /// On while `chat.timestampFormat` holds a pattern (or its field is open).
    private var usesCustomTimestamp: Bool {
        editsCustomTimestamp || !app.settings[.chatTimestampFormat].allSatisfy(\.isWhitespace)
    }

    /// Turning it on starts from the pattern in effect; off removes the
    /// custom pattern so the clock settings apply again.
    private var customTimestamp: Binding<Bool> {
        Binding(
            get: { usesCustomTimestamp },
            set: { isOn in
                editsCustomTimestamp = isOn
                if isOn {
                    app.settings[.chatTimestampFormat] = style.timestampPattern
                } else {
                    app.settings.reset(.chatTimestampFormat)
                }
            }
        )
    }

    private static let sampleDate: Date = {
        Calendar.current.date(bySettingHour: 14, minute: 5, second: 9, of: Date()) ?? Date()
    }()

    /// The sample time in the pattern chat uses right now.
    private var timestampSample: String {
        let text = style.timestamp(Self.sampleDate)
        return text.isEmpty ? "(empty)" : text
    }

    // MARK: Options

    /// Fixed choices plus the current value when it was set by hand.
    static func options<Value: Hashable & Comparable>(
        _ values: [Value],
        current: Value,
        label: (Value) -> String
    ) -> [(value: Value, label: String)] {
        var all = values
        if !all.contains(current) { all.append(current); all.sort() }
        return all.map { ($0, label($0)) }
    }

    static func duration(_ seconds: Double) -> String {
        if seconds < 60 { return "\(Int(seconds)) seconds" }
        if seconds < 3600 {
            let minutes = seconds / 60
            let text = minutes.rounded() == minutes ? "\(Int(minutes))" : String(format: "%.1f", minutes)
            return minutes == 1 ? "1 minute" : "\(text) minutes"
        }
        let hours = seconds / 3600
        return hours == 1 ? "1 hour" : String(format: "%g hours", hours)
    }
}

/// A switch for a setting that follows macOS until it's changed in Vela.
/// It shows the effective value, with "Same as macOS" under it while it
/// follows, or a "Use macOS Setting" button once it's been changed.
struct SystemFollowingToggleRow<Links: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    let detail: String
    @Binding var value: SystemFollowingBool
    /// What macOS says.
    let system: Bool
    /// Where the system's setting is, for the button's help: "your
    /// keyboard settings".
    let systemPlace: String
    let reset: () -> Void
    let links: Links

    init(
        _ title: String,
        detail: String,
        value: Binding<SystemFollowingBool>,
        system: Bool,
        systemPlace: String = DeviceWords.keyboardSettings,
        reset: @escaping () -> Void,
        @ViewBuilder links: () -> Links = { EmptyView() }
    ) {
        self.title = title
        self.detail = detail
        _value = value
        self.system = system
        self.systemPlace = systemPlace
        self.reset = reset
        self.links = links()
    }

    private var follows: Bool { value == .system }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityHidden(true)
                Text(detail)
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                HStack(spacing: 12) {
                    if follows {
                        Text("Same as \(DeviceWords.system)")
                            .font(.ui(size: 11.5, weight: .medium))
                            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                            .accessibilityHidden(true)
                    } else {
                        SettingsLinkButton("Use \(DeviceWords.system) Setting", action: reset)
                            .help("Follow \(systemPlace) (\(system ? "on" : "off") there)")
                            .accessibilityLabel("Use \(DeviceWords.system) Setting for \(title)")
                            .accessibilityHint("\(DeviceWords.system) has it \(system ? "on" : "off").")
                    }
                    links
                }
                .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: Binding(
                get: { value.resolved(system: system) },
                set: { value = SystemFollowingBool($0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .accessibilityHint(follows ? "\(detail) Same as \(DeviceWords.system)." : "\(detail) Changed from the \(DeviceWords.system) setting.")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(minHeight: 40)
    }
}

/// Font size with a slider and a stepper, 9–28 pt.
///
/// All on one line where it fits, as the Mac and an iPhone at most text
/// sizes have it. Where it doesn't (an iPhone 12 mini at the accessibility
/// text sizes, where the value broke into "1 / 3 / pt"), the value goes
/// beside the title, and the slider and the stepper's buttons on the line
/// under them.
struct FontSizeRow: View {
    @Environment(\.theme) private var theme
    @Binding var size: Double

    var body: some View {
        ViewThatFits(in: .horizontal) {
            SettingsRow("Size", labelsControl: true) { oneLine }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Size")
                        .font(.ui(size: 13))
                        .foregroundStyle(theme[ThemeKey.settingsForeground])
                    Spacer(minLength: 8)
                    value.fixedSize()
                }
                // The slider and the stepper say both.
                .accessibilityHidden(true)
                HStack(spacing: 8) {
                    smallA
                    slider.frame(maxWidth: .infinity)
                    largeA
                    stepper { Text("Font size") }
                        .labelsHidden()
                }
            }
            // As a `SettingsRow` is.
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(minHeight: 40)
        }
    }

    private var oneLine: some View {
        HStack(spacing: 8) {
            smallA
            slider.frame(width: 130)
            largeA
            stepper { value.frame(minWidth: 38, alignment: .trailing) }
        }
    }

    private var smallA: some View {
        Text("A")
            .font(.ui(size: 10))
            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            .accessibilityHidden(true)
    }

    private var largeA: some View {
        Text("A")
            .font(.ui(size: 16))
            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            .accessibilityHidden(true)
    }

    private var slider: some View {
        Slider(value: Binding(
            get: { min(28, max(9, size)) },
            set: { size = $0.rounded() }
        ), in: 9...28) { Text("Font size") }
            .labelsHidden()
            .controlSize(.small)
            .accessibilityValue("\(Int(size)) points")
    }

    private var value: some View {
        Text("\(Int(size)) pt")
            .font(.ui(size: 12).monospacedDigit())
            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
    }

    private func stepper<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        Stepper(value: $size, in: 9...28, step: 1) { label() }
            .controlSize(.small)
            .accessibilityLabel("Font size")
            .accessibilityValue("\(Int(size)) points")
    }
}

/// A font's pop-up menu, in a `SettingsRow`: under the row's title and
/// description at an iPhone's width (Settings on iPad too), beside them on
/// the Mac.
///
/// 200 points wide, as it always was, where its choice fits on one line in
/// them. On iPhone and iPad a longer choice gets the width it needs on one
/// line, up to the row's: on an iPhone 12 mini, "SF Mono (System)" broke
/// onto a second line at XXXL and AX1, which the picker cut off. Where even
/// the row is too narrow (AX XXXL, where "System" broke into "Sys" and
/// "tem"), the choice takes as many lines as it needs, broken only between
/// words, in a menu with the same choices: iOS's pop-up picker keeps one
/// line's height whatever its text, and cuts off the rest.
///
/// `ViewThatFits` measures the picker on one line, and the menu only where
/// that doesn't fit.
struct FontMenuPicker<Choices: View>: View {
    /// What VoiceOver calls it ("Chat font").
    let title: String
    /// What it shows for the selection ("SF Mono (System)").
    let choice: String
    @Binding var selection: String
    @ViewBuilder let choices: Choices

    var body: some View {
        #if os(macOS)
        picker.frame(width: 200)
        #else
        ViewThatFits(in: .horizontal) {
            picker
                .fixedSize()
                .frame(minWidth: 200)
            wrapping
        }
        #endif
    }

    private var picker: some View {
        Picker(title, selection: $selection) { choices }
            .labelsHidden()
            .pickerStyle(.menu)
    }

    #if os(iOS)
    /// The choice over more than one line, with its chevrons, in the accent
    /// color as the picker's are. A word wider than the row shrinks to fit
    /// on its line, as `WholeWordsText` does everywhere.
    private var wrapping: some View {
        Menu {
            Picker(title, selection: $selection) { choices }
                .labelsHidden()
                .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                WholeWordsText(choice, size: Self.textSize)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.ui(size: Self.textSize))
                    .imageScale(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // What VoiceOver says for iOS's picker: its title and the choice,
        // in one label ("Monospace font, SF Mono (System)").
        .accessibilityLabel("\(title), \(choice)")
    }

    /// The picker's 17 points, in `Font.ui`'s points: the same size as the
    /// picker's text up to XXXL. At the accessibility sizes `Font.ui` grows
    /// a little less than iOS's `.body`, as the rows' titles do, so the
    /// choice is about a tenth smaller than the picker's would be at
    /// AX XXXL.
    private static var textSize: CGFloat { 17 * 13 / 16 }
    #endif
}

/// Installed font families, computed once.
enum FontCatalog {
    #if os(macOS)
    static let families: [String] = NSFontManager.shared.availableFontFamilies
        .filter { !$0.hasPrefix(".") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    /// Families whose regular face is fixed-pitch.
    static let monospacedFamilies: [String] = families.filter { family in
        guard let members = NSFontManager.shared.availableMembers(ofFontFamily: family),
              let name = members.first?.first as? String,
              let font = NSFont(name: name, size: 12)
        else { return false }
        return font.isFixedPitch
    }
    #else
    static let families: [String] = UIFont.familyNames
        .filter { !$0.hasPrefix(".") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    /// Families whose regular face is fixed-pitch.
    static let monospacedFamilies: [String] = families.filter { family in
        guard let name = UIFont.fontNames(forFamilyName: family).first,
              let font = UIFont(name: name, size: 12)
        else { return false }
        return font.fontDescriptor.symbolicTraits.contains(.traitMonoSpace)
    }
    #endif
}
