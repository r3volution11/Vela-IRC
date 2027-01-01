# Contributing to Vela

Thanks for helping build Vela! This guide covers the basics. [AGENTS.md](AGENTS.md) is the short version: what "done" means, the rules that always apply, and what only the maintainer runs. Most coding agents read it on their own, along with the `AGENTS.md` files in `Packages/VelaKit/`, `website/` and `scripts/`.

## Getting started

1. Install **Xcode 27** or later. Vela targets **macOS 26+**.
2. Clone the repo and open `Vela.xcodeproj`, or work on the package directly:
   ```sh
   swift build --package-path Packages/VelaKit
   swift test  --package-path Packages/VelaKit
   ```
3. Almost all code lives in `Packages/VelaKit`. The `Vela/` app target is intentionally tiny. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) maps the modules and follows a message from the socket to the screen.
4. Run the app with `scripts/run.sh --dev` (or ⌘R in Xcode). Debug builds are a separate app, **Vela Dev** (bundle id `io.github.r3volution11.Vela.dev`, with its own icon: the Sunrise colorway with two more stars), with their own sandbox: settings, networks, history and Keychain items. They never touch the Vela you use every day, and the two can run at the same time. To try things without any network, add `--demo`. Demo mode skips the Community Terms that App Store builds show at first launch: add `--community-terms` to see them (**Agree** isn't saved), and on a Mac, `--edition app-store` runs the demo as the Mac App Store edition (no Updates, and a download link for the Alfred workflow) or `--edition direct` as the download. The store edition itself is the `Vela-AppStore` scheme (see [docs/RELEASING.md](docs/RELEASING.md#the-mac-app-store-edition)). Vela Dev also has a **Developer** menu: an element inspector, layout outlines, a performance HUD and a state simulator (see [Developer tools](#developer-tools-vela-dev)).
5. **Stop the Keychain prompts after each build:** if you have an Apple Development or Developer ID certificate, run `scripts/dev-signing.sh` once. Vela Dev is signed ad hoc by default, and the Keychain trusts an ad hoc app only for that exact build, so after every rebuild it asks for your password once per saved password and channel key. The script writes the git-ignored `Config/Signing.xcconfig`, which signs Vela Dev with your certificate instead, so every build has the same identity. Choose **Always Allow** once more, and later builds won't ask. `scripts/dev-signing.sh --remove` goes back to ad hoc. For iCloud sync in Vela Dev, it also needs a provisioning profile: with an Apple Development certificate, `scripts/dev-signing.sh --make-profile` has Xcode make one (your Mac must be registered in your developer account); with a Developer ID certificate, make a Developer ID profile for Vela Dev in your developer account and install it first. Without one, Vela Dev runs as before and says sync isn't available.
6. GIF search in local builds needs Vela's KLIPY key, kept out of the repository: maintainers run `scripts/klipy-key.sh --local` once, which writes it from 1Password to the git-ignored `Config/Secrets.xcconfig`. Without it, use your own free key from [KLIPY](https://partner.klipy.com) in **Settings → Media → GIFs**.

## Code guidelines

- **Swift 6 with strict concurrency.**
  - `VelaUI`, `VelaCore`, `VelaIntelligence` and `VelaIntents` default to `@MainActor`.
  - Protocol, storage and media code is nonisolated or actor-based.
- **Every source file starts with the MPL-2.0 header:**
  ```swift
  // This Source Code Form is subject to the terms of the Mozilla Public
  // License, v. 2.0. If a copy of the MPL was not distributed with this
  // file, You can obtain one at https://mozilla.org/MPL/2.0/.
  ```
- **Never hard-code colors in views.** Every color comes from the current theme via a token, such as `theme[ThemeKey.chatBackground]`. If you need a new surface, add a token to `ThemeRegistry` with dark and light defaults (usually a reference to an existing token) and regenerate the schema:
  ```sh
  swift run --package-path Packages/VelaKit vela-theme-tool schema > schemas/vela-theme.schema.json
  ```
- **Tag new surfaces for the inspector.** A new kind of row, bar or panel gets a `.devTag("Name", tokens: […])` after its padding and background, naming the tokens it draws with (see [Developer tools](#developer-tools-vela-dev)). It costs nothing in release builds.
- **Tests use Swift Testing** (`import Testing`), and they make no sound (see [Tests](#tests)). Protocol code should be covered by `MockTransport`-driven tests.
- **Scrolling has a budget.** Vela must scroll smoothly on the slowest Macs it supports (2019–2020 Intel Macs, an 8 GB M1). If you change the message list, its rows or inline media, run `scripts/benchmark-scroll.sh` before and after: it scrolls a big, fixed channel in a Release build and compares the numbers with `benchmarks/scroll-baseline.json`. Its window is invisible and never takes the focus or the pointer, so you can keep working while it runs (about 12 minutes). On iPhone and iPad, `scripts/benchmark-scroll-ios.sh --device <name>` does the same on your own device, against `benchmarks/scroll-baseline-ios.json`. See [docs/RELEASING.md](docs/RELEASING.md#scroll-benchmark). A change to the sidebar's or the tabs' rows gets `SidebarAndTabsBenchmark` before and after, in an optimized test build (the command is in the suite's comment): it resizes and scrolls a sidebar of 300 conversations and a row of 40 tabs offscreen, and reports each step's wall time, main-thread CPU, instructions retired and how many rows were built and laid out.
- **The message list mustn't freeze.** On macOS 26, SwiftUI's lazy stack could lock up the main thread for good when the list kept its bottom in place through size changes (see `sizeChangeAnchor` in `MessageListView.swift`), and when a short conversation's rows ran just past the list's height, in a tile, which is why such a conversation is laid out whole there (see `ListStackChoice` in `ScrollPinning.swift`). On iOS 26 it could lay the same rows out without end, at full CPU, scrolled up with a tall row at the list's bottom edge, while the scroll view aligned the rows to its bottom, which is why iOS sits a short conversation on the message box another way (see `ListBottomAlignment` in `MessageListView.swift`). If you change how the list scrolls (its scroll position, anchors or stack), run `scripts/fuzz-message-list.sh --stress --hours 2` on macOS 26, in a VM: it drives the real list as fast as it goes, a few runs at a time, samples any run that stops, and says how any run that ends early ended (its status, the stack that called `exit()`, and what the system logged). Before the fix it froze about once every dozen runs of 45 seconds. The test behind it, `MessageListFuzzTests`, runs only with `VELA_LIST_FUZZ=1`.
- **Document it on velairc.app, in the same pull request.** The website is Vela's user manual. Whenever a feature, setting, command, shortcut or visible behavior is added, changed or removed, update:
  - the pages that mention it in `website/` (search every page for the old names);
  - the generated reference (`npm run generate` in `website/`);
  - `CHANGELOG.md` (every detail, for contributors, with the pull request and the code: see [The Changelog](#the-changelog)), the README and the ROADMAP where they mention it;
  - `RELEASE-NOTES.md`, the short notes people read, when it's a highlight or a fix people would notice ([AGENTS.md](AGENTS.md#rules-that-always-apply));
  - the screenshots it changes.

  `npm run impact -- --diff` in `website/` lists what to look at (see [The Feature Map](#the-feature-map)). Add what's missing when you find a gap, even one your change didn't make. Then run `npm run docs:build && npm run docs:check && npm test` in `website/`. See [AGENTS.md](AGENTS.md#done-means) and [website/AGENTS.md](website/AGENTS.md).
- Keep pull requests focused. One feature or fix per PR is easiest to review.

### The Changelog

`CHANGELOG.md` is the detailed record, for anyone working on Vela; `RELEASE-NOTES.md` has the short notes people read. Under each version's `## <version> - <date>` heading:

- **Each entry is a bullet with a bold lead,** saying the change as people would see it, then every detail: where it is, what it does, its settings.json keys and the guide page about it.
- **It ends with where it came from,** in parentheses: its pull requests, the issues they fix and the main code, a semicolon between each, as in ``([#160]; issue [#144]; `VelaStore/WindowSizeSettings.swift`: `SettingKey.navigationFitToWindowSize`, `VelaUI/Foundation/WindowSizes.swift`)``. A path that starts with a module's name is under `Packages/VelaKit/Sources/`; any other starts at the repository's root. Add the pull request's number once it's open.
- **Each `[#n]` is a reference link,** defined in a list at the end of the version's section: `[#160]: https://github.com/r3volution11/Vela-IRC/pull/160`, or `/issues/` for an issue. GitHub links a bare `#160` in issues and pull requests, but not in a file.
- **What only contributors see,** such as tests, CI, scripts, release tooling and the docs tooling, goes under `### For Contributors` at the end of the version's section, a line each, with its pull request.

The release scripts read only the headings (`## <version> - <date>`) and whether a section has entries, and the release notes come from `RELEASE-NOTES.md`, so none of this reaches what people read ([docs/RELEASING.md](docs/RELEASING.md#release-notes)).

### Notices

Anything Vela brings up on its own follows one formula: **a sheet asks, a card offers, a capsule tells.** The pieces are in `VelaUI/Notices/`.

| Tier | Surface | Today |
| --- | --- | --- |
| Decide, one conversation | A pane sheet (`NoticePaneSheet`): drops from the top of that conversation's pane and dims only it. The sidebar, other networks and other panes keep working. | A taken nickname |
| Decide, the whole app | A window sheet (`noticeWindowSheet`) | — |
| Offer, or lasting app status | A card (`NoticeCard`, `WindowNotices`): 340 pt in the bottom-trailing corner just above the message box, the list making room for it | Message history kept, Set Up Vela for upgraders, a window size's message style |
| Status that passes | A capsule (`NoticeCapsule`, `ConnectionBubble`, `NickRequestTop`) | Connection, links, Undo, networks brought from iCloud at first launch |

- **One breakpoint.** Where the conversation is narrower than 560 pt, a card docks above the message box instead of floating in the corner.
- **Cards wait their turn.** Status cards come first. At most one offer shows a launch, never in the first seconds, while you type, or over a sheet, the palette or another question. A card that no longer applies goes by itself.
- **Dismissal.** A question always has a safe choice (Not Now, Cancel) that Esc, ⌘. and the VoiceOver escape gesture pick. An answered card stays answered on that device (`LaunchRecord`, never synced); an offer shows once ever.
- **An offer that comes of what you just did** (the one so far: Vela showing Modern in place of Columns in a window too narrow for it) is a card of one line with a × (`NoticeWords.line`), and the exceptions are its own:
  - It doesn't count as the launch's offer, and it comes a second after the change settles (never during a resize or a turn) rather than after the launch's few seconds.
  - It goes with what brought it: once the person's own style is back (Columns, with room for it again), it fades out over 0.3 seconds, as when it goes by itself, a frame or more after the restyle, even mid-drag, and then what's below closes the gap, never in a pass that commits a size (`WindowNotices.leaving`). It isn't answered by going, and a sheet in its place goes at once.
  - It shows once ever for each size and style; Keep Columns, Layout Settings… and × all answer it, and × (with Esc and the VoiceOver escape gesture) is its safe choice, keeping what Vela picked.
  - Unanswered, it goes by itself after about 8 seconds (3 after the pointer or the keyboard's focus leaves it), keeping what Vela picked: a choice that undoes itself if you don't confirm it, as a TV's or a Mac's display resolution does. Going by itself, it fades out over 0.3 seconds (the same with Reduce Motion, since it only fades), then what's below closes the gap at once; answered, it goes at once like every notice. Gone by itself once, it can come at a later launch; a second time counts as an answer. It never goes by itself while VoiceOver or Switch Control is on (`SizeSwitchCardTimer`).
  - With tiles, it shows in the tile it's about when that's the active one, otherwise where the window's cards go. At the largest text on iPhone and iPad it's a sheet like any other card's, with no timer; swiping it away is its ×.
- **Never stop the whole window for one conversation's question.** A pane sheet keeps the rest of the app working.
- **Accessibility.** A sheet takes the VoiceOver focus and keeps the keyboard inside it; a card is announced and reachable in the window's order. At the largest text on iPhone and iPad, anything that asks becomes a real sheet whose words scroll above buttons pinned at its foot, and capsules stack and wrap by word. Notice text uses the theme's foreground colors, never a shadow behind text (a shadow goes on the background shape only), and nothing is told by color alone.

## Tests

`swift test --package-path Packages/VelaKit` runs every test target.

**Every module also builds for iOS.** All but VelaUI are tested on an iPhone Simulator with the `VelaKit-Core` scheme, and CI runs this too:

```sh
cd Packages/VelaKit
xcodebuild test -scheme VelaKit-Core -destination 'platform=iOS Simulator,name=iPhone 17'
```

Install a Simulator runtime first (Xcode → Settings → Components, or `xcodebuild -downloadPlatform iOS`). VelaUI builds for iOS too, though its tests are Mac-only for now; CI builds the whole iOS app.

**Test runs make no sound.** The hosted UI tests open real windows (offscreen) and send them keys and commands, and one with nothing to do beeps: Tab with no completion, an arrow past the end of the message list, a command nothing handles. So:

- **App code beeps through `Beep`:** `Beep.play()` (`VelaUI/Foundation/Beep.swift`), never `NSSound.beep()` or `NSBeep()` itself. `SilentTestRunTests` fails when a file in `Packages/VelaKit/Sources` or `Vela/` beeps directly.
- **The test run silences every beep once,** as the test bundle loads and before any test runs, so suites need no setup. `VelaTestSupport` (`Packages/VelaKit/Tests/VelaTestSupport`) turns `Beep` off, and AppKit's alert sound too: AppKit beeps by itself, through `NSBeep()`, for a key or a command nothing handles. `VelaUITests` links it; a new test target that opens windows or sends keys should too. `SilentTestRunTests` fails if the run isn't silent.
- **No test relies on a real beep.** To count beeps, swap the hook and put it back afterwards (`Beep.sound = { … }`), or a controller's own, like `MessageListController.beep`.
- **For work that's about sound,** keep it on: `VELA_TEST_SOUNDS=1 swift test --package-path Packages/VelaKit`.

**Waits count running time.** A test that waits for something checks for it on the main actor with `RunningDeadline` from `VelaTestKit` (`Packages/VelaKit/Tests/VelaTestKit`; `waitUntil` in `VelaCoreTests` wraps it), never with a bare sleep or a wall-clock deadline. A target's tests run at once and share the main actor, so under load a test can wait seconds for a turn there, and a wall-clock limit runs out though nothing it watched was slow.

**Sent clicks bring their own modifier keys.** SwiftUI's selectable text takes a click's modifiers from the keyboard as it is (`NSEvent.modifierFlags`), not from the event, so a click a test sends while you hold ⌘ or ⇧ (working on something else during a run) selects like a ⌘- or ⇧-click. Hosted tests that click text send their events with `withKeyboardModifiers(event.modifierFlags) { NSApp.sendEvent(event) }` (`VelaUITests`), which stands in the event's own modifiers while it's handled.

A test that saves to the real login keychain (under a throwaway service of its own, never Vela's) takes the `.savesToLoginKeychain` trait from `VelaTestKit`. It skips the test where the keychain is locked, as over SSH in a test VM, where every save fails with "User interaction is not allowed".

To check that a run is silent, watch the alert sounds macOS plays while it runs. There's one line per sound, naming the process that asked for it (`swiftpm-testing-helper` or `xctest` for a test run). Look for `Incoming Request`: the `audio file path` line appears only when the sound is first loaded, not for every beep.

```sh
/usr/bin/log stream --style compact --predicate 'process == "systemsoundserverd" AND eventMessage CONTAINS "Incoming Request"'
```

### What CI Runs

CI (`.github/workflows/ci.yml`) runs on every pull request and on pushes to `main`, `next` and `vela-2`. Its Mac jobs run on GitHub's `xcode-27` runner, a small, slow virtual Mac: there Build & test and iOS core take about half an hour each, and the iOS accessibility audit about an hour, and GitHub runs only one or two of them at a time. A pull request's Mac jobs can run on the maintainer's Mac instead ([Where the Mac Jobs Run](#where-the-mac-jobs-run)), and you can run CI on your own Mac ([Running CI on Your Own Mac](#running-ci-on-your-own-mac)). Either way, a pull request runs only the jobs its files need. The first job, "What changed", decides with `scripts/ci-changes.mjs`:

| Job | On a pull request, it runs when the change touches |
| --- | --- |
| Build & test, iOS core, Mac accessibility audit | Anything but docs no test reads. A change only to `website/` pages, `AGENTS.md` files, `CONTRIBUTING.md` and other Markdown skips them. |
| iOS accessibility audit | Screen code (`VelaUI`, `VelaTheme`), the iOS app and its UI tests, the Xcode project, the package manifest, `Config/` and the workflows |
| Website | `website/`, `RELEASE-NOTES.md` (the changelog page), `CHANGELOG.md`, `docs/` and the Swift sources, which the generated reference pages read |

Pushes always run every job, so whatever a pull request skipped still runs on the branch it merges into. Some docs are read by Swift tests, so changing them runs the app's jobs: `RELEASE-NOTES.md` (What's New, and the test that keeps each release's notes short) and `CHANGELOG.md` (whose releases it must match), `docs/THEMES.md` (the theme token table), `website/terms.md` (the terms the app shows) and `website/reference/media-sites.md`. When you add a test that reads another file outside `Packages/`, add the file to `isDocsOnly` in `scripts/ci-changes.mjs`. Its tests, which CI runs first (`node --test scripts/ci-changes.test.mjs`), find most such files themselves. To see what a branch would run: `BASE=origin/next node scripts/ci-changes.mjs`.

The Mac jobs' test steps write their output to a file and print it from there as it grows (`scripts/ci-log.sh`), about a second behind. A runner that's slow to read a step's output then holds up only the printing, never a test writing it, which once stopped all of VelaCoreTests for over a minute ([#238](https://github.com/r3volution11/Vela-IRC/issues/238)). Run a new test step the same way.

#### Where the Mac Jobs Run

While the maintainer has it switched on, a pull request's Mac jobs run on the maintainer's Mac, each in a throwaway [Tart](https://github.com/openai/tart) VM made to match GitHub's `xcode-27` image, rather than waiting for GitHub's runners ([scripts/ci-runner/README.md](scripts/ci-runner/README.md)). "What changed" decides that too, with `.github/actions/mac-runner`, and its summary says which it chose and why. They run on the Mac when all of these hold:

- local CI is on: the `LOCAL_CI` repository variable is `on`;
- the Mac's runner was heard from in the last 15 minutes (`LOCAL_CI_HEARTBEAT`), so a Mac that's asleep or away never holds a pull request up;
- the pull request comes from a branch of this repository. A fork's runs on GitHub's runners, always; to skip the wait, run CI on your own Mac first ([Running CI on Your Own Mac](#running-ci-on-your-own-mac)).

Pushes to `main`, `next` and `vela-2`, the weekly media check and manual runs stay on GitHub's runners, so everything is still checked on GitHub's own image once it merges. The Mac runs one job at a time, and a pull request that runs every job takes about an hour there: Build & test about 16 minutes, iOS core 5, the Mac audit 10 and the iOS audit 25. On GitHub the same jobs take over two hours of runner time (31, 27, 17 and 57 minutes), after waiting an hour or more, on a busy day, for a runner.

What's different on the Mac's VM:

- **It's faster and bigger:** 8 CPUs and 16 GB, against GitHub's 3 CPUs and 7 GB. Size every wait for a hang, not for the speed you see: a test that's only slow on GitHub's runner shows up on the push after it merges.
- **The same Xcode and Simulator:** Xcode 27.1 (27A9275), the iOS 27.2 Simulator (24B8117) with GitHub's iPhones and iPads (the audit runs on iPhone 18 Pro), and Xcode 27.3's Simulator service, as on GitHub's image. Its macOS is 27.0 (26A428), and GitHub's 27.0.1 (26A434).
- **The same settings:** Reduce Motion and Reduce Transparency are on in the Mac VM and off in its Simulators, as on GitHub's runner.
- **No SwiftPM cache:** each job builds the package from scratch, which takes a few minutes there.

The VMs count against Apple's limit of two macOS VMs running at once on a Mac. A job's VM is named `vela-ci-job-…`; `scripts/ci-runner/ctl.sh status` shows what's running. Never stop or delete one: wait for it.

Three more workflows run on their own: [Deploy Website](.github/workflows/deploy-site.yml) publishes velairc.app when a push to `main` changes it, [Media sites](.github/workflows/media-sites.yml) checks the media sites against the real ones ([Where the live checks run](#where-the-live-checks-run)), and [Stars and forks](.github/workflows/stars-and-forks.yml), on Linux, tells the maintainer about stars and forks, which GitHub sends no notifications for: it comments on the "Stars and forks" issue and mentions the maintainer, whom GitHub then emails.

### Running CI on Your Own Mac

A pull request from a fork runs its Mac jobs on GitHub's runners, never on the maintainer's Mac, and on a busy day they can take a few hours. You needn't wait for them to know whether your change passes: run the quick checks as you work, and, if you like, the whole of CI on your own fork, with its Mac jobs on your own Mac.

#### The Quick Checks

Most of what CI runs is a command you can run in your checkout. `BASE=upstream/next node scripts/ci-changes.mjs` says which jobs your branch needs (`origin/next` in a clone of Vela's repository).

| CI job | On your Mac |
| --- | --- |
| Build & test | `swift test --package-path Packages/VelaKit` (or `--filter <Suite>` for the suites you touched); `xcodebuild build -project Vela.xcodeproj -scheme Vela -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`, and the same with `-scheme Vela-AppStore`; and `scripts/update-alfred-workflow.sh --check` |
| iOS core | `cd Packages/VelaKit && xcodebuild test -scheme VelaKit-Core -destination 'platform=iOS Simulator,name=iPhone 17'`, then, back at the top, `xcodebuild build -project Vela.xcodeproj -scheme Vela-iOS -destination 'platform=iOS Simulator,name=iPhone 17'` |
| iOS accessibility audit | The command in [Accessibility](#accessibility), on a Simulator you've booted (about 7 minutes) |
| Mac accessibility audit | Only in CI, or in a macOS VM ([Accessibility](#accessibility)): it takes the keyboard and the pointer |
| Website | `cd website && npm ci && npm test && npm run docs:build && npm run docs:check` |

What CI adds on top of these:

- **A clean Mac:** a fresh checkout and build, with none of your Mac's settings, caches, Simulators or `Config/*.xcconfig`.
- **GitHub's versions:** Xcode 27.1 and the iOS 27.2 Simulator, where yours may be newer.
- **Reduce Motion and Reduce Transparency:** CI's Mac has them on (its Simulators don't). A test that fails only in CI may have found a real Reduce Motion bug: turn them on in System Settings → Accessibility and run it again.
- **A slower machine:** GitHub's runner has 3 CPUs and 7 GB, so a wait that's only just long enough on your Mac can run out there.
- **The Mac accessibility audit,** above.
- **Every job once it merges:** the push to the branch it merges into runs the jobs its files didn't need, too.

#### Full CI on Your Fork

The runner that runs the maintainer's pull requests ([scripts/ci-runner](scripts/ci-runner/README.md)) can run your fork's, on your Mac: the same scripts, and the same `vela-ci` image, made to match GitHub's runner. With it on, a pull request inside your fork (a branch into your fork's `next`) runs every CI job it needs, its Mac jobs on your Mac, each in a throwaway VM, one after another: about an hour for a pull request that needs them all. Your Mac runs only your fork's own pull requests.

You need:

- **An Apple silicon Mac with 32 GB of memory or more.** Each job's VM takes 8 CPUs and 16 GB while it runs. A smaller VM works too, more slowly, with `ci_cpu` and `ci_memory` in the runner's [settings](scripts/ci-runner/README.md#settings).
- **About 200 GB of free disk space,** for the image the build starts from (an 80 GB download), `vela-ci` itself and the Simulator runtime.
- **About 30 minutes** to build the image, after the download.
- **[Tart](https://github.com/openai/tart)** (`brew install openai/tools/tart`), jq (`brew install jq`, if `command -v jq` finds none) and the [GitHub CLI](https://cli.github.com), logged in as the owner of your fork (`gh auth login`, with the `repo` scope it asks for).
- **Xcode 27.3,** the newest on GitHub's image. The build downloads the iOS 27.2 Simulator runtime with it, which Xcode 27.1 can't, and copies its Simulator service into the image, as GitHub's image has.

Then:

1. **Fork Vela with its `next` branch, and clone your fork.** `gh repo fork r3volution11/Vela-IRC --clone` does both: it copies every branch, and makes your fork `origin` and Vela's repository `upstream`. On github.com, untick **Copy the `main` branch only**.
2. **Turn on your fork's workflows.** GitHub leaves a fork's off: open its **Actions** tab and choose **I understand my workflows, go ahead and enable them**.
3. **Build the image:** `scripts/ci-runner/build-image.sh`.
4. **Install the runner for your fork:**
   ```sh
   scripts/ci-runner/ctl.sh install --repo <you>/Vela-IRC
   ```
   Without `--repo`, it takes your checkout's `origin`. It checks that `gh` is logged in as an admin of the repository, which on a fork only its owner is, records it, and installs a launchd agent that runs the runner from then on, at every login, without a window. It says so if your fork's workflows are still off.
5. **Check it:** `scripts/ci-runner/ctl.sh status` names your fork and says whether local CI is on.
6. **Open a pull request in your fork,** from your branch into its `next`: `gh pr create --repo <you>/Vela-IRC --base next`. Its "What changed" job says where the Mac jobs run, and why.

You set no variables by hand. The runner keeps two on your fork, which are your fork's own (Vela's repository has its own, and neither sees the other's): `LOCAL_CI`, the switch, which it sets to `on` as it starts and `off` as it stops, and `LOCAL_CI_HEARTBEAT`, the time it was last heard from, every 5 minutes. Mac jobs come to your Mac only while `LOCAL_CI` is `on` and the heartbeat is less than 15 minutes old, so while your Mac sleeps or is offline, your fork's new runs go to GitHub's runners by themselves. `gh variable list --repo <you>/Vela-IRC` shows them.

While it's on:

- **Apple's limit is two macOS VMs at once** on a Mac, and a job's VM is one of them. The runner runs one job at a time and never starts a VM that would make three, so a VM of your own can run beside it. With `ci_max_vms=2` in its settings, it runs two jobs at a time while no other VM is running. Its VMs are named `vela-ci-job-…`: leave them to it.
- **Your Mac stays awake while a job runs** (not its display).
- **Pushes run on GitHub's runners,** as on Vela's repository: pushing your fork's `next`, `main` or `vela-2`, to keep it up to date, starts a run of every job there. Cancel it if you don't need it: `gh run cancel <run> --repo <you>/Vela-IRC`.

To switch it off:

```sh
scripts/ci-runner/ctl.sh off         # your fork's Mac jobs go to GitHub's runners; the runner stops, and stays off at login
scripts/ci-runner/ctl.sh on          # back on
scripts/ci-runner/ctl.sh uninstall   # off, and the agent removed
```

`off` deletes a job's VM if one is running, so that job fails: re-run it. The runner's [README](scripts/ci-runner/README.md#uninstall) says how to delete the image and the downloads, to get the disk space back.

Only your fork's own code runs on your Mac. A pull request into your fork from anyone else's fork, or from Vela's repository, runs on GitHub's runners, and the runner cancels any run from elsewhere that asks for your Mac. For more, set your fork's **Settings → Actions → General → Approval for running fork pull request workflows from contributors** to require approval for all outside contributors. Nothing secret goes into the VMs: `gh`'s token stays on your Mac, and each VM gets only a runner configuration good for one job, on its standard input.

#### Pull Requests into Vela

A pull request from your fork into r3volution11/Vela-IRC runs its Mac jobs on GitHub's `xcode-27` runners, whatever your runner or the maintainer's is doing: the maintainer's Mac runs only branches of Vela's own repository, and yours only your fork's. "What changed" says so: "this isn't a pull request from this repository". A first-time contributor's run waits for the maintainer to approve it. Run your fork's CI first, and the one on GitHub usually passes the first time.

## Running on iPhone and iPad

The iPhone and iPad app, coming in Vela 2.0, is the `Vela-iOS` scheme. Like the Mac's Debug builds, it's **Vela Dev**, a separate app from the App Store's Vela. `scripts/run-ios.sh` builds and runs it without opening Xcode:

```sh
scripts/run-ios.sh --demo                       # the iPhone 17 Simulator, with sample content
scripts/run-ios.sh --sim "iPad Air 11-inch (M4)" --demo
scripts/run-ios.sh --demo --screenshot shot.png # save what the Simulator shows
scripts/run-ios.sh --device "My iPhone"         # your own iPhone or iPad, by name
```

The Simulator needs no Apple account. The script runs it without opening Simulator.app; open that yourself to see and use the app. In demo mode, `-- --panel sidebar` or `-- --panel members` opens that panel on an iPhone, and `-- --demo-clock 9:41` dates the demo as if it's 9:41 today (on the Mac too): its messages end just before 9:41, as a Simulator's status bar set to 9:41 shows (`xcrun simctl status_bar <device> override --time …`, as `website/scripts/screenshots-ios.sh` does).

The demo's seven channels fit in most tab rows and sidebars, so for tests of rows that scroll, add `--demo-busy` (with `--demo`, on the Mac too). Libera.Chat, open on #vela as ever, then has 32 channels, eight of them with names of 25 characters or more, and four private conversations, and three more networks follow Ergo Testnet, six in all, two with long names. Unread lines are spread across them, with mentions of you in the middle and at the end of Libera.Chat's channels and on another network, each in Activity. With `--layout tabsOnTop`, the tab row runs past the window on every iPhone, iPad and Mac: `xcrun simctl launch <udid> io.github.r3volution11.Vela.dev --demo --demo-busy --layout tabsOnTop`. Each added conversation has a few lines and no links, so launch stays quick and nothing is fetched. Without `--demo-busy`, the demo is just as the website's screenshots and clips need it (`DemoBusyTests` holds that).

Demo mode needs no network. The pictures, GIFs, videos and link cards its lines link to are files bundled with the app, in `Packages/VelaKit/Sources/VelaUI/Resources/DemoMedia`, served by `DemoMedia.swift` (which lists where each came from) to the same code that would load them from the web: the demo, its screenshots and clips, and the tests that use it work offline and look the same every time. Its links use RFC 2606 example hosts (`img.example.net`, `notes.example.org` and the like), plus velairc.app for its own page; nothing on the demo's hosts is fetched, and other links go to the network as usual. To change one, change its line in `DemoContent.swift`, its file and its entry in `DemoMedia.files` together (`DemoMediaTests` checks that every link that previews has a file and every file a link), and its credit on [the License page](website/help/license.md#screenshots) and in `THIRD_PARTY_NOTICES.md`.

The GIF ada posts in #vela runs through a month of the Moon's phases, so a still catches it on whatever frame was playing. For stills, add `--demo-moon-today` (with `--demo`, on the Mac too): the GIF holds the frame for the real Moon's phase on the demo's date, today, at `--demo-clock`'s time if it's given, so every screenshot of a day shows the same Moon, and the right one. `DemoMoon.swift` measures how much of each frame is lit and on which side (NASA's frames are north up, as the Moon looks from the northern hemisphere: lit on the right while it waxes), works out the phase after Meeus's *Astronomical Algorithms*, and serves the nearest frame on the Moon's side, at the same address, as a GIF of two frames, so it still has its GIF badge. The website's screenshot scripts pass it, and so do the App Store previews and the website's Mac clips, where a month of phases every two seconds pulled the eye from what each shot shows; the iPhone and iPad clips leave it off, so the GIF plays there (`DemoMoonTests`). To retake a few stills beside ones taken on another day, give that day: `--demo-moon-date 2026-12-31` holds the Moon as it was then, at the demo's time of day, with or without `--demo-moon-today`. The screenshot and preview scripts pass it when `VELA_MOON_DATE=2026-12-31` is set (the iPhone and iPad tests get it through `TEST_RUNNER_VELA_MOON_DATE`).

Demo mode never opens the setup guide by itself, so the welcome screen's shots stay as they are. To see it and the nickname screens (on the Mac too, and with `scripts/demo-screenshot.sh`, whose header lists every demo argument):

- `--setup-guide nick|theme|layout|text|sidebar` opens the guide on that page: `nick` is Choose a Nickname as the first launch shows it, with its ways past it, and the others are Customize Appearance's pages. Add `--no-networks` for a first launch's empty sidebar.
- `--nick-filled` fills Choose a Nickname in (doug, with the backups dougie and dg), `--nick-advanced` opens its **Advanced**, and `--nick-focus` puts the keyboard up in its nickname field.
- `--nick-taken` has Libera.Chat ask for another nickname: the sheet over its console (or `--select` another conversation for the bubble, such as `--select "Libera.Chat/#vela"`).
- `--welcome-search rust` starts the welcome screen's search typed, and `--setup-guide-offer` shows the card Vela 1 upgraders see.
- `--history-kept` shows the card saying chat history is still saved. The window's cards come a few seconds after launch, once it settles.

To run on your own iPhone or iPad:

1. Turn on Developer Mode on it (**Settings → Privacy & Security**). Then connect it to your Mac once and trust the Mac.
2. Sign in to Xcode with your Apple account (**Xcode → Settings → Accounts**). A free account works for your own devices.
3. Create `Config/Local.xcconfig` (git ignores it) with your team ID and a bundle ID of your own, since a bundle ID belongs to one team:

   ```
   VELA_IOS_TEAM = ABCDE12345
   VELA_IOS_BUNDLE_ID = com.example.vela.dev
   ```

   With a free account, add `VELA_IOS_ENTITLEMENTS =` as well: iCloud sync's entitlements (an iCloud container named after your bundle ID, and a shared keychain group) need a paid developer team. Vela runs without them, and Settings → iCloud Sync says sync isn't available in that build.

4. Run `scripts/run-ios.sh --device "<its name>"` with the device unlocked. `xcrun devicectl list devices` lists the names.

The `Vela-iOSUITests` target checks the iPhone app with the on-screen keyboard: the message box (Return sends, and autocorrect leaves nicks, channels, commands, links and `:emoji:` codes alone while still correcting prose), the emoji and GIF picker (a popover above the message box), the network editor's port (the number pad, digits only), a first launch's welcome screen through Quick Connect to an open channel (`QuickConnectTests`; demo mode never connects, so `--demo --no-networks` shows the whole flow offline), and the setup guide (`SetupGuideTests`: Choose a Nickname and its Skip, Set Up a Bouncer… and Add a Network…, the welcome screen's two buttons, Customize Appearance's pages, the empty sidebar's card, and a network asking for another nickname with `--nick-taken`). The tests tap keys like a person, since text typed by a test is never autocorrected, so they take a couple of minutes. They're not in CI yet; run them when you change the message box:

```sh
xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS -destination 'platform=iOS Simulator,name=iPhone 17'
```

When you write shared code:

- Reach for the platform layer before AppKit: `PlatformColor` and friends, `Platform.open(_:)`, `Platform.copy(_:)`, `.linkPointer()`, `.platformColor`.
- Size interface text with `.font(.ui(size: 12))` rather than `.font(.system(size: 12))`: the same on the Mac, bigger on iPhone and iPad, where it follows Dynamic Type. Make what a finger taps at least 44 points tall there.
- Put what only the Mac has behind `#if os(macOS)`, and leave out of iOS any button that would do nothing there.
- Name both platforms in an availability check: `#available(macOS 27, iOS 27, *)`.

See [Platforms](docs/ARCHITECTURE.md#platforms).

## Accessibility

A feature isn't done until it works with:

- **VoiceOver,** on the Mac and on iPhone and iPad: everything has a name, a control says its state, a group that reads as one thing is one element, and what a menu or a gesture does is also an action.
- **The keyboard alone:** on the Mac (with and without keyboard navigation in System Settings), and on iPad with a keyboard and with Full Keyboard Access.
- **Large text:** on iPhone and iPad, up to the largest accessibility sizes of Dynamic Type.
- **Reduce Motion, Reduce Transparency and Differentiate Without Color,** and Increase Contrast.

The user guide's [Accessibility](https://velairc.app/guide/accessibility) page says what people can expect; keep it true.

How the code does it:

- **Views read Vela's answers, never the system's.** Use `\.reducesMotion`, `\.differentiatesWithoutColor`, `\.underlinesLinks` and `\.increasesContrast` (`VelaUI/Foundation/AccessibilityEnvironment.swift`), not `accessibilityReduceMotion`, `accessibilityDifferentiateWithoutColor` or `colorSchemeContrast`: Settings → Accessibility can override the system, and Vela's forced window appearance keeps `colorSchemeContrast` at `.standard`. Code outside a view asks `Platform.accessibility`. Dim and strengthen through `ContrastStrength` (or `Color.dimmed(_:increasesContrast:)`), so Increase Contrast reaches it.
- **Size text with `.font(.ui(size:))`,** never `.font(.system(size:))`, so it follows Dynamic Type on iPhone and iPad. A glyph that keeps its size at every text size (`.ui(size:upTo:)`, as on toolbar buttons) needs the Large Content Viewer on its button (`.accessibilityShowsLargeContentViewer`).
- **Never tell a state by color alone.** Add a shape, a symbol or text, at least with Differentiate Without Color on.
- **Say what changes out of sight** with `StatusAnnouncement` (a network dropping, a search's result count), and where the keyboard went with `KeyboardAnnouncement`. Both speak only while VoiceOver runs; post once per change, never for what's there at launch or loaded from history.
- **Check themes' contrast** with `swift run --package-path Packages/VelaKit vela-theme-tool check`. It checks every color that carries text or meaning, and holds high-contrast themes to 7:1. A built-in theme that fails it fails `BuiltInThemeTests` too, except for a pair kept as designed, which is a warning: contrast fixes to a built-in theme are subtle, and `vela-theme-tool changes v2.0` shows how far a change moved its colors ([Contrast and Themes as Designed](docs/THEMES.md#contrast-and-themes-as-designed)).
- **Apple's accessibility audit runs in CI.**
  - **iPhone:** `Vela-iOSUITests/AccessibilityAuditTests` audits the main screens, every Settings pane and the palette, at the standard and the largest text size, with Increase Contrast on (the standard themes keep secondary text and timestamps under 4.5:1 on purpose; `vela-theme-tool check` holds those). The "iOS accessibility audit" job runs it on every push, and on pull requests that change screen code ([What CI Runs](#what-ci-runs)). A test that fails there runs once more, so a runner that can't quit the app between tests, or stalls a screenshot, doesn't fail the job; a finding fails both times. To run it yourself, on a Simulator you've booted (it takes about 7 minutes; never open Simulator.app for it):
    ```sh
    xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
      -only-testing:Vela-iOSUITests/AccessibilityAuditTests
    ```
    An issue the audit gets wrong is excused in the test with its reason; fix the rest.
  - **Mac:** the `Vela-macOS-UITests` scheme audits the main window, every Settings pane, the palette and the emoji picker. It drives the app and takes the keyboard and pointer, so it runs only in CI (the "Mac accessibility audit" job), not on your Mac. It blocks a merge, as the iPhone audit does, and a test that fails there runs once more too. To run it yourself, use a macOS VM: it needs Automation Mode, Reduce Motion and Reduce Transparency on as CI's runner has them, and a 1x screen at 1024×768 (`tart set <vm> --display 1024x768px`).
  - **Both audits run each screen to its end.** The tests report every issue the audit finds themselves, so XCTest never needs a screenshot of an issue's element: for one off the screen it can't take one, and it ends the test there. A test that something else ends part-way, such as a screenshot of XCTest's own timing out on a stalled runner, fails, naming the screen and the pass it cut short.

## Developer tools (Vela Dev)

Vela Dev has a **Developer** menu, the last of the app's menus, with tools like a browser's devtools. The command palette lists them too, under "Developer:". They're compiled only into Debug builds (`#if DEBUG`): release builds have no menu, no tagging and none of the code.

| Tool | Shortcut | What it does |
| --- | --- | --- |
| **Inspect Element** | ⌥⌘I | Point at something to see what it's drawn with: the theme tokens and their hex values in the current theme, its font (family, size, weight), its size and its padding, and the tagged views it's inside. Click to pin it; the pinned panel has **Open in Theme Editor** for each token, which leaves inspect mode and opens the theme editor searching for that token. Click it again to unpin. Esc leaves inspect mode. While you inspect, the window's content gets no clicks or hovers. |
| **Layout Outlines** | ⌥⌘O | Outlines every tagged view with its name and size, shades its padding green and marks the gaps between neighbors (views directly inside the same tagged view) in pink, like a browser's box model. |
| **Performance HUD** | ⌥⌘P | A panel at the top right of the main window. **frame**: the frame rate and frame time, with the worst of the last second; **dropped**: frames missed, in the last second and since the HUD opened; **hitches**: how late the late frames were, in ms per second (as `scripts/benchmark-scroll.sh` reports it); **stalls**: gaps of 50 ms or more, when the main thread was blocked; **memory**: the memory footprint (what Activity Monitor shows); **rows**: message list rows built per second and in all. The numbers come from the main window's display link on the main thread and refresh twice a second. The display link runs only while the HUD is showing. |

### The state simulator

The menu's **State Simulator** section puts the window into states that are hard to reach on demand:

- **Network Offline**, **Network Connecting** and **Network Online**;
- **Incoming Mention**: someone in #simulator says your nick. Be in another buffer to see the badge and the notification;
- **Very Long Nick and Message**: a 64-character nick and a long message with an unbroken word and a long link;
- **Huge Channel**: #huge, with 5,000 members and 10,000 messages;
- **Reconnect Storm**: the connection drops and comes back 15 times in a row, with a netsplit's quits and joins each time. Choose it again to stop it;
- **Remove Simulator Network**.

All of it happens on a network of its own, **Simulator**, which the first of these adds. Your real networks are never touched, and nothing is saved: the network isn't in `networks.json` and has no message history, chat logs or Keychain items; it's never the channel Vela reopens at launch; Spotlight, Siri and Shortcuts never see it; and its connection is a stand-in that never opens a socket (**Connect** fails at once). Quitting forgets it. The states go through `NetworkSession`'s own event handling, the same code a server's lines go through. A mention posts a real notification, as one from a real network would. The code is `DevSimulator` in VelaCore.

### Checking links and the AppleScript dictionary

`Vela/Vela.sdef` is an interface the Alfred workflow, the Raycast extension and people's scripts build on: only ever add to it (never rename a term, code or cocoa key without [updating the extensions first](#working-across-vela-and-the-extensions)). `ScriptingDictionaryTests` check it against the code, but not Cocoa scripting itself, and `osascript` needs your terminal to be allowed to control Vela Dev (a permission prompt). Instead, Vela Dev in demo mode can drive its own dictionary, and a `vela-dev://` link, from inside the app, where macOS asks nothing, and write a report:

```sh
open -g -n build/DerivedData/Build/Products/Debug/Vela.app --args --demo --no-activate --automation-self-test
cat ~/Library/Containers/io.github.r3volution11.Vela.dev/Data/tmp/AutomationSelfTest.txt
```

`--no-activate` keeps it from taking the focus, and from asking for it: on the Mac, a sheet that opens while an app is in the background makes macOS bounce its Dock icon until it's clicked, so in demo mode with `--no-activate` Vela Dev drops those requests (`AttentionRequests`). `--no-activate` works only with `--demo`. The code is `AutomationSelfTest` in `Packages/VelaKit/Sources/VelaUI/DevTools/`, Debug builds only.

Channel links (`https://velairc.app/join/…`) open Vela as universal links, which macOS hands a running app as a web page's activity. `--link-self-test` hands Vela Dev one the same way, through the app's delegate, and reports which of the window's handlers got it (`receivesLinks()`), without Launch Services, so no other copy of Vela Dev sees it:

```sh
open -g -n build/DerivedData/Build/Products/Debug/Vela.app --args --demo --no-activate --link-self-test
cat ~/Library/Containers/io.github.r3volution11.Vela.dev/Data/tmp/LinkSelfTest.txt
```

To see what a link opens, start Vela with `--open-url <link>`: it goes the way every link goes, as Vela starts.

### Showing touches and keys in recordings

Screen recordings don't show touches, and neither shows the keys pressed. Start Vela Dev with `--show-touches` (on the Mac, an iPhone or an iPad, in demo mode or not) and it draws them over its windows: a mark under each finger for as long as it's down (a bold white ring with a thin rainbow band inside it and a dot at the point), following a drag and fading as it lifts (XCUITest's taps and swipes too), the same mark at the pointer while a mouse button is down on the Mac (on the screen as the button goes down, before the click's own work, so a click that takes a while shows its mark growing in while Vela works on it), and a caption at the bottom left with the keys as they're pressed ("⌥⌘1", "⇧⌘P", "Return", and typed text as it reads). It takes no touch, click or key and never the focus, so tests and recordings run as they would without it:

```sh
open -g -n build/DerivedData/Build/Products/Debug/Vela.app --args --demo --no-activate --show-touches
xcrun simctl launch <udid> io.github.r3volution11.Vela.dev --demo --show-touches
```

`Vela-iOSUITests/ShowTouchesTests` taps, drags, holds and types with it on, and checks that each still reaches Vela: record the Simulator (`xcrun simctl io <udid> recordVideo`) while it runs to see it. On the Mac, turn off "Show inline predictive text" (System Settings → Keyboard → Text Input) before recording, or start Vela Dev with `-NSAutomaticInlinePredictionEnabled NO` after `--args`, which turns it off for that launch alone (the clip flows do): the letters that match a gray prediction go to the prediction and never reach Vela, so the caption would miss them. The code is `ShowTouches` in `Packages/VelaKit/Sources/VelaUI/DevTools/`, in Debug builds only, and draws in fixed colors like the other tools.

### Tagging views

Inspect Element and Layout Outlines see the views tagged with `devTag`:

```swift
.padding(.horizontal, 14)
.background(theme[ThemeKey.inputBackground])
.devTag(
    "Message box",
    tokens: [ThemeKey.inputBackground, ThemeKey.inputForeground],
    font: style.bodyFont,                                        // optional: what its text uses
    padding: EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)  // optional: for the green band
)
```

- **Put the tag after the view's padding and background,** so its frame is the view's box.
- **List the tokens the view draws with now,** most telling first. A row's tokens can follow its state: hovered, selected, highlighted.
- **`SurfaceFill` and `surfaceBackground` tag themselves** with their token, so every surface of the main window is covered. So are the shared components: message and event rows, sidebar and member rows, tabs, the header, the message box, badges, themed buttons and text fields, the palette and the settings pages, sections, cards and rows.
- **What it costs.** In release builds `devTag` returns the view itself, and its arguments are never evaluated: no modifier, no stored properties, no environment reads. In Debug builds, with the tools off, a tagged view carries an empty background and one check of whether they're on. Only with Inspect Element or Layout Outlines on does each tagged view report its frame.
- **What it doesn't see:** sheets, popovers and menus, which aren't in the window's own view tree.

The code is in `Packages/VelaKit/Sources/VelaUI/DevTools/`. The tools draw in fixed colors rather than theme tokens, so they read the same over every theme: the one exception to never hard-coding colors.

To check that a release build has none of it, build Release and look for the tools' symbols and strings. Every count should be 0:

```sh
xcodebuild -project Vela.xcodeproj -scheme Vela -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData-release build
VELA=build/DerivedData-release/Build/Products/Release/Vela.app/Contents/MacOS/Vela
nm -a "$VELA" | grep -c 'DevTag\|DevTools\|DevSimulator\|devToolsHost\|ShowTouches\|KeyCaption\|TouchMark'
strings -a "$VELA" | grep -c 'Inspect Element\|simulator.invalid\|Message row\|show-touches'
```

## Working across Vela and the extensions

The Alfred workflow and the Raycast extension live in their own repositories, [vela-alfred-workflow](https://github.com/r3volution11/vela-alfred-workflow) and [vela-raycast-extension](https://github.com/r3volution11/vela-raycast-extension). Both talk to Vela through its AppleScript dictionary (`Vela/Vela.sdef`) and its `vela://` links, and **Settings → Integrations** offers them. For a change that touches Vela and either of them:

1. **Change Vela's dictionary first.** Additions are safe: a new term, property or command breaks nothing. A removal or a rename (of a term, a four-character code or a cocoa key), or a command that behaves differently, comes only after both extensions have been updated not to need the old one, and raises the application's `scripting version` (`VelaAutomation.scriptingVersion`), which the extensions read. `ScriptingDictionaryTests` check the dictionary against Vela's code.
2. **The extensions' CI checks their terms against `Vela.sdef`** on Vela's `main` and `next`, so a term they use that Vela doesn't have (yet, or any more) fails there.
3. **Use the same branch name in every repository** for one cross-cutting change, so it's easy to see what goes together, and merge Vela's side first.
4. **Refresh the workflow Vela bundles** once the workflow's change is released: `scripts/update-alfred-workflow.sh --release latest` (or `--local` to try an unreleased build from a checkout next to Vela's), then commit `Vela/Integrations/Vela.alfredworkflow` and `integrations/alfred-workflow.json` together. CI fails when they don't match. See [integrations/README.md](integrations/README.md).

## Media sites

`Packages/VelaKit/Sources/VelaMedia/MediaSites.swift` is the source of truth for the sites whose links Vela plays or shows inline: YouTube, Tenor, Reddit and the rest. For each it lists the domains (media and CDN hosts too), the domain a site rule is written for, every link form with what Vela shows and fetches, a privacy note, and sample links with what each must turn into. Three things come from it, so the list, the docs and the app can't drift apart:

- **The website's [Supported media sites](https://velairc.app/reference/media-sites) page** (`website/reference/media-sites.md`), generated by `vela-media-tool`.
- **Offline tests** (`MediaSitesTests`, part of every `swift test`). They fail when a sample isn't recognized as declared by `MediaClassifier`, `GIFLinks` and `RedditLinks`; when a domain isn't covered by the declared site rule; when a provider or domain in that code has no entry; when a lookalike host (`notyoutube.com`) passes for the site; and when the website page is stale.
- **Live checks** (`LiveMediaSiteTests`), which resolve every live sample against the real site: the title is there, the thumbnail and player load, the GIF's MP4 downloads within the size cap, and so on.

### Adding or changing a site

1. Teach Vela the links, with unit tests against stubbed responses: video sites in `MediaClassifier` and `EmbedInfo`, GIF sites in `GIFLinks`.
2. Add or update its entry in `MediaSites.all`, with a sample link for every link form. Pick samples that will last: public-domain or official uploads (NASA, the Blender Foundation's *Big Buck Bunny*) on accounts that don't delete things. Give each sample `live:` checks for what must hold on the real site. A sample that can't be checked live (an unlisted video, a share link) needs a `note` saying why.
3. Regenerate the website page:
   ```sh
   swift run --package-path Packages/VelaKit vela-media-tool docs --write website/reference/media-sites.md
   ```
4. Run the tests, then the live checks for the site:
   ```sh
   swift test --package-path Packages/VelaKit --filter VelaMediaTests
   scripts/check-media-sites.sh --site <id>       # the ids are in MediaSites.swift; --list shows them
   ```
5. Document it like any other change: the [inline media guide](website/guide/inline-media.md) if it changes what people see, and `CHANGELOG.md`.

### Where the live checks run

- **On GitHub:** the [Media sites](.github/workflows/media-sites.yml) workflow runs when a push or pull request changes media code, every Monday, and on demand from the Actions tab. GitHub emails the repository owner when a scheduled run fails.
- **Before every release:** `scripts/release.sh` stops if a site fails (see [docs/RELEASING.md](docs/RELEASING.md#when-the-media-check-fails)).
- **On your Mac:** `scripts/check-media-sites.sh` prints a report per site and exits with 1 if one failed. It's the same as `VELA_LIVE_MEDIA_TESTS=1 swift test --package-path Packages/VelaKit --filter LiveMediaSiteTests`.
- **What the browser engine costs:** for sites behind bot checks (`BrowserMetadataFetcher`), `VELA_BROWSER_FALLBACK_MEASURE=1 swift test --package-path Packages/VelaKit --filter LiveBrowserFallbackMeasurement` loads the IMDb sample (or `VELA_BROWSER_FALLBACK_URL`) with and without the content blocking, through a local counting proxy, and prints the time to metadata and the bytes and connections per host.
- **When you push,** if you install the git hook:
  ```sh
  scripts/install-git-hooks.sh                 # once per clone; --uninstall removes it
  ```
  The `pre-push` hook runs `scripts/check-media-sites.sh` only when the commits you're pushing change `Sources/VelaMedia`, `Sources/VelaUI/Embeds`, `Tests/VelaMediaTests` or the check script, and stops the push if a site fails. Other pushes only cost a `git log`. `git push --no-verify` skips it. The hook never commits or signs anything, so it works with signed commits.

## Website analytics

velairc.app uses Google Analytics, and Cloudflare Web Analytics beside it for page counts without cookies. **The app has none, and must never get any:** no analytics, usage tracking or anything else that phones home. The one request Vela makes on its own is the daily update check (Sparkle), which sends only Vela's version, never a system profile, and can be turned off; keep it that way (see [Privacy](https://velairc.app/help/privacy#updates)).

- **Where it lives:** `website/.vitepress/theme/analytics.ts` (loading, consent and events) and `analyticsRules.ts` (the rules, tested by `npm test` in `website/`). It runs only on velairc.app, never on a local preview.
- **Consent:**
  - Visitors whose time zone is in Europe get a banner, and neither loads until they choose **Allow**.
  - Global Privacy Control counts as a no.
  - Anyone can change their choice on the [Privacy page](https://velairc.app/help/privacy#this-website).
  - `npm run docs:check` fails if a page loads either one directly.
  - Cloudflare's counter reads the page's address itself, so it never loads on `/join/`, whose address names a server and a channel (`cloudflareMayLoad`).
- **Events:** Google's tag counts the first page view, scrolling and outbound clicks itself. `analytics.ts` adds:
  - `page_view` for each page after the first;
  - `vela_download` for a Vela.dmg link (`file_name`, `edition: direct`, `placement`) or a link to Vela's App Store page (`edition: app_store`, `placement`);
  - `github_repo_click` for other repository links (`link_type`, `placement`);
  - `copy_code` (`code_language`);
  - `search` (`search_term`, and `result_count`, at most 16);
  - `open_in_vela` for a `vela://` link, such as `/join/`'s **Open in Vela** (`placement` only).

  Clicks carry `placement`, where on the page the link is (`PLACEMENTS` in `analyticsRules.ts`): `hero`, `home_cta`, `nav_download`, `download_card` and so on. The device the guide shows steps for stays in the visitor's browser and is never sent.
- **Try it:** add `?analytics=debug` to any URL. It works locally too. Events are logged to the console instead of sent, for as long as the tab stays open.
- **When you change what's measured,** update the Privacy page's "This website" section to match.

### Short Links

The links in Vela's posts, such as `https://go.velairc.app/hi-x`, are a small Cloudflare Worker in [`links/`](links/README.md). It keeps **one total per link per day** and a second one for bots, and nothing about who clicked: no address, browser, country, time or cookie. Keep it that way. They're for posts only: the app and the site's own pages link straight to where they're going.

## Writing for Mac, iPhone and iPad

velairc.app has one guide for all three devices, a little like a site in several languages: one page per topic, and each visitor sees the steps, screenshots and clips for their own device. It's picked from their browser the first time, remembered from page to page in that browser, and changed with **Showing Steps For** (Mac · iPhone · iPad) at the top of a page. A link can choose it too: `https://velairc.app/guide/tab-stacks?device=ipad` (the page remembers it and takes it out of the address). Write each page once and set apart only what differs:

```md
To find a channel by name:

::: device mac
Choose **File → Find Channels…** (<kbd>⌘J</kbd>).
:::

::: device touch
Tap **Discover** at the top of the sidebar.
:::

Then <Device mac>click</Device><Device touch>tap</Device> **Join**.
```

- **Devices:** `mac`, `iphone`, `ipad`, and `touch` for iPhone and iPad together. They combine (`::: device mac ipad`, `<Device iphone ipad>`). A misspelled device fails the build or `npm run docs:check`, so nothing can vanish by accident.
- **Only what differs.** Everything outside a block shows on every device. Keep shared explanations outside, and keep blocks to the steps themselves.
- **No headings inside a block** (the "On this page" outline would link to hidden headings), and no `<Device>` in a heading (it changes the anchor). A section about one device keeps a visible heading with a badge, `## Tabs on iPhone <Badge text="iPhone" />`, and its text outside any block.
- **A page that leaves out a device** lists the ones it covers in its frontmatter, and where to go instead (left out, `devices` means all three):

  ```yaml
  devices: [mac]
  alternatives:
    iphone: { text: Siri & Shortcuts, link: /guide/siri-shortcuts }
    ipad: { text: Siri & Shortcuts, link: /guide/siri-shortcuts }
  ```

  `alternative: { text, link }` is the same page for every missing device (`touch:` works as a key too). Without one, the note just says what the page is about. The page gets a tag in the sidebar, where it's dimmed (still in place) for visitors on the other devices; they see the page for its first device, with a note at the top ("This page is about the Mac. On iPhone, see Siri & Shortcuts."), and the missing devices are off in Showing Steps For, saying the same when hovered, focused or tapped. (`deviceAlternative` is the old name of `alternative`.)
- **Showing Steps For** appears on every page with something that changes with the device: a device block, `<Device>`, `<Screenshot>`, `<DeviceVideo>` or `devices:`. Pages with none (the reference tables, Changelog, Terms) don't show it, as it would change nothing.
- **Words:** "click" and "right-click" (or "Control-click") in Mac steps; "tap", "touch and hold" and "swipe" in touch steps. Keys in `<kbd>` use the Mac's symbols, which iPad keyboards share.
- **Screenshots:** `<Screenshot src="/screenshots/<name>.webp" alt="…" caption="…" />` names the Mac's picture; the iPhone and iPad versions are found by name, `screenshots/ios/iphone-<name>.webp` and `ios/ipad-<name>.webp` (made by `website/scripts/screenshots-ios.sh`), framed like the device. With `light="/screenshots/<other>.webp"`, the light versions follow the same rule (`ios/iphone-<other>.webp`). `alt-iphone`, `alt-ipad`, `caption-iphone` and `caption-ipad` describe them when the Mac's words don't fit. `devices="mac"` marks a screen only the Mac has (the theme editor); a screenshot inside a device block takes the block's devices. A device whose picture isn't made yet shows the Mac's, labeled "On the Mac". A picture already made for one device, `<Screenshot device="iphone" src="/screenshots/ios/iphone-….webp">`, shows as it is, to everyone (put it in a device block, or give it `devices`, to keep it to that device). Artwork that is the same everywhere (the app icons) takes `shared`: one picture for every device, never labeled or flagged as missing. A screenshot opens large, in a lightbox that steps through the page's pictures, when a window can show it bigger than the page does: every iPhone and iPad picture, and every Mac picture at least 1.15 times as wide as it's tall. Settings panes and sheets taller than that, and `shared` artwork, don't open. Its large copy comes from the screenshot scripts with the shot ([website/AGENTS.md](website/AGENTS.md#screenshots-and-clips)).
- **Clips:** `<DeviceVideo name="quick-connect" alt="…" caption="…" />` shows `website/public/videos/mac-quick-connect.mp4`, `iphone-…` or `ipad-…` for the visitor's device, each with its poster, the same name in `.webp`; `devices` and the `alt-`/`caption-` props work as for screenshots, and `label` names it on its Play/Pause button (by default from `name`: "Quick Connect"). Make them short, silent, looping H.264 MP4s with the index first (`ffmpeg … -c:v libx264 -pix_fmt yuv420p -an -movflags +faststart`). A clip loads only once it's on screen, plays while it's there, and waits for **Play** under Reduce Motion.
- **Check what's missing:** `npm run docs:check` lists, as warnings, every screenshot and clip a page should have for a device it covers but doesn't yet; `npm run docs:check -- --strict-media` fails on them (and on clips with sound, not H.264 or not ready to stream).
- **Recording the clips:** `website/scripts/videos.sh` records all of them from demo mode, or `videos.sh discover` one flow on every device, `videos.sh ipad-tabs mac` single clips and whole devices. `Vela-iOSUITests/WebsiteVideoTests` plays each iPhone and iPad flow at a person's pace on Simulators of the script's own while it records the screen; the Mac's run in the vela-27.0 Tart VM (`website/scripts/videos-mac.sh`, flows in `video-tools/mac-flows.zsh`), so nothing takes the focus on your Mac. Every clip is in Vela Night at 9:41, H.264 at 60 frames a second with no sound, its end faded into its first frame so it loops. Before a recording is encoded, `video-tools/cadence.zsh` checks how smoothly it moves: in steady motion (a scroll, an animation, a drag) a new picture should come every 16.7 ms, and a take that misses a tick there more than 15% of the time, comes more than 60% late wherever it moves (a recording at 30 fps), or freezes even once isn't made into a clip: a freeze is 100-650 ms with nothing drawn (demo mode's screens never sit that still: #vela's moon phases GIF changes every 67 ms) followed by a jump, so an animation is cut short or something just appears, and each one is printed with its time. Run it again when the Mac is quieter, or find what's holding up the app (`VELA_VIDEO_CADENCE=report` lets it through). A take whose recording stopped before its flow ended isn't made into a clip either, rather than having its last frame held to make up its length, which froze a clip part-way: screencapture in the VM now and then stops by itself a few seconds into a take, so `videos-mac.sh` records a Mac take again when screencapture is gone at the flow's end, or the recording is more than a second shorter than the flow, up to three takes (`VELA_VIDEO_TAKES`). An iPhone or iPad take whose Simulator recorder stopped early is reported, to record again. The iOS Simulator freezes on its own, though, whatever the Mac's load and with Vela's main thread idle: for 100-450 ms at a time while a GIF plays as a context menu, a scroll or a touch mark animates, and during any of the system's drags, so a flow with those can't pass in the Simulator. The Simulator writes a frame per layer it redraws, often two or three within a few milliseconds, so those count as one, and a GIF at 30 fps or the typing dots' rests don't count against a take. `cadence.zsh --report <file>` prints the numbers for any recording or clip. Pointer drags in the Mac's flows go at a hand's pace, about 600 points a second, and the iPad's at 400. The scripts set their iPad Simulator to Full Screen Apps, so neither clips nor screenshots show iPadOS's window corner. A new flow is a `WebsiteVideoTests` test and a `mac-flows.zsh` function, plus its name in both scripts (and in `videos.sh`'s `only_on` when only some devices have it). What's New's clips (2.5's `tiles`, `find-in-conversation` and `search-or-commands`, 2.6's `custom-formats` and `narrow-window`, and 2.7's `window-sizes`, the home page's too, and `nick-width`) show the input: their flows start Vela Dev with `--show-touches` (`launch_shown` on the Mac, which also turns macOS's inline predictions, completions and corrections off for that launch with arguments like `-NSAutomaticInlinePredictionEnabled NO`, leaving the VM's settings alone). Where a flow's window doesn't fill what it records (Settings on its own, or a window made narrower), `plain_backdrop` hides the other apps and puts a plain backdrop in Vela Night's `window.background` over the desktop (`vinput backdrop`). Nothing plays through a pause there, so the moment `vinput` rests on a point before it presses is a still screen that ends in the click's mark, and `cadence.zsh` counts one of 100-650 ms as a freeze: click as the pointer arrives instead, with a rest of 0 (`vinput click <x> <y> <seconds> 0`), as `nick-width` does.
- **Never rename a page or change an anchor that something outside the site links to.** The apps link to `guide/alfred-and-raycast` (`#alfred`, `#raycast`), `guide/automation` (`#errors`), `guide/beta`, `guide/bouncers#why-a-bouncer`, `guide/icloud-sync`, `guide/install`, `guide/integrations#irc-links`, `guide/siri-shortcuts` (`#spotlight`), `guide/updates`, `help/license` (`#built-with`), `help/privacy` (`#updates`), `/changelog`, `/support`, `/terms` and `/join/`, and every copy of Vela checks `/appcast.xml` for updates. The Alfred workflow and the Raycast extension also link to `guide/automation#applescript` and `#links`. To find them all again: `grep -rhoE 'velairc\.app/[A-Za-z0-9_./#-]*' Vela Vela-iOS Packages/VelaKit/Sources | sort -u`, and the same in the extensions' repositories. Pin a changed heading's old anchor with `{#id}`.
- **Search engines, visitors on other computers and browsers without JavaScript** see every device's steps, screenshots and clips, each labeled, so a page must read well that way too.

## The Feature Map

`website/scripts/features.mjs` ties each of Vela's features to the site pages about it, the code that makes it, its settings keys, its CHANGELOG entries and its developer docs, so a change can be traced to every doc it touches. From `website/`:

```sh
npm run impact -- --diff                  # your uncommitted changes
npm run impact -- --range next..HEAD      # your branch
npm run impact -- Packages/VelaKit/Sources/VelaUI/Tabs/TabFit.swift
```

It lists the features the change touches, the pages to review, the screenshots and clips on them (with the commands that retake them), the developer docs, what to regenerate, and the features no new CHANGELOG entry names. Pull requests get the same report in CI's summary. It only reports: read the pages it lists against your change.

- **A page with a section about a feature** it isn't the home of says so in its frontmatter: `covers: [tiles]`. A misspelled id fails the build.
- **A new feature gets an entry:** its home pages, code, settings and changelog patterns. New files in an existing feature go in its `code`.
- **`npm test` fails when the map goes stale,** such as a glob that matches nothing or a Swift file, page or setting no feature claims. The details are in [website/AGENTS.md](website/AGENTS.md#features-and-impact).

## Contributing a theme

1. Start from an existing theme in `Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/`, or export one from Vela's theme editor.
2. Check contrast: chat text should meet WCAG AA against the chat background.
3. If your theme ports someone else's palette, confirm the license allows it and add attribution to `docs/THEME-CREDITS.md`.
4. Open a PR using the *Theme submission* template, with screenshots of the message layouts: Classic, Modern, Columns and Custom.

## Reporting bugs

Questions are best asked in **#vela** on Libera.Chat ([web chat](https://web.libera.chat/#vela)). For bugs, open an issue with the bug report template. A good one says:

- **Vela's version,** and on a Mac whether it's the download or the Mac App Store edition;
- **the device and its system,** such as "MacBook Pro, macOS 26.4" or "iPad Air, iPadOS 27.2", and anything unusual about the setup, like an external display;
- **the steps,** from the start, that make it happen;
- **what you expected,** and what happened instead;
- the IRC network, server software or bouncer, if it's involved.

**Never paste passwords, SASL credentials or private logs.** Maintainers label each issue `bug` or `enhancement` and with its feature's id from the [feature map](#the-feature-map), and the pull request that fixes it closes it ("Fixes #n").

## License

By contributing, you agree that your contributions are licensed under the [MPL-2.0](LICENSE).
