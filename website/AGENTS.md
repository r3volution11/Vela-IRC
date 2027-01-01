# velairc.app

The website is VitePress, built from this folder, and it's Vela's user manual. Docs are part of every change that people can see or configure, and they go in the same pull request as the change. That covers adding, changing or removing a feature, a setting, a command or a shortcut, and fixes that change behavior. When you find something people need that no page says, write it then. The root [AGENTS.md](../AGENTS.md) applies too.

## Commands

| To | Run |
| --- | --- |
| Install | `npm ci` |
| Work on a page with live reload | `npm run docs:dev` |
| Regenerate the reference pages | `npm run generate` |
| Build (regenerates first, and fails on dead links) | `npm run docs:build` |
| Check the built site | `npm run docs:check` (add `-- --strict-media` to fail on missing screenshots and clips) |
| Run the scripts' tests | `npm test` |
| See which docs a change touches | `npm run impact -- --diff`, `--range next..HEAD` or file paths (add `--json` for scripts) |
| Preview a build | `npm run docs:preview` (other devices on your network can open it too) |

## Writing

- **One guide for Mac, iPhone and iPad.** Write each page once and set apart only what differs, with `::: device mac` / `::: device touch` blocks and `<Device>`. No headings inside a block. Mac steps "click" and "right-click"; touch steps "tap", "touch and hold" and "swipe". The details are in [Writing for Mac, iPhone and iPad](../CONTRIBUTING.md#writing-for-mac-iphone-and-ipad).
- **Capital Case headings,** as in the app. A page's meta description stays under 200 characters (`docs:check` enforces it).
- **Never rename a page or change an anchor that the apps, the extensions or the update feed (`/appcast.xml`) use.** [CONTRIBUTING.md](../CONTRIBUTING.md#writing-for-mac-iphone-and-ipad) lists them, with the command that finds them. To change such a heading, pin its old anchor with `{#id}`.
- **Don't edit generated pages by hand.** The settings reference, theme tables and presets come from the Swift sources through `scripts/generate.mjs` (into `_generated/`). The Supported Media Sites page comes from `vela-media-tool` (see [Media sites](../CONTRIBUTING.md#media-sites)).
- **Search every page for old names** when a feature or setting changes, help and troubleshooting pages included.
- **The changelog page** shows `RELEASE-NOTES.md` from the repository root, the short notes people read: edit that file. The detailed `CHANGELOG.md` is for contributors and stays on GitHub. See **Release notes are short** in the [root AGENTS.md](../AGENTS.md#rules-that-always-apply).

## Features and Impact

`scripts/features.mjs` is the feature map: about 45 features, one per thing a person would name (`tiles`, `message-box`, `recap`), each with:

- `home`: the pages about it ("guide/tiles");
- `code`: globs for the files that make it, from the repository root;
- `settings`: the settings.json key prefixes that belong to it ("tabs.");
- `changelog`: patterns for its CHANGELOG.md leads;
- `dev`: developer docs about it, as "docs/ARCHITECTURE.md#anchor".

A page with a section or steps about a feature it isn't the home of says so in its frontmatter, `covers: [tiles, tab-stacks]`; a passing link doesn't count. An unknown id fails the build, with the list of valid ones.

`npm run impact` reads a change (`--diff`, `--range A..B` or file paths) and lists the features it touches, the pages to review (homes, then pages that cover them), the screenshots and clips on those pages with the commands that retake them, the developer docs, what to regenerate and the settings keys changed, what docs the change already updates, the features with code changes that no new CHANGELOG lead names, and the files in no feature. It only reports. It finds what a change is about, so still search the pages for a renamed button's or setting's old name. It reads the names each script makes from `screenshots.sh`, `screenshots-ios.sh` and `videos.sh`: a new clip's flow goes in `videos.sh`'s `flows` (and `only_on`, when only some devices have it), even one only the Mac records, or the report calls it made by hand.

When you add a feature, give it an entry: home, code, settings and changelog, and `dev` where a developer doc covers it. New code in an existing feature goes in that feature's `code`; plumbing with no user docs goes in `INTERNAL`. `npm test` (`features.test.ts`) fails when the map goes stale: a home that isn't a page, a glob that matches nothing, a Swift file, module or VelaUI folder no feature claims, a guide, customize or help page with no feature (or not in `GENERAL_PAGES`), or a setting with no feature.

## Screenshots and Clips

These scripts are in `website/scripts/`; run them from the repository root.

- **Mac screenshots:** `website/scripts/screenshots.sh <app> <names…>`, in Vela Night and Vela Day. With no arguments it builds Release and takes every shot; to take some, the first argument is always the app. A plain local Release build can't be signed with 2.0's entitlements, so pass a Debug product built into `build/DerivedData` (`build/DerivedData/Build/Products/Debug/Vela.app`). Release-build retakes are part of release prep. A Debug build names itself Vela Dev in one shot, `settings-automation` (Settings → Integrations' AppleScript and vela:// Links, with `vela-dev://` links), so keep that one's Release capture unless you're taking it from Release; Vision OCR of the changed shots finds any other. To take it from Release, build Release into a DerivedData of its own under `build/`, copy the app with a bundle ID of its own and sign the copy ad hoc with the build's entitlements (as `design/app-store/screenshots/capture-mac.zsh` does), delete the Release app at once, pass the copy (`screenshots.sh <copy> settings-automation`), then delete the copy.
- **Large copies, for the lightbox:** in the same pass, `screenshots.sh` keeps a copy of each picture that opens large as `public/screenshots/large/<name>.avif`, from the capture before it's scaled down, up to 2560 px wide: every layout showcase shot, the home page's other Mac shots (its `large_shots`, whatever their shape), and every other shot at least 1.15 times as wide as it's tall (`opens_large`, the same rule as `opensLarge` in `lightbox.ts`). `screenshots-ios.sh` keeps one of every iPad shot (`large/ios/ipad-<name>.avif`, from the 2752 px capture). The iPhone's need none: a capture is 1206 px, about the 1170 kept. Both need `avifenc` (`brew install libavif`). `generate.mjs` lists them in `_generated/large-images.json`, which `Lightbox.vue` loads the first time a picture opens; a picture with no large copy opens at its normal size. So a new `<Screenshot>` gets its large copy when its shot is taken, with nothing to list. A new home page picture taller than 1.15:1 that should open large goes in `large_shots`. The hero's pictures don't open, so they have none.
- **iPhone and iPad:** `website/scripts/screenshots-ios.sh`, on simulators of its own, with the status bar at 9:41 (demo mode's `--demo-clock 9:41` matches the messages' times).
- **Clips:** `website/scripts/videos.sh`. They're short, silent, looping H.264 MP4s at 60 fps with a poster each. The Mac's clips are recorded in a VM, so nothing takes the focus. A recording that came out choppy (`video-tools/cadence.zsh`: ticks missed in steady motion, or a freeze and then a jump) isn't made into a clip: record it again while the Mac is quiet, and if it still freezes, look for what holds up the app. Nor is a take whose recording stopped before its flow ended: the Mac's is recorded again, up to three takes, and an iPhone's or iPad's is reported, to record again.
- **Retake what the UI changed,** and run `npm run docs:check -- --strict-media` to see what's missing for each device.
- **The social card** is drawn by `social-card.swift` beside a demo screenshot, in Inter from `public/fonts/inter`, on the dark page's colour; `website/scripts/screenshots.sh <app> og-image` makes `public/og-image.jpg` from it.

## How It Looks

- **The site's colors come from Vela Day and Vela Night,** Vela's own themes. In dark mode the surfaces (the page, nav bar, sidebar, popovers, embeds, borders and code) are Vela Night's moved down together to the night scene's ground at the hero's foot, #10121a, so the hero meets the page with no seam; the text and accents are Vela Night's own. The home page's feature cards keep their own fill, at 1.11:1 against the page in both modes. What else carries the dark page's colour follows it: the dark `theme-color` in `config.mts`, the social card (`scripts/social-card.swift`) and the disk image's window (`scripts/dmg/background.swift` in the repository). Code blocks use copies of the Vela Theme for VS Code (`.vitepress/code-themes/vela-day.json` and `vela-night.json`): copy them again whenever that theme changes.
- **The lightbox** (`Lightbox.vue`, `lightbox.ts`, and Pictures That Open Large in `vela.css`) covers the window in a scrim of the page's own background, with the picture as big as it goes and the step buttons in the margins beside it. On the home page its options go in a row under the picture (on a phone, one setting to a line). On a documentation page it steps through the page's pictures, counted, each named for its section with its caption under it. `<Screenshot>` decides which pictures open (`opensLarge`): every iPhone and iPad picture, and every Mac picture at least 1.15 times as wide as it's tall. Settings panes and sheets taller than that don't open, since a window can't show them bigger than the page's column does, and nor does `shared` artwork. A picture written as a link to its own file, `<a class="zoom-link" data-zoom-src>` (as `generate.mjs` writes the built-in themes'), opens too (`ZoomLinks.vue`), and a ⌘-click still opens the file. The home page's hero doesn't open. The lightbox uses the site's tokens only, so it follows Vela Night and Vela Day, and its text keeps 4.5:1 over the scrim whatever shows through it. A picture's expand badge shows on hover and keyboard focus, and always on touch screens. On an iPhone's or iPad's screenshot it sits just below the status bar, clear of the clock and battery: `statusBars.ts` has each screen the screenshot scripts take (its shape and its status bar's height in points), and a picture of any other shape keeps the corner. A new Simulator size, or an iPad held upright, needs its line there; `npm test` (`scripts/lightbox.test.ts`) fails until it has one.
- **Changes to how the site looks** go to the maintainer as options first, with screenshots in light and dark at desktop and phone widths.
- **The home page's hero** (`HomeHero.vue`, and Home Hero in `vela.css`) is Vela's welcome scene with the app on a Mac and an iPhone. The scene's layers and the app's pictures are in `public/hero/night/` and `public/hero/day/`, and the text is Inter (`public/fonts/inter`). As the page scrolls, only transforms move, softly, and nothing does with Reduce Motion. Its text keeps WCAG AA's 4.5:1 over the scene at every width in both modes, at rest and at every scroll while it's on the screen: by night a shade of the sky behind the buttons does it, moving with the far ridge. Check the contrast at rest and scrolled after moving the text or changing the scene or the parallax.

## Analytics

Analytics run only on velairc.app, never in the app, and only from `.vitepress/theme/analytics.ts` and `analyticsRules.ts`. Visitors in Europe get a consent banner first, and Global Privacy Control counts as a no. When what's measured changes, update the Privacy page's "This website" section too ([Website analytics](../CONTRIBUTING.md#website-analytics)).

## Checking Pages in a Browser

To check pages without taking the focus, drive headless Chrome (`--headless=new --remote-debugging-port=…`) from a small Node script over the DevTools protocol:

- **Widths and colors:** set the device metrics to 1440 px and to 390 px (mobile), and emulate `prefers-color-scheme` dark and light.
- **Errors:** watch the console, exceptions and HTTP errors, so hydration mismatches and 404s show up.
- **Restart `vitepress preview` after every build.** It indexes `dist` when it starts, so the new hashed assets 404 and the page never hydrates. That looks like "clicks do nothing".
- **Focus and blur** (menus, listboxes) need `Emulation.setFocusEmulationEnabled`, or they're flaky in headless Chrome.
- **Cropping a screenshot:** `sips --cropOffset 0 0` gives a centered crop. Use `cwebp -crop x y w h` for an exact one.

## Deploying

The Deploy Website workflow publishes velairc.app from `main` when a push changes `website/`. Only the maintainer pushes to `main`.
