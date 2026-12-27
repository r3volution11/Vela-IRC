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
import VelaStore
import VelaTheme

/// "What's New in Vela <version>": important notices for this Mac first,
/// then the release's headlines, if it has any (a few short clips with a
/// title and a line each, `WhatsNewHeadlines`), then its short notes
/// (its section of RELEASE-NOTES.md: highlights and fixes), and All
/// Releases, a link to every release's notes on velairc.app. Opens on the
/// first launch of a new version (``WhatsNewLaunch``) and from Help →
/// What's New in Vela. Esc, Return or ⌘W closes it.
struct WhatsNewView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.dismiss) private var dismiss
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #else
    private var openSettings: () -> Void { { [uiState] in uiState.showsSettings = true } }
    #endif
    @Environment(\.openURL) private var openURL
    #if os(iOS)
    /// A sheet, outside the window `MobileRootView` lays out again for a
    /// new text size: read here, so the notes follow it while they're open.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif
    /// At the accessibility text sizes on iPhone and iPad the title
    /// scrolls with the notes, and the footer's link and button stack:
    /// fixed above the notes, the title alone would take half the screen.
    @LargeText private var isLargeText

    /// Parsed once per window, not on every redraw.
    @State private var content = WhatsNewContent.load()
    /// The height the notes have: a headline's clip is never taller than
    /// about 60% of it, so each can be seen whole with its title under it.
    @State private var notesHeight: CGFloat = 0

    /// The notes' side margin.
    private static let margin: CGFloat = 28

    /// The tallest a headline's clip may be.
    private var maxClipHeight: CGFloat {
        min(340, max(140, (notesHeight * 0.6).rounded()))
    }

    var body: some View {
        let notices = WhatsNewNotice.current(in: WhatsNewContext(
            version: content.version,
            settings: app.settings,
            record: app.launchRecord
        ))

        VStack(spacing: 0) {
            if !isLargeText {
                header
                SettingsHairline()
            }
            ScrollView {
                if isLargeText { header }
                VStack(alignment: .leading, spacing: 20) {
                    if !notices.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(notices) { notice in noticeView(notice) }
                        }
                        .padding(.horizontal, Self.margin)
                    }
                    if !content.headlines.isEmpty {
                        WhatsNewHeadlinesView(
                            headlines: content.headlines,
                            maxClipHeight: maxClipHeight,
                            margin: Self.margin
                        )
                    }
                    Group {
                        if content.blocks.isEmpty {
                            Text("The release notes aren't available. All Releases has them on the website.")
                                .font(.ui(size: 13))
                                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                        } else {
                            ReleaseNotesBlocksView(blocks: content.displayBlocks)
                        }
                    }
                    .padding(.horizontal, Self.margin)
                }
                // The band runs from the header's line, with nothing above it.
                .padding(.top, startsWithBand(notices: notices) ? 0 : 22)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { notesHeight = $0 }
            #if os(iOS)
            .modifier(WhatsNewDemoScroll())
            #endif
            SettingsHairline()
            footer
        }
        #if os(macOS)
        .ignoresSafeArea(.container, edges: .top)
        .themedWindowBorder()
        .background(theme[ThemeKey.settingsBackground])
        .background(ThemedWindowConfigurator(theme: theme, title: "What's New in Vela", resizable: true))
        .frame(minWidth: 480, idealWidth: 560, maxWidth: 760, minHeight: 420, idealHeight: 620)
        #else
        // A sheet on iPhone and iPad.
        .id(dynamicTypeSize)
        .background(theme[ThemeKey.settingsBackground])
        .presentationBackground(theme[ThemeKey.settingsBackground])
        #endif
        // Esc closes, like a sheet. (⌘W is the window's own Close.)
        .background {
            Button("Close", action: close)
                .keyboardShortcut(.cancelAction)
                .shortcutOnly()
        }
    }

    private func startsWithBand(notices: [WhatsNewNotice]) -> Bool {
        notices.isEmpty && !content.headlines.isEmpty
    }

    // MARK: Header and footer

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Platform.appIcon
                .resizable()
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("What's New in Vela \(content.displayVersion)")
                    .font(.ui(size: 20, weight: .bold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                if let subtitle = content.subtitle {
                    Text(subtitle)
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        // Clear of the traffic lights in the hidden title bar.
        .padding(.top, Platform.isMac ? 40 : 24)
        .padding(.bottom, 16)
    }

    private func close() {
        #if os(macOS)
        dismissWindow(id: WindowID.whatsNew)
        #else
        dismiss()
        #endif
    }

    private var footer: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            SettingsLinkButton("All Releases", systemImage: "arrow.up.right.square") {
                openURL(ReleaseNotes.allReleasesURL)
            }
            .help(ReleaseNotes.allReleasesURL.absoluteString)
            .accessibilityHint("Opens every release's notes on velairc.app in your browser.")
            if !isLargeText { Spacer() }
            Button("Continue", action: close)
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
    }

    // MARK: Notices

    private func noticeView(_ notice: WhatsNewNotice) -> some View {
        SettingsCallout(.info, notice.title, message: notice.message) {
            if let paneID = notice.settingsPane, let pane = SettingsPane(rawValue: paneID) {
                Button(notice.settingsButtonTitle ?? "Open Settings") {
                    uiState.settingsEditor.requestedPane = pane
                    openSettings()
                }
                .buttonStyle(ThemedButtonStyle())
            }
        }
    }
}

/// What the window shows, read from the bundled release notes.
struct WhatsNewContent {
    /// The bare version, "1.6.1", whose notes these are.
    var version: String
    /// The version in the title: "1.6.1 Beta 2" for a beta.
    var displayVersion: String
    /// "November 18, 2026", or which release the notes are from when this
    /// version has none of its own. None while the version's section isn't
    /// dated.
    var subtitle: String?
    var blocks: [ReleaseNotes.Block]
    /// `blocks` with their inline markdown parsed, once.
    var displayBlocks: [ReleaseNotesDisplayBlock]
    /// The clips above the notes; none for most versions.
    var headlines: [WhatsNewHeadline]

    init(version: String, subtitle: String?, blocks: [ReleaseNotes.Block]) {
        self.version = version
        displayVersion = version
        self.subtitle = subtitle
        self.blocks = blocks
        displayBlocks = blocks.enumerated().map { ReleaseNotesDisplayBlock(id: $0, block: $1) }
        headlines = WhatsNewHeadlines.headlines(for: version)
    }

    /// `version`'s notes: its own section, found by the bare number (a
    /// beta's are in Unreleased), with the label in the title.
    static func load(version: AppVersion = .current) -> WhatsNewContent {
        var content = make(version: version.number, notes: ReleaseNotes.bundledText())
        content.displayVersion = version.display
        return content
    }

    static func make(version: String, notes: String?) -> WhatsNewContent {
        guard let notes, let section = ReleaseNotes.section(for: version, in: notes) else {
            return WhatsNewContent(version: version, subtitle: nil, blocks: [])
        }
        let subtitle: String?
        if section.version == version {
            // Only a real date: a section not dated yet ("## 2.0.1 -
            // Unreleased") is the one a store build carries until its
            // release day, and people reading it shouldn't see "Unreleased".
            subtitle = section.date.flatMap(formattedDate)
        } else if section.version == "Unreleased" {
            subtitle = "Changes since the last release"
        } else {
            subtitle = "Notes from Vela \(section.version)"
        }
        return WhatsNewContent(version: version, subtitle: subtitle, blocks: ReleaseNotes.blocks(from: section.body))
    }

    /// `2026-11-18` → "November 18, 2026".
    private static func formattedDate(_ text: String) -> String? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(identifier: "UTC")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: text) else { return nil }
        return date.formatted(Date.FormatStyle(date: .long, time: .omitted, timeZone: TimeZone(identifier: "UTC")!))
    }
}

/// One block with its text ready to draw.
struct ReleaseNotesDisplayBlock: Identifiable {
    let id: Int
    let block: ReleaseNotes.Block
    let text: AttributedString

    init(id: Int, block: ReleaseNotes.Block) {
        self.id = id
        self.block = block
        switch block {
        case .heading(_, let text), .paragraph(let text), .item(_, _, let text):
            self.text = ReleaseNotes.inline(text)
        }
    }
}

/// A release's notes: their headings, paragraphs and lists.
private struct ReleaseNotesBlocksView: View {
    @Environment(\.theme) private var theme
    let blocks: [ReleaseNotesDisplayBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                blockView(block)
                    .padding(.top, block.id > 0 && block.isHeading ? 12 : 0)
            }
        }
        .tint(theme[ThemeKey.accentText])
    }

    @ViewBuilder
    private func blockView(_ display: ReleaseNotesDisplayBlock) -> some View {
        switch display.block {
        case .heading(let level, _):
            Text(display.text)
                .font(.ui(size: level <= 3 ? 15 : 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            Text(display.text)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .fixedSize(horizontal: false, vertical: true)
        case .item(let level, let marker, _):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker ?? (level == 0 ? "•" : "◦"))
                    .font(.ui(size: 13).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .accessibilityHidden(true, isEnabled: marker == nil)
                Text(display.text)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(level) * 18)
        }
    }
}

private extension ReleaseNotesDisplayBlock {
    var isHeading: Bool {
        if case .heading = block { true } else { false }
    }
}

#if os(iOS)
/// Demo mode's `--whats-new --settings-scroll <points>` on iPhone and iPad,
/// as a Mac snapshot's: What's New scrolled down that far once it's laid
/// out, or to its end for 9999 or more. Nothing without the arguments.
private struct WhatsNewDemoScroll: ViewModifier {
    static let offset: CGFloat? = ProcessInfo.processInfo.arguments.contains("--whats-new")
        ? DemoArguments.settingsScroll(from: ProcessInfo.processInfo.arguments)
        : nil

    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        if let offset = Self.offset {
            content
                .scrollPosition($position)
                .task {
                    try? await Task.sleep(for: .milliseconds(800))
                    if offset >= 9999 { position.scrollTo(edge: .bottom) } else { position.scrollTo(y: offset) }
                }
        } else {
            content
        }
    }
}
#endif
