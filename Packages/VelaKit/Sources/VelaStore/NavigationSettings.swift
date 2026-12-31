// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// How servers and channels are navigated.
public enum NavigationStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Compact tree (collapsible to an icon rail).
    case sidebar
    /// Vivaldi-style two-level tab stacks: servers, then the selected server's channels.
    case tabs
    /// Neither: just the conversation (Settings → Presets → Focus). The
    /// command palette and ⌘1–⌘9 switch channels. Versions before 1.5 read
    /// it as the sidebar.
    case focus
}

/// Where the tab stacks are drawn when `navigation.style` is `tabs`.
public enum TabStackPlacement: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Below the channel title strip.
    case top
    /// In the window's title bar, next to the traffic lights (the topic moves to a popover).
    case titleBar
    /// Just above the message input.
    case bottom
}

/// What shows in place of tabs in the title bar where they don't fit
/// (`tabs.titleBarFallback`): on an iPhone held upright, in a narrow window,
/// with several networks or big text.
public enum TabTitleBarFallback: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Tabs on top, under the channel title bar.
    case top
    /// Tabs at the bottom, above the message box.
    case bottom
    /// The sidebar.
    case sidebar
    /// Focus: just the conversation.
    case focus
    /// The tabs stay in the title bar at every width.
    case none
}

/// How the sidebar shows in a compact layout: on iPhone, or in an iPad
/// window too narrow for the Mac's panes (`sidebar.compactStyle`).
public enum CompactSidebarStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Hidden until you swipe right or tap the sidebar button, then over
    /// the conversation.
    case drawer
    /// Your networks' icons always at the edge, Discord-style; tapping one
    /// opens its channels beside them.
    case rail
}

/// How the sidebar shows beside the conversation on iPad, and on the
/// biggest iPhones in landscape (`sidebar.wideStyle`).
public enum WideSidebarStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// The Mac's tree of networks and their channels, collapsible to a rail
    /// (`sidebar.collapsed`).
    case tree
    /// Discord-style: your networks' icons in a rail, and one network's
    /// channels and private conversations beside it.
    case railAndChannels
}

/// How the sidebar and the member list meet the screen's edges on iPad,
/// and on the biggest iPhones in landscape (`navigation.panes`).
public enum WidePaneStyle: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// From the top of the screen to the bottom, in their own colors, as on
    /// the Mac.
    case edgeToEdge
    /// Rounded panels a little in from the screen's edges, over the
    /// window's color, as in iPadOS's own apps.
    case floating
}

/// Whether Vela turns as an iPhone does (`navigation.rotation`): Settings →
/// Layout → iPhone and Narrow Windows → Rotate. Some layouts suit a small
/// iPhone better one way round, so a person can keep Vela that way. An iPad
/// window can't lock its rotation, so iPad and the Mac ignore it.
public enum PhoneRotation: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// With the iPhone: upright, or on its side either way round, as the
    /// iPhone is held. Never upside down, as iPhone apps aren't.
    case withDevice
    /// Upright Only: upright however the iPhone is held.
    case upright
    /// Sideways Only: on its side, either way round, however the iPhone is
    /// held.
    case sideways
}

// In an extension, so the settings reference (website/scripts/generate.mjs)
// reads only the setting's own values from the enum above.
extension PhoneRotation {
    /// The ways round Vela's interface can be, as UIKit's
    /// `UIInterfaceOrientation` names them. Kept free of UIKit so the
    /// mapping is tested on the Mac and iOS alike.
    public enum Orientation: Sendable, CaseIterable, Hashable {
        case portrait
        case portraitUpsideDown
        case landscapeLeft
        case landscapeRight
    }

    /// The orientations Vela allows with this choice: on an iPhone
    /// (`onPhone`), what the choice says, within what the app's Info.plist
    /// allows an iPhone (upright and both sides); on an iPad, every one,
    /// whatever the choice.
    public func orientations(onPhone: Bool) -> Set<Orientation> {
        guard onPhone else { return Set(Orientation.allCases) }
        return switch self {
        case .withDevice: [.portrait, .landscapeLeft, .landscapeRight]
        case .upright: [.portrait]
        case .sideways: [.landscapeLeft, .landscapeRight]
        }
    }

    /// Whether the choice holds Vela one way round, so choosing it turns
    /// Vela at once if it's the other way (`UIWindowScene.requestGeometryUpdate`).
    public var locks: Bool { self != .withDevice }
}

/// What the wide layouts (the Mac's window, an iPad's) do when the sidebar,
/// a readable conversation and the member list don't all fit
/// (`navigation.whenNoRoom`): Settings → Layout → When There's No Room for
/// Both Lists. iPhone's member list is a panel, so it never applies there.
public enum WhenNoRoom: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Make Room for the Conversation: the member list starts hidden, and
    /// shown, the sidebar steps back under the conversation to a strip of
    /// icons, until a tap on it brings it back and closes the list.
    case makeRoom
    /// Keep Both Open: both lists stay, and the conversation gets narrower,
    /// as Vela did before 2.5.
    case keepBoth
}

extension WhenNoRoom {
    /// The default: Make Room on iPad, and Keep Both on the Mac, so a Mac
    /// window goes on as it was. (On iPhone it means nothing.) The settings
    /// reference shows both (website/scripts/generate.mjs).
    #if os(macOS)
    public static let deviceDefault: WhenNoRoom = .keepBoth
    #else
    public static let deviceDefault: WhenNoRoom = .makeRoom
    #endif
}

/// When the server row of the two-level tab stack is shown.
public enum ServerTabRowMode: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// Hidden when there's only one network.
    case auto
    case always
    /// Never, but with tiles, whose stack tab is in it.
    case hidden
}

// MARK: Keys

extension SettingKey where Value == NavigationStyle {
    public static var navigationStyle: SettingKey<NavigationStyle> {
        .init("navigation.style", default: .sidebar,
              summary: "Navigate servers and channels with the sidebar, with tab stacks, or with neither (focus): then the command palette and ⌘1–⌘9 switch channels.")
    }
}

extension SettingKey where Value == PhoneRotation {
    public static var navigationRotation: SettingKey<PhoneRotation> {
        .init("navigation.rotation", default: .withDevice,
              summary: "On iPhone: withDevice turns Vela as you turn the iPhone, upright or on either side; upright keeps Vela upright however you hold the iPhone; sideways keeps it on its side, either way round. iPad and the Mac ignore it.")
    }
}

extension SettingKey where Value == CompactSidebarStyle {
    public static var sidebarCompactStyle: SettingKey<CompactSidebarStyle> {
        .init("sidebar.compactStyle", default: .drawer,
              summary: "On iPhone, and in a narrow iPad window: drawer hides the sidebar until you swipe right or tap its button; rail keeps your networks' icons at the edge, and tapping one opens its channels. The Mac ignores it.")
    }
}

extension SettingKey where Value == WideSidebarStyle {
    public static var sidebarWideStyle: SettingKey<WideSidebarStyle> {
        .init("sidebar.wideStyle", default: .tree,
              summary: "On iPad, and on big iPhones in landscape: tree is the Mac's sidebar; railAndChannels keeps your networks' icons in a rail with the chosen network's channels beside it. The Mac ignores it.")
    }
}

extension SettingKey where Value == WidePaneStyle {
    public static var navigationPanes: SettingKey<WidePaneStyle> {
        .init("navigation.panes", default: .edgeToEdge,
              summary: "On iPad, and on big iPhones in landscape: edgeToEdge runs the sidebar and the member list from the top of the screen to the bottom in their own colors; floating makes them rounded panels a little in from the edges. The Mac ignores it.")
    }
}

extension SettingKey where Value == WhenNoRoom {
    public static var navigationWhenNoRoom: SettingKey<WhenNoRoom> {
        .init("navigation.whenNoRoom", default: WhenNoRoom.deviceDefault,
              summary: "On iPad and the Mac, when the sidebar, a readable conversation and the member list don't all fit in the window: makeRoom starts the member list hidden, and once you show it, the sidebar steps back to a strip of icons under the conversation until you tap it, which brings the sidebar back and hides the list; keepBoth keeps both lists open and makes the conversation narrower. A readable conversation is 300 points wide at 13-point text, and wider as the text grows. Until you set it, Vela decides by the window's size: with the Sidebar layout, the sidebar steps back to its rail while the member list shows in a Medium window (and a Narrow one on the Mac), and in a Wide one it's makeRoom on iPad and keepBoth on the Mac. Once you set it, it holds at every size; Reset Setting hands it back to Vela. iPhone, whose member list slides over the conversation, ignores it.")
    }
}

extension SettingKey where Value == TabStackPlacement {
    public static var tabsPlacement: SettingKey<TabStackPlacement> {
        .init("tabs.placement", default: .top,
              summary: "Where tab stacks appear: top (below the title strip), titleBar or bottom (above the input).")
    }
}

extension SettingKey where Value == TabTitleBarFallback {
    public static var tabsTitleBarFallback: SettingKey<TabTitleBarFallback> {
        .init("tabs.titleBarFallback", default: .top,
              summary: "With tabs in the title bar, what shows where fewer than three channel tabs fit beside the networks (an iPhone held upright, a narrow window): top, bottom, sidebar, focus, or none to keep the tabs in the title bar. The title bar's tabs come back once four fit.")
    }
}

extension SettingKey where Value == ServerTabRowMode {
    public static var tabsServerRow: SettingKey<ServerTabRowMode> {
        .init("tabs.serverRow", default: .auto,
              summary: "Show the server tab row always, only when connected to more than one network (auto), or not at all (hidden): then the keyboard, the menus and the command palette switch networks. With tiles, it always shows.")
    }
}

extension SettingKey where Value == Double {
    public static var tabsRoundness: SettingKey<Double> {
        .init("tabs.roundness", default: 0.35,
              summary: "Tab corner roundness from 0 (square) to 1 (pill).")
    }
    public static var tabsHeight: SettingKey<Double> {
        .init("tabs.height", default: 28, summary: "Tab height in points.")
    }
    public static var tabsTopicOpacity: SettingKey<Double> {
        .init("tabs.topicOpacity", default: 0.65,
              summary: "With tabs in the title bar, how solid the topic floating over the messages is, from 0 (clear) to 1 (solid). Reduce Transparency and Increase Contrast make it solid.")
    }
    public static var tabsTopicBlur: SettingKey<Double> {
        .init("tabs.topicBlur", default: 0.5,
              summary: "With tabs in the title bar, how much the messages behind the floating topic are blurred, from 0 (not at all) to 1.")
    }
}

extension SettingKey where Value == Bool {
    public static var tabsShowUnreadBadges: SettingKey<Bool> {
        .init("tabs.showUnreadBadges", default: true, summary: "Show unread counts on tabs.")
    }
    public static var tabsShowTopic: SettingKey<Bool> {
        .init("tabs.showTopic", default: true,
              summary: "With tabs in the title bar, show the channel's topic floating over the top of the messages. It slides away while you read older messages. Off, the topic is behind the title bar's info button.")
    }
    public static var tabsShowCloseButtons: SettingKey<Bool> {
        .init("tabs.showCloseButtons", default: true, summary: "Turn the # or avatar at the start of a channel or query tab into a close button while the pointer is on it.")
    }
    public static var navigationHidePrefixWhenCut: SettingKey<Bool> {
        .init("navigation.hidePrefixWhenCut", default: true,
              summary: "Hide a channel's # (or the picture before a private chat) in the sidebar and on tabs when its name wouldn't fit otherwise, so more of the name shows. Channels on one network whose names differ only in their #s, like #linux and ##linux, always keep them.")
    }
    public static var navigationPanelButtons: SettingKey<Bool> {
        .init("navigation.panelButtons", default: true,
              summary: "On iPhone, and in a narrow iPad window: show the buttons that open the sidebar and the member list. Off, swipe right for the sidebar and left for the members. The Mac ignores it.")
    }
    public static var chatMonospace: SettingKey<Bool> {
        .init("chat.monospace", default: false,
              summary: "Render chat text in chat.monospaceFontFamily, like a terminal client.")
    }
}

/// Keys added for navigation and presets, for `SettingsCatalog`.
enum NavigationSettingsCatalog {
    static var descriptors: [SettingDescriptor] {
        [
            SettingKey.navigationStyle.descriptor,
            SettingKey.navigationRotation.descriptor,
            SettingKey.sidebarCompactStyle.descriptor,
            SettingKey.sidebarWideStyle.descriptor,
            SettingKey.navigationPanes.descriptor,
            SettingKey.navigationPanelButtons.descriptor,
            SettingKey.navigationWhenNoRoom.descriptor,
            SettingKey.navigationHidePrefixWhenCut.descriptor,
            SettingKey.tabsPlacement.descriptor,
            SettingKey.tabsTitleBarFallback.descriptor,
            SettingKey.tabsShowTopic.descriptor,
            SettingKey.tabsTopicOpacity.descriptor,
            SettingKey.tabsTopicBlur.descriptor,
            SettingKey.tabsServerRow.descriptor,
            SettingKey.tabsRoundness.descriptor,
            SettingKey.tabsHeight.descriptor,
            SettingKey.tabsShowUnreadBadges.descriptor,
            SettingKey.tabsShowCloseButtons.descriptor,
            SettingKey.chatMonospace.descriptor,
        ]
    }
}

// MARK: Presets

/// A whole-window setup from Vela 1.0–1.4: navigation, message layout,
/// density, media and how unread messages show, in one bundle.
///
/// Settings → Presets no longer offers these: since Vela 1.5 it chooses a
/// window layout, a message style and a density independently
/// (``PresetAxis``, ``PresetChoice``). They're kept for `--preset` in demo
/// mode (screenshots, the scroll benchmark), for tests that want a whole
/// setup, and so migrations can recognize setups they made. They never
/// change the theme.
public struct SettingsPreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let systemImage: String
    public let values: [String: JSONValue]

    public init(id: String, name: String, summary: String, systemImage: String, values: [String: JSONValue]) {
        self.id = id
        self.name = name
        self.summary = summary
        self.systemImage = systemImage
        self.values = values
    }

    public static let classic = SettingsPreset(
        id: "classic",
        name: "Classic IRC",
        summary: "Sidebar tree, one-line messages in a monospace font, dense spacing and compact link titles. Channels open at the newest messages, with no New line. Feels like Textual or irssi.",
        systemImage: "terminal",
        values: [
            "navigation.style": "sidebar",
            "chat.layout": "classic",
            "chat.monospace": true,
            "chat.fontSize": 12,
            "chat.lineSpacing": 1,
            "chat.messageSpacing": 2,
            "chat.showAvatars": false,
            "chat.showJoinPart": "show",
            "chat.openAt": "newest",
            "chat.showUnreadMarker": false,
            "chat.showTimestamps": true,
            "sidebar.rowHeight": 20,
            "sidebar.fontSize": 12,
            "memberList.visible": true,
            "media.linkPreviewSize": "minimal",
            "media.videos": "compact",
            "media.imageSize": "thumbnail",
        ]
    )

    public static let modern = SettingsPreset(
        id: "modern",
        name: "Modern Chat",
        summary: "Vela's defaults: sidebar, grouped messages (one name header per run of messages), link previews with thumbnails and inline video players.",
        systemImage: "bubble.left.and.text.bubble.right",
        values: [
            "navigation.style": "sidebar",
            "chat.layout": "grouped",
            "chat.monospace": false,
            "chat.fontSize": 13,
            "chat.lineSpacing": 3,
            "chat.messageSpacing": 10,
            "chat.showAvatars": false,
            "chat.showJoinPart": "collapse",
            "chat.openAt": "firstUnread",
            "chat.showUnreadMarker": true,
            "chat.showTimestamps": true,
            "sidebar.rowHeight": 22,
            "sidebar.fontSize": 12,
            "memberList.visible": true,
            "media.linkPreviewSize": "standard",
            "media.videos": "player",
            "media.imageSize": "full",
        ]
    )

    public static let tabbed = SettingsPreset(
        id: "tabbed",
        name: "Tabbed",
        summary: "Vivaldi-style tab stacks instead of a sidebar, grouped messages and rounded tabs. Great for one network and a few channels.",
        systemImage: "rectangle.stack",
        values: [
            "navigation.style": "tabs",
            "tabs.placement": "top",
            "tabs.roundness": 0.5,
            "tabs.serverRow": "auto",
            "chat.layout": "grouped",
            "chat.monospace": false,
            "chat.fontSize": 13,
            "chat.lineSpacing": 2,
            "chat.messageSpacing": 8,
            "chat.showAvatars": false,
            "chat.showJoinPart": "collapse",
            "chat.openAt": "firstUnread",
            "chat.showUnreadMarker": true,
            "memberList.visible": false,
            "media.linkPreviewSize": "standard",
            "media.videos": "player",
            "media.imageSize": "full",
        ]
    )

    public static let focus = SettingsPreset(
        id: "focus",
        name: "Focus",
        summary: "Pill tabs in the title bar, the Columns layout, no avatars or join/part noise, member list hidden, one-line link previews and small images. Maximum text, minimum chrome.",
        systemImage: "text.alignleft",
        values: [
            "navigation.style": "tabs",
            "tabs.placement": "titleBar",
            "tabs.roundness": 1,
            "tabs.serverRow": "auto",
            "chat.layout": "columns",
            "chat.monospace": false,
            "chat.fontSize": 13,
            "chat.lineSpacing": 2,
            "chat.messageSpacing": 3,
            "chat.showAvatars": false,
            "chat.showJoinPart": "hide",
            "chat.openAt": "firstUnread",
            "chat.showUnreadMarker": true,
            "memberList.visible": false,
            "media.linkPreviewSize": "minimal",
            "media.videos": "player",
            "media.imageSize": "thumbnail",
        ]
    )

    public static let all: [SettingsPreset] = [.classic, .modern, .tabbed, .focus]
}

extension SettingsStore {
    /// Writes every key of `preset` (demo mode's `--preset`, tests).
    public func apply(_ preset: SettingsPreset) {
        setValues(preset.values.mapValues { Optional($0) })
    }

    /// The preset whose values all match the current settings (defaults
    /// count), or nil when the configuration is custom.
    public func matchingPreset() -> SettingsPreset? {
        SettingsPreset.all.first { preset in
            SettingsPreset.valuesMatch(preset.values) {
                self.value(forKey: $0) ?? SettingsCatalog.descriptor(forKey: $0)?.defaultValue
            }
        }
    }
}

extension SettingsPreset {
    /// Whether every key in `presetValues` resolves to its value, where
    /// `resolve` gives the stored value or the default. Numbers compare
    /// loosely, so a stored `12.0` matches a preset's `12`.
    static func valuesMatch(_ presetValues: [String: JSONValue], resolving resolve: (String) -> JSONValue?) -> Bool {
        presetValues.allSatisfy { key, value in
            let current = resolve(key)
            if case .number(let a) = current, case .number(let b) = value { return abs(a - b) < 0.0001 }
            return current == value
        }
    }
}
