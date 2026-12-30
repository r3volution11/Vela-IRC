# VelaKit

Almost all of Vela's code lives here: nine modules, two command-line tools and their tests. [docs/ARCHITECTURE.md](../../docs/ARCHITECTURE.md) maps the modules and follows a message from the socket to the screen. This file is what to keep in mind while changing them; the root [AGENTS.md](../../AGENTS.md) applies too.

A code change that people can see or configure isn't done until velairc.app says so. Update the [website](../../website/AGENTS.md) and `CHANGELOG.md` in the same pull request, and `RELEASE-NOTES.md` when it's a highlight or a fix people would notice ([Done Means](../../AGENTS.md#done-means), item 5). What's New shows the running version's section of `RELEASE-NOTES.md` (`VelaUI/WhatsNew/ReleaseNotes.swift`), never `CHANGELOG.md`, and `WhatsNewUITests` keeps every section short.

## Concurrency

- **Swift 6, strict concurrency.** VelaCore, VelaIntelligence, VelaIntents and VelaUI default to `@MainActor`. Protocol, storage and media code is nonisolated or actor-based.
- **Keep the main thread for the UI.** Parsing, disk, image decoding and downsampling, and link previews happen off it ([What Leaves the Main Thread](../../docs/ARCHITECTURE.md#what-leaves-the-main-thread)).

## Views

- **Colors come from theme tokens** (`theme[ThemeKey.…]`). A new surface gets a token in `ThemeRegistry`, with dark and light defaults. Then regenerate the schema and the token table, which `ThemeSchemaTests` compare with the registry. From this folder:
  - `swift run vela-theme-tool schema > ../../schemas/vela-theme.schema.json`;
  - `swift run vela-theme-tool tokens`, pasted between the markers in `docs/THEMES.md`.
- **Tag new surfaces for the inspector** with `.devTag("Name", tokens: […])`, after their padding and background. It costs nothing in Release.
- **Size text with `.font(.ui(size:))`,** never `.font(.system(size:))`, so it follows Dynamic Type on iPhone and iPad. What a finger taps is at least 44 points tall there.
- **Read Vela's accessibility answers, not the system's:** `\.reducesMotion`, `\.differentiatesWithoutColor`, `\.underlinesLinks` and `\.increasesContrast`. Dim and strengthen through `ContrastStrength`, and say what changes out of sight with `StatusAnnouncement` ([Accessibility](../../CONTRIBUTING.md#accessibility)).
- **Hide from VoiceOver on a condition with `.accessibilityHidden(true, isEnabled: condition)`,** never `.accessibilityHidden(condition)`. On iOS, an ancestor's `.accessibilityHidden(false)` undoes every `.accessibilityHidden(true)` under it: the window's, while no palette was open, left the conversation under an iPhone's sidebar in VoiceOver's reach.
- **A menu labeled with words and a symbol, whose name for VoiceOver isn't the words, takes a `NamedMenuLabel`,** with the menu's `.accessibilityLabel` too (and `describesImage: false` for `.menuStyle(.button)`). With a plain `Label`, once the window has been in the background, AppKit's menu button takes the words for its title, which VoiceOver reads first ("Presets, menu button"), and on macOS 27 a borderless menu is described by its symbol ("List"). A test sends its window to the background and back with `KeyLikeWindow.answersAsKey`, as `NamedMenuLabelHostedTests` does (#220).
- **A button that's there only for its keyboard shortcut ends with `.shortcutOnly()`,** never `.opacity(0)` or `.hidden()`. On a Mac with keyboard navigation on, Tab stops at every button, drawn or not, and an invisible one shows no focus ring: the ⌘1…⌘9 buttons held Tab for nine presses on the way into Set Up Vela. On iPhone and iPad it also keeps them out of what XCUITest finds (see Test Quirks). `ShortcutOnlyButtonTests` checks the sources.
- **Views that draw messages or panes read the style the window shows, never the setting.** A tile's size can show Modern for Columns, and a window's size its own window layout (Vela 2.7's window sizes): message views read `style.layout` (and the spacing) from `\.chatStyle`, the window's chrome `style.navigationStyle` and `style.tabPlacement`, and what isn't a view (commands, menus) `UIState.shownWindowLayout(settings:)` or `WindowSizes.shownLayout(in:settings:)`. Never `settings[.chatLayout]`, `settings[.navigationStyle]` or `settings[.tabsPlacement]` for what's on screen; only Settings, which shows the person's own, and what writes them, read those ([Window Sizes](../../docs/ARCHITECTURE.md#window-sizes)).
- **Use the platform layer before AppKit or UIKit:** `PlatformColor`, `Platform.open(_:)`, `Platform.copy(_:)` and `.linkPointer()`. Mac-only code goes behind `#if os(macOS)`, an availability check names both platforms (`#available(macOS 27, iOS 27, *)`), and a button that would do nothing on iOS isn't shown there.
- **Automation modes never take the focus.** Demo, benchmark and screenshot modes don't call `NSApp.activate` or `makeKeyAndOrderFront`; a window that must stay visible uses `orderFrontRegardless()`.

## Lists That Scroll

The message list, the member list and the sidebar must stay smooth on a 2019 Intel Mac and an 8 GB M1.

- **No per-row extras:** avoid geometry readers, `onGeometryChange`, AppKit overlays, formatters and rebuilding attributed text in a row. Cache by line id and the inputs that matter, and do work when it's needed (at right-click, not on every draw).
- **Don't let observation reach every row.** Row bodies read raw storage where [Patterns That Keep Scrolling Cheap](../../docs/ARCHITECTURE.md#patterns-that-keep-scrolling-cheap) says so, and scroll bookkeeping stays `@ObservationIgnored`.
- **Media:** decode off the main thread, pause offscreen players and animations, and size caches with `MemoryBudget`.
- **Measure before and after** with `scripts/benchmark-scroll.sh`, and on iOS `scripts/benchmark-scroll-ios.sh`. Compare full runs, not a sweep alone: a sweep starts with cold caches. A change to how the list scrolls (its position, anchors or stack) also gets `scripts/fuzz-message-list.sh` on macOS 26, in a VM.
- **The sidebar's and the tabs' rows** have `SidebarAndTabsBenchmark`, in an optimized build with its counters (the command is in the suite's comment). It drags a sidebar of 300 conversations and a row of 40 tabs through 30 widths and scrolls them, step by step. Run it before and after, interleaved, and compare the instructions retired: times move with the core a run lands on. `ViewThatFits` in a row measures every way it tries on every pass; a `Layout` that keeps what it measured in its cache doesn't.

## Settings

- **A setting is a `SettingKey`** in `VelaStore/SettingKeys.swift`, listed in `SettingsCatalog.all`, with its pane, title and ranges in `SettingsMetadata.swift` ([Settings and Their Metadata](../../docs/ARCHITECTURE.md#settings-and-their-metadata)). The settings editor, the default settings file and velairc.app's settings reference all come from these: run `npm run generate` in `website/` after adding or changing one.
- **People's files keep working.** Renaming or removing a key needs a `SettingsMigration` rule, and a change that would break people's files waits for a major version, called out in the CHANGELOG.
- **Decide whether it syncs.** `SyncScope` and `SyncGroup` in `VelaStore/Sync/SyncSettings.swift` say which keys iCloud sync shares, and which a device can keep for itself.
- **`settings.json` is edited in place,** keeping people's comments and formatting (`SettingsFileWriter`): never rewrite the whole file.

## Intelligence

- **On the device first.** Catch Me Up, Recap and translation run on Apple Intelligence; the AI providers people add themselves are optional.
- **Prompts carry only what the model needs:** the message lines, the user's own nick where "you" needs it, and the instructions. Never a channel or network name, which can trip safety checks on its own and is metadata the model doesn't need. `CatchUpEngineTests.promptsNeverNameTheChannelOrNetwork` and `RecapPrivacyTests` guard it; keep a test like them for any new prompt.

## Media Sites

`VelaMedia/MediaSites.swift` is the source of truth for the sites whose links Vela shows inline. It feeds velairc.app's Supported Media Sites page, the offline `MediaSitesTests` and the live checks. To add or change a site, follow [Media sites](../../CONTRIBUTING.md#media-sites).

## Tests

- **One target per module** (`Tests/<Module>Tests`). `VelaTestKit` has the shared helpers (`RunningDeadline`, the `.savesToLoginKeychain` trait); `VelaTestSupport` silences the run.
- **Hosted UI tests** (`VelaUITests`) open real windows offscreen and send them keys and clicks. Clicks go through `withKeyboardModifiers(event.modifierFlags) { NSApp.sendEvent(event) }`, so a key someone holds while working doesn't change them.
- **Keychain tests** use a throwaway service of their own, never Vela's.
- **A hint that tells people to type a command gets a case in `CommandHint`** (`VelaUITests/CommandHintTests.swift`): a placeholder, a status or error line, a tip, an example. Its test sets up the state that shows it and types the command as the hint writes it, and it must do what the hint says, with no usage line or error. A message box placeholder names its command in `InputBar.Availability.command(in:)`, and usage lines are run filled in. `CommandHintTests` reads the sources and fails on text that names a `/command` with no case; text that only says what a command does goes in its `mentions`.
- **Mind both platforms:** `xcodebuild test -scheme VelaKit-Core` runs every module but VelaUI on an iPhone Simulator, as CI does, and it hides Swift Testing's failure details. Reproduce a failure there locally. VelaUI builds for iOS only as part of the `Vela-iOS` app (`xcodebuild build -project ../../Vela.xcodeproj -scheme Vela-iOS -destination 'platform=iOS Simulator,name=iPhone 17'`).

### Test Quirks

- **CI's Mac has Reduce Motion and Reduce Transparency on,** and is a 3-core virtual Mac with about 7 GB, so `MemoryBudget` halves its caches. Reproduce a CI-only failure with `hosted.app.settings[.accessibilityReduceMotion] = .on` (and Reduce Transparency or Differentiate Without Color as fits), and slow a run down with `taskpolicy -b swift test …`. CI's iOS Simulator has both settings off.
- **A stopped main run loop ends `swift test`, quietly.** The test runner's main thread runs a bare `CFRunLoopRun()` and exits with status 0 as soon as it returns: the rest of the run is skipped, with no failure and no last line. AppKit stops that run loop whenever an event is posted to the queue, to hand it to the event loop, which in Vela carries on: `NSApp.postEvent`, and AppKit's own, such as the spelling guesses that come up after a pause by a misspelled word. Send events with `window.sendEvent` or `NSApp.sendEvent`, never post them, and turn text checking off in a message box a test leaves bits of words in, as `MessageListFuzzTests` does (#64).
- **macOS 26 draws selectable text two ways:** as `TextInteraction` views, or as `SwiftUI.SelectionTextField`, which tracks the mouse in its own loop. Synthetic clicks on the second can hang, and tests that look for `TextInteraction` fail with it, so such tests are limited to macOS 27 and later: mark them `.needsTextInteraction`, and keep a sent click off message text on 26 (as `scrollingAnotherTileLeavesTheKeysWhereTheyAre` does).
- **macOS 26's SwiftUI names things differently in AppKit:** a `TextField`'s prompt is its `placeholderString` (27 sets `placeholderAttributedString`), and a `Menu` button's name is its accessibility label, with an empty title. A test that finds a control by either reads both.
- **XCUITest's tree on iOS isn't VoiceOver's.** SwiftUI lists a view hidden with `accessibilityHidden(true)` among the elements it gives UI automation (`automationElements`), marked hidden, and XCUITest finds it, at least outside a scroll view: the image viewer's button for Esc was a second "Close" (#198). To see what VoiceOver reaches, walk UIKit's accessibility elements from inside the app (`accessibilityElements`, or `accessibilityElementCount()` and `accessibilityElement(at:)`), with a temporary probe.
- **The iOS Simulator's keyboard:** `typeKey(.return)` and `typeKey(.escape)` never reach the app. Send ⌘. for Esc (UIKit turns it into `UIKeyCommand.inputEscape`), and tap a row for Return. `typeText` switches to the on-screen keyboard; afterwards hardware `typeKey` presses stop arriving, and later tests act as if a hardware keyboard is attached. Type with `typeKey`, letter by letter. On iOS 27.2, `typeKey` with ⌘+ or ⌘− reaches the app in some runs and not in others, on the same code: check a zoom with ⌘= and ⌘0.
- **Text recognition in the iOS 27.2 Simulator** can find no text at all in a crop where a picture sits beside the words: Vision's accurate pass returned nothing for Choose a Layout's Columns row, though it read the name cropped alone, and the fast pass read it (#202). A test that reads the screen with Vision tries `.fast` where `.accurate` finds nothing (`LargeTextTests.recognizedText`).
- **`UserDefaults` is shared** between `swift test` runs that run at the same time, so a test that reads it can fail when two runs overlap.
- **A blinking caret can keep XCUITest waiting.** In the iOS 27.2 Simulator, with the on-screen keyboard up (as it comes up now and then, between hardware keys), the caret blinking in Advanced's search field kept XCUITest from ever seeing the app idle: each key and tap waited out a minute ("App animations complete notification not received") before going on. Keep the steps in a focused field few, as `SettingsSearchKeysTests` does.
