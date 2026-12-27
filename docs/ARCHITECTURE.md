# Vela Architecture

This is a map of Vela's code for new contributors. It shows how the code is split up and how a message travels from the socket to the screen. It also covers where state lives and the rules the code follows.

For setup, code style, tests and developer tools, read [`CONTRIBUTING.md`](../CONTRIBUTING.md). For what Vela does, read the [user guide](https://velairc.app), built from [`website/`](../website/). Theme authors want [`docs/THEMES.md`](THEMES.md).

## Repository Layout

- [`Vela/`](../Vela/) is the macOS app target, and it stays small. [`Vela/VelaApp.swift`](../Vela/VelaApp.swift) creates one `VelaScenes` and nothing else. The target also holds the Sparkle updater, the App Shortcuts phrases and the AppleScript dictionary.
- [`Vela-iOS/`](../Vela-iOS/) is the iPhone and iPad app target, smaller still: [`Vela-iOS/VelaMobileApp.swift`](../Vela-iOS/VelaMobileApp.swift) creates the iOS `VelaScenes`. It also takes the files both apps share from `Vela/` (the App Shortcuts phrases, the icons and the asset catalog). Its target lists the Mac-only files there as exceptions, so a new file in `Vela/` goes into both apps unless you add it to that list.
- [`Vela-AppStore/`](../Vela-AppStore/) is what the Mac App Store edition's target, **Vela-AppStore**, has of its own: its `Info.plist` (no Sparkle keys, and `VelaEdition` = `appStore`), its entitlements, and `AppStoreUpdater.swift`, its "no updater". It builds the same sources as `Vela/`, without Sparkle, `SparkleUpdater.swift` or the bundled Alfred workflow. See [`docs/RELEASING.md`](RELEASING.md#the-mac-app-store-edition).
- [`Packages/VelaKit/`](../Packages/VelaKit/) is a Swift package with almost all of the code. [`Packages/VelaKit/Package.swift`](../Packages/VelaKit/Package.swift) is the source of truth for modules and dependencies.
- [`website/`](../website/) is velairc.app. [`website/scripts/generate.mjs`](../website/scripts/generate.mjs) builds parts of its reference from the Swift sources.
- [`scripts/`](../scripts/) holds the run, test, benchmark and release tools.

Only the Vela app target links Sparkle. VelaUI reaches it through the `AppUpdater` protocol in [`Packages/VelaKit/Sources/VelaUI/Updates/AppUpdater.swift`](../Packages/VelaKit/Sources/VelaUI/Updates/AppUpdater.swift).

## Module Map

The modules live in [`Packages/VelaKit/Sources/`](../Packages/VelaKit/Sources/), listed here lowest first. Modules marked ★ make `@MainActor` their default isolation.

| Module | Owns | Depends on |
| --- | --- | --- |
| VelaFoundation | JSONC parsing and in-place edits, `JSONValue`, `FileWatcher`, nick colors | nothing |
| VelaIRC | The socket (`NetworkTransport`), parsing (`IRCMessage`), registration, CAP, SASL, flood control, batches, mIRC formatting | nothing |
| VelaMedia | Link detection, URL classification, link previews, image and video loading, site rules, GIF search | nothing |
| VelaStore | SQLite (`VelaDatabase`), `settings.json`, `networks.json`, the Keychain, `AppPaths`, presets | VelaFoundation, GRDB |
| VelaTheme | The token registry, loading and resolving themes, VS Code import, live reload | VelaFoundation, ZIPFoundation |
| VelaCore ★ | The app model: `AppModel`, `NetworkSession`, `BufferModel`, slash commands, unread counts, Activity, chat logs | VelaIRC, VelaStore, VelaMedia, VelaFoundation |
| VelaIntelligence ★ | Catch Me Up, Recap and translation, on Apple Intelligence or AI providers you add | VelaCore, VelaIRC, VelaStore, VelaMedia, VelaFoundation |
| VelaIntents ★ | App Intents for Siri, Shortcuts and Spotlight, `vela://` links, AppleScript | VelaCore, VelaIntelligence, VelaStore |
| VelaUI ★ | Every scene and view, menus, the command palette, Settings, the theme editor | VelaCore, VelaIntents, VelaIntelligence, VelaTheme, VelaMedia, VelaIRC, VelaStore, Savage, ZIPFoundation |

The main edges, top to bottom:

```
Vela, Vela-iOS (app targets)
└── VelaUI
    ├── VelaIntents
    │   └── VelaIntelligence
    │       └── VelaCore
    │           ├── VelaIRC
    │           ├── VelaMedia
    │           └── VelaStore ── VelaFoundation
    └── VelaTheme ── VelaFoundation
```

Two command-line tools build on these. `vela-theme-tool` writes the theme schema and token table, and `vela-media-tool` writes the website's media sites page.

## How a Message Flows

### From the Socket to a Buffer

1. **Bytes become lines.** `NetworkTransport` in [`Packages/VelaKit/Sources/VelaIRC/IRCTransport.swift`](../Packages/VelaKit/Sources/VelaIRC/IRCTransport.swift) wraps an `NWConnection` on its own dispatch queue. A server given by its IPv4 address is first looked up with `getaddrinfo` on that queue (`ServerEndpoint`), which gives its NAT64 address on a network with only IPv6; host names and IPv6 addresses go to Network framework as they are. `LineFramer` splits lines and decodes UTF-8, falling back to Latin-1.
2. **Lines become messages.** `IRCClient` in [`Packages/VelaKit/Sources/VelaIRC/IRCClient.swift`](../Packages/VelaKit/Sources/VelaIRC/IRCClient.swift) is an actor, one per connection. It parses each line, tags included, with `IRCMessage(line:)`.
3. **The client handles the protocol.** It answers PING and consumes CAP, AUTHENTICATE and BATCH itself. Everything else leaves as an `IRCClientEvent` on its `events` stream, which has one consumer.
4. **Events reach the main actor.** `NetworkSession` in [`Packages/VelaKit/Sources/VelaCore/NetworkSession.swift`](../Packages/VelaKit/Sources/VelaCore/NetworkSession.swift) owns the client and loops over `events` in a main-actor task. `handle(_:batch:)` routes each message by command to `handleChat`, `handleJoin`, `handleNumeric` and the rest.
5. **A message becomes a line.** `handleChat` skips ignored senders and picks the buffer with `ensureBuffer(name:kind:)`. It decides whether the line is a highlight and builds a `ChatLine`. Lines from history batches or bouncer playback get `isHistory`.
6. **The line joins its buffer.** `NetworkSession.add(_:to:)` calls `BufferModel.append` ([`Packages/VelaKit/Sources/VelaCore/Models.swift`](../Packages/VelaKit/Sources/VelaCore/Models.swift)). That drops copies and trims old lines to `chat.scrollbackInMemory`. `add` then counts unread lines and mentions.
7. **The host reacts.** `AppModel` in [`Packages/VelaKit/Sources/VelaCore/AppModel.swift`](../Packages/VelaKit/Sources/VelaCore/AppModel.swift) is the session's `SessionHost`. It posts notifications, updates the Dock, records Activity and passes lines to chat logs. Most of these jobs have their own `AppModel+….swift` extension.

### From a Buffer to Disk

1. `add(_:to:)` also turns the line into a `MessageRecord` and queues it. The queue is written 400 ms after its first record.
2. `writeBuffer` chains each database write behind the one before, so they land in order.
3. `VelaDatabase.append` in [`Packages/VelaKit/Sources/VelaStore/VelaDatabase.swift`](../Packages/VelaKit/Sources/VelaStore/VelaDatabase.swift) inserts the batch in one transaction and skips duplicates. A trigger keeps the `messages_fts` search index current.
4. With `history.save` off, no messages are written (`HistoryStorage`). Buffer state, such as read position, mute and order, is saved either way.

A new or restored buffer loads its newest 200 saved lines. Scrolling near the top calls `loadOlderHistory`, which reads the database first and then sends `CHATHISTORY BEFORE`.

On a server with `chathistory`, each conversation catches up after connecting ([`NetworkSession+CatchUp.swift`](../Packages/VelaKit/Sources/VelaCore/NetworkSession+CatchUp.swift)): from the newest message Vela has there (never its own notes, such as "Disconnected"), or with none (a relaunch with history off) the read position, it asks for the newest page (`LATEST <target> timestamp=…`), then the page before the oldest so far (`BEFORE`, by `msgid=` where `MSGREFTYPES` allows, else by timestamp a millisecond on, stepping past a millisecond that holds more than a page), until a page reaches that point or comes back short, up to 1,000 lines kept. A page's lines land in the buffer as one change (`BufferModel.stageLines()`), and a buffer lets go of its oldest lines only as a line arrives at the end, never while older lines go in or a catch-up runs. `CHATHISTORY TARGETS` finds private conversations that aren't open. Pages after a channel's first take turns, two at a time per connection, so the flood-control queue stays free for what you type. A catch-up that stops at its limit leaves `historyGapFloor` and `historyGapTop` on the buffer, and `loadOlderHistory` then asks the server first, from `historyGapTop`, since the database doesn't have those lines; both are kept in memory only. One cut short picks up next time from `unfinishedCatchUpFloor` and `unfinishedCatchUpOldest`. Answers are matched to requests in the order sent: CHATHISTORY commands go out in the order asked (`historySends`), a server answers in order, a FAIL that names no target answers the oldest, and a request with no answer gives up after a minute (`historyAnswerTimeout`).

### From a Buffer to the Screen

`AppModel`, `NetworkSession` and `BufferModel` are `@Observable` classes. Views read them directly; there is no view-model layer.

1. `MainWindowView` lays out the sidebar, the chat column and the member list. The chat column is `ChatColumnView`, in [`Packages/VelaKit/Sources/VelaUI/Chat/ChatPaneView.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/ChatPaneView.swift). It hosts tiles (`TileView`), each with its header, list and message box; see [What's Selected and What's on Screen](#whats-selected-and-whats-on-screen).
2. `MessageListView` in [`Packages/VelaKit/Sources/VelaUI/Chat/MessageListView.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/MessageListView.swift) reads `buffer.lines`. `MessageDisplayCache` turns them into `DisplayItem`s: day dividers, the unread marker, collapsed join and part runs, and lines.
3. Rows sit in a `LazyVStack`, or on macOS 26, for a conversation of 40 rows or fewer, a `VStack` that lays out every row (`ListStackChoice` in [`ScrollPinning.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/Messages/ScrollPinning.swift)). Each is a `DisplayItemRow`, in [`Packages/VelaKit/Sources/VelaUI/Chat/Messages/MessageRowView.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/Messages/MessageRowView.swift). What people say becomes a `MessageRow` in the classic, grouped or columns layout. Other lines become an `EventRow`.
4. Row text comes from `MessageTextCache` in [`Packages/VelaKit/Sources/VelaUI/Chat/Messages/MessageTextRenderer.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/Messages/MessageTextRenderer.swift). `MessageTextRenderer.render` builds an `AttributedString` with mIRC formatting, links, mentions and nick colors.
5. Links get inline media from `MessageEmbedsView` in [`Packages/VelaKit/Sources/VelaUI/Embeds/`](../Packages/VelaKit/Sources/VelaUI/Embeds/). `PreviewDecider` says what to show. `LinkPreviewService` fetches metadata, and `ImageLoader` fetches images.
6. `MessageListController` and `ScrollPinning` keep the list at the bottom until the reader scrolls up. Read the note on scroll anchors in [`CONTRIBUTING.md`](../CONTRIBUTING.md#code-guidelines) before changing them.

### What's Selected and What's on Screen

Tiling (Vela 2.5; `TilingFeature` can still turn it off in one place) shows several conversations at once. The model is in [`Packages/VelaKit/Sources/VelaCore/Tiles/`](../Packages/VelaKit/Sources/VelaCore/Tiles/) and [`AppModel+Tiles.swift`](../Packages/VelaKit/Sources/VelaCore/AppModel+Tiles.swift).

- **One selection.** `AppModel.selectedBufferID` is always the active tile's conversation, so everything that acts on "the current conversation" (⌘W, the member list, AppleScript, Siri) acts on it.
- **One funnel.** `setScreen` changes the selection, the tiles (`tileGroup`) and what's on screen (`shownBufferIDs`) together, and `screenChanged` does what leaving and arriving do: a conversation leaving the screen is read to its newest line, one arriving gets its New marker and is read. Switching tiles changes neither. Nothing else writes the selection.
- **On screen is read.** `isBufferVisible` is the window being active and the conversation being in `shownBufferIDs`, so a tile that isn't active doesn't count lines as unread, send them to Activity or notify, and its read marker keeps up. `activeBuffer(in:)`, where WHOIS, CTCP and FAIL replies go, falls back to the most recently active tile on the network.
- **Folded is out of sight.** When the tiles don't fit and the window shows one (`setTilesFolded`), or an iPhone's keyboard folds a tile to its header, the others leave `shownBufferIDs`, so their new lines count as unread. `TileUnread` says so where they are: a folded header shows "3 new · 1 mention" in its topic's place, and the "1 of 2" control a dot, or an "@" for a mention, with VoiceOver hearing which tile has what. As in the sidebar, mentions break through muting and plain lines don't.
- **The rules** (at least one tile, no conversation twice, no split of one or inside one on the same axis, fractions adding up to 1) are kept by every `TileLayout` operation and checked by `validate(limit:)`; a saved layout that breaks one isn't read.
- **Per tile in the window.** Each tile's views get a `TileContext` (and a `tileID`, which the message list reads instead, so switching tiles never runs a list's body). Requests that name no tile go to the active one: the message box's focus and picker (`UIState.requests(for:)`), the messages' focus (`FocusRequest.tile`), and jumps to a line (`LineJump`) go to one conversation's list. What the window has once (the translation task, Siri's on-screen conversation, VoiceOver's connection announcements) hangs on the column, for the active tile.

### Sending from the Composer

1. `InputBar` in [`Packages/VelaKit/Sources/VelaUI/Input/InputBar.swift`](../Packages/VelaKit/Sources/VelaUI/Input/InputBar.swift) gets Return from `ComposerTextView`, an `NSTextView` wrapper, and the Send button's click. Its `submit()` first has the text view take what an input method is still composing as typed (`ComposerControl.commitComposition`), since marked text isn't in the binding on a Mac and the box keeps it when its text is set, then calls `NetworkSession.submit(_:in:replyTo:)`.
2. `InputCommand.parse` in [`Packages/VelaKit/Sources/VelaCore/InputCommand.swift`](../Packages/VelaKit/Sources/VelaCore/InputCommand.swift) turns the text into an `InputCommand`. Plain text is `.say`, and `/me` is `.action`.
3. `NetworkSession.perform(_:in:replyTo:)` runs it. For chat, `sendChat` adds a `+draft/reply` tag when replying and splits long text with `IRCMessage.chatLines`.
4. `NetworkSession.send` passes each `IRCMessage` to `IRCClient.send`. The client queues it behind flood control (`IRCFloodPolicy`: a burst of 5, then one per 500 ms).
5. After the write, the client emits `.sent`. With `echo-message`, the line appears when the server echoes it back. Without it, `handleSent` adds the line itself.

## How a Link Is Followed

Every link Vela follows, from outside or inside, goes through one parser and one router. A link only shows things: it never sends, joins by itself or connects by itself.

1. **It comes in** at `LinkEventHandler.open(_:)` in [`Packages/VelaKit/Sources/VelaUI/Automation/AutomationSupport.swift`](../Packages/VelaKit/Sources/VelaUI/Automation/AutomationSupport.swift), from:
   - the "get URL" Apple event (`vela://` links on the Mac, whether or not a window is open);
   - `receivesLinks()` on the main window scene's root, outside the Community Terms: `onOpenURL` (`vela://` links on iPhone and iPad, and universal links, which SwiftUI hands over as URLs) and `onContinueUserActivity(NSUserActivityTypeBrowsingWeb)` (universal links, as macOS and some of iOS hand them over). It also sets the window's `openURL`, so a channel link clicked in a topic or Activity opens in Vela rather than the browser;
   - the message list's `openURL` (`MessageListController.openInVela`): channel links posted in messages. (Its `vela://join/<channel>` links on channel names join on the message's network, without the router.)
   - `--open-url <url>`, at launch (`AppInstances`), for UI tests and screenshots.
2. **`VelaLinkRouter.open(_:)`** in [`Packages/VelaKit/Sources/VelaIntents/Automation/VelaLinkRouter.swift`](../Packages/VelaKit/Sources/VelaIntents/Automation/VelaLinkRouter.swift) ignores the same link twice within a second (a universal link can come in both ways), parses it, and waits for `AppModel.isReady` if Vela is still starting.
3. **`VelaLink.parse(_:)`** reads `vela://` and `vela-dev://` links and `https://velairc.app/join/` (or `/join`) links, and nothing else: no user, password or port before velairc.app, no parameter twice, no unknown parameter, no value too long or with control characters. A channel link is `.joinServer(JoinLink)`; `JoinLink` checks its `server=` (a host name or IPv4 address, a port 1–65535, 6697 by default) and `channel=` (`#` added without a prefix).
4. **`VelaAutomation.offerToJoin(_ link:)`** asks `ChannelDiscovery.session(for: JoinLink)` for a network you've added: the same address (through soju, the one the bouncer connects to), else the same network Vela knows (`KnownNetworks`), else one with its name. On one, it's `vela://join`: the channel if you're in it, or Join by Name filled in. On none, `presenter.offerQuickConnect` with `ChannelDiscovery.channel(for:)`: the known network with Vela's own values, or the server's address as the network's name, always with TLS.
5. **The window** (`AutomationPresenterBridge`) sets `UIState.linkQuickConnect`, closing Find Channels, the palette and search. The window's `ChannelBrowserDialogs` (`takesLinks: true`: `MobileRootView`'s, and `MainWindowView`'s on the Mac) takes it and shows Quick Connect, once no sheet with something typed in it is open (`UIState.isShowingSheetWithWork`). Quick Connect says when Vela doesn't know the server. In demo mode, **Connect and Join** never connects (`ChannelDiscovery.join`).

**Copy Link** and **Share…** make links the other way: `ChannelLinkMenuItems` in [`Packages/VelaKit/Sources/VelaUI/Components/BufferActions.swift`](../Packages/VelaKit/Sources/VelaUI/Components/BufferActions.swift), in the sidebar's, the tabs' and the title bar's channel menus, asks `JoinLink.link(for:on:app:)` as the menu opens. It gives a direct network's own TLS address, a soju network's upstream address (from `BOUNCER LISTNETWORKS`) or, failing those, the TLS address of the network Vela knows by its address or name, and never a bouncer's address. Discover's and Find Channels' `ChannelMenuItems` use `ChannelDiscovery.joinLink(for:)`, which does the same for a channel from your network's list and uses erkstats.info's address otherwise.

## First Launch and Your Nickname

### The Setup Guide

Already Use Vela?, Choose a Nickname and Customize Appearance's four pages are one guide, `SetupGuide` in [`Packages/VelaKit/Sources/VelaCore/SetupGuide.swift`](../Packages/VelaKit/Sources/VelaCore/SetupGuide.swift), an `@Observable` the app model owns (`AppModel.setupGuide`).

- **Its pages and ways through** are in [`Packages/VelaKit/Sources/VelaStore/SetupGuideRecord.swift`](../Packages/VelaKit/Sources/VelaStore/SetupGuideRecord.swift): `SetupGuideStep` (`sync`, `nick`, then `theme`, `layout`, `text`, `sidebar`), grouped in three `SetupGuidePath`s, and `SetupGuideFlow`: `firstLaunch` (the nickname, after Already Use Vela? where `steps(asksAboutSync:)` says so), `setUp` (Set Up Vela…: the nickname, then the look pages), `look` (Customize Appearance) and `nick` (Choose a Nickname from the welcome screen or the palette).
- **It starts by itself once:** `SetupGuideLaunch.prepare` (VelaUI) calls `startAtLaunch(hasNetworks:asksAboutSync:)`, which opens `firstLaunch` when there are no networks and this device has no outcome yet, starting at `sync` when `FirstLaunchSync.isOffered` (iCloud looks available: the container, and an `ubiquityIdentityToken`). Demo mode, screenshots and tests never start it; `--setup-guide <page>` opens it in demo mode.
- **It writes no settings itself.** Each page's controls write the real settings as they're chosen, and Choose a Nickname's **Continue** writes the `identity.*` keys. The guide keeps only where it is: `SetupGuideProgress` (how it ended, the page it's on, the paths finished, and the offer to Vela 1 upgraders, which `SetupGuideUpgradeOffer.run` decides once per device) in `LaunchRecord.setupGuide`, user defaults that never sync.
- **The pages** are in [`Packages/VelaKit/Sources/VelaUI/SetupGuide/`](../Packages/VelaKit/Sources/VelaUI/SetupGuide/): `GuidePagesContainer` with its scene band and bar, `YourNickPage` and `NickPageModel` for the nickname (kept in `UIState` while it's open, so a new text size loses nothing typed), `NickPageExit` for the first launch's Skip, Set Up a Bouncer… and Add a Network…, `AlreadyUseVelaPage` and `AlreadyUseVelaBar` for Already Use Vela?, and the look pages' content in `SetupGuidePages.swift`. On iPhone and in a narrow iPad window it covers the screen (`setupGuidePresentation()`); with room, it takes the conversation's place in `ChatColumnView`. The welcome screen's buttons (`WelcomeSetupButtons`) and the empty sidebar's card open it, as do Settings and the palette.

### Already Use Vela?

[`Packages/VelaKit/Sources/VelaCore/FirstLaunchSync.swift`](../Packages/VelaKit/Sources/VelaCore/FirstLaunchSync.swift) (`AppModel.firstLaunchSync`) runs the first launch's question. **Sync with iCloud** only turns on `sync.enabled`: the first sync is `CloudSyncController`'s, with its wait for iCloud's listing (below), so this page can never write the new device's defaults over iCloud. Its `phase` is worked out from the sync's own state (asking, bringing, nothing yet, iCloud unavailable), so a relaunch mid-wait picks up where it was. It waits with no time limit for networks that a sync brought (`CloudSyncController.broughtNetworks`, so a Quick Connect link's network isn't taken for iCloud's): then it ends the first-launch guide if it's still open, selects the first network (and its first channel once joined) and calls `onArrival`, which shows the capsule. **Set Up This Mac** leaves sync on and goes on to Choose a Nickname. Sync turned on any other way while the page shows (the palette, Settings) counts as the answer too; the empty sidebar's card leaves out its Turn On iCloud Sync meanwhile (`sidebarOffersSync`), since the page asks already. Before sync is on, `CloudSyncController.lookForSharedNetworks()` reads iCloud's listing of the folder, read-only, to say whether another device's networks are there.

### Your Nickname

The `identity.*` keys (`identity.nick`, `identity.alternateNicks`, `identity.username`, `identity.realName`) are the nickname every network uses unless it has its own. They sync with the `connections` `SyncGroup`. `YourIdentity` in [`Packages/VelaKit/Sources/VelaStore/YourIdentity.swift`](../Packages/VelaKit/Sources/VelaStore/YourIdentity.swift) reads and saves them (trimmed, backups without repeats).

`AppModel.clientConfig(for:)` resolves each network's identity with `YourIdentity.resolve(_:fallbackNick:)`: the network's own nickname, or Your Nickname's, with its backups only when the network has no nickname of its own; the username and real name field by field. With no nickname anywhere, `AppModel.fallbackNick`. A network's empty fields in `networks.json` mean Your Nickname's, so changing it changes every network that follows it. `ChannelDiscovery.preferredNick` suggests it to Quick Connect, and `ChannelDiscovery.add` leaves a new network's nickname empty when it's Your Nickname's.

### When a Nickname Is Taken

1. **The client tries yours, then your backups.** During registration, `IRCClient` answers 433, 432, 436 and 437 with the next of `nickCandidates(for:)`: the nickname, then `alternateNicks` in order. It never makes one up.
2. **Out of them, it asks and waits.** It emits `.nickNeeded(IRCNickRequest)` (the nickname turned down, the numeric, the server's words, the ones tried, and a suggestion from `IRCNickRequest.suggestion(after:preferred:chosen:nickLength:)`: the nickname with `_`, within the server's `NICKLEN`), pauses the connect timeout, and starts `nickAnswerTimeout` (10 minutes), after which it disconnects.
3. **The session keeps the question.** `NetworkSession` sets `nickRequest` (the UI's) and `registrationNickRefusal` (Quick Connect's, which asks in its own sheet), writes the console's line (`NickPrompt`), and doesn't reconnect by itself while a question is open. A disconnect while waiting keeps the question.
4. **The answer.** `answerNickRequest(_:)` checks it with `Nickname.problem`, then sends it with `IRCClient.chooseNick(_:)` while the client is still registering, or connects again with it tried after the others (`chosenNicks`).
5. **The UI** is [`Packages/VelaKit/Sources/VelaUI/Chat/NickRequestPrompt.swift`](../Packages/VelaKit/Sources/VelaUI/Chat/NickRequestPrompt.swift): `NoticePaneSheet`, a sheet that drops over the console's pane alone and dims only it (the rest of the window keeps working; Esc, ⌘. and Not Now put the question off until you come back to the console), `NickRequestTouchSheet` instead on iPhone, in a narrow iPad window and at the accessibility text sizes, `NickRequestTop`'s bubble in the network's other conversations, and a badge on the network's sidebar row (`SidebarNetworkHeader`). It never stops the whole window: it's one network's question. The other notices follow the same formula ([Notices](../CONTRIBUTING.md#notices)).

## Where State Lives

`AppPaths` in [`Packages/VelaKit/Sources/VelaStore/AppPaths.swift`](../Packages/VelaKit/Sources/VelaStore/AppPaths.swift) names the files. The root is `Application Support/Vela` inside the app's sandbox container. Vela Dev has its own bundle ID, so it has its own container and Keychain service.

| What | Where | Owner |
| --- | --- | --- |
| Settings | `settings.json` (JSON with comments) | `SettingsStore` |
| Networks | `networks.json` | `NetworkConfigStore` |
| Messages, buffer state, reactions, Activity, link preview cache | `vela.sqlite` | `VelaDatabase` |
| User themes | `Themes/` | `ThemeStore` |
| Plain-text chat logs | `Logs/`, or a folder you choose | `ChatLogService` |
| The copies from the last iCloud sync | `Sync/` | `CloudSync` |
| Passwords, channel keys, client certificates, AI provider keys | The Keychain | `Keychain` |
| What's New version, migrations already run, where the setup guide got to, the window's notices answered and the tiles (per device, never synced) | User defaults | `LaunchRecord` |
| Drafts, reply targets, open sheets | Memory only | `UIState` |

Secrets never go in the JSON files. A `NetworkConfig` only records that a password exists, and `AppModel.clientConfig(for:)` reads it from the Keychain.

`Keychain` keeps secrets in the data protection keychain, in the access group the `VelaKeychainAccessGroup` Info.plist key names, which Vela shares on every Mac, iPhone and iPad. A build without the entitlement for it (a contributor's ad hoc build, or `swift test`) falls back to the login keychain on a Mac and the app's default group on iOS; one lookup on first use decides. With `sync.enabled` and `sync.passwords` on, secrets are synchronizable items that iCloud Keychain shares. The app calls `Keychain.setSyncsSecrets(_:)` off the main thread at launch and whenever those settings change: it moves secrets between this device's copies and synced ones (an existing synced copy wins, and turning sync off never deletes a synced copy), and on a Mac it moves secrets from before 2.0 out of the login keychain, once. Client certificates stay in the login keychain and never sync. `Keychain.inMemory()` keeps each copy apart in memory, so tests can check all of this without the real keychain.

`networks.json` is read once at launch and written by the app. Unlike `settings.json`, it isn't watched for outside edits. When iCloud sync rewrites it, `CloudSyncController` calls `AppModel.reloadNetworks()`.

### Settings and Their Metadata

Each setting is a `SettingKey<Value>` with a dotted name, a default and a summary.

- The keys are static members of `SettingKey`, in [`Packages/VelaKit/Sources/VelaStore/SettingKeys.swift`](../Packages/VelaKit/Sources/VelaStore/SettingKeys.swift). Navigation and tab keys are in `NavigationSettings.swift`, and the `sync.*` keys in `Sync/SyncSettings.swift`. There is no type called `SettingKeys`.
- `SettingsCatalog.all`, in the same file, lists every key. The settings editor, the default settings document and the website's settings reference all come from it.
- [`Packages/VelaKit/Sources/VelaStore/SettingsMetadata.swift`](../Packages/VelaKit/Sources/VelaStore/SettingsMetadata.swift) adds categories, the Settings pane, titles, number ranges and value suggestions.
- `SettingsValidator` and `SettingsCompletion` power the JSON view in Settings → Advanced. `SettingsMigration` upgrades files from older versions.

Code reads and writes with a subscript: `settings[.chatFontSize]`, or `$settings[.chatFontSize]` for a binding.

### How Settings Changes Propagate

- **App writes.** A new value lands in `SettingsStore.values` at once. The file is written 300 ms later, as small edits that keep comments and formatting.
- **Outside edits.** A `FileWatcher` reloads `settings.json` when it changes on disk. If the file doesn't parse, the last good values stay and app writes wait.
- **Views.** A view that reads `app.settings[.key]` updates through Observation. Observation tracks the whole `values` dictionary, so any change wakes every reader. Keep that work cheap.
- **Models.** `AppModel` watches the settings it needs with `withObservationTracking`, re-arming after each change. See `observeDockSettings` for an example.
- **Sessions.** A `NetworkSession` reads `AppModel.behavior` when it needs a setting, so it never holds a stale copy.
- **Theme and chat style.** `VelaEnvironmentModifier` in [`Packages/VelaKit/Sources/VelaUI/VelaScenes.swift`](../Packages/VelaKit/Sources/VelaUI/VelaScenes.swift) rebuilds `ChatStyle` and hands the `appearance.*` keys to `ThemeStore`.

### iCloud Sync

iCloud sync (`sync.*`, off until someone turns it on, on each device) shares `settings.json`, `networks.json` and `Themes/` through a folder in iCloud Drive, and secrets through iCloud Keychain. There's no server and no CloudKit. Each device keeps using its own files, and a sync merges them with the shared copies.

- [`VelaStore/Sync/SyncSettings.swift`](../Packages/VelaKit/Sources/VelaStore/Sync/SyncSettings.swift) has the `sync.*` keys, `SyncGroup` (the groups of settings.json keys, by prefix, that a device can keep with `sync.deviceOnly`) and `SyncScope`, which says whether a key syncs. `sync.*` and `updates.*` never do.
- [`VelaStore/Sync/SyncMerge.swift`](../Packages/VelaKit/Sources/VelaStore/Sync/SyncMerge.swift) has the three-way merges, as pure functions on values. The base is the shared copy as it was after this device's last sync. Settings merge key by key. Networks are matched by `id` (a soju bouncer's networks by bouncer and bouncer network, since each device gives them its own id) and merged field by field when both sides changed one, with `modifiedAt` picking the winner. `clientCertificateRef`, `pendingParts` and `pendingDetaches` stay on each device. A network is removed only when the shared copy lists it in `removedNetworks` (kept for 180 days), never because it's missing. Themes merge file by file from content hashes; when both sides changed one, the loser is kept as "Name copy.json".
- [`VelaStore/Sync/CloudSync.swift`](../Packages/VelaKit/Sources/VelaStore/Sync/CloudSync.swift) is the engine: file work, for a background queue. It reads and writes the shared copies through `NSFileCoordinator`, and keeps the bases in `Sync/`. A device's first sync takes iCloud's side of every conflict; after that, the file saved last wins. It also copes with iCloud's ways:
  - A shared file that's gone syncs like a first sync, and so does another Apple Account (a digest of `ubiquityIdentityToken`, which forgets the bases).
  - A shared file that isn't downloaded is requested, and the sync waits for iCloud's change notice instead of blocking.
  - A write that lost to another device's at the same moment, which iCloud keeps as a conflict version ([`CloudConflicts.swift`](../Packages/VelaKit/Sources/VelaStore/Sync/CloudConflicts.swift), through `NSFileVersion`), merges again from the copy it started from.
  - A local file that changes during a sync waits for the next one, never overwritten.
  - settings.json is edited through `SettingsFileWriter`, so comments survive on both sides.
- [`VelaCore/CloudSyncController.swift`](../Packages/VelaKit/Sources/VelaCore/CloudSyncController.swift) runs it in the app, one sync at a time, off the main thread: at launch, on becoming active, 2 seconds after a local change (settings, networks or the Themes folder), and half a second after an `NSMetadataQuery` update from iCloud. Afterwards it reloads settings and calls `AppModel.reloadNetworks()`; `ThemeStore` follows its folder by itself. `CloudLocation` finds the container's `Documents` folder from the `VelaICloudContainer` Info.plist key, which iCloud Drive shows as "Vela" (or "Vela Dev"); a build without the container is `.notInThisBuild`.
- **A device's first sync waits for iCloud's listing.** Before it, `CloudSyncController` waits for an `NSMetadataQuery` of the folder (`MetadataQueryListing`, behind `CloudListing` and the `startListing` seam) to answer, and `listingSettle` (3 s) more. Unanswered after `listingTimeout` (30 s), it syncs and writes nothing, says `.downloading` and asks again after `listingRetry`. A file the listing has but the disk doesn't is waited for, never taken as missing, and a device with nothing of its own writes no empty shared copies, so a new device never puts its defaults over iCloud's (`FirstLaunchSyncTests`, `CloudSyncControllerTests`).
- The UI is [`VelaUI/Settings/SyncPane.swift`](../Packages/VelaKit/Sources/VelaUI/Settings/SyncPane.swift) (Settings → iCloud Sync), the first launch's [Already Use Vela?](#already-use-vela), `WelcomeSyncOffer` in [`VelaUI/Window/PaneViews.swift`](../Packages/VelaKit/Sources/VelaUI/Window/PaneViews.swift), and the palette's iCloud commands in [`VelaUI/Commands/SyncCommands.swift`](../Packages/VelaKit/Sources/VelaUI/Commands/SyncCommands.swift).
- Secrets sync through `Keychain.setSyncsSecrets(_:)`, described above.

`CloudSync` takes any folder as iCloud and any `CloudConflicts`, so `CloudSyncTests` and `SyncMergeTests` run without iCloud. Demo mode's `--icloud` flag stands a temporary folder in for iCloud Drive, and `--setup-guide sync` shows Already Use Vela? on one (with `--icloud-networks`, `--icloud-slow` and `--icloud-sync` for its other states).

## Theming

1. A theme is a JSON file of token colors. Every file in [`Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/`](../Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/) loads; there's no list to update. User themes come from the `Themes` folder.
2. `ThemeRegistry` in [`Packages/VelaKit/Sources/VelaTheme/ThemeRegistry.swift`](../Packages/VelaKit/Sources/VelaTheme/ThemeRegistry.swift) lists every token with dark and light defaults. A default can refer to other tokens, so a few base colors give a full theme.
3. `ThemeResolver` turns a `ThemeDefinition` into a `ResolvedTheme`. Lowest first: token defaults, included themes, the theme's own colors, then `appearance.colorCustomizations`.
4. `ThemeStore` in [`Packages/VelaKit/Sources/VelaTheme/ThemeStore.swift`](../Packages/VelaKit/Sources/VelaTheme/ThemeStore.swift) keeps the result in `current`. It resolves again when settings, the system appearance, a theme file or the editor's draft change.
5. `VelaEnvironmentModifier` puts `themeStore.current` in the environment as `\.theme`. Views read `theme[ThemeKey.chatBackground]` and never hard-code colors.

Hot paths resolve colors once. `MessageTextPalette.cached(theme:style:)` keeps the last palette, and cached message text carries its colors. For fallbacks, see [`docs/THEMES.md`](THEMES.md#how-defaults-and-fallbacks-work).

## Window Sizes

Since Vela 2.7 the layouts fit the window, as a responsive website's do ([Window Sizes](https://velairc.app/guide/window-sizes) on velairc.app). It was built behind `WindowSizeFeature.isEnabled` ([`VelaStore/WindowSizeSettings.swift`](../Packages/VelaKit/Sources/VelaStore/WindowSizeSettings.swift)), on in every build since 2.7. `--window-sizes off` turns it off for a run: off, nothing is measured and Vela lays out as 2.6 does. `--window-sizes on` turns it on again (the last one wins).

- **The sizes.** [`VelaStore/WindowSize.swift`](../Packages/VelaKit/Sources/VelaStore/WindowSize.swift) is pure. `WindowSizeRules` classes a width as Narrow (under 40 em), Medium or Wide (70 em and up), and a height as Short (under 30 em). One em is the chat text's size, `ChatStyle.fontSize`: 13 points on the Mac, 16 on iPhone and iPad at the default text size. So bigger text makes the same window smaller. Each line has 2 em of give, so a window resized back and forth across it doesn't switch on every frame. A tile's `TileSize` also says whether Columns leaves its text 25 em.
- **What Vela picks.** `WindowSizeRules` also says what each size shows. Columns becomes Modern in a Narrow tile, and in a Medium one its text doesn't fit. In a Short one, an exact Comfortable density becomes Standard. The panes' pick (`PanePick`: the rail by the member list at Medium, panels at Narrow) applies only to the Sidebar layout. A choice the person made for a size wins: Short's first, then the width's.
- **Measured, then committed.** Each window has a `WindowSizes` ([`VelaUI/Foundation/WindowSizes.swift`](../Packages/VelaKit/Sources/VelaUI/Foundation/WindowSizes.swift)), as `UIState.windowSizes`. The window's root reports its size (`measuresWindowSize()`, inside the safe area and as if the keyboard were down), and `TileArea` reports where each tile rests, from the `TileGeometry` it already has. That's arithmetic per frame, and a pending size is written only when its class changes. Nothing observed changes until a commit, one transaction without animation:
  - **in a drag,** as it goes, like a CSS container query: a Mac window resized by its edge (`LiveResizeProbe`), an iPad's in Stage Manager (`SizeTransitionProbe`, from `UIWindowScene.Geometry.isInteractivelyResizing`), or a pane or tile divider dragged (`windowSizeLive(_:isOn:)`). The window's size commits when the window crosses its line (its panes), and each tile's when that tile's own room crosses its line, measured with the room it has then, so a conversation can change its message style before the panes change, or without them. A tile restyles at most once a drag (`restyles`, from the tile area's chat style, says which sizes look different): a later crossing in the same drag, such as the rail freeing room and bringing Columns back, waits for the drag to end, when each tile settles to what fits. With VoiceOver on, every restyle waits for the end, because a restyle makes the rows' accessibility elements anew and VoiceOver's cursor would move;
  - **through a turn,** nothing until it's over: a Mac window turning into or out of full screen, or an iPhone or iPad turning (below);
  - otherwise a change commits after 150 ms without another;
  - the first measure, a tile coming or going, and a new text size commit at once.
- **A part at a time.** The parts go at least a frame apart (`stepDelay`, 17 ms), the panes first: the window's size (the sidebar at its rail, the panels), then the tiles', measured where the new panes left them, then the size card's: `steppedTiles`, which it goes by, a frame after the tiles' last commit even mid-drag, and with nothing live `settledTiles`, which it comes by. Laid out in one pass, a change of the panes and of every row's style cost the lazy list several times what each costs alone (it re-resolved the bottom anchor, building 6 to 16 times the rows on screen), and the card coming or going changes the room after the newest message, which re-anchors the list again. On iPhone and iPad a drag's crossing commits on the next turn, never inside an animation UIKit lays the window's new size out in.
- **A turn commits once it's over.** An iPhone or iPad turning is live from `viewWillTransition` to the end of its animation (`SizeTransitionProbe`), so the turn lays the conversation out at its new size in the style it had, as with the window sizes off, and the new style comes in once, after it. Not committed before the turn, though that would lay the new style out once rather than twice: UIKit animates the turn's layout, the list's scroll offset with it, from where it was on screen. Rows in another message style are new views with nothing to animate from, so as the offset slid to the newest line the list showed whatever was there on the way: older messages, or nothing past the end (an iPhone turned sideways into Columns blanked its list for about 0.4 s). And the sizes before a turn are a guess: a Plus or Pro Max's counted the room its sideways safe area takes as the conversation's, so Columns showed as the turn began, then Modern again once it ended.
- **The person's choices.** `WindowSizeSettings.swift` holds the settings for each size: `chat.layoutBySize.narrow`, `.medium`, `.wide` and `.short` (the message style), `chat.densityBySize.short`, and `navigation.layoutBySize.*` (the window layout). Each is `automatic` by default, which leaves the pick to Vela. The `chat.` ones sync with the messages and the `navigation.` ones stay on the device, as their prefixes do elsewhere. `WindowSizeSettingsCatalog` lists them only while the feature is on for the run (`WindowSizeFeature.isActive`), so with `--window-sizes off`, the editor, the validator, completion and Search or Commands don't know them, and `website/scripts/generate.mjs` publishes them while `isEnabled` is `true` in the source. Search or Commands offers each as a choice (**Messages: Message Style in Narrow Windows…**, **Layout: Window Layout in Medium Windows…**). `ChatStyle.bySize` carries them (empty while off; `ChatStyle(settings:windowSizes:)` takes the switch, for tests).
- **Demo sizes.** With `--demo`, `--window-size narrow,short` (any width, `short` optional) forces the size the window and every tile get, for screenshots and checks.
- **Each tile's style.** `TileArea` hands each tile its style for the size it last committed, `ChatStyle.applyingWindowSize(_:)` (in `TileWindowSizeStyle`, read once a tile, not by the rows). The rows read the style from the environment as always, and a style that comes out the same leaves them alone. The palette's timestamp commands go by the style the active tile shows (`WindowSizes.shownLayout(in:settings:)`); Settings and its previews show the person's own. While on, the scroll benchmarks' reports record the window's size, the key tile's and the style it showed.
- **The panes.** The navigation layout follows the window's own width; the message layout follows each tile's. In the Sidebar layout, `PaneDefaults.pick(at:…)` turns the window's committed size into a `PanePick`: at Medium, the sidebar steps back to its rail whenever the member list shows, room or not, the list's room counted beside the rail (`PaneDefaults.panes(…, pick:)`); at Narrow, iPhone and iPad get the panels whatever the size class (`MobileRootView`'s `MobileLayouts`, which also sets `UIState.isCompactLayout`), and the Mac, which has no panels, the rail. A `navigation.whenNoRoom` the person set themselves (Keep Both Lists Open on the rail's menu sets it) wins over the rail, and a window layout chosen for the size wins over both. `MainWindowView` and `RegularMobileLayout` read the pick from `UIState.windowSizes.window` themselves, not from `ChatStyle`, so a pane change never reaches the message rows. A commit's transaction turns animations off, so the panes change at once; the person's own Show Sidebar or member list toggle still slides.
- **The reader's place.** `ChatStyle.ownShape` says when a tile's size, not the person, changed the message style or spacing. Then `MessageListView.sizeRestyled()` puts the row the reader was at back at the top, as an iPhone's change of width does, by that row's own frame (`ListLandingProbe`, `correctLanding`; on the Mac only while the window sizes are on, so its rows are otherwise as they were). At the newest line, the list follows it. A change the person makes goes as it always has.
- **Through a drag, on the Mac.** `WindowSizes.watchDrags(_:)` tells each message list as a drag starts and once its parts have committed. On macOS 27 and later, a list up the conversation holds the row being read by its id through the drag, its top at the top (`MessageListView.dragChanged`), so each frame lays out the rows around it, rows already built, and a restyle in the drag lays them out in place, with nothing to put back. Left to its offset, as a live resize was before, each frame measured the rows at a new width, the stack estimated the rows above anew, the offset reached other rows and built them: the place drifted, as far as the newest line, and the rows built piled up, for a restyle to render every one again on the frame after it (346 to 424 of 1,000 rows here). SwiftUI now and then misplaces a held row as it estimates (by 153 to 3,000 points in one frame), so the list checks it at each change of its scroll geometry and holds it again on the next turn (`checkHeldRow`). Once the drag is over, the row's frame has the last word and the position holds where the list is, not the row (`releaseJumpTarget`), as after a jump. macOS 26 keeps the offset through each change of width, not a row it holds, so the row slipped on most frames, and a restyle that came on a slipped one lost the place: there, as in 2.6, a drag keeps its offset and a restyle puts the row back (`MessageListController.holdsRowsThroughDrags`). iPhone and iPad keep their place by each change of width instead (`widthChanged`).
- **The person's choices in Settings.** By Window Size (`BySizeSection`, closed until opened) sits under the Window Layout cards in Settings → Layout and under the Message Style cards in Settings → Messages, only while the window sizes are on. A menu for each size starts on Automatic, which names Vela's pick for the person's own choice ("Automatic (Columns If It Fits)"); Messages adds Density in Short Windows. `BySizeWords` has the words, the sizes in points at the chat text's size. `SettingsReveal.messagesBySize` (the card's Layout Settings…) and `--settings-section bySize` open it and scroll to it.
- **A window layout for a size.** A window layout chosen for the main window's committed size (`navigation.layoutBySize.*`) takes the place of the person's own: `ChatStyle.applyingWindowLayout(_:)` in the main window's environment (`isPrimary`; Settings shows the person's own), before the title bar's fallback, and only while some size has a choice, so the window's size isn't read otherwise. Code that isn't a view (the commands, their menus, the channel title bar's Hide and Show) reads `UIState.shownWindowLayout(settings:)`; Hide Channel Title Bar with a size's own Tabs on Top changes that size's choice to Tabs in Title Bar. Views never read `settings[.navigationStyle]` or `settings[.chatLayout]` for what's on screen ([Packages/VelaKit/AGENTS.md](../Packages/VelaKit/AGENTS.md#views)).
- **The card.** When a tile's size has Vela show Modern in place of the person's Columns (Vela's pick, not a choice made for the size), `WindowNoticeCandidates.sizeSwitch(app:sizes:)` offers `WindowNotice.sizeSwitch` ([`VelaCore/WindowNotices.swift`](../Packages/VelaKit/Sources/VelaCore/WindowNotices.swift)): "Messages are in Modern here: Columns needs a wider window." It's a card of one line with Keep Columns, Layout Settings… and a × ([Notices](../CONTRIBUTING.md#notices) has its exceptions to the other cards' rules). Its offer, `SizeSwitchOffer`, is answered once for each width class and style (`windowSize.messageStyle.narrow.columns` in the `LaunchRecord`), and carries the tile it's about, which equality leaves out: the card goes in that tile while it's the active one (`WindowNotices.sizeCardTile`, read by `WindowNoticePlacement`), and otherwise where the window's cards go. It comes by the tiles' sizes once they've settled (`WindowSizes.settledTiles`: a frame after the tiles' last commit, never while a change is live), so it never comes during a drag, nor in the pass that restyles, and it waits a second once its size applies and the window is calm. It goes by their sizes a frame after they commit, live or not (`WindowSizes.steppedTiles`), so it goes with Columns, even mid-drag (the maintainer's decision of Dec 26, #144), and while a drag goes on it doesn't move from the active tile to another: moving there is coming there. Keep Columns writes `chat.layoutBySize.<size>` in a transaction without animation, so Columns comes back in the same frame; × keeps Modern. Unanswered, `WindowNoticeCard` puts it away after `SizeSwitchCardTimer`'s 8 seconds (3 after a hover or the keyboard's focus leaves it, or after a drag that outlasted them settles; never with VoiceOver or Switch Control on), fading it out over `SizeSwitchCardTimer.fade` (0.3 s, an opacity change only, so the same with Reduce Motion; a hover or the keyboard's focus meanwhile holds it again) and then removing it at once, through `WindowNotices.timedOut(_:)`: a first timeout is only noted, and a second in a later launch counts as keeping Modern. The person's own layout comes back by itself when the tile is wide enough again, and the card goes with it: no longer applying, it's `WindowNotices.leaving`, still shown where it is while `WindowNoticeCard` fades it out the same way (whatever the pointer, VoiceOver or Switch Control), and the window takes it away after the fade (`SizeSwitchCardTimer.leave`, through `WindowNotices.left(_:)`, nothing recorded): never while a size's commit waits its frame, and in a drag the next part waits a frame after it (`WindowSizes.holdAFrame()`). With VoiceOver on, Columns comes back once the drag ends, and the card goes after that. A sheet in its place (the accessibility text sizes on iPhone and iPad) goes at once. An iPad's window dragged in Stage Manager goes the same way as a Mac's; an iPhone or iPad turning commits once it's over, and the card goes a frame after that.
- **Screenshots and clips** launch with `--window-sizes off` (`website/scripts/screenshots.sh`, `screenshots-ios.sh`, the iOS screenshot and video UI tests, `video-tools/mac-flows.zsh`), so each shows the layout it names at any size. The last `--window-sizes` wins, so a shot can turn them on again, as the iPhone's and iPad's `layout-columns` does with Columns chosen for Narrow windows.

`WindowSizeRulesTests` and `WindowSizeSettingsTests` (VelaStore, so on iOS too) cover the rules and the settings; `WindowSizesTests` the commits; `WindowSizeStyleTests` each tile's style and the commands; and `SizeSwitchHostedTests` a hosted window over 1,000 rows resized by its edge: from 1180 to 740 points and back, with the member list and without, at the newest line and scrolled up, one restyle each way, the newest line or the reading row kept through each within a point; 1180 to 740 and back in one drag, Columns back only once it's let go; and with the sizes off, nothing changes. `PaneDefaultsTests` covers the pick for each size, and `StepBackHostedTests` a 740-point Mac window: the rail by the list, Show Sidebar and Keep Both Lists Open, and the whole sidebar back at 1180, at once. `WindowNoticesTests` covers the card's rules (not the launch's offer, a second's wait, answered for each size and style, fading out and then gone when it no longer applies, unanswered, and for good once it's leaving, the second timeout, following its tile), `WindowSizesTests` when it may come and go (going mid-drag a frame after Columns is back, never coming mid-drag, with VoiceOver after the let-go's restyle, not moving to another tile mid-drag), and `SizeCardHostedTests` the card in a hosted 680-point window: docked, Keep Columns back to Columns at once, × keeping Modern, going by itself, staying with VoiceOver, going with Columns mid-drag (with Reduce Motion and without) and with VoiceOver at the drag's end, no card coming during a drag, and with two tiles, in the active one. `SizeSwitchHostedTests.aDragBackToColumnsTakesTheCardWithIt` prints what the card's going costs mid-drag over 1,000 rows. `BySizeSectionTests` covers By Window Size's words and Automatic's names, a window layout chosen for a size, and the card's Layout Settings… opening the section.

## Concurrency and Performance

### Isolation Rules

- VelaCore, VelaIntelligence, VelaIntents and VelaUI set `defaultIsolation(MainActor.self)`. The app model lives on the main actor, so SwiftUI reads it without hops.
- VelaFoundation, VelaIRC, VelaStore, VelaTheme and VelaMedia are nonisolated by default. Their observable stores, `SettingsStore`, `NetworkConfigStore` and `ThemeStore`, are marked `@MainActor` by hand.
- Value types in main-actor modules that cross actors are marked `nonisolated`, such as `ChatLine`, `BufferID` and `InputCommand`.
- `VelaDatabase` is a `Sendable` class, not an actor. GRDB's `DatabasePool` serializes writes and runs reads in parallel.

### What Leaves the Main Thread

| Work | Where |
| --- | --- |
| Socket I/O, line framing, and the NAT64 lookup of an IPv4 address (`getaddrinfo` synthesizes nothing on the main thread) | `NetworkTransport`, on its own dispatch queue |
| Registration, CAP, SASL, keepalive, flood control | The `IRCClient` actor |
| Database reads and writes | `VelaDatabase`'s async methods |
| Link previews, images, GIF videos, GIF search | The `LinkPreviewService`, `ImageLoader`, `LoopingVideoLoader` and `GIFSearchClient` actors |
| Image decoding and animation frames | `@concurrent` functions in VelaMedia and [`Packages/VelaKit/Sources/VelaUI/Embeds/`](../Packages/VelaKit/Sources/VelaUI/Embeds/) |
| Chat log files | The `ChatLogWriter` actor |
| File watching | `FileWatcher`, on a utility queue; handlers hop back with `Task { @MainActor in … }` |
| Spotlight indexing, message search, settings JSON parsing | Detached tasks |

Two methods read the database synchronously on purpose. `savedHistoryNow()` runs while `AppModel` is created. `buffersNow(networkID:)` serves AppleScript while Vela is launching.

### Patterns That Keep Scrolling Cheap

Vela must scroll smoothly on 2019–2020 Intel Macs and an 8 GB M1. These patterns carry that load:

- **Incremental rows.** `MessageDisplayCache` extends its last result when lines are appended, so a new message costs work for new lines only.
- **Text rendered once.** `MessageTextCache` keeps each line's rendered text. It holds 4,000 lines, or 2,000 on 8 GB Macs (`MemoryBudget`), and trims under memory pressure.
- **Narrow invalidation.** When someone joins, leaves or changes nick, `BufferModel.nickChangeCount` moves. Only lines that mention them render again.
- **Equatable rows.** `DisplayItemRow` is `Equatable`, so SwiftUI skips rows whose inputs didn't change.
- **Reads without subscriptions.** In row bodies, `BufferModel.member(foldedNick:)` and `nickColorIndex(for:palette:)` read raw storage (`_memberMap`, `_lines`). Otherwise every row would re-run on each new line.
- **No observation per frame.** `MessageListController` keeps its scroll bookkeeping `@ObservationIgnored`, so scrolling never re-evaluates rows.
- **Batched side effects.** Messages are written every 400 ms. Replayed history updates unread totals at most every 150 ms.
- **Bounded memory.** A buffer keeps `chat.scrollbackInMemory` lines, at least 200. Media caches are LRU caches sized by `MemoryBudget`.

If you touch the list, its rows or inline media, run [`scripts/benchmark-scroll.sh`](../scripts/benchmark-scroll.sh) before and after, and on an iPhone [`scripts/benchmark-scroll-ios.sh`](../scripts/benchmark-scroll-ios.sh). Vela Dev's Performance HUD (⌥⌘P) counts rows built per second. See [`docs/RELEASING.md`](RELEASING.md#scroll-benchmark) for the baseline.

## Tests

Each module has a test target named after it, such as `VelaCoreTests`, in [`Packages/VelaKit/Tests/`](../Packages/VelaKit/Tests/). `VelaTestSupport` silences beeps, and `VelaTestKit` has shared helpers such as `RunningDeadline`.

- `swift test --package-path Packages/VelaKit` runs everything. Add `--filter VelaCoreTests`, or a suite name, to run less.
- Tests use Swift Testing. The rules for silence, waits and sent clicks are in [`CONTRIBUTING.md`](../CONTRIBUTING.md#tests).
- Protocol tests drive sessions with `MockTransport` from `IRCTransport.swift`. `NetworkSession` takes a `transportFactory` for this.
- `VelaDatabase.inMemory()`, `Keychain.inMemory()` and `AppModel.demo()` give tests models without disk or network. `AppPaths.overrideRoot(_:)` moves every file.
- `VelaUITests` hosts real windows offscreen and sends them keys.
- Some tests need an environment variable, such as `VELA_LIVE_TESTS` for live servers. See [`README.md`](../README.md) and [`CONTRIBUTING.md`](../CONTRIBUTING.md#media-sites).

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs the package tests and builds the app for pushes to `main` and `next` and for pull requests. Longer checks live in [`scripts/`](../scripts/): the scroll benchmark, the message list fuzzer, the media site checks and the updater test.

## Platforms

Vela ships for macOS 26 and later. The iPhone and iPad app, for iOS 26 and later, is coming in Vela 2.0 and is being built on the `vela-2` branch:

- **Everything builds for both, VelaUI included.** The `VelaKit-Core` scheme tests every module but VelaUI on an iPhone Simulator, and CI builds the iOS app as well. VelaUI's tests are still Mac-only.
- **The iOS window is `MobileRootView`** ([`Packages/VelaKit/Sources/VelaUI/Mobile/`](../Packages/VelaKit/Sources/VelaUI/Mobile/)), made of the Mac's own views:
  - With room (an iPad in regular width), it's the Mac's window: the sidebar or tabs, the conversation and the member list side by side.
  - Compact (iPhone, or a narrow iPad window), the conversation fills the screen, and the sidebar and members slide over it, from a button or a swipe. Shared views that behave differently there, such as the header's buttons, read the `compactShell` environment value, which is nil on the Mac.
  - Settings and the other windows of the Mac are sheets. Settings on iOS is `MobileSettingsView`, a list of the same panes (`SettingsPaneView`).
  - The Mac's menus (`VelaCommands`) are iPadOS's menu bar and give iPad the same keyboard shortcuts.
  - The message box is a `UITextView` (`ComposerTextView` in [`Packages/VelaKit/Sources/VelaUI/Input/ComposerTextView.swift`](../Packages/VelaKit/Sources/VelaUI/Input/ComposerTextView.swift)). iOS can't switch autocorrect off for part of the text, so near IRC syntax (`ProtectedTextRanges`, shared with the Mac) it turns autocorrect off and reloads the keyboard, refuses corrections the keyboard makes there anyway, and undoes one that the next keystroke makes protected. Its text rules that don't depend on the text view, such as `:shortcode:` emoji and Tab completion, are in `ComposerEditing`. Each conversation has a message box of its own (`InputBar(...).id(buffer.id)`): one taken out of the window as the conversation changes hands the next one, in its tile, the keys it had (with a keyboard: GameController's, or a key pressed in it since its last touch) and any focus request it never saw (`ComposerUITextView.handOn(in:hadKeys:)`), as the Mac's message box takes the keys as it appears.
  - In the background, Vela keeps running for about 25 seconds (`BackgroundGrace` in `SystemEventsReporter.swift`), then reports `.suspending`. With `connection.keepOpenInBackground` on, `AppModel.systemWillSuspend()` leaves the connections open and pauses their keepalives; back in the foreground, `.resuming` has each check its connection with a PING that only a PONG passes (`IRCClient.verifyConnection(within:)`), and reconnects at once those that don't answer or closed meanwhile. Off, it leaves its networks politely and reconnects when you come back.
- **Shared views use the platform layer** in [`Packages/VelaKit/Sources/VelaUI/Foundation/Platform.swift`](../Packages/VelaKit/Sources/VelaUI/Foundation/Platform.swift):
  - `PlatformColor`, `PlatformFont`, `PlatformImage`, `PlatformView` and `PlatformWindow`, which are the AppKit types on the Mac.
  - `Platform.open(_:)`, `Platform.copy(_:)`, `Platform.reducesMotion`, `Platform.isVoiceOverRunning` and `Platform.appIcon`.
  - `.linkPointer()`, and `.platformColor` on theme colors.
  - `Font.ui(size:weight:design:)` for the interface's text: sizes in the Mac's points, drawn bigger on iPhone and iPad (by 16/13, and following Dynamic Type). The messages' sizes come from `ChatStyle`, which scales them the same way, and keeps rows and tabs big enough to tap there.
- **Mac-only code sits behind `#if os(macOS)`.** That covers:
  - the window shell (`MainWindowView`, window chrome, title bars);
  - menus built from `NSMenu`, the keyboard focus areas and key monitors, and the scroll view probes behind message pinning;
  - the settings.json editor, the theme editor's export, the Dock icon, Sparkle's update UI, Settings → Integrations, AppleScript and the developer tools.
- **Some iOS parts are stand-ins until the iOS app is built:**
  - keyboard navigation, message pinning, the full-screen image viewer, video controls and the KLIPY logos.
- **Sleep, wake and activation come from `AppLifecycle`** ([`Packages/VelaKit/Sources/VelaCore/AppLifecycle.swift`](../Packages/VelaKit/Sources/VelaCore/AppLifecycle.swift)), never from `NSApp` or `NSWorkspace` directly. On the Mac it reads AppKit; on iOS, `MobileRootView` reports its scene phase (`reportsSystemEvents()`).
- **The system light or dark setting comes from `SystemAppearance`.** On iOS, `MobileRootView` reports it from its window scene. That's why the theme's light or dark goes on the window (`windowInterfaceStyle(_:)`) rather than through `preferredColorScheme(_:)`, which SwiftUI applies to the whole scene and would hide the system's setting.
- **`FileWatcher` uses FSEvents on the Mac** and a directory source on iOS, where only the Files app and iCloud change Vela's files from outside.
- **Which edition is running comes from `AppEdition`** in VelaFoundation: `.direct` (the download, with Sparkle) or `.appStore`, read from the `VelaEdition` Info.plist key. iPhone and iPad are always `.appStore`, and a Mac build without the key is `.direct`. App Store builds show the Community Terms before anything else: `CommunityTerms` in VelaCore has their text and decides when they show, and `CommunityTermsView` in [`Packages/VelaKit/Sources/VelaUI/Welcome/`](../Packages/VelaKit/Sources/VelaUI/Welcome/) draws them.
- **Availability checks name both platforms:** `#available(macOS 27, iOS 27, *)`. With only `macOS 27`, the check passes on every iOS version.

## Where Do I Find…

| Task | Start here |
| --- | --- |
| Add a slash command | [`Packages/VelaKit/Sources/VelaCore/InputCommand.swift`](../Packages/VelaKit/Sources/VelaCore/InputCommand.swift) (a case, `parse`, `knownCommands`), then `NetworkSession.perform(_:in:replyTo:)`. Document it in [`website/reference/slash-commands.md`](../website/reference/slash-commands.md). |
| Handle a server command or numeric | `handle(_:batch:)` and `handleNumeric` in [`Packages/VelaKit/Sources/VelaCore/NetworkSession.swift`](../Packages/VelaKit/Sources/VelaCore/NetworkSession.swift) |
| Request an IRCv3 capability | `IRCClient.defaultCapabilities` in [`Packages/VelaKit/Sources/VelaIRC/IRCClient.swift`](../Packages/VelaKit/Sources/VelaIRC/IRCClient.swift) |
| Add a setting | A key and a `SettingsCatalog.all` entry in [`Packages/VelaKit/Sources/VelaStore/SettingKeys.swift`](../Packages/VelaKit/Sources/VelaStore/SettingKeys.swift), metadata in `SettingsMetadata.swift`, and a pane in [`Packages/VelaKit/Sources/VelaUI/Settings/`](../Packages/VelaKit/Sources/VelaUI/Settings/). `SettingsCatalogTests` counts the keys. |
| Add a media site | [`Packages/VelaKit/Sources/VelaMedia/MediaSites.swift`](../Packages/VelaKit/Sources/VelaMedia/MediaSites.swift). Follow [the steps in CONTRIBUTING](../CONTRIBUTING.md#adding-or-changing-a-site). |
| Add a theme | A JSON file in [`Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/`](../Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/). See [CONTRIBUTING](../CONTRIBUTING.md#contributing-a-theme). |
| Add a theme token | `ThemeRegistry.swift` and `ThemeKey.swift` in [`Packages/VelaKit/Sources/VelaTheme/`](../Packages/VelaKit/Sources/VelaTheme/), then regenerate the schema with `vela-theme-tool` |
| Change the message row | [`Packages/VelaKit/Sources/VelaUI/Chat/Messages/`](../Packages/VelaKit/Sources/VelaUI/Chat/Messages/): `MessageRowView.swift` for layouts, `EventRows.swift` for events, `MessageTextRenderer.swift` for text |
| Add an App Intent | [`Packages/VelaKit/Sources/VelaIntents/Intents/`](../Packages/VelaKit/Sources/VelaIntents/Intents/), with `@Dependency` for `AppModel`. Phrases go in [`Vela/VelaShortcuts.swift`](../Vela/VelaShortcuts.swift). |
| Add an AppleScript term | [`Vela/Vela.sdef`](../Vela/Vela.sdef) first. Read [the rules for the extensions](../CONTRIBUTING.md#working-across-vela-and-the-extensions). |
| Add a menu item or palette command | [`Packages/VelaKit/Sources/VelaUI/Commands/VelaCommandCatalog.swift`](../Packages/VelaKit/Sources/VelaUI/Commands/VelaCommandCatalog.swift) |
| Add or change a network Vela knows (presets, Quick Connect, Report) | `KnownNetworks.all` in [`Packages/VelaKit/Sources/VelaCore/Discovery/KnownNetworks.swift`](../Packages/VelaKit/Sources/VelaCore/Discovery/KnownNetworks.swift). Check each value on the network's own website, and note where in a comment. |
| Change how joining a channel on a new network works (Quick Connect) | `ChannelDiscovery.join` in [`Packages/VelaKit/Sources/VelaCore/Discovery/ChannelDiscovery.swift`](../Packages/VelaKit/Sources/VelaCore/Discovery/ChannelDiscovery.swift) (with its optional SASL login, `ChannelDiscovery.Login`), the numerics and failed logins it reads in `NetworkSession+JoinOutcome.swift`, and the sheet in [`Packages/VelaKit/Sources/VelaUI/Discover/QuickConnectSheet.swift`](../Packages/VelaKit/Sources/VelaUI/Discover/QuickConnectSheet.swift). What's typed in it, its phase and the join under way are a `QuickConnectModel`, which outlives the view: on iPhone and iPad a new text size builds the view again. `ChannelBrowserDialogs` presents it, from outside what a new text size builds again (the window's on iOS, `MobileRootView`); the window's own presents it for channel links too (see [How a Link Is Followed](#how-a-link-is-followed)) |
| Change links: `vela://` links and channel links (`https://velairc.app/join/?server=…&channel=…`) | See [How a Link Is Followed](#how-a-link-is-followed). The format of channel links, and what they may give, is `JoinLink` in [`Packages/VelaKit/Sources/VelaCore/Discovery/JoinLink.swift`](../Packages/VelaKit/Sources/VelaCore/Discovery/JoinLink.swift); reading every link is `VelaLink.parse` in [`Packages/VelaKit/Sources/VelaIntents/Automation/VelaLink.swift`](../Packages/VelaKit/Sources/VelaIntents/Automation/VelaLink.swift). The associated domain (`applinks:velairc.app`) is in every entitlements file but `Vela/Vela-Local.entitlements`. |
| Change what happens when a network turns the login down | `IRCClientConfig.saslRequired`, which `AppModel.clientConfig(for:)` sets for every network with a SASL login, and `NetworkSession.stoppedAtLogin`, which keeps it from reconnecting until the login changes (`AppModel.updateNetwork`) or you reconnect. A login whose password isn't in the keychain stops before connecting: `AppModel.missingLogin(for:)` (a `SessionHost` method) gives `LoginRefusal.passwordMissing`, and `AppModel.connectNetworksWhosePasswordArrived()` looks again as Vela becomes active. The connection bubble (`Chat/ConnectionBubble.swift`) says so, with Edit Network… |
| Change the first launch, Choose a Nickname or Customize Appearance | `SetupGuide` and its flows; see [The Setup Guide](#the-setup-guide). Demo mode's arguments are in `SetupGuideDemo.swift` and the header of [`scripts/demo-screenshot.sh`](../scripts/demo-screenshot.sh). |
| Change what happens when a nickname is taken | See [When a Nickname Is Taken](#when-a-nickname-is-taken). `NickRequestTests` and `IRCClientTests` cover it. |
| Change what iCloud sync shares | `SyncGroup` and `SyncScope` in [`Packages/VelaKit/Sources/VelaStore/Sync/SyncSettings.swift`](../Packages/VelaKit/Sources/VelaStore/Sync/SyncSettings.swift), and `SyncMerge.deviceOnlyNetworkFields` for network fields |
| Change the database schema | Append a migration in [`Packages/VelaKit/Sources/VelaStore/DatabaseSchema.swift`](../Packages/VelaKit/Sources/VelaStore/DatabaseSchema.swift); never edit a shipped one |
