# Working on Vela

Vela is an IRC app for Mac, iPhone and iPad, written in Swift 6 and SwiftUI. This file is the short list of what's always true when you change it. It's written for coding agents, most of which read `AGENTS.md` on their own, and for the people working with them or without them. The how-to lives in [CONTRIBUTING.md](CONTRIBUTING.md), [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/RELEASING.md](docs/RELEASING.md); this file points into them rather than repeating them.

Each area has more rules of its own, which agents load as they work there: [Packages/VelaKit/AGENTS.md](Packages/VelaKit/AGENTS.md) for the app's code and tests, [website/AGENTS.md](website/AGENTS.md) for velairc.app, and [scripts/AGENTS.md](scripts/AGENTS.md) for the tooling.

## What Vela Is

- **An IRC app, and only that.** Vela is very configurable but stays focused on IRC chat: no email, calendars or feeds. IRC infrastructure, such as bouncers and finding channels, is in scope.
- **Easy defaults, the user's choice.** When a behavior could reasonably go either way, make it a setting with a sensible default, and document it.
- **Private by design.** The app has no analytics, telemetry or usage tracking, and must never get any. Besides the IRC networks people add, it connects only where a feature needs to: link previews, GIF search, finding channels, and the update check, which sends only Vela's version. The [Privacy](website/help/privacy.md) page lists them all, and each can be turned off. Any future diagnostics or feedback must be opt-in and show what it sends. Website analytics stay on velairc.app ([Website analytics](CONTRIBUTING.md#website-analytics)).
- **For every Mac, iPhone and iPad it supports:** macOS 26, iOS 26 and iPadOS 26 and later, down to the slowest supported Macs (2019–2020 Intel Macs and an M1 with 8 GB).

## Layout

| Path | What's there |
| --- | --- |
| `Packages/VelaKit/` | Almost all the code: nine modules ([module map](docs/ARCHITECTURE.md#module-map)), `vela-theme-tool`, `vela-media-tool`, and their tests |
| `Vela/` | The Mac app target, kept tiny, with the Sparkle updater, App Shortcuts and the AppleScript dictionary (`Vela.sdef`) |
| `Vela-iOS/` | The iPhone and iPad app target |
| `Vela-AppStore/` | What the Mac App Store edition has of its own (it has no Sparkle) |
| `Vela-iOSUITests/`, `Vela-macOSUITests/` | UI tests, the accessibility audits and the website's screenshot and clip flows |
| `website/` | velairc.app (VitePress): the guide, the settings reference and the changelog |
| `links/` | go.velairc.app: the short links in Vela's posts, and the private page that makes them (a Cloudflare Worker) |
| `scripts/` | Run, test, benchmark and release tools (the website's screenshot and clip tools are in `website/scripts/`) |
| `docs/` | Architecture, releasing, themes and theme credits |
| `benchmarks/` | The scroll benchmark's baselines |
| `schemas/` | The theme file schema (generated) |
| `integrations/` | The record of the bundled Alfred workflow, and Raycast notes |
| `design/` | Sources for the app icon, the welcome scene and the App Store screenshots |
| `Config/` | Build settings. `Secrets.xcconfig`, `Signing.xcconfig` and `Local.xcconfig` are git-ignored and never committed |

## Commands

| To | Run |
| --- | --- |
| Build the package (the Mac) | `swift build --package-path Packages/VelaKit` |
| Run the suites you touched | `swift test --package-path Packages/VelaKit --filter <Suite>` |
| Run every test | `swift test --package-path Packages/VelaKit` |
| Test the modules on iOS (all but VelaUI) | `cd Packages/VelaKit && xcodebuild test -scheme VelaKit-Core -destination 'platform=iOS Simulator,name=iPhone 17'` |
| Build the iOS app (VelaUI included) | `xcodebuild build -project Vela.xcodeproj -scheme Vela-iOS -destination 'platform=iOS Simulator,name=iPhone 17'` |
| Run Vela Dev on the Mac | `scripts/run.sh --dev` (add `--demo` for offline sample content). It brings the app to the front: agents build, then launch with `open -g -n build/DerivedData/Build/Products/Debug/Vela.app --args --demo --no-activate` |
| Run on iPhone or iPad | `scripts/run-ios.sh --demo`, or `--device "<name>"` |
| Check theme contrast | `swift run --package-path Packages/VelaKit vela-theme-tool check` |
| Build and check the site | `cd website && npm run docs:build && npm run docs:check && npm test` |
| See which docs a change touches | `cd website && npm run impact -- --diff` (or `--range next..HEAD`) |
| Measure scrolling | `scripts/benchmark-scroll.sh` (about 12 minutes, and it never takes the focus) |

Debug builds are **Vela Dev**, a separate app with its own data, so they never touch the Vela someone uses every day. Don't leave a Release `build/Vela.app` lying around: two apps with one bundle id confuse Siri, Shortcuts and Spotlight.

## Done Means

A change is done when all of these hold. Say in the commit or pull request what you checked, and how.

1. **It works, checked for real.** Run the suites for what changed, plus a live or end-to-end check where one exists: demo mode, the self-tests in [CONTRIBUTING.md](CONTRIBUTING.md#checking-links-and-the-applescript-dictionary), or a VM. Green unit tests alone aren't proof that a feature works.
2. **It builds for every platform it touches.** VelaKit compiles for the Mac and for iOS. After changing shared code, build both: `swift build` for the Mac, and for iOS the `VelaKit-Core` scheme, or the `Vela-iOS` app when VelaUI changed (`VelaKit-Core` doesn't build VelaUI). Code only the Mac has goes behind `#if os(macOS)`.
3. **It's accessible.** It works with VoiceOver on the Mac and on iOS, with the keyboard alone and at the largest text sizes. It respects Reduce Motion, Reduce Transparency, Differentiate Without Color and Increase Contrast, and never tells anything by color alone ([Accessibility](CONTRIBUTING.md#accessibility)).
4. **It's fast enough for the slowest supported Mac.** Know what runs per row and per frame, what's cached, and what leaves the main thread. A change to the message list, its rows or inline media gets a scroll benchmark before and after. A real cost goes in the commit message, and a feature with one gets a cheaper alternative offered first.
5. **It's documented, always, in the same pull request.** velairc.app is Vela's user manual, and it stays true. Anything that adds, changes or removes a feature, a setting, a command, a shortcut or behavior people can see updates it. So does a fix that changes what people see or do, and anything else people would need to know: a limit, a new requirement, a new connection (the [Privacy](website/help/privacy.md) page). When you notice something people need that the site doesn't say, add it, even if your change didn't cause the gap. The docs never wait for a later change, and a pull request with nothing to document says so. Update:
   - velairc.app (`website/guide`, `customize` and `help`, and the hand-written reference pages, such as slash commands, keyboard shortcuts and IRCv3; search every page for the old names);
   - the generated reference (`npm run generate` in `website/`);
   - `CHANGELOG.md` (the newest section, a bold lead per entry, ending with its pull request, issues and code: [The Changelog](CONTRIBUTING.md#the-changelog)), the detailed record for anyone working on Vela;
   - `RELEASE-NOTES.md`, the short notes people read, when the change is a highlight of the release or a fix people would notice (see **Release notes are short**, below);
   - the README or ROADMAP where they mention it;
   - screenshots, when the UI they show changes.

   To find them, run `npm run impact -- --diff` (or `--range next..HEAD`) in `website/`: it maps the change through the feature map (`website/scripts/features.mjs`) to the pages, screenshots, clips and developer docs to review, and says which features no CHANGELOG entry names. A new feature gets an entry in the map: its home pages, code, settings and changelog patterns ([Features and Impact](website/AGENTS.md#features-and-impact)).
6. **It works on older systems too.** A bug that shows only on an older supported version (macOS 26.0, say) gets fixed, not shipped as a known issue.

## Rules That Always Apply

- **Ask before changing how anything looks.** Colors, layout, spacing, icons, components and artwork are the maintainer's call. Propose options with screenshots in a dark and a light theme, in an issue or a draft pull request, and let the maintainer pick. Fixes that restore an approved look, like an alignment or a contrast nudge, are fine; say what you changed. Artwork follows the welcome scene: flat backgrounds with realistic, shaded characters and props, and stars drawn as round, glowing points. Never outline or line-art styles.
- **Release notes are short; the changelog is detailed.** What people read about a release, on velairc.app/changelog, in What's New, on the App Store and in TestFlight's notes, is short and comes from `RELEASE-NOTES.md`. Each release there has up to five highlights, a sentence each (`- **Lead.** One sentence.`), then one `**Fixes:**` line naming the fixes people would notice, ending in "and more" when there are others. Say more only when a change needs it: something people have to do, a setting that moved or went away, privacy, or a new connection. No settings.json keys, measurements or how it works inside. Every detail stays in `CHANGELOG.md`, for anyone working on Vela.
- **Notices follow one formula:** a sheet asks, a card offers, a capsule tells ([Notices](CONTRIBUTING.md#notices)).
- **Theme tokens only.** Views never hard-code colors. A new surface gets a new token with dark and light defaults ([Code guidelines](CONTRIBUTING.md#code-guidelines)).
- **Themes look as their authors made them.** Contrast fixes are subtle (at most 3.5% lightness, hue and chroma kept); bigger gaps are marked as designed, never recolored, and high-contrast themes always pass ([Contrast and Themes as Designed](docs/THEMES.md#contrast-and-themes-as-designed)).
- **Capital Case** for headings, buttons, menu items and section titles, as Apple writes them: "Catch Me Up", "Find Channels…". Short prepositions at the end stay lowercase ("Invite to"). Running text, toggle labels, alert questions and menu choices like "Last 4 hours" use sentence case.
- **Nothing identifying goes to a language model.** Prompts for Catch Me Up, Recap and translation carry the message lines, the user's own nick where "you" needs it, and the instructions: never a channel or network name. `CatchUpEngineTests.promptsNeverNameTheChannelOrNetwork` and `RecapPrivacyTests` hold that.
- **Public interfaces only grow.** The Alfred workflow, the Raycast extension and people's scripts build on `Vela/Vela.sdef` and `vela://` links: only add to them ([Working across Vela and the extensions](CONTRIBUTING.md#working-across-vela-and-the-extensions)). People's `settings.json` and theme files keep working: a renamed or removed setting gets a `SettingsMigration` rule, and a change that would break people's files waits for a major version, called out in the CHANGELOG.
- **Pages the apps link to keep their addresses.** Never rename a velairc.app page or change an anchor that the apps, the extensions or the update feed use ([the list](CONTRIBUTING.md#writing-for-mac-iphone-and-ipad)).
- **Every Swift source file starts with the MPL-2.0 header.**
- **Never put secrets or private logs** in code, tests, issues or commits: passwords, SASL credentials, API keys, or anything from `Config/Secrets.xcconfig`.

## Tests

- **Swift Testing** (`import Testing`). Protocol code is tested through `MockTransport`.
- **Run what you changed, not everything:** the suites for the code you changed and for what depends on it. The full suite (over 3,000 tests, several minutes) is for cross-cutting changes: session and model code in VelaCore, settings plumbing, persistence, or a merge of a lot of work.
- **Tests are silent.** App code beeps through `Beep.play()`, never `NSSound.beep()`, and a test target that opens windows links `VelaTestSupport` ([Tests](CONTRIBUTING.md#tests)).
- **Never take the focus.** People keep working while tests, benchmarks and screenshot runs go:
  - Launch builds with `open -g`, and demo runs with `--no-activate`, which also keeps a sheet from bouncing Vela Dev in the Dock. It works only with `--demo`.
  - Keep automation windows visible with `orderFrontRegardless()`, never `NSApp.activate`.
  - Never open Simulator.app. Boot and delete your own simulators by UDID, and never run `simctl shutdown all`.

  When something truly needs the focus, say so and ask first. The Mac accessibility audit (`Vela-macOS-UITests`) takes the keyboard and pointer, so it runs only in CI or in a VM, never on a Mac someone is using.
- **Wait for conditions, and size limits to a hang.** Poll with `RunningDeadline` (`waitUntil` in the VelaCore tests); never sleep and then check once. A time limit guards against a hang (say 30–60 seconds), not the speed you expect: GitHub's CI runner is a small, slow virtual Mac.
- **CI's Mac has Reduce Motion and Reduce Transparency on** (its iOS Simulator doesn't). A test that fails only on CI may have found a real Reduce Motion bug: rerun it locally with those settings on before calling it a flake.
- **Mind the VMs.** A Mac runs at most two macOS VMs at once, and local CI's job VMs (`vela-ci-job-…`) count. Check `tart list` before starting one, and wait when two are running. Never stop or delete a VM you didn't start.
- More quirks, such as the iOS Simulator's keyboard and macOS 26's selectable text, are in [Packages/VelaKit/AGENTS.md](Packages/VelaKit/AGENTS.md#test-quirks).

## Git, Branches and Pull Requests

- **Branches.** `main` is the released app and deploys velairc.app, and `next` is the next release (its betas). Vela 2.0 is built on `vela-2` until it ships. Open pull requests against the branch the work is for, and ask in the pull request if you're not sure.
- **Commit subjects** say what changed, for a person reading the log, often as "Area: what changed": "Tabs: no crash when a row is narrower than its edge fades". The body says why, and how it was checked.
- **The maintainer's name in full.** Write it as "Doug C. Hardester" (or "the maintainer") in commits, pull requests, issues, code comments, docs and anything public: never a first name alone. Sample nicks in tests and demo chat, like `doug`, are nicks and stay as they are.
- **No tool credits** in commits or pull requests: no co-author trailers for AI tools, no "generated with" lines. The project says once, in the README and on velairc.app, that it was made with the help of AI.
- **Keep pull requests focused:** one feature or fix each. The [template](.github/pull_request_template.md) lists the checks.
- **Issues track bugs and agreed follow-ups.** Each reported bug, and each follow-up the maintainer agrees to, is a GitHub issue, labelled `bug` or `enhancement` and with its feature's id from the feature map (`tiles`, `message-box`). The pull request that fixes it closes it with "Fixes #n". Plans that haven't been announced aren't issues.
- **Coding agents:**
  - Commit verified work in small steps.
  - Put a docs step in every plan and every brief you hand another agent, with the whole site as its scope, not a list of pages ([Done Means](#done-means), item 5).
  - Never force-push or rewrite published history, and push to `main` or `next` only when the maintainer asks.
  - After pushing, check that CI passed (`gh run list --branch <branch>`), and fix or explain a failure before moving on. CI runs on pushes to `main`, `next` and `vela-2`, and on pull requests, so open a draft pull request to test another branch. A pull request runs only the jobs its files need: docs alone skip the Mac jobs ([What CI Runs](CONTRIBUTING.md#what-ci-runs)). Its Mac jobs run on the maintainer's Mac, in throwaway VMs, while local CI is on, and on GitHub's runners otherwise; "What changed" says which ([Where the Mac Jobs Run](CONTRIBUTING.md#where-the-mac-jobs-run)).

## Maintainer Only

Contributors and agents don't run these unless the maintainer asks: they publish, sign, or act on shared accounts.

- **Releases.** `scripts/release.sh --publish`, `scripts/release-store.sh --upload` and `scripts/testflight.sh`, and anything that changes the update feed, App Store Connect or GitHub releases. A build is uploaded only when the maintainer says so. Each upload gets What to Test notes (written by hand for a build people will try, in the short format of `RELEASE-NOTES.md`; otherwise its version's section of `RELEASE-NOTES.md`) and a `testflight/<version>-<build>` tag ([TestFlight](docs/RELEASING.md#testflight)).
- **Local CI.** `scripts/ci-runner/ctl.sh` (but `status` and `logs`) and `scripts/ci-runner/build-image.sh`: they decide where everyone's pull requests run, and register runners ([scripts/ci-runner/README.md](scripts/ci-runner/README.md)). A contributor runs them on their own Mac for their own fork only ([Running CI on Your Own Mac](CONTRIBUTING.md#running-ci-on-your-own-mac)).
- **Secrets** stay in the maintainer's password manager and in private temporary files: the GIF search (KLIPY) key, the App Store Connect key and the update signing key. Never print, log or commit them, or copy them into a VM. Never turn off commit signing to get past a locked keychain.
- **Release testing** runs the preflight, and the tests on the oldest supported macOS (26.x) and on 27.0 in VMs ([Before each release](docs/RELEASING.md#before-each-release)).

## Where to Read More

| For | Read |
| --- | --- |
| Setup, code guidelines, tests, accessibility and the developer tools | [CONTRIBUTING.md](CONTRIBUTING.md) |
| Modules, how a message flows, settings, concurrency and platforms | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Releases, betas, the App Store and TestFlight | [docs/RELEASING.md](docs/RELEASING.md) |
| Themes and their file format | [docs/THEMES.md](docs/THEMES.md) |
| The app's code and tests | [Packages/VelaKit/AGENTS.md](Packages/VelaKit/AGENTS.md) |
| velairc.app | [website/AGENTS.md](website/AGENTS.md) |
| The scripts | [scripts/AGENTS.md](scripts/AGENTS.md) |
