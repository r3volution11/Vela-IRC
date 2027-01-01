// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// Launch arguments for demo mode, handy for screenshots and UI work:
///
///     Vela --demo --theme "Lighter" --preset tabbed --set chat.layout=classic --set tabs.roundness=1
///     Vela --demo --layout focus --message-style columns --density compact
///     Vela --demo --themes-dir ~/Desktop/MyThemes --theme "Harbor"
///
/// `--layout`, `--message-style` and `--density` pick a choice of Settings →
/// Presets by id (`PresetChoice`); `--preset` applies one of Vela 1.0–1.4's
/// whole setups (`SettingsPreset`).
///
/// `--set` values are parsed as JSON when possible (numbers, booleans,
/// arrays), otherwise used as strings.
///
/// `--palette buffers` or `--palette commands` opens the command palette.
///
/// `--topic <id>` starts the welcome screen (`--no-networks`) or Discover
/// (`--discover`) on one of Discover's topics (`programming`, `linux`…,
/// `DiscoveryTopic.all`). `--quick-connect <channel>` opens Quick Connect
/// for one of the demo's channels across IRC ("##programming", or
/// "OFTC/#tor"; `DemoChannelSearch`), over the welcome screen or Discover;
/// in a Mac snapshot it's drawn on its own, and `--quick-connect-phase
/// connecting|joining|nick-in-use|registered-only|cannot-connect` shows
/// it at that step. Connect and Join never connects in demo mode: it adds
/// the demo's network and opens the channel.
///
/// On iPhone and iPad, `--panel sidebar` or `--panel members` opens that
/// panel over the conversation, `--settings-pane <id>` opens Settings
/// (`--settings-scroll <points>` scrolls its pane down, as on the Mac),
/// `--tab-overview` the tabs' overview and `--add-network` the network
/// editor. `--recap` opens the open conversation's Recap sheet, as its
/// log; `--recap-place network`, `--recap-span 240` and `--recap-output
/// summary` change it as they do a Mac snapshot's (`SnapshotSupport`).
/// With `--settings-pane aiProviders`, `--add-provider` opens the
/// sheet that adds an AI provider (on the Mac too), and `--ai-providers`
/// lists demo providers there and in AI Privacy (`DemoProviders`: OpenAI,
/// Anthropic, Google Gemini and a server, never online; on the Mac,
/// Ollama and LM Studio found running). `--settings-section
/// <id>` scrolls that pane to a section, or to a theme card on Appearance
/// (`vela-day`), for the site's videos.
///
/// `--setup-guide nick|theme|layout|text|sidebar` opens Set Up Vela on that
/// page, nick as the first launch has it (`--nick-filled` fills Choose a
/// Nickname in, `--nick-advanced` opens its Advanced, `--nick-focus` puts
/// the keyboard up); `--nick-taken` has Libera.Chat ask for another
/// nickname; `--welcome-search rust` starts the welcome screen's search
/// typed (the field focused, the keyboard up); and `--setup-guide-offer`
/// shows the offer to Vela 1 upgraders (`SetupGuideDemo`). The main
/// window's other card (`NoticeDemo`): `--history-kept` the message
/// history's, as after an upgrade that kept it.
///
/// Demo mode skips the Community Terms of App Store builds;
/// `--community-terms` shows them (Agree isn't remembered). On the Mac,
/// `--edition app-store` runs the demo as the Mac App Store edition (no
/// Updates, the Alfred workflow as a download), and `--edition direct` as
/// the direct download (`AppEdition.demoOverride(in:)`).
///
/// `--whats-new` opens What's New (a Mac snapshot draws its window, 560 ×
/// 640 unless `--size` is given), with `--whats-new-frame
/// poster|<seconds>` showing a still in place of each headline's clip
/// (`WhatsNewHeadlineStill`). `--settings-scroll <points>` scrolls it
/// down, as it does a Settings pane.
///
/// `--demo-clock 9:41` dates the demo as if it's 9:41 today (24-hour,
/// `21:05` for 9:05 PM), whatever the real time: its messages, and the
/// times Activity, Recap and the rest show against now (`DemoClock`). For
/// screenshots and videos whose status bar is fixed at 9:41.
///
/// `--demo-moon-today` holds the moon GIF in #vela on the frame for the
/// real Moon's phase on the demo's date (today, at `--demo-clock`'s time
/// if given), so every still shows the same Moon, and the right one
/// (`DemoMoon`). Without it the GIF plays, as clips need. It takes no
/// value, so `apply(_:to:)` passes over it with the other flags.
/// `--demo-moon-date 2026-12-31` holds that day's Moon instead, at the
/// demo's time of day, so stills retaken later match ones taken that day.
///
/// `--holiday-date 2026-12-20` shows that day's holiday touches (December's
/// snow, and Santa until the 25th), whatever the date (in Debug builds
/// without `--demo` too). `--snow-time <seconds>` sets where the snowfall
/// starts and the still a snapshot shows (`SnowOptions`); a Debug snapshot
/// with `--snow-frames <folder>` draws a clip's frames into it. `--santa
/// now` flies Santa a second after the scene appears, on any date (`--santa
/// loop`, again and again). `--santa-still small|none` is what Reduce
/// Motion shows, and `--santa-canvas` draws his whole flight frame by
/// frame, to compare its cost (`SantaOptions`).
///
/// `--demo-busy` fills the demo with more than fits: Libera.Chat, open on
/// #vela as ever, has 32 channels (some with long names) and four private
/// conversations, and three more networks follow Ergo Testnet (six in
/// all), with unread lines and mentions spread across them
/// (`DemoContent.populateBusy(libera:)`). With `--layout tabsOnTop`, the
/// tab row runs past the window on every device, for tests of rows that
/// scroll. On its own, without `--demo`, it does nothing.
///
/// Demo mode never reads or writes the real Themes folder: it gets a fresh
/// temporary one, empty unless `--themes-dir <folder>` copies that folder's
/// theme files in (the folder itself is left alone).
///
/// `--window-sizes off` lays Vela out as 2.6 did, whatever the window's
/// size (`WindowSizeFeature`, on since 2.7), and `--window-size
/// narrow,short` holds every size at one (`forcedWindowSize(from:)`).
///
/// Not demo mode's, but often given with it: `--show-touches` (Vela Dev
/// only, demo or not) draws touches, clicks and the keys pressed over the
/// windows, for recordings (`ShowTouches`). It takes no value, so
/// `apply(_:to:)` passes over it with the other flags; it isn't named here
/// in code, which would put it in release builds.
enum DemoArguments {
    /// A new, isolated themes folder for a demo run: a temporary folder
    /// holding a copy of the theme files in `--themes-dir`, if given and
    /// readable. Never `AppPaths.themesDirectory`.
    static func themesDirectory(for arguments: [String], fileManager: FileManager = .default) -> URL {
        // Removed when the demo quits (DemoScratch), or swept by a later run.
        let directory = DemoScratch.makeDirectory(prefix: "VelaDemo-Themes-", in: fileManager.temporaryDirectory)
        guard let index = arguments.firstIndex(of: "--themes-dir"), arguments.indices.contains(index + 1) else {
            return directory
        }
        let path = (arguments[index + 1] as NSString).expandingTildeInPath
        let source = URL(fileURLWithPath: path, isDirectory: true)
        let files = ThemeLoader.themeFiles(in: source)
        if files.isEmpty {
            FileHandle.standardError.write(Data("demo: no theme files found in \(source.path) (the app is sandboxed: put them in its container, e.g. ~/Library/Containers/<bundle id>/Data/tmp)\n".utf8))
        }
        for file in files {
            try? fileManager.copyItem(at: file, to: directory.appendingPathComponent(file.lastPathComponent))
        }
        return directory
    }

    @MainActor
    static func apply(_ arguments: [String], to settings: SettingsStore) {
        var iterator = arguments.makeIterator()
        while let argument = iterator.next() {
            switch argument {
            case "--theme":
                guard let name = iterator.next() else { continue }
                settings[.appearanceSwitching] = .fixed
                settings[.appearanceTheme] = name
            case "--preset":
                // Vela 1.0–1.4's whole setups (classic, modern, tabbed, focus).
                guard let id = iterator.next(), let preset = SettingsPreset.all.first(where: { $0.id == id }) else { continue }
                settings.apply(preset)
            case "--layout", "--message-style", "--density":
                // Settings → Presets' rows: `--layout tabsOnTop`, `--message-style columns`, `--density compact`.
                let axis: PresetAxis = switch argument {
                case "--layout": .windowLayout
                case "--message-style": .messageStyle
                default: .density
                }
                guard let id = iterator.next(), let choice = PresetChoice.named(id, on: axis) else { continue }
                settings.choose(choice)
            case "--select", "--tile", "--tile-arrangement", "--tile-splits", "--active-tile", "--tile-drag", "--tile-drag-point", "--themes-dir", "--panel", "--panel-drag", "--settings-pane", "--settings-scroll", "--settings-section", "--palette", "--channel-list", "--channel-list-select",
                 "--topic", "--quick-connect", "--quick-connect-phase", "--demo-clock", AppEdition.demoArgument,
                 "--setup-guide", "--welcome-search", WhatsNewHeadlineStill.argument, "--find", "--find-current", "--demo-arrivals", "--demo-notification", "--join",
                 "--holiday-date", DemoMoon.dateArgument, "--snow-time", "--snow-frames", "--snow-frame-count",
                 "--santa", "--santa-still", "--window-sizes", "--window-size":
                // Handled by `selectBuffer(from:in:)` once sessions exist,
                // by `themesDirectory(for:)`, by `compactPanel(from:)`, by
                // `clock(from:)` before the demo starts, by
                // `AppEdition.current`, by `SetupGuideDemo`, by What's
                // New's headlines, (Debug builds) by `TileDemoArrivals`, by
                // the holidays (`HolidayController`, `SnowOptions`,
                // `SantaOptions`, `SnapshotSupport`), by the demo's media
                // (`DemoMoon.day(from:)`), and by the window sizes
                // (`WindowSizeFeature`, `forcedWindowSize(from:)`).
                _ = iterator.next()
            case "--set":
                guard let pair = iterator.next(), let eq = pair.firstIndex(of: "=") else { continue }
                let key = String(pair[..<eq])
                let raw = String(pair[pair.index(after: eq)...])
                let value = (try? JSONC.value(from: Data(raw.utf8))) ?? .string(raw)
                settings.setValue(value, forKey: key)
            default:
                continue
            }
        }
    }

    /// `--window-size narrow`, `medium`, `wide`, or one of them with
    /// `,short` (`narrow,short`): in demo mode, the size the window and
    /// every tile commit, whatever their measure, for screenshots of a
    /// size (`WindowSizes`). Only with the window sizes on, as they are
    /// unless `--window-sizes off`, which is Vela as 2.6 lays it out and
    /// which the site's screenshots pin.
    static func forcedWindowSize(from arguments: [String]) -> WindowSize? {
        guard arguments.contains("--demo"), let value = value(after: "--window-size", in: arguments) else { return nil }
        let parts = value.split(separator: ",").map(String.init)
        guard let first = parts.first, let width = WidthClass(rawValue: first),
              parts.dropFirst().allSatisfy({ $0 == "short" }), parts.count <= 2 else { return nil }
        return WindowSize(width: width, isShort: parts.count == 2)
    }

    /// `--demo-busy`: the busy demo, with more networks, channels and
    /// private conversations than fit. It takes no value, so `apply(_:to:)`
    /// passes over it with the other flags (`--no-networks`, `--no-selection`).
    static func isBusy(_ arguments: [String]) -> Bool {
        arguments.contains("--demo-busy")
    }

    /// The demo's Apple Intelligence, with canned summaries; with
    /// `--ai-providers`, also the demo's own AI providers, put in the
    /// demo's `settings` (`DemoProviders`). Neither ever goes online.
    static func intelligence(for arguments: [String], settings: SettingsStore) -> IntelligenceServices {
        arguments.contains("--ai-providers")
            ? .demo(providersIn: settings, onMac: Platform.isMac)
            : .demo()
    }

    /// `--demo-clock 9:41`: the time of day the demo's clock starts at
    /// (`DemoClock`). Hours 0–23, then a colon and two digits for the
    /// minutes ("9:41", "09:41", "21:05"); nil for anything else.
    static func clock(from arguments: [String]) -> DemoClock.TimeOfDay? {
        guard let index = arguments.firstIndex(of: "--demo-clock"), arguments.indices.contains(index + 1) else { return nil }
        let parts = arguments[index + 1].split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let hour = Int(parts[0]), let minute = Int(parts[1])
        else { return nil }
        return DemoClock.TimeOfDay(hour: hour, minute: minute)
    }

    /// `--panel sidebar` or `--panel members` opens that panel over the
    /// conversation in a compact layout: an iPhone, or a narrow iPad window.
    static func compactPanel(from arguments: [String]) -> CompactPanel? {
        guard let index = arguments.firstIndex(of: "--panel"), arguments.indices.contains(index + 1) else { return nil }
        return switch arguments[index + 1] {
        case "sidebar": .sidebar
        case "members": .members
        default: nil
        }
    }

    /// `--panel-drag members:120` (or `sidebar:120`) holds that open panel
    /// part way through a drag that puts it away, the finger 120 points
    /// along: for checking that the whole panel moves with the finger.
    /// With `--panel` for the same panel.
    static func panelDrag(from arguments: [String]) -> (panel: CompactPanel, distance: CGFloat)? {
        guard let index = arguments.firstIndex(of: "--panel-drag"), arguments.indices.contains(index + 1) else { return nil }
        let parts = arguments[index + 1].split(separator: ":")
        guard parts.count == 2, let distance = Double(parts[1]) else { return nil }
        switch parts[0] {
        case "sidebar": return (.sidebar, CGFloat(distance))
        case "members": return (.members, CGFloat(distance))
        default: return nil
        }
    }

    /// `--channel-list Libera.Chat`: that network's channels (a sheet on
    /// iPhone and iPad; on the Mac, snapshots read it, `SnapshotSupport`).
    static func channelListNetwork(from arguments: [String], in app: AppModel) -> UUID? {
        guard let index = arguments.firstIndex(of: "--channel-list"), arguments.indices.contains(index + 1) else { return nil }
        let name = arguments[index + 1]
        return app.sessions.first { $0.displayName.caseInsensitiveCompare(name) == .orderedSame || $0.config.name.caseInsensitiveCompare(name) == .orderedSame }?.id
            ?? app.sessions.first?.id
    }

    /// `--channel-list-select "#linux"`: the channel a Mac snapshot of the
    /// channel list (`--channel-list`) shows selected, with its topic and
    /// Join beside the list.
    static func channelListSelection(from arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--channel-list-select"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `--welcome-search rust`: what the welcome screen's (or the guide's)
    /// search starts with, typed.
    static func welcomeSearch(from arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--welcome-search"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `--topic programming`: the topic the welcome screen or Discover
    /// starts on.
    static func topic(from arguments: [String]) -> DiscoveryTopic? {
        guard let index = arguments.firstIndex(of: "--topic"), arguments.indices.contains(index + 1) else { return nil }
        let id = arguments[index + 1]
        return DiscoveryTopic.all.first { $0.id == id || $0.title.caseInsensitiveCompare(id) == .orderedSame }
    }

    /// `--format-editor`: the custom layout's format editor, open.
    static func opensFormatEditor(from arguments: [String]) -> Bool {
        arguments.contains("--format-editor")
    }

    /// `--quick-connect "##programming"`: the demo channel Quick Connect
    /// opens for.
    static func quickConnectChannel(from arguments: [String]) -> DiscoveredChannel? {
        guard let index = arguments.firstIndex(of: "--quick-connect"), arguments.indices.contains(index + 1) else { return nil }
        return ChannelDiscovery.demoChannel(arguments[index + 1])
    }

    /// `--quick-connect-phase nick-in-use`: the step a Mac snapshot shows
    /// Quick Connect at.
    @MainActor
    static func quickConnectPhase(from arguments: [String], channel: DiscoveredChannel) -> QuickConnectSheet.Phase {
        guard let index = arguments.firstIndex(of: "--quick-connect-phase"), arguments.indices.contains(index + 1) else { return .ready }
        let network = KnownNetworks.network(matching: channel.network)?.name ?? channel.network.name
        return switch arguments[index + 1] {
        case "connecting": .working(.connecting)
        case "joining": .working(.joining)
        case "nick-in-use": .failed(.nickInUse(nick: "doug", network: network))
        case "registered-only": .failed(.needsRegisteredNick(channel: channel.name, network: network))
        case "cannot-connect": .failed(.cannotConnect(network: network, reason: "Host not found"))
        case "login-failed": .failed(.loginFailed(network: network))
        default: .ready
        }
    }

    /// `--quick-connect-login`: Quick Connect with its "I have an account"
    /// fold open.
    static func quickConnectShowsLogin(from arguments: [String]) -> Bool? {
        arguments.contains("--quick-connect-login") ? true : nil
    }

    /// `--settings-pane layout` opens Settings on that pane (iPhone and
    /// iPad; on the Mac, snapshots read it, `SnapshotSupport`).
    static func settingsPane(from arguments: [String]) -> SettingsPane? {
        guard let index = arguments.firstIndex(of: "--settings-pane"), arguments.indices.contains(index + 1) else { return nil }
        return SettingsPane(rawValue: arguments[index + 1])
    }

    /// `--settings-scroll 900` scrolls the Settings pane `--settings-pane`
    /// opens down 900 points, or to its end for 9999 (iPhone and iPad, in
    /// demo mode; on the Mac, snapshots read it, `SnapshotSupport`).
    static func settingsScroll(from arguments: [String]) -> CGFloat? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: "--settings-scroll"),
              arguments.indices.contains(index + 1), let points = Double(arguments[index + 1]), points > 0
        else { return nil }
        return CGFloat(points)
    }

    /// `--settings-section vela-day`: where the pane `--settings-pane` opens
    /// is scrolled to (a section's or a theme card's id; iPhone and iPad).
    static func settingsSection(from arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--settings-section"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `--command-field release` opens Search or Commands with "release"
    /// typed (searching messages); `--command-field "> unread"` opens it on
    /// commands with "unread" typed.
    static func commandFieldText(from arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--command-field"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `--find the` opens Find in Conversation with "the" typed, on its
    /// newest match; `--find-current 4` puts it on the fourth (newest first,
    /// as "4 of 17" counts).
    static func conversationFind(from arguments: [String]) -> (text: String, current: Int)? {
        guard let index = arguments.firstIndex(of: "--find"), arguments.indices.contains(index + 1) else { return nil }
        var current = 1
        if let at = arguments.firstIndex(of: "--find-current"), arguments.indices.contains(at + 1), let number = Int(arguments[at + 1]) {
            current = max(1, number)
        }
        return (arguments[index + 1], current)
    }

    /// `--palette buffers` opens Go to Conversation; `--palette commands`
    /// opens Search or Commands on its commands, as ⇧⌘P does.
    static func commandPalette(from arguments: [String]) -> CommandPaletteMode? {
        guard let index = arguments.firstIndex(of: "--palette"), arguments.indices.contains(index + 1) else { return nil }
        return switch arguments[index + 1] {
        case "buffers": .buffers
        case "commands": .commands
        default: nil
        }
    }

    /// `--join "##linux"` or `--join "OFTC/#tor"`, any number of times:
    /// joins that channel as `/join` would, on the first network or the one
    /// named, for screenshots of names the demo doesn't have (`#linux` and
    /// `##linux`, which keep their #s, `ConversationGlyph`). The demo is
    /// connected from the start, so it's joined in a moment; it isn't
    /// selected.
    @MainActor
    static func joinChannels(from arguments: [String], in app: AppModel) {
        for index in arguments.indices where arguments[index] == "--join" && arguments.indices.contains(index + 1) {
            let parts = arguments[index + 1].split(separator: "/", maxSplits: 1).map(String.init)
            let (networkName, channel) = parts.count == 2 ? (parts[0], parts[1]) : (nil, parts[0])
            let session = networkName.map { name in
                app.sessions.first { $0.displayName.caseInsensitiveCompare(name) == .orderedSame }
            } ?? app.sessions.first
            guard let session else { continue }
            Task { try? await app.join(channel, on: session.id, key: nil) }
        }
    }

    /// `--select "#ergo"` or `--select "OFTC/#debian"` picks the initial buffer.
    /// Each `--select` picks one in turn, so the last is open and an
    /// earlier one on another network is where that network's tabs open
    /// (`--select "Ergo Testnet/#ergo" --select "#vela"`).
    @MainActor
    static func selectBuffer(from arguments: [String], in app: AppModel) {
        for index in arguments.indices where arguments[index] == "--select" && arguments.indices.contains(index + 1) {
            let parts = arguments[index + 1].split(separator: "/", maxSplits: 1).map(String.init)
            let (networkName, bufferName) = parts.count == 2 ? (parts[0], parts[1]) : (nil, parts[0])
            for session in app.sessions where networkName.map({ session.displayName.caseInsensitiveCompare($0) == .orderedSame }) ?? true {
                if let buffer = session.buffer(named: bufferName) ?? (bufferName == "*" ? session.serverBuffer : nil) {
                    app.select(buffer)
                    break
                }
            }
        }
    }

    /// The buffer an argument names: "#swift", "OFTC/#debian", or a
    /// network's console as "Libera.Chat/*".
    static func buffer(named argument: String, in app: AppModel) -> BufferModel? {
        let parts = argument.split(separator: "/", maxSplits: 1).map(String.init)
        let (networkName, bufferName) = parts.count == 2 ? (parts[0], parts[1]) : (nil, parts[0])
        for session in app.sessions where networkName.map({ session.displayName.caseInsensitiveCompare($0) == .orderedSame }) ?? true {
            if let buffer = session.buffer(named: bufferName) ?? (bufferName == "*" ? session.serverBuffer : nil) {
                return buffer
            }
        }
        return nil
    }

    /// Tiles for screenshots and the benchmark (tiling must be on,
    /// `TilingFeature`): `--tile <buffer>` once per tile, in reading order
    /// (`--tile empty` for an empty one), laid out by `--tile-arrangement
    /// sideBySide|stacked|grid` (grid by default for four or more, side by
    /// side otherwise), with `--active-tile <n>` (1 is the first) active.
    /// `--select` before them says what the first tile shows, if no
    /// `--tile` does.
    ///
    /// `--tile-splits trailing,bottom` lays them out as Split Right and
    /// Split Down would, in place of an arrangement: each tile after the
    /// first splits off the one before it, on that edge (`TileEdge`;
    /// trailing for any not given). `--tile "#vela" --tile "#swift" --tile
    /// "#vela-offtopic" --tile-splits trailing,bottom` is #vela on the left
    /// and the other two stacked on its right.
    static func applyTiles(from arguments: [String], to app: AppModel) {
        guard TilingFeature.isEnabled else { return }
        var entries: [String] = []
        for index in arguments.indices where arguments[index] == "--tile" && arguments.indices.contains(index + 1) {
            entries.append(arguments[index + 1])
        }
        guard entries.count >= 2 else { return }
        let first = entries[0] == "empty" ? nil : buffer(named: entries[0], in: app)
        if let first { app.select(first) }
        let edges = value(after: "--tile-splits", in: arguments)?
            .split(separator: ",").map { TileEdge(rawValue: String($0)) ?? .trailing } ?? []
        for (index, entry) in entries.dropFirst().enumerated() {
            let buffer = entry == "empty" ? nil : buffer(named: entry, in: app)
            app.split(edges.indices.contains(index) ? edges[index] : .trailing, showing: buffer)
        }
        let arrangement = value(after: "--tile-arrangement", in: arguments).flatMap(TileArrangement.init(rawValue:))
        if arrangement != nil || edges.isEmpty {
            app.arrangeTiles(arrangement ?? (entries.count >= 4 ? .grid : .sideBySide))
        }
        if let number = value(after: "--active-tile", in: arguments).flatMap(Int.init) {
            app.activateTile(number: number)
        }
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `--tile-drag <buffer> --tile-drag-point x,y`: a conversation being
    /// dragged onto the tiles, with the pointer at x,y in the window (points
    /// from its top left), for screenshots of the drop zones.
    static func tileDrag(from arguments: [String], in app: AppModel) -> (BufferModel, CGPoint)? {
        guard TilingFeature.isEnabled, let name = value(after: "--tile-drag", in: arguments),
              let buffer = buffer(named: name, in: app),
              let parts = value(after: "--tile-drag-point", in: arguments)?.split(separator: ",").compactMap({ Double($0) }),
              parts.count == 2 else { return nil }
        return (buffer, CGPoint(x: parts[0], y: parts[1]))
    }
}
