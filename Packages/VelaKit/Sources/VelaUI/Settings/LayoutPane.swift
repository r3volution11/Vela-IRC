// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme
import VelaFoundation

/// Navigation style, tab stacks, sidebar and member list.
struct LayoutPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    /// The navigation cards' width. Narrower than `stackingWidth` (an
    /// iPhone upright, a narrow iPad window), they go one above another; an
    /// iPad's Settings sheet is narrow by size class but has room for three.
    @State private var cardsWidth: CGFloat?
    private static let stackingWidth: CGFloat = 480

    private var stacksCards: Bool {
        guard let cardsWidth else { return false }
        return cardsWidth < Self.stackingWidth
    }

    var body: some View {
        @Bindable var settings = app.settings
        let navigation = settings[.navigationStyle]
        let usesTabs = navigation == .tabs
        let usesSidebar = navigation == .sidebar

        SettingsPage("Layout", subtitle: "Choose how you move between networks and channels, and how much room each pane gets.", pane: .layout) {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Navigation")
                let layout = stacksCards
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
                layout {
                    navigationCard(.sidebar, title: "Sidebar", subtitle: "A compact tree of networks and channels that can collapse to an icon rail.")
                    navigationCard(.tabs, title: "Tabs", subtitle: "Vivaldi-style tab stacks: one row for networks, one for the selected network's channels.")
                    navigationCard(.focus, title: "Focus", subtitle: Self.focusSubtitle)
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardsWidth = $0 }
                // The window layout for each size of window, Automatic
                // until chosen (Vela 2.7's window sizes).
                if WindowSizeFeature.isActive {
                    BySizeSection(axis: .windowLayout)
                        .padding(.top, 4)
                }
            }

            #if !os(macOS)
            SettingsSection(
                "iPad",
                footer: "On iPad, and on big iPhones held sideways: wherever the sidebar fits beside the conversation."
            ) {
                SettingsSegmentedRow(
                    title: "Sidebar",
                    detail: "Tree is the Mac's sidebar, which collapses to a rail of tiles. Rail and Channels keeps your networks' icons in a rail with one network's channels beside it.",
                    selection: $settings[.sidebarWideStyle],
                    options: [(.tree, "Tree"), (.railAndChannels, "Rail and Channels")]
                )
                .opacity(usesSidebar ? 1 : 0.6)
                SettingsSegmentedRow(
                    title: "Panes",
                    detail: "Edge to Edge runs the sidebar and the member list from the top of the screen to the bottom, as on the Mac. Floating makes them rounded panels a little in from the edges.",
                    selection: $settings[.navigationPanes],
                    options: [(.edgeToEdge, "Edge to Edge"), (.floating, "Floating")]
                )
            }

            SettingsSection(
                "iPhone and Narrow Windows",
                footer: "On iPhone, and in an iPad window too narrow for the sidebar, the conversation fills the screen."
            ) {
                // iPhone only: an iPad window can't lock its rotation.
                if Platform.isPhone {
                    SettingsSegmentedRow(
                        title: "Rotate",
                        detail: "Upright Only keeps Vela upright however you hold your iPhone; Sideways Only keeps it on its side.",
                        selection: $settings[.navigationRotation],
                        options: [(.withDevice, "With the iPhone"), (.upright, "Upright Only"), (.sideways, "Sideways Only")]
                    )
                    // For `--settings-section rotate` (screenshots).
                    .id("rotate")
                }
                SettingsSegmentedRow(
                    title: "Sidebar",
                    detail: "Hidden slides in when you swipe right or tap the sidebar button. Rail keeps your networks' icons at the edge; tap one for its channels.",
                    selection: $settings[.sidebarCompactStyle],
                    options: [(.drawer, "Hidden"), (.rail, "Rail")]
                )
                .opacity(usesSidebar ? 1 : 0.6)
                SettingsToggle(
                    "Sidebar and member buttons",
                    detail: "Off, swipe right for the sidebar and left for the members.",
                    isOn: $settings[.navigationPanelButtons]
                )
            }
            // For `--settings-section iphone-narrow` (screenshots of Rotate
            // under the section's title).
            .id("iphone-narrow")
            #endif

            SettingsSection(
                "Tabs",
                footer: usesTabs ? nil : "These apply when navigation is set to Tabs."
            ) {
                SettingsSegmentedRow(
                    title: "Placement",
                    detail: "Title bar puts tabs \(Platform.isMac ? "beside the window buttons" : "in the bar at the top"); the topic floats over the messages. You can also \(DeviceWords.openMenu) the channel title bar to hide it.",
                    selection: $settings[.tabsPlacement],
                    options: [(.top, "Top"), (.titleBar, "Title bar"), (.bottom, "Bottom")]
                )
                // For `--settings-section tabs-placement` (screenshots).
                .id("tabs-placement")
                // Where tabs in the title bar give way to another layout.
                TitleBarFallbackPicker()
                    .opacity(settings[.tabsPlacement] == .titleBar ? 1 : 0.6)
                Group {
                    SettingsToggle(
                        "Show the topic over the messages",
                        detail: "With tabs in the title bar. It slides away while you read older messages. Off, it's behind the ⓘ button.",
                        isOn: $settings[.tabsShowTopic]
                    )
                    // For `--settings-section tabs-topic` (screenshots).
                    .id("tabs-topic")
                    SettingsSliderRow(
                        title: "Topic opacity",
                        value: $settings[.tabsTopicOpacity],
                        range: 0...1,
                        step: 0.05,
                        minimumLabel: "Clear",
                        maximumLabel: "Solid",
                        width: 150,
                        format: { "\(Int(($0 * 100).rounded()))%" }
                    )
                    .opacity(settings[.tabsShowTopic] ? 1 : 0.6)
                    SettingsSliderRow(
                        title: "Topic blur",
                        value: $settings[.tabsTopicBlur],
                        range: 0...1,
                        step: 0.05,
                        minimumLabel: "None",
                        maximumLabel: "Full",
                        width: 150,
                        format: { "\(Int(($0 * 100).rounded()))%" }
                    )
                    .opacity(settings[.tabsShowTopic] ? 1 : 0.6)
                }
                .opacity(settings[.tabsPlacement] == .titleBar ? 1 : 0.6)
                VStack(alignment: .leading, spacing: 0) {
                    SettingsSliderRow(
                        title: "Roundness",
                        value: $settings[.tabsRoundness],
                        range: 0...1,
                        step: 0.05,
                        minimumLabel: "Square",
                        maximumLabel: "Pill",
                        width: 150,
                        format: { "\(Int(($0 * 100).rounded()))%" }
                    )
                    TabRoundnessPreview()
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                }
                SettingsSegmentedRow(
                    title: "Network row",
                    detail: Platform.isMac
                        ? "Auto hides the row of network tabs while you're connected to just one network. With Hidden, switch networks with ⌃⌘[ and ⌃⌘]. Tiles always show it."
                        : "Auto hides the row of network tabs while you're connected to just one network. With Hidden, switch networks in Search or Commands. Tiles always show it.",
                    selection: $settings[.tabsServerRow],
                    options: [(.auto, "Auto"), (.always, "Always"), (.hidden, "Hidden")]
                )
                SettingsSliderRow(
                    title: "Tab height",
                    value: $settings[.tabsHeight],
                    range: 22...40,
                    format: SettingsFormat.points
                )
                SettingsToggle("Unread badges", detail: "Show unread and mention counts on tabs.", isOn: $settings[.tabsShowUnreadBadges])
                SettingsToggle("Close buttons", detail: Platform.isMac ? "A × takes the place of a tab's # or avatar when you point at it." : "A × takes the place of a tab's # or avatar when you point at it with a trackpad or mouse.", isOn: $settings[.tabsShowCloseButtons])
            }
            .opacity(usesTabs ? 1 : 0.6)

            SettingsSection(
                "Sidebar",
                footer: Self.sidebarFooter(usesSidebar: usesSidebar)
            ) {
                SettingsToggle(
                    "Collapse to icon rail",
                    detail: Platform.isMac ? "Show only network icons; hover to expand." : "Show only network icons; swipe right on them, or point at them, to expand.",
                    isOn: $settings[.sidebarCollapsed]
                )
                // iPhone's and iPad's rows are touch points of their own
                // (`sidebar.touchRowHeight`); the Mac's are
                // `sidebar.rowHeight`.
                if !Platform.isMac {
                    SettingsSliderRow(
                        title: "Row height",
                        value: $settings[.sidebarTouchRowHeight],
                        range: ChatStyle.padRowHeightRange,
                        format: SettingsFormat.points
                    )
                } else {
                    SettingsSliderRow(
                        title: "Row height",
                        value: $settings[.sidebarRowHeight],
                        range: 18...34,
                        format: SettingsFormat.points
                    )
                }
                SettingsSliderRow(
                    title: "Font size",
                    value: $settings[.sidebarFontSize],
                    range: 10...17,
                    step: 0.5,
                    format: SettingsFormat.points
                )
                SettingsToggle("Unread counts", detail: "Show the number of unread messages next to each channel.", isOn: $settings[.sidebarShowUnreadCounts])
            }
            .opacity(usesSidebar ? 1 : 0.6)

            SettingsSection("Sidebar and Tabs") {
                SettingsToggle(
                    "Hide the # when a name doesn't fit",
                    detail: "A name that would be cut off takes the room of its #, or of the picture before a private chat. Channels whose names differ only in their #s, like #linux and ##linux, keep them.",
                    isOn: $settings[.navigationHidePrefixWhenCut]
                )
                // For `--settings-section hide-prefix` (screenshots).
                .id("hide-prefix")
            }

            if TilingFeature.isEnabled, app.tileLimit > 1 {
                SettingsSection("Tiles", footer: Self.tilesFooter) {
                    SettingsSegmentedRow(
                        title: "Active tile",
                        detail: "How the tile you're typing into stands out from the others.",
                        selection: $settings[.navigationActiveTile],
                        options: [(.messageBox, "Message box"), (.border, "Border"), (.header, "Header")]
                    )
                    SettingsSliderRow(
                        title: "Space between tiles",
                        value: $settings[.navigationTileGap],
                        range: 0...12,
                        minimumLabel: "Hairline",
                        maximumLabel: "Wide",
                        width: 150,
                        format: { $0 < 0.5 ? "Hairline" : "\(Int($0.rounded())) pt" }
                    )
                    SettingsToggle(
                        "Reopen tiles",
                        detail: "Open the tiles you had when Vela last quit on this device.",
                        isOn: $settings[.navigationRestoreTiles]
                    )
                    SettingsSegmentedRow(
                        title: "While dragging a divider",
                        detail: Self.dividerDragDetail,
                        selection: $settings[.navigationTileDividerDrag],
                        options: [(.moveTiles, "Move the tiles"), (.showLine, "Show a line")]
                    )
                    SettingsToggle(
                        "Animate other tiles",
                        detail: "Motion in the tiles you aren't typing into, like the dots that show someone typing. With Reduce Motion they hold still either way.",
                        isOn: $settings[.navigationAnimateOtherTiles]
                    )
                    SettingsToggle(
                        "Play GIFs and videos in other tiles",
                        detail: "Off, GIFs in the tiles you aren't typing into show a still frame, and a video pauses when you go to another tile.",
                        isOn: $settings[.navigationPlayMediaInOtherTiles]
                    )
                }
            }

            SettingsSection("Member List") {
                // As the layout has it: hidden at first where it has no
                // room, making room for the conversation (`PaneDefaults`).
                SettingsToggle("Show member list", detail: "The list of people in the current channel, on the right.", isOn: $settings.memberListShown)
                SettingsSliderRow(
                    title: "Width",
                    value: $settings[.memberListWidth],
                    range: 120...320,
                    step: 5,
                    format: SettingsFormat.points
                )
            }

            // The Mac and iPad: iPhone's member list is a panel.
            if PaneDefaults.decidesByWidth {
                SettingsSection(NoRoomChoice.title, footer: NoRoomChoice.footer) {
                    NoRoomChoice()
                }
                // For `--settings-section no-room` (screenshots).
                .id("no-room")
            }
        }
    }

    /// How tiles are made: with the keyboard on the Mac, and on iPad by
    /// touch too.
    private static var tilesFooter: String {
        #if os(macOS)
        "Split Right (⌘D) and Split Down (⇧⌘D) show conversations side by side. Tile layouts stay on this device and never sync."
        #else
        if TilingFeature.tilesFollowShape {
            return "Touch and hold a conversation and choose Open in New Tile to show two at once: one above the other with your iPhone upright, side by side when you turn it. With a keyboard, Split is ⌘D. Tile layouts stay on this device and never sync."
        }
        return "Touch and hold a conversation and choose Open in New Tile, or drag it onto a tile, to show conversations side by side; with a keyboard, Split Right is ⌘D and Split Down ⇧⌘D. Tile layouts stay on this device and never sync."
        #endif
    }

    private static var dividerDragDetail: String {
        #if os(macOS)
        "Move the tiles with it, or show a line where it will go and resize them when you let go, which is lighter work for a slower Mac."
        #else
        "Move the tiles with it, or show a line where it will go and resize them when you let go, which is lighter work for an older \(DeviceWords.device)."
        #endif
    }

    private static var isPad: Bool {
        #if os(macOS)
        false
        #else
        UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }

    /// The Sidebar section's note: on iPad, that rows under 44 points are
    /// smaller than Apple's guideline for touch.
    private static func sidebarFooter(usesSidebar: Bool) -> String? {
        let elsewhere = usesSidebar ? nil : "These apply when navigation is set to Sidebar."
        guard !Platform.isMac else { return elsewhere }
        let rows = "Apple's guideline for something you tap is 44 points. Make the rows taller if they're hard to hit."
        return [elsewhere, rows].compactMap(\.self).joined(separator: " ")
    }

    /// How you switch conversations in Focus: with the keyboard on the
    /// Mac, from the conversation's name on iPhone and iPad.
    private static var focusSubtitle: String {
        #if os(macOS)
        "Neither: just the conversation. Switch with Go to Conversation (⌘P) or ⌘1\u{2060}–\u{2060}⌘9."
        #else
        "Neither: just the conversation. Tap its name at the top to switch, or with a keyboard, press ⌘P."
        #endif
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.ui(size: 13, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.settingsForeground])
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 4)
    }

    private func navigationCard(_ style: NavigationStyle, title: String, subtitle: String) -> some View {
        var config = LayoutSchematicConfig(settings: app.settings)
        config.navigation = style
        config.showMedia = false
        // The device Vela runs on: a Mac window, an iPad on its side, or an
        // iPhone upright, beside the text when the cards are stacked.
        let device = LayoutSchematic.Device.current
        let sideways: CGFloat? = device == .phone && stacksCards ? 66 : nil
        return SettingsChoiceCard(
            title,
            subtitle: subtitle,
            isSelected: app.settings[.navigationStyle] == style,
            sideways: sideways,
            // Not animated: switching lays the whole main window out once,
            // not on every frame of an animation (see MainWindowView).
            action: { app.settings[.navigationStyle] = style },
            preview: {
                #if os(macOS)
                LayoutSchematic(config: config, theme: theme)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(theme[ThemeKey.settingsBorder])
                    )
                #else
                LayoutSchematic(config: config, theme: theme, device: device, border: theme[ThemeKey.settingsBorder])
                    .frame(maxHeight: device == .phone && sideways == nil ? 180 : nil)
                #endif
            }
        )
    }
}

/// `navigation.whenNoRoom`: what gives way where the sidebar, a readable
/// conversation and the member list don't all fit (`PaneDefaults`).
///
/// With the window sizes on, Vela decides until the person chooses: a
/// Medium window steps the sidebar back to its rail while the member list
/// shows, whatever the device's default (`PaneDefaults.pick`). So while the
/// key is unset, neither choice is selected, and the note says what Vela
/// does, rather than the picker showing the default, which wouldn't be
/// what the window does, and which choosing couldn't save: a picker
/// doesn't set what it already shows. Reset Setting, in the settings
/// editor, hands the choice back to Vela.
struct NoRoomChoice: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    static let title = "When There's No Room for Both Lists"
    static let footer = "That's when the window is too narrow for the sidebar, the member list and lines of messages long enough to read comfortably at your text size."

    /// Whether Vela decides until the person chooses: while the layouts
    /// fit the window (the run's window sizes, and Fit layouts to the
    /// window). Off, the default is what the window does, as in 2.6.
    static func decidesBySize(_ settings: SettingsStore) -> Bool {
        WindowSizeFeature.fits(in: settings)
    }

    /// What's chosen: nil while Vela decides, until the person chooses.
    static func choice(in settings: SettingsStore) -> WhenNoRoom? {
        decidesBySize(settings) && !settings.isSet(.navigationWhenNoRoom) ? nil : settings[.navigationWhenNoRoom]
    }

    var body: some View {
        let settings = app.settings
        let chosen = Self.choice(in: settings)
        let detail = Self.detail(for: chosen)
        let selection = Binding<WhenNoRoom?>(
            get: { chosen },
            set: { choice in
                if let choice { settings[.navigationWhenNoRoom] = choice }
            }
        )
        VStack(alignment: .leading, spacing: 8) {
            Picker(Self.title, selection: selection) {
                Text("Make Room for the Conversation").tag(WhenNoRoom?.some(.makeRoom))
                Text("Keep Both Open").tag(WhenNoRoom?.some(.keepBoth))
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .accessibilityHint(detail)
            Text(detail)
                .font(.ui(size: 11.5))
                .settingsNoteForeground()
                .fixedSize(horizontal: false, vertical: true)
                // The picker's hint says it.
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    /// What `choice` does (nil: Vela decides), with the device's words. The
    /// sizes go by name, as By Window Size above names them with their
    /// points: at the largest text sizes, points would run to thousands.
    static func detail(for choice: WhenNoRoom?) -> String {
        switch choice {
        case nil:
            if Platform.isMac {
                return "Vela decides by the window's size. With the Sidebar layout, in a Narrow or Medium window, the sidebar steps back to its rail while the member list shows. In a Wide one, both lists stay open."
            }
            return "Vela decides by the window's size. With the Sidebar layout, in a Medium window, the sidebar steps back to its rail while the member list shows, and in a Narrow one, both lists are panels, as on iPhone. In a Wide one, the conversation gets the room, as with Make Room for the Conversation."
        case .makeRoom:
            let back = Platform.isMac
                ? "Click the strip's sidebar button to bring the sidebar back and hide the list, or right-click the strip to keep both open."
                : "Tap the strip's sidebar button to bring the sidebar back and hide the list, or touch and hold it to keep both open."
            return "The member list starts hidden. Show it, and the sidebar steps back under the conversation, leaving a strip of icons. \(back)"
        case .keepBoth:
            return "The sidebar and the member list both stay open, and the conversation gets narrower."
        }
    }
}

/// A few real-size tabs drawn at the current roundness and height.
private struct TabRoundnessPreview: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    /// With Reduce Motion the tabs change shape in place, without morphing.
    @Environment(\.reducesMotion) private var reduceMotion

    /// Three channels and a conversation (no `#`, an avatar). The third
    /// shows its close button, as when the pointer is on its `#`.
    private let tabs: [(isChannel: Bool, name: String, unread: Int)] = [(true, "vela", 0), (true, "swift", 3), (true, "macdev", 0), (false, "alice", 1)]

    var body: some View {
        let height = style.tabHeight
        let radius = style.tabCornerRadius(forHeight: height)
        HStack(spacing: 6) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                let isActive = index == 0
                let foreground = isActive ? theme[ThemeKey.accentForeground] : theme[ThemeKey.buttonSecondaryForeground]
                HStack(spacing: 4) {
                    Group {
                        if style.tabsShowCloseButtons, index == 2 {
                            Image(systemName: "xmark")
                                .font(.ui(size: 8, weight: .bold))
                                .foregroundStyle(foreground)
                                .frame(width: 16, height: 16)
                                .background(
                                    RoundedRectangle(cornerRadius: max(3, style.tabCornerRadius(forHeight: 16)), style: .continuous)
                                        .fill(foreground.opacity(0.14))
                                )
                        } else if tab.isChannel {
                            Text("#")
                                .font(.ui(size: 12, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(foreground)
                        } else {
                            AvatarView(nick: tab.name, size: 15)
                        }
                    }
                    .frame(width: 16, height: 16)
                    Text(tab.name)
                        .font(.ui(size: 12, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(foreground)
                    if style.tabsShowUnreadBadges, tab.unread > 0 {
                        UnreadBadge(count: tab.unread, isHighlight: tab.unread == 1)
                    }
                }
                .padding(.horizontal, max(10, radius * 0.6 + 8))
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(isActive ? theme[ThemeKey.accent] : theme[ThemeKey.buttonSecondaryBackground])
                )
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        // As wide as the row, whatever the tabs need: at the largest text
        // sizes four tabs don't fit an iPhone's row, and made Tabs wider
        // than the screen. What doesn't fit runs under the box's edge, as
        // tabs do in a full tab bar.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme[ThemeKey.titleBarBackground])
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme[ThemeKey.settingsBorder])
        )
        .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: radius)
        .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of tabs with \(Int((style.tabRoundness * 100).rounded())) percent roundness")
        // A picture: without the trait the Mac gives it no role at all.
        .accessibilityAddTraits(.isImage)
    }
}
