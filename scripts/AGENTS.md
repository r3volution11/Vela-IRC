# Scripts

The tools for running, testing, measuring and releasing; the website's screenshot and clip tools are in `website/scripts/`. Each script's header comment is its manual. Most print it with `--help`, but not all: read the header before running one, since a script that doesn't know `--help` may simply run. The root [AGENTS.md](../AGENTS.md) applies too.

## Which Ones to Run

**Anyone can run these.** They build, check or measure, publish nothing and leave the screen alone (except `run.sh`, below):

| Script | What it does |
| --- | --- |
| `run.sh` | Builds and launches Vela on the Mac: `--dev` for Vela Dev (Debug), `--demo` for offline sample content. It brings the app to the front, so agents build and then launch with `open -g` ([Commands](../AGENTS.md#commands)) |
| `run-ios.sh` | Builds Vela Dev for iPhone and iPad, and runs it on a Simulator or your own device |
| `dev-signing.sh` | Signs Vela Dev with your own certificate, so the Keychain stops asking after every build |
| `benchmark-scroll.sh`, `benchmark-scroll-ios.sh` | Measure how smoothly and cheaply Vela scrolls a big channel, against `benchmarks/` |
| `fuzz-message-list.sh` | Runs the message list fuzz test over and over (on macOS 26, in a VM), and says how any run that froze or ended early ended |
| `check-media-sites.sh` | Checks every supported media site's sample links against the real sites |
| `check-gif-search.sh` | Checks GIF search against the real services |
| `demo-screenshot.sh` | Renders the main window or a Settings pane in demo mode to a PNG |
| `export-icon.sh` | Renders `Vela/AppIcon.icon` into the flat images the README and website use |
| `install-git-hooks.sh` | Installs the `pre-push` hook, which runs the media site checks when media code changes |
| `update-adult-domains.sh` | Refreshes the adult-domain list the preview filter uses |
| `update-alfred-workflow.sh` | Refreshes the Alfred workflow Vela bundles |
| `verify-release.sh`, `verify-appstore.sh` | Check a built disk image or store build |
| `ci-log.sh` | Runs a command with its output going to a file, and prints the file as it grows: CI's test steps run through it, so a runner slow to read their output never holds a test up. `scripts/ci-log.sh --help` |
| `ci-log.test.mjs` | Tests that `ci-log.sh` prints all of a command's output, however fast it's written, and ends with its exit code (`node --test scripts/ci-log.test.mjs`; needs macOS) |
| `ci-changes.mjs` | Says which CI jobs a pull request needs, from the files it changes ([What CI Runs](../CONTRIBUTING.md#what-ci-runs)). `node scripts/ci-changes.mjs --help` |
| `ci-runner/ctl.sh status`, `ci-runner/ctl.sh logs` | Say which repository local CI serves, whether it's on, what its VMs are doing and which jobs wait for the Mac, and show its logs ([ci-runner/README.md](ci-runner/README.md)) |
| `ci-runner/host.sh --dry-run` | Says what the local CI runner would start and cancel for the repository's queue right now, and does neither |
| `ci-runner.test.mjs` | Tests where CI's Mac jobs go and the local CI runner, on Vela's repository and on a fork, with stand-ins for `gh`, `tart` and `launchctl` (`node --test scripts/ci-runner.test.mjs`) |
| `release-notes.sh` | Prints a release's short notes from `RELEASE-NOTES.md`, as Markdown or with `--plain` as text for TestFlight's What to Test and the App Store's What's New ([Release notes](../docs/RELEASING.md#release-notes)). `node --test scripts/release-notes.test.mjs` tests how the release scripts find each section: a stable release's dated one, and a beta's under way, `## <version> - Unreleased` or `## Unreleased` |

**Only the maintainer runs these,** or someone they ask: they sign, publish, use the maintainer's keys, or take over the screen. The `ci-runner` ones a contributor runs on their own Mac for their own fork ([Running CI on Your Own Mac](../CONTRIBUTING.md#running-ci-on-your-own-mac)).

| Script | What it does |
| --- | --- |
| `release-preflight.sh` | Checks that everything is ready for a release, without touching your files or branches. It reads the GIF key, expects `main`, and runs the scroll benchmark, so it takes a while |
| `test-update.sh` | Tests the in-app updater end to end with a local feed, never touching your Vela. It opens the test app and takes the focus (`--prepare` only builds) |
| `release.sh` | Builds a signed, notarized Vela.dmg; `--publish` tags and publishes the release |
| `make-dmg.sh` | Makes the disk image (`release.sh` runs it) |
| `release-store.sh` | Builds for the App Store; `--upload` uploads to App Store Connect, tags the commit and runs `testflight.sh` |
| `testflight.sh` | Waits for App Store Connect to process an upload, writes its What to Test (by default, the version's short notes from `RELEASE-NOTES.md`) and checks the TestFlight group; with `--external`, adds it to an external group by way of Beta App Review; lists and adds testers |
| `klipy-key.sh` | Writes the GIF search key from the password manager into the git-ignored `Config/Secrets.xcconfig` |
| `sparkle-key.sh` | Manages the update signing key |
| `ci-runner/ctl.sh` | Installs the local CI runner's launchd agent for a repository (`install --repo`), and switches local CI on and off: where every pull request's Mac jobs run ([ci-runner/README.md](ci-runner/README.md)) |
| `ci-runner/build-image.sh` | Builds `vela-ci`, the Tart image each local CI job's VM is cloned from (about 30 minutes, after an 80 GB download) |
| `ci-runner/host.sh` | The local CI runner itself, which the agent runs |

## Writing a Script

- **zsh, strict:** `#!/bin/zsh`, then `set -euo pipefail`, then `cd "${0:A:h}/.."` so paths start at the repository root. The exception is a script CI runs on Linux, which has no zsh: `ci-changes.mjs` is Node, with its tests beside it (`node --test`).
- **The header comment is the manual.** It says what the script does, its options, its environment variables and its exit codes. `usage()` prints it for `--help`, which every new script handles before doing anything else. Unknown options stop the script, never pass through.
- **The MPL-2.0 header** goes at the top, after the `#!` line, as in the Swift sources.
- **Shared code goes in `lib/`:** `*.zsh` files are sourced, never run, and Swift helpers (`lib/*.swift`) run with `swift`. Scripts that run several checks report each with `check_pass`, `check_fail` or `check_skip` from `lib/release-checks.zsh`, and end with the summary.
- **Test what a release depends on with sample files,** as `release-notes.test.mjs` does for `lib/release-notes.zsh`: Node's `node --test`, as for `ci-changes.mjs`, running the zsh functions on fixtures it writes to a temporary folder. It needs zsh, so CI's Linux jobs can't run it; run it when you change the lib.
- **Never print a secret.** Say whether it's there and what's wrong with it, never its value. A key goes in a private temporary folder (`umask 077; mktemp -d`, files mode 600), never on a command line, and a trap on `EXIT`, `INT`, `TERM` and `HUP` deletes it however the script ends.
- **Mind zsh's special names:** `status`, `history` and `path` (which is `$PATH`) can't be used as plain variables.
- **Quote `$!` into an array element:** `pids[$name]="$!"`. Unquoted, zsh stores the text `$!`.
- **Brace a variable before a colon:** in zsh, `"$ref:refs/heads/main"` reads `:r` as a modifier ("remove the extension") and pushes `HEADefs/heads/main`. Write `"${ref}:refs/heads/main"`; the same goes for `:h`, `:t`, `:e` and the other modifiers.
- **Never take the focus.** Launch apps with `open -g`, and give demo and automation runs `--no-activate`.
- **Document new and changed scripts** in [CONTRIBUTING.md](../CONTRIBUTING.md) or [docs/RELEASING.md](../docs/RELEASING.md), as well as in their header.
