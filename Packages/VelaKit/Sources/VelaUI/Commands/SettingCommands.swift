// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation
import VelaStore

extension VelaCommandCatalog {
    /// Every setting that's a switch or a choice, set from the palette:
    /// "Messages: Large Emoji" turns on or off (checked while on), and
    /// "Messages: Clock Format…" lists its values with the one in effect checked.
    /// Settings with commands of their own (`SettingCommands.covered`)
    /// aren't repeated.
    var settingCommands: [VelaCommand] {
        // As the Updates and iCloud commands are: only in a build that
        // updates itself, and one with Vela's iCloud container.
        var unavailable: Set<String> = []
        if context.updates?.isAvailable != true { unavailable.insert("updates") }
        let sync = context.app.cloudSync
        if sync == nil || sync?.isAvailable == false || sync?.state == .notInThisBuild { unavailable.insert("sync") }
        return Self.settingCommands(settings: context.app.settings, uiState: context.uiState, unavailable: unavailable)
    }

    /// Static so tests can build them from a bare settings store.
    /// `unavailable` holds key prefixes ("updates") this build can't use.
    static func settingCommands(settings: SettingsStore, uiState: UIState, unavailable: Set<String> = []) -> [VelaCommand] {
        SettingsCatalog.all.compactMap { descriptor in
            guard SettingCommands.offers(descriptor.key), !unavailable.contains(descriptor.category),
                  let kind = SettingCommands.Kind(descriptor)
            else { return nil }
            return settingCommand(descriptor, kind: kind, settings: settings, uiState: uiState)
        }
    }

    /// "Messages: Hidden Words…": Settings → Messages at its Hidden Words
    /// (`chat.hiddenWords`), a list the palette can't set itself. Says how
    /// many there are.
    var hiddenWordsCommand: VelaCommand {
        let context = context
        return Self.hiddenWordsCommand(count: context.app.settings[.chatHiddenWords].count) {
            context.uiState.settingsSectionReveal = .hiddenWords
            context.uiState.settingsEditor.requestedPane = .messages
            context.openSettings()
        }
    }

    /// Static, so tests can build it.
    static func hiddenWordsCommand(count: Int, show: @escaping () -> Void) -> VelaCommand {
        VelaCommand(
            id: "setting.chat.hiddenWords", category: .settings, categoryTitle: SettingsCategory.chat.title,
            title: SettingCommands.titles["chat.hiddenWords"] ?? "Hidden Words…",
            summary: SettingCommands.summaries["chat.hiddenWords"],
            keywords: ["chat.hiddenWords", "hide", "filter", "word filter", "block words", "mute words", "spam", "profanity", "setting"],
            detail: count == 0 ? nil : count.formatted()
        ) {
            show()
        }
    }

    private static func settingCommand(_ descriptor: SettingDescriptor, kind: SettingCommands.Kind, settings: SettingsStore, uiState: UIState) -> VelaCommand {
        let key = descriptor.key
        let current = SettingCommands.current(of: descriptor, in: settings)
        let title = SettingCommands.titles[key] ?? descriptor.name
        let group = descriptor.settingsCategory?.title ?? descriptor.groupTitle
        let keywords = [key, descriptor.groupTitle.lowercased(), "setting"]
        switch kind {
        case .toggle:
            let isOn = current?.boolValue ?? false
            return VelaCommand(
                id: "setting.\(key)", category: .settings, categoryTitle: group, title: title,
                summary: SettingCommands.summaries[key], keywords: keywords, isChecked: isOn
            ) { settings.setValue(.bool(!isOn), forKey: key) }
        case .choice(let choices):
            let chosen = choices.first { $0.value == current }
            return VelaCommand(
                id: "setting.\(key)", category: .settings, categoryTitle: group, title: "\(title)…",
                summary: SettingCommands.summaries[key],
                keywords: keywords + choices.map { $0.title.lowercased() },
                detail: chosen?.title
            ) {
                let items = choices.map { choice in
                    PaletteAction(id: "setting.\(key).\(choice.id)", title: choice.title, isChecked: choice.value == current) {
                        settings.setValue(choice.value, forKey: key)
                    }
                }
                uiState.commandPalette = .actions(PaletteActions(title: title, items: items, returnsFocusTo: .messageBox))
            }
        }
    }
}

/// Which settings the palette sets, and what it calls them.
enum SettingCommands {
    /// What the palette ticks for `descriptor`: what's set, or else its
    /// default, except for a setting Vela decides until it's set, which
    /// ticks nothing until someone chooses (`decidesUntilSet`).
    static func current(of descriptor: SettingDescriptor, in settings: SettingsStore) -> JSONValue? {
        if let value = settings.value(forKey: descriptor.key) { return value }
        // Not a ternary: JSONValue takes `nil` as a literal, so one would
        // give `.null` rather than no value.
        if decidesUntilSet(descriptor.key, settings: settings) { return nil }
        return descriptor.defaultValue
    }

    /// Settings Vela decides by itself until someone sets them, so their
    /// default isn't what the window does: `navigation.whenNoRoom`, while
    /// the layouts fit the window (a Medium window's sidebar steps back to
    /// its rail until it's set, `PaneDefaults.pick`). With Fit layouts to
    /// the window off, its default is what the window does, as in 2.6.
    static func decidesUntilSet(_ key: String, settings: SettingsStore) -> Bool {
        key == "navigation.whenNoRoom" && WindowSizeFeature.fits(in: settings)
    }

    /// A switch, or a choice of values (each with its title).
    enum Kind {
        case toggle
        case choice([Choice])

        init?(_ descriptor: SettingDescriptor) {
            if descriptor.followsSystem {
                self = .choice([
                    Choice(id: "system", title: SettingCommands.systemTitle, value: .string("system")),
                    Choice(id: "on", title: "On", value: .bool(true)),
                    Choice(id: "off", title: "Off", value: .bool(false)),
                ])
            } else if let values = descriptor.enumValues, !values.isEmpty {
                self = .choice(values.map { raw in
                    Choice(id: raw, title: SettingCommands.choiceTitles[raw] ?? Self.titleCase(SettingsMetadata.enumLabel(raw)), value: .string(raw))
                })
            } else if descriptor.schema.objectValue?["type"]?.stringValue == "boolean" {
                self = .toggle
            } else {
                return nil
            }
        }

        /// "Mentions and highlight words" → "Mentions and Highlight Words".
        static func titleCase(_ label: String) -> String {
            let minor: Set<String> = ["a", "an", "and", "as", "at", "by", "for", "in", "of", "on", "or", "the", "to", "via"]
            return label.split(separator: " ", omittingEmptySubsequences: false).enumerated().map { index, word in
                let text = String(word)
                guard index == 0 || !minor.contains(text), let first = text.first, first.isLowercase else { return text }
                return first.uppercased() + text.dropFirst()
            }.joined(separator: " ")
        }
    }

    struct Choice {
        let id: String
        let title: String
        let value: JSONValue
    }

    /// The first choice of a setting that follows the system's.
    static var systemTitle: String {
        #if os(macOS)
        "Same as macOS"
        #else
        "Same as \(DeviceWords.system)"
        #endif
    }

    /// Whether the palette offers `key` on this device.
    static func offers(_ key: String) -> Bool {
        guard !covered.contains(key), !excluded.contains(key), summaries[key] != nil else { return false }
        #if os(macOS)
        return !touchOnly.contains(key) && !padOnly.contains(key) && !phoneOnly.contains(key)
        #else
        // Not on iPhone: what a Mac and an iPad have of their own.
        if macAndPad.contains(key), !PaneDefaults.decidesByWidth { return false }
        // Not on iPad: what only an iPhone has.
        if phoneOnly.contains(key), !Platform.isPhone { return false }
        return !macOnly.contains(key)
        #endif
    }

    /// Switches and choices with commands of their own elsewhere in the
    /// catalog (View, Chat, Media, Typing, Dock…), or that a preset sets;
    /// and lists that open where they're edited ("Hidden Words…",
    /// ``VelaCommandCatalog/hiddenWordsCommand``).
    static let covered: Set<String> = [
        "chat.hiddenWords",
        "appearance.switching", "appearance.increaseContrast", "appearance.messageBoxBorder", "appearance.appIcon",
        "appearance.celebrateHolidays",
        "chat.layout", "chat.showJoinPart", "chat.openAt", "chat.showUnreadMarker",
        "chat.timestampPosition.classic", "chat.timestampPosition.grouped", "chat.timestampPosition.columns",
        "chat.showTimestamps", "chat.colorNicks", "chat.colorNicksInText", "chat.showAvatars", "chat.renderFormatting",
        "chat.monospace", "navigation.style", "tabs.placement", "tabs.serverRow",
        "sidebar.collapsed", "memberList.visible",
        "media.autoLoad", "media.showLinkCards", "media.filterAdultSites", "media.blurImages",
        "media.linkPreviewSize", "media.videos", "media.imageSize",
        "input.writingTools", "input.smartPunctuation", "input.autocorrect", "input.textReplacements",
        "input.spellCheck", "input.grammarCheck",
        "dock.showBadge", "activity.showButton", "history.save", "logging.enabled", "updates.channel",
        "sync.enabled",
    ]

    /// Switches and choices left out of the palette on purpose, each with
    /// why.
    static let excluded: Set<String> = []

    /// Settings that only mean something on the Mac. The settings reference
    /// on velairc.app marks them "Mac" (website/scripts/generate.mjs).
    static let macOnly: Set<String> = [
        // The Dock: iPhone and iPad have only the app icon's badge, always a
        // number (dock.showBadge and dock.badgeCounts drive it, so they stay).
        "dock.badgeStyle", "dock.showOffline", "dock.bounce", "dock.bounceFor",
        // Only a Mac can show channels for adults (Settings → Networks).
        "discover.showAdultChannels",
        // Only the Mac's direct download updates itself; iPhone and iPad use the App Store.
        "updates.checkAutomatically", "updates.installAutomatically", "updates.channel",
        // UIKit's text view has no grammar checking, and the iOS keyboard
        // applies text replacements itself, whatever this says.
        "input.grammarCheck", "input.textReplacements",
    ]

    /// Settings that only mean something on iPhone and iPad. The settings
    /// reference marks them "iPhone & iPad".
    static let touchOnly: Set<String> = [
        "sidebar.compactStyle", "sidebar.wideStyle", "navigation.panes", "navigation.panelButtons",
        "sidebar.touchRowHeight",
        // A Mac isn't suspended: it disconnects when it sleeps.
        "connection.keepOpenInBackground",
    ]

    /// Settings that only mean something on iPad. The settings reference
    /// marks them "iPad". They're numbers, which the palette doesn't offer,
    /// so iPhone never lists them either. None at the moment:
    /// `sidebar.touchRowHeight` is iPhone's too since 2.5.
    static let padOnly: Set<String> = [
    ]

    /// Settings that only mean something on iPhone. The settings reference
    /// marks them "iPhone".
    static let phoneOnly: Set<String> = [
        // An iPad window can't lock its rotation.
        "navigation.rotation",
    ]

    /// Settings that mean something on the Mac and iPad, not on iPhone,
    /// whose member list is a panel. The settings reference marks them
    /// "Mac & iPad".
    static let macAndPad: Set<String> = [
        "navigation.whenNoRoom",
    ]

    /// Palette titles where the setting's name doesn't read well as a
    /// command (the settings editor's name otherwise).
    static let titles: [String: String] = [
        "chat.clock": "Clock Format",
        "chat.customFormat": "Custom Message Format",
        "chat.timestampSeconds": "Show Seconds in Timestamps",
        "chat.nickColorSource": "Nick Color Shades",
        "chat.hiddenWords": "Hidden Words…",
        "sidebar.showUnreadCounts": "Show Unread Counts in the Sidebar",
        "media.browserFallback": "Load Previews That Need a Browser",
        "media.restrictToAllowed": "Previews Only from Listed Sites",
        "notifications.highlights": "Mentions and Highlight Words",
        "dock.badgeStyle": "Dock Badge Style",
        "dock.showOffline": "Offline Mark on the Dock Icon",
        "dock.bounce": "Bounce the Dock Icon",
        "connection.autoReconnect": "Reconnect Automatically",
        "connection.keepOpenInBackground": "Keep Connections Open in the Background",
        "channels.confirmLeave": "Ask Before Leaving a Channel",
        "channels.confirmRemove": "Ask Before Removing a Channel",
        "channels.bouncerCloseRemoves": "Closing a Channel Removes It from the Bouncer",
        "discover.otherNetworks": "Search Other Networks via erkstats.info",
        "discover.showAdultChannels": "Show Channels for Adults",
        "logging.includeEvents": "Log Channel Events",
        "logging.includeServer": "Log Server Messages",
        "intelligence.catchUp": "Offer Catch Me Up",
        "intelligence.recap": "Offer Recap",
        "tabs.showUnreadBadges": "Show Unread Counts on Tabs",
        "tabs.showCloseButtons": "Show Close Buttons on Tabs",
        "tabs.showTopic": "Show the Topic Over the Messages",
        "navigation.hidePrefixWhenCut": "Hide the # When a Name Doesn't Fit",
    ]

    /// Titles for values that read better than their labels.
    static let choiceTitles: [String: String] = [
        // chat.clock (the other "system" values are covered)
        "system": systemTitle,
        "12h": "12-Hour",
        "24h": "24-Hour",
        // chat.nickColorSource
        "theme": "Theme's Colors Only",
        "themeAndShades": "Theme's Colors and Shades",
        // sidebar.compactStyle, as Settings → Layout calls it
        "drawer": "Hidden",
        // navigation.rotation ("iPhone" keeps its small i)
        "withDevice": "With the iPhone",
        // chat.layoutBySize.*, as Settings → Messages names the style
        // (chat.layout itself has the Message Style commands)
        "grouped": "Modern",
    ]

    /// The palette's sentence for each setting it offers (see
    /// `VelaCommand.summary`). A switch or choice without one isn't
    /// offered, and `CommandSummaryTests` lists it.
    static let summaries: [String: String] = [
        "accessibility.reduceMotion": "Calms Vela's motion: no slides or fades, and GIFs wait to be played",
        "accessibility.differentiateWithoutColor": "Shows unread, mentions and status with shapes as well as color",
        "accessibility.underlineLinks": "Underlines links in messages so they don't rely on color alone",
        "accessibility.colorBlindNickColors": "Colors nicks from a palette made for color blindness",
        "accessibility.announceMentions": "Has VoiceOver speak new mentions in the conversations on screen",
        "chat.clock": "Chooses a 12-hour or 24-hour clock for message times",
        "chat.customFormat": "Chooses the format the Custom message style draws each message in",
        "chat.timestampSeconds": "Adds seconds to the time next to each message",
        "chat.nickColorSource": "Chooses whether people who share a name color get shades of it",
        "chat.largeEmoji": "Shows a bigger emoji when a message is only emoji",
        "chat.hiddenWords": "Hides messages that say a word or phrase you choose",
        "sidebar.showUnreadCounts": "Shows how many unread messages each channel has in the sidebar",
        "media.browserFallback": "Loads previews from sites that only show their page to a browser",
        "media.restrictToAllowed": "Shows previews only from sites your site rules allow",
        "gifs.enabled": "Adds a GIFs tab to the emoji picker to search and send GIFs",
        "gifs.provider": "Chooses whether GIF search uses KLIPY or GIPHY",
        "gifs.rating": "Chooses the most explicit GIFs search shows, from G to R",
        "gifs.animatePreviews": "Plays GIFs in the picker instead of showing still images",
        "notifications.highlights": "Notifies you when someone mentions you or a highlight word",
        "notifications.privateMessages": "Notifies you about every message in a private conversation",
        "notifications.sound": "Plays a sound with each notification",
        "dock.badgeStyle": "Chooses how the Dock badge shows its count: a number or a dot",
        "dock.showOffline": "Marks the Dock icon while a network is unexpectedly offline",
        "dock.bounce": "Chooses if and how long the Dock icon bounces for new messages",
        "highlight.replies": "Counts replies to your messages as mentions of you",
        "activity.keepRead": "Chooses how long mentions you've read stay in Activity",
        "activity.keepUnread": "Chooses how long mentions you haven't read stay in Activity",
        "input.showSendButton": "Shows a send button at the end of the message box",
        "input.sendTypingIndicators": "Tells people in a conversation when you're typing",
        "input.showTypingIndicators": "Shows when others in a conversation are typing",
        "connection.autoReconnect": "Reconnects on its own when a network's connection drops",
        "connection.keepOpenInBackground": "Keeps networks connected in the background instead of quitting them",
        "channels.confirmLeave": "Asks before you leave a channel",
        "channels.confirmRemove": "Asks before you remove a channel from your list",
        "channels.bouncerCloseRemoves": "Removes a channel from your bouncer too when you close its tab",
        "discover.otherNetworks": "Lets Find Channels search other networks through erkstats.info",
        "discover.showAdultChannels": "Shows channels for adults in Discover and Find Channels",
        "moderation.banMask": "Chooses whether bans match someone's host, user name or nick",
        "logging.includeEvents": "Adds joins, leaves, name changes and topic changes to chat logs",
        "logging.includeServer": "Logs each network's server messages in a file of their own",
        "intelligence.catchUp": "Offers a summary of what you missed in a busy channel",
        "intelligence.recap": "Offers reports of what was said in a channel, network or everywhere",
        "intelligence.privateCloudCompute": "Sends long catch-ups to Apple's Private Cloud Compute, encrypted",
        "intelligence.spotlightChannels": "Lists your channels and conversations in Spotlight",
        "intelligence.spotlightMessages": "Lets Spotlight search your saved messages",
        "updates.checkAutomatically": "Checks velairc.app for a new version of Vela once a day",
        "updates.installAutomatically": "Installs new versions when you quit Vela, without asking",
        "navigation.rotation": "Keeps Vela upright or sideways however you hold your iPhone",
        "sidebar.compactStyle": "Chooses how the sidebar shows on iPhone and in narrow windows",
        "sidebar.wideStyle": "Chooses how the sidebar shows beside the conversation on iPad",
        "navigation.panes": "Chooses whether the sidebar and member list float on iPad",
        "navigation.panelButtons": "Shows buttons that open the sidebar and the member list",
        "navigation.whenNoRoom": "Chooses whether the sidebar steps back when both lists don't fit",
        "navigation.hidePrefixWhenCut": "Lets a long name take the room of its # in the sidebar and on tabs",
        "tabs.showUnreadBadges": "Shows unread and mention counts on tabs",
        "tabs.showCloseButtons": "Turns a tab's icon into a close button when you point at it",
        "tabs.showTopic": "Floats the channel's topic over the messages with tabs in the title bar",
        "tabs.titleBarFallback": "Chooses what shows where tabs in the title bar don't fit",
        // Tiling's, listed only while it's on (TileSettings.swift).
        "navigation.activeTile": "Chooses how the tile you're typing into stands out",
        "navigation.restoreTiles": "Reopens the tiles you had when Vela last quit on this device",
        "navigation.tileDividerDrag": "Moves the tiles as you drag a divider, or shows a line where it goes",
        "navigation.animateOtherTiles": "Lets the tiles you aren't typing into move, like the typing dots",
        "navigation.playMediaInOtherTiles": "Plays GIFs and videos in the tiles you aren't typing into",
        "sync.networks": "Shares your networks and their channels through iCloud",
        "sync.passwords": "Shares passwords and AI keys through iCloud Keychain, encrypted",
        "sync.themes": "Shares the themes in your Themes folder through iCloud",
        // The window sizes' (WindowSizeSettings.swift): Settings → Messages
        // and Settings → Layout, By Window Size.
        "navigation.fitToWindowSize": "Fits the message style and the sidebar to each window's size",
        "chat.layoutBySize.narrow": "Chooses the message style in narrow windows and tiles",
        "chat.layoutBySize.medium": "Chooses the message style in medium-width windows and tiles",
        "chat.layoutBySize.wide": "Chooses the message style in wide windows and tiles",
        "chat.layoutBySize.short": "Chooses the message style in short windows and tiles",
        "chat.densityBySize.short": "Chooses the spacing between messages in short windows and tiles",
        "navigation.layoutBySize.narrow": "Chooses the window layout in narrow windows",
        "navigation.layoutBySize.medium": "Chooses the window layout in medium-width windows",
        "navigation.layoutBySize.wide": "Chooses the window layout in wide windows",
        "navigation.layoutBySize.short": "Chooses the window layout in short windows",
    ]
}
