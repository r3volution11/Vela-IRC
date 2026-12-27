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
| Preview a build | `npm run docs:preview` (other devices on your network can open it too) |

## Writing

- **One guide for Mac, iPhone and iPad.** Write each page once and set apart only what differs, with `::: device mac` / `::: device touch` blocks and `<Device>`. No headings inside a block. Mac steps "click" and "right-click"; touch steps "tap", "touch and hold" and "swipe". The details are in [Writing for Mac, iPhone and iPad](../CONTRIBUTING.md#writing-for-mac-iphone-and-ipad).
- **Capital Case headings,** as in the app. A page's meta description stays under 200 characters (`docs:check` enforces it).
- **Never rename a page or change an anchor that the apps, the extensions or the update feed (`/appcast.xml`) use.** [CONTRIBUTING.md](../CONTRIBUTING.md#writing-for-mac-iphone-and-ipad) lists them, with the command that finds them. To change such a heading, pin its old anchor with `{#id}`.
- **Don't edit generated pages by hand.** The settings reference, theme tables and presets come from the Swift sources through `scripts/generate.mjs` (into `_generated/`). The Supported Media Sites page comes from `vela-media-tool` (see [Media sites](../CONTRIBUTING.md#media-sites)).
- **Search every page for old names** when a feature or setting changes, help and troubleshooting pages included.
- **The changelog page** shows `RELEASE-NOTES.md` from the repository root, the short notes people read: edit that file. The detailed `CHANGELOG.md` is for contributors and stays on GitHub. See **Release notes are short** in the [root AGENTS.md](../AGENTS.md#rules-that-always-apply).

## Screenshots and Clips

These scripts are in `website/scripts/`; run them from the repository root.

- **Mac screenshots:** `website/scripts/screenshots.sh <app> <names…>`, in Vela Night and Vela Day. With no arguments it builds Release and takes every shot; to take some, the first argument is always the app. A plain local Release build can't be signed with 2.0's entitlements, so pass a Debug product built into `build/DerivedData` (`build/DerivedData/Build/Products/Debug/Vela.app`). Release-build retakes are part of release prep.
- **iPhone and iPad:** `website/scripts/screenshots-ios.sh`, on simulators of its own, with the status bar at 9:41 (demo mode's `--demo-clock 9:41` matches the messages' times).
- **Clips:** `website/scripts/videos.sh`. They're short, silent, looping H.264 MP4s at 60 fps with a poster each. The Mac's clips are recorded in a VM, so nothing takes the focus. A recording that came out choppy (`video-tools/cadence.zsh`: ticks missed in steady motion, or a freeze and then a jump) isn't made into a clip: record it again while the Mac is quiet, and if it still freezes, look for what holds up the app.
- **Retake what the UI changed,** and run `npm run docs:check -- --strict-media` to see what's missing for each device.
- **The social card** is drawn by `social-card.swift` beside a demo screenshot; `website/scripts/screenshots.sh <app> og-image` makes `public/og-image.jpg` from it.

## How It Looks

- **The site's colors come from Vela Day and Vela Night,** Vela's own themes. Code blocks use copies of the Vela Theme for VS Code (`.vitepress/code-themes/vela-day.json` and `vela-night.json`): copy them again whenever that theme changes.
- **Changes to how the site looks** go to the maintainer as options first, with screenshots in light and dark at desktop and phone widths.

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
