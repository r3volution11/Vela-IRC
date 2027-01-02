# Releasing Vela

How to ship a signed, notarized Vela and publish it on GitHub, from a one-time setup to checking the download. Once everything is ready, one command does the release: `scripts/release.sh --publish` builds, checks, tags and publishes it. The App Store builds, for iPhone and iPad and the Mac App Store, have their own script: see [Store Releases](#store-releases).

The website's **Download** button points at `https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg`. Every release must therefore:

- upload an asset named exactly `Vela.dmg`;
- be marked as the latest release, not a pre-release.

If no published release is marked latest, or the latest has no asset named `Vela.dmg`, that link returns 404.

Betas are the exception: a beta is a pre-release, never marked latest, so the Download button keeps giving the newest stable release. `scripts/release.sh --publish --channel beta` builds one from `next`; see [Beta Releases](#beta-releases).

A release has just the one disk image, with no version in its name: the release page already says which version it is. The mounted disk is named "Vela", and from version 2 on it carries the major version ("Vela 2"), so a major release looks like one. `--publish` takes care of both.

Beside it, `SHA256SUMS` lists the DMG's SHA-256. The Alfred workflow and the Raycast extension aren't part of a Vela release: they're released from their own repositories, and the app carries a copy of the workflow for **Settings → Integrations**. See [The Alfred workflow](#the-alfred-workflow).

From 1.1, Vela updates itself with [Sparkle](https://sparkle-project.org): installed copies read the update feed at `https://velairc.app/appcast.xml` and install the same `Vela.dmg` from the GitHub release. `--publish` signs the DMG for the updater and adds the release to the feed. See [Updates](#updates).

## Release builds and development builds

Vela has two identities, so a release never collides with your own testing.

| | Release | Development |
| --- | --- | --- |
| Built by | `scripts/release.sh` (signed and notarized), or `scripts/run.sh` (local, unsigned) | `scripts/run.sh --dev`, or ⌘R in Xcode |
| Configuration | Release | Debug |
| Signed | With your Developer ID certificate (`scripts/release.sh`), or ad hoc (`scripts/run.sh`) | Ad hoc, or with your own certificate after `scripts/dev-signing.sh` (git-ignored `Config/Signing.xcconfig`), so the Keychain trusts every build |
| App name | Vela | Vela Dev |
| App icon | Glint (`Vela/AppIcon.icon`) | Sunrise with two more stars (`Vela/AppIconDev.icon`) |
| Bundle id | `io.github.r3volution11.Vela` | `io.github.r3volution11.Vela.dev` |
| Data | `~/Library/Containers/io.github.r3volution11.Vela/` | `~/Library/Containers/io.github.r3volution11.Vela.dev/` |
| Updates | From velairc.app's feed, once the [update key](#the-update-signing-key) is in `Vela/Info.plist` | Never: no feed, and the updater isn't started |

macOS keys an app's sandbox, preferences, notification settings and Siri & Shortcuts registration to its bundle id. Vela Dev therefore has its own settings, networks, history and Keychain items, and runs side by side with Vela.

The Mac App Store edition, built by the **Vela-AppStore** scheme, has the release's identity: the same bundle id and container. See [The Mac App Store Edition](#the-mac-app-store-edition).

The release build you ship uses the same identity as the `build/Vela.app` that `scripts/run.sh` makes. Installing a release over it keeps your settings and history. See [Upgrading from your local build](#upgrading-from-your-local-build).

## One-time setup

1. **Join the Apple Developer Program** (paid, yearly) with the Apple ID you'll sign with. Distributing outside the Mac App Store needs a Developer ID certificate, and only members can create one. Note your **Team ID**: Membership details at [developer.apple.com/account](https://developer.apple.com/account). It's a 10-character code.
2. **Create a Developer ID Application certificate.**
   - In Xcode → Settings → Accounts, add your Apple ID and select your team (not the free Personal Team).
   - Click **Manage Certificates…**, then **+**, then **Developer ID Application**. Only the account holder can create this certificate.
   - **If Xcode says "This operation can only be performed by the account holder"** although you are: accept any pending agreement at [developer.apple.com/account](https://developer.apple.com/account), or create the certificate on the website instead.
     1. In Keychain Access, choose **Keychain Access → Certificate Assistant → Request a Certificate From a Certificate Authority…**, enter your email and name, choose **Saved to disk** and save the request.
     2. At developer.apple.com → **Certificates, IDs & Profiles** → **Certificates** → **+**, choose **Developer ID Application** with the **G2 Sub-CA**, upload the request, download the certificate and double-click it.
     3. Install Apple's intermediate certificate too: the website doesn't, Xcode does. Without it the certificate shows as invalid. Download [DeveloperIDG2CA.cer](https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer) and double-click it.
   - It goes into your login keychain. Check it:
     ```sh
     security find-identity -v -p codesigning | grep "Developer ID Application"
     ```
     You should see one line like `"Developer ID Application: Your Name (TEAMID)"`. If that prints nothing, but `security find-identity -p codesigning` (without `-v`) lists it, the intermediate certificate is missing; see above.
   - **Back it up.** Export the certificate with its private key as a `.p12` from Keychain Access, and store it somewhere safe, such as your password manager. Losing the key means creating a new certificate.
3. **Let Xcode make the provisioning profiles.** iCloud sync's entitlements (Vela's iCloud container and the keychain group passwords sync in) and channel links' associated domain (`applinks:velairc.app`) need a provisioning profile, even with Developer ID. Xcode makes and renews them; the release script only asks it to. It needs:
   - an **Apple Development** certificate too (Xcode → Settings → Accounts → Manage Certificates… → **+** → **Apple Development**): the archive is signed with it;
   - **this Mac registered** in your developer account (developer.apple.com → Certificates, IDs & Profiles → Devices; `xcodebuild` can't register a Mac);
   - your account **signed in to Xcode**.

   The first release build then has Xcode make a "Mac Team Provisioning Profile" for the archive and a "Mac Team Direct Provisioning Profile" (Developer ID, valid for years) for the export, and enable iCloud, the container and Associated Domains on the App ID if they aren't already. (Turning on Associated Domains makes new profiles: the first build after it does.)
4. **Store notarization credentials** under the profile name the release script uses, `vela-notary`. Either way works; the script only uses the profile.
   - **An App Store Connect API key (recommended).** It belongs to your developer team, works only for App Store Connect and notarization, and keeps your Apple ID's password out of it.
     1. At [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Users and Access** → **Integrations** → **App Store Connect API**: the first time, click **Request Access** (the account holder approves it).
     2. Under **Team Keys** (not Individual Keys), click **+**, name it (say, "Vela notarization") and give it the **Developer** role.
     3. Download the `.p8` file (you can only download it once), and note its **Key ID** and the **Issuer ID** above the list.
     4. Store it:
        ```sh
        xcrun notarytool store-credentials vela-notary --key ~/Downloads/AuthKey_<KEYID>.p8 --key-id <KEYID> --issuer <ISSUER-ID>
        ```
        Then keep the `.p8` in your password manager and delete the download: `notarytool` keeps its own copy in your keychain.
   - **Or an app-specific password.** Quicker, but tied to your Apple ID, and app-specific passwords can also reach its iCloud mail, contacts and calendars. Create one at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords, then:
     ```sh
     xcrun notarytool store-credentials vela-notary --apple-id "<apple-id-email>" --team-id "<TEAMID>"
     ```
     `notarytool` asks for the password, and you never type it into a file.
   - Check it: `xcrun notarytool history --keychain-profile vela-notary`.
5. **Set up the GitHub CLI:** `brew install gh`, then `gh auth login`. The CI checks and publishing use it.
   - To sign release tags, set up signing in git, such as an SSH key in 1Password. Publishing signs the tag whenever git has a signing key (`user.signingkey`, or `tag.gpgSign`).
6. **Set up the 1Password CLI**, which reads the update signing key and the GIF key: `brew install 1password-cli`, then in the 1Password app turn on **Settings → Developer → Integrate with 1Password CLI**. Check it with `op --account my.1password.com vault list`.
7. **Create the update signing key, once:** `scripts/sparkle-key.sh --create`, then paste the public key it prints into `Vela/Info.plist` (replacing `SPARKLE_PUBLIC_KEY_PLACEHOLDER`) and commit it. See [The update signing key](#the-update-signing-key). Until then, every release build refuses to start.
8. **Save the GIF key** (KLIPY, for the picker's GIF search) in 1Password as an API Credential item, "Vela - KLIPY - Mac API Credentials", in the Personal vault, with the key in its **credential** field. Check it with `scripts/klipy-key.sh --check`. Every release build reads it from there, and refuses to start without it. See [The GIF key](#the-gif-key).
9. **Do a dry run.** `scripts/release.sh --skip-notarize --skip-preflight` signs with your Developer ID without contacting Apple. It shows that the certificate, export and disk image steps work. `--skip-preflight` leaves out the [release checks](#release-checks), which would otherwise stop the build until everything is ready to ship; the post-build checks still run.

## Before each release

This is a stable release, built from `main`. A beta is built from `next` and differs in a few steps; see [Beta Releases](#beta-releases).

Start by running the release checks on their own:

```sh
scripts/release.sh --preflight
```

It runs every [preflight check](#preflight-checks) and builds no release (only the scroll benchmark's own copy of Vela). It ends with a summary: each check with PASS, FAIL or SKIP, and for each failure what to do. Work through the steps below and run it again until it says **Ready to release**. `scripts/release.sh` runs the same checks before it builds anything, and refuses to build while one fails.

The checks catch what can be checked. Deciding the version, writing the changelog and the release notes, and trying the build are still up to you:

1. **Pick the version.** Use [semantic versioning](https://semver.org): bump the major version for breaking changes to settings or theme files (2.0.0), the minor version for new features (1.1.0) and the patch for fixes only (1.0.1). Call out every breaking change in the changelog.
   - The version is `MARKETING_VERSION` in `Vela.xcodeproj/project.pbxproj` (the Vela target's Debug and Release configurations).
   - Also bump `CURRENT_PROJECT_VERSION`, the build number, by 1 for every build you ship, betas included: it rises across both channels.
   - The easiest way is Xcode: Vela target → General → Version and Build.
   - **Straight to stable, for now.** A patch (mostly fixes, such as a 2.5.1) always goes straight to the stable channel, with no beta round. Minor and major versions may have betas once there are testers besides the maintainer to try them and give feedback; until then, they go straight to stable too, after the maintainer's own testing and App Review. Either way, the version's sections in `CHANGELOG.md` and `RELEASE-NOTES.md` stay `## <version> - Unreleased` until release day, then get its date.
   - *Checked:* both configurations agree, the version is newer than the previous stable release's, the build number is higher than the previous release's in either channel, and the tag `v<version>` isn't taken.
2. **Finish the changelog and the release notes.** In `CHANGELOG.md`, rename `## Unreleased` to `## <version> - <yyyy-mm-dd>`. Read it through as a user would, and move what only contributors see (tests, CI, scripts, tooling) under its `### For Contributors`, at the end of the section. Check that every entry ends with its pull request, issues and code, and that each `[#n]` has its link at the end of the section ([The Changelog](../CONTRIBUTING.md#the-changelog)). Start a new empty `## Unreleased` section above it for the next cycle. Then give the version's section of `RELEASE-NOTES.md` the same heading, date and all. That file has the short notes people read, the [release notes](#release-notes): up to five highlights, a sentence each (`- **Lead.** One sentence.`), then one `**Fixes:**` line naming the fixes people would notice, ending in "and more" when there are others. Say more only when a change needs it: something people have to do, a setting that moved or went away, privacy, or a new connection. No settings.json keys, measurements or how it works inside: every detail stays in `CHANGELOG.md`.
   - *Checked:* in both files, the newest version section has that heading and entries, and `## Unreleased` has none. The package tests (`WhatsNewUITests`) check that every section of `RELEASE-NOTES.md` is short (five highlights at most, each with its bold lead, no subheadings, 160 words at most) and that its dated releases are `CHANGELOG.md`'s. Whether the entries read well is up to you.
3. **Refresh the adult-domain list:** `scripts/update-adult-domains.sh`. Check its summary; see [The adult-domain list](#the-adult-domain-list).
   - *Checked:* the list was refreshed since the previous release.
4. **Bundle the newest Alfred workflow.** If [the workflow](https://github.com/r3volution11/vela-alfred-workflow/releases) has a release newer than the one `integrations/alfred-workflow.json` records (or the record says `local build`), bundle it: `scripts/update-alfred-workflow.sh --release latest`, then commit both files. See [The Alfred workflow](#the-alfred-workflow).
   - *Checked:* the bundled file matches its record. Whether it's the newest release is up to you; the preflight's summary says when it's a local build.
5. **Commit, push and wait for CI.**
   - *Checked:* you're on `main`, nothing is uncommitted, `origin/main` has your commit, and CI passed for exactly that commit. The checks also run the package tests, build and check the website, compare the generated files with the code, check the media sites against the real sites, and check that scrolling costs no more than the [scroll benchmark](#scroll-benchmark)'s baseline allows.
6. **Check the docs and screenshots.** Every user-facing change is documented on the site. If the UI changed, re-shoot with `website/scripts/screenshots.sh` and commit the images. *Not checked.*
7. **Try the Release build yourself:** `scripts/run.sh`, then use it for a bit. Release builds are optimized, and occasionally behave differently from the Debug build you develop with. *Not checked.*
8. **Test on the older systems.** Run the package tests on the oldest macOS Vela supports (the newest 26.x) and on 27.0, in virtual machines ([Tart](https://tart.run) images come with Xcode), since your Mac and CI's runner have newer versions. A bug that shows only on an older version gets fixed before the release, not listed as a known issue. Never copy `Config/Secrets.xcconfig` into a VM. A Mac runs at most two macOS VMs at once, and local CI's job VMs count: to run both of these at once, switch it off first (`scripts/ci-runner/ctl.sh off`, then `on` after; [Where the Mac Jobs Run](../CONTRIBUTING.md#where-the-mac-jobs-run)). *Not checked.*
9. **Do the [accessibility pass](#accessibility-pass-before-a-release)** on the Mac, an iPhone and an iPad. *Not checked.*
10. **Do the [real-device check](#real-device-check-before-a-release)** on an iPhone and an iPad, before the build goes to App Review. *Not checked.*
11. **Check the release notes.** They're made from the version's section of `RELEASE-NOTES.md` and a standard footer; see [Release notes](#release-notes). To write your own, pass `--notes <file>`.
   - *Checked:* before it builds anything, `--publish` checks that the section has entries, or that the `--notes` file isn't empty.

## Accessibility pass before a release

The accessibility audit tests run in CI, but they can't tell whether Vela is pleasant to use. Before each release, with the Release build on a Mac and a current build on an iPhone and an iPad:

1. **VoiceOver on the Mac and on an iPhone.** Read a conversation from top to bottom: each message is one item, with who said it, a reply, reactions and the time. Use a message's actions (reply, react, copy, open a link), and the Messages, Mentions and Links rotors. Run a command from the palette, and turn something on and off in Settings → Accessibility.
2. **Keyboard only, on the Mac and on an iPad.** Without the mouse or a touch: go to every area with ⌥⌘1–⌥⌘4 and F6, pick and act on a message, open a member's actions, switch channels and get back to the message box. On the Mac, once more with keyboard navigation on in System Settings.
3. **The largest text size on an iPhone** (Settings → Accessibility → Display & Text Size → Larger Text, with Larger Accessibility Sizes on and the slider at the end). Look at a conversation, the palette, Activity, Settings and the emoji picker: nothing cut off or overlapping, and everything still reachable.
4. **Reduce Motion and Increase Contrast on,** on the Mac and the iPhone. Open and close the panels and the member list, switch themes, and look at a GIF: nothing slides, fades or plays by itself. Check that the high-contrast theme stands in and the interface's borders and focus rings are stronger.

Fix what fails before releasing, as for any other bug.

## Real-Device Check Before a Release

The UI tests run on the demo's sample content, in a simulator, on the Mac's network. Real phones have more channels than fit, real fingers, cellular networks and bouncers that restart, and that's where the bugs of December 2026 hid: a swipe on a full tab row opened the member list (#76), a server given by its IPv4 address never connected on T-Mobile's IPv6-only network (#72), and a bouncer restarted without saved channels left them closed (#74). Before a build goes to App Review, spend about 10 minutes with the TestFlight build on a real iPhone (the smallest you have) and an iPad, on your own networks:

1. **A full tab row.** With tabs at the top and more tabs than fit, swipe the row both ways: it scrolls, and no panel opens. Then swipe in from each edge of the conversation: the sidebar and the member list open.
2. **Turn the phone** with a conversation scrolled up: it keeps its place.
3. **Leave and come back.** Leave Vela for about 2 minutes and about 10, on cellular and on Wi-Fi: after 2 minutes it's still connected, with no rejoin lines.
4. **Cellular only.** With Wi-Fi off, connect to a network, and to your bouncer if you use one, given by its host name and by its IPv4 address.
5. **Your bouncer restarts.** Restart it, or reconnect it: the channels you had open come back, and detached ones stay detached.
6. **The message box's hints.** Leave a channel and type what the message box suggests (`/join`): it does what the hint says.
7. **Type and send** in each layout you use, and in two tiles on the iPad: the message lands where you typed it.

Each of these has, or is getting, an automated test ([#78](https://github.com/r3volution11/Vela-IRC/issues/78), [#80](https://github.com/r3volution11/Vela-IRC/issues/80), [#81](https://github.com/r3volution11/Vela-IRC/issues/81), [#82](https://github.com/r3volution11/Vela-IRC/issues/82)); the check on a real device stays, since a test can't hold a phone. A failure is a bug like any other: file it and fix it before the build goes to review.

## Building and publishing the release

```sh
scripts/release.sh --publish
```

That's the whole release. It builds and checks Vela, then tags the commit it built, pushes the tag and publishes the GitHub release. Without `--publish`, it stops once the DMG is built and checked, and you [publish by hand](#publishing-by-hand).

What it does:
1. Reads the version and build number from the Vela target's Release configuration.
2. Finds your **Developer ID Application** certificate and Team ID, and checks that the `vela-notary` profile exists.
3. Checks that `Vela/Info.plist` has the [update signing key](#the-update-signing-key)'s public half, not the placeholder (`--adhoc` only notes it), and that the [GIF key](#the-gif-key) can be read from 1Password (1Password may ask you to approve; `--adhoc` builds go on without it). With `--publish`, also checks that `gh` is installed and signed in, that the key in 1Password is the one `Vela/Info.plist` has (1Password asks you to approve), that the [update feed](#the-update-feed) takes this build, and that there are [release notes](#release-notes). If not, it stops before building anything.
4. **Runs the [preflight checks](#preflight-checks)** (`scripts/release-preflight.sh`): git, the version, changelog and release notes, the update key and feed, the GIF key, CI, the adult-domain list, the generated files, the bundled Alfred workflow, the package tests, the website, the media sites and the scroll benchmark. If one fails, it prints the summary and stops before archiving.
5. **Archives** a universal (Apple silicon + Intel) Release build into `build/release/Vela.xcarchive`, with the GIF key built in from a private xcconfig that's deleted as soon as the archive is done (see [The GIF key](#the-gif-key)). The build's full output is in `build/release/archive.log`.
6. **Exports** it with Developer ID signing, the hardened runtime and a secure timestamp, signed with `Vela/Vela.entitlements`. The archive is signed automatically for development and the export with Developer ID, both with profiles Xcode makes (`-allowProvisioningUpdates`; see [One-time setup](#one-time-setup)), which allow iCloud sync's entitlements. The export signs Sparkle's framework, XPC services and helpers with your Developer ID too.
7. **Verifies** the signature (`codesign --verify --deep --strict`), both architectures, and that the App Sandbox entitlement is present.
8. **Notarizes the app and staples** the ticket to it, so it verifies offline even after it's copied out of the disk image.
9. **Builds the DMG** with `scripts/make-dmg.sh` (`Vela.app` plus an Applications shortcut, in a window drawn like the website; see [The disk image window](#the-disk-image-window)), signs it, **notarizes and staples** the DMG too, and runs a Gatekeeper assessment.
10. **Checks the DMG** as users get it, with the [post-build checks](#post-build-checks) (`scripts/verify-release.sh`). If one fails, it stops.
11. Writes `build/release/Vela.dmg` and `build/release/SHA256SUMS`.
12. With `--publish`, **publishes** the release once every check has passed: signs the DMG for the updater and adds it to the update feed, then the tag, the GitHub release, a check of the download, and the feed on velairc.app. See [Publishing](#publishing).
13. Prints a summary of every check and its result.

Notarization usually takes a few minutes. If Apple rejects a submission, the script prints Apple's log; the usual causes are an unsigned nested binary or a missing hardened-runtime flag. For testing the pipeline, `--skip-notarize` signs without notarizing, and `--adhoc` doesn't use your Developer ID at all; see [Options](#options).

## Release checks

`scripts/release.sh` checks the release twice: the **preflight checks** before it builds anything, and the **post-build checks** on the finished DMG. Each check prints a PASS, FAIL or SKIP line as it runs; a failure says what's wrong and how to fix it. Every preflight check runs even after one fails, so you see everything to fix at once. With `--publish`, the [publishing](#publishing) steps add their own lines. The run ends with a summary of all of them, and any failure stops the release.

### Preflight checks

`scripts/release.sh --preflight` runs these on their own, and so does `scripts/release-preflight.sh`. They build no app other than the scroll benchmark's own copy, and don't touch your files or branches: besides fetching `main` and the tags from `origin`, they write only to ignored folders (`build/release-preflight/` for logs and the SwiftPM build, `build/benchmark/`, `website/node_modules`, the website's build output).

"The previous stable release" below is the newest `v<major>.<minor>` or `v<major>.<minor>.<patch>` tag in HEAD's history, other than this release's own tag; betas' tags (`v1.7.0-beta.2`) don't count. "The previous release in either channel" counts them too.

The checks for a beta (`--channel beta`) differ where this list says so; see [Beta Releases](#beta-releases).

#### Git

Skipped for `--adhoc`.

- **On main.** Releases are built from `main`; a beta, from `next` (**On next**). *If it fails:* merge your work into `main` and `git switch main`.
- **Clean working tree.** No uncommitted changes and no untracked files, so the release is exactly the commit CI tested. Ignored files such as `build/` don't count. *If it fails:* it lists the files. Commit them, stash them (`git stash -u`) or delete them. For a test build, `--allow-dirty` lets them through.
- **Pushed.** After `git fetch`, `origin/main` contains HEAD (a beta: `origin/next`). *If it fails:* `git push origin main` (pull first if `origin/main` moved on), then wait for CI.
- **Includes main** (a beta only). `next` contains `origin/main`, such as the last stable release's feed commit, so the beta's feed commit on `main` merges back into `next` and `git fetch . next:main` stays a fast-forward. *If it fails:* `git merge origin/main` on `next`, push it and wait for CI.
- **Tag `v<version>` is new.** Neither your clone nor `origin` has the tag (a beta: `v<version>-beta.<N>`). For a beta, `v<version>` mustn't exist either: a beta of a version that's out would come after it. *If it fails:* if that version was released, bump the version and the changelog. If the tag was made by mistake and nothing was published, delete it, as the check says (`git tag -d v<version>`, `git push origin :refs/tags/v<version>`).

#### Version

Skipped for `--adhoc`.

- **Version.** `MARKETING_VERSION` is the same in the Vela target's Debug and Release configurations, has the form `<major>.<minor>` or `<major>.<minor>.<patch>` (2.5, 2.5.1), and is newer than the previous stable release. For a beta, it's the version the beta leads to. *If it fails:* set it in Xcode (Vela target → General → Version), which changes both configurations.
- **Build number.** `CURRENT_PROJECT_VERSION` is a whole number above 0, the same in both configurations, and higher than the previous release's in either channel (read from the project at its tag). *If it fails:* set it to one more than that release's (Xcode: Build).
- **Version label** (a beta only). `Vela/Info.plist` has `VelaVersionLabel` = `$(VELA_VERSION_LABEL)`, the label the app shows after its version ("Beta 2"). *If it fails:* the build doesn't have the app's channel support yet; a beta needs it.
- **Changelog section.** The newest version section in `CHANGELOG.md` is `## <version> - <yyyy-mm-dd>`, with a real date, and has entries. Headings, blank lines and HTML comments aren't entries. For a beta it's the reverse: its version has no dated section yet, since that's for its stable release (`## <version> - Unreleased` is fine). *If it fails:* rename `## Unreleased` to that heading, or fix the heading's version or date.
- **Changelog Unreleased.** `## Unreleased`, if there is one, has no entries; empty `### Added`-style headings are fine. Anything listed there is in this build, so it belongs in this release's section. For a beta, the version's section under way must have entries instead: they're its release notes. That's `## <version> - Unreleased`, or `## Unreleased` when the file has no section named for the version (brackets and the case of "Unreleased" don't matter); with both, `## Unreleased` must be empty. *If it fails:* move the entries into `## <version> - <date>` (for a beta, write them under `## <version> - Unreleased`, or fix the version in its heading).
- **Release notes section.** The newest version section in `RELEASE-NOTES.md`, the short notes people read, has the same heading as `CHANGELOG.md`'s, `## <version> - <yyyy-mm-dd>`, and notes. Not checked for a beta. *If it fails:* write the version's short notes there ([Before each release](#before-each-release), step 2), or give the heading the changelog's version and date.
- **Release notes Unreleased.** `RELEASE-NOTES.md`'s `## Unreleased`, if there is one, has no entries. For a beta, the version's section under way, found as in `CHANGELOG.md`, must have them: they're the beta's release notes. *If it fails:* move them into `## <version> - <date>` (for a beta, write them under `## <version> - Unreleased`, or fix the version in its heading).

#### Updates

- **Update key.** `Vela/Info.plist`'s `SUPublicEDKey` is a public key (the base64 of 32 bytes), not the placeholder. Skipped for `--adhoc`. *If it fails:* create the key and paste its public half; see [The update signing key](#the-update-signing-key).
- **Update feed.** `website/public/appcast.xml` passes `node website/scripts/appcast.mjs check`, and takes this release (`appcast.mjs can-add`): no item for this build number yet, a build higher than every item's, betas included, and in order by the [feed's rules](#the-update-feed). A beta checks `origin/main`'s feed, where its item goes, and `next`'s copy must be the same. *If it fails:* fix what it lists (don't edit items by hand; see [The update feed](#the-update-feed)), or bump `CURRENT_PROJECT_VERSION` if this build is already in it.

#### GIF key

- **GIF key.** `scripts/klipy-key.sh --check` passes: the KLIPY key can be read from 1Password and is 64 letters and digits. 1Password may ask you to approve. The check says what's wrong, never the key. With `--adhoc`, a key that can't be read is only noted. *If it fails:* unlock 1Password, then run `scripts/klipy-key.sh --check`, which says why it can't read the key; see [The GIF key](#the-gif-key).

#### CI

Skipped for `--adhoc` and `--skip-ci-check`. These checks ask GitHub with `gh`, so it must be installed and signed in (`gh auth login`).

- **CI workflow.** The **CI** workflow (`.github/workflows/ci.yml`) has a finished, successful run for exactly HEAD's commit. *If it fails:*
  - no run yet: push, wait for CI to finish (`gh run watch`), and run the checks again;
  - still running: wait for it, then run the checks again;
  - failed: the check links the run. Fix what failed, push and wait again; for a fluke, `gh run rerun <id> --failed`.
- **Media sites workflow.** If the **Media sites** workflow ran for HEAD (it runs when media code changes), it passed. Not running is fine; the media sites check below covers it. *If it fails:* as for CI. For a site that's broken, see [When the media check fails](#when-the-media-check-fails).

#### Adult-domain list

- **Adult-domain list.** The list was refreshed since the previous stable release (for a beta too): its header has a later `# Date:` or a different upstream `# Commit:` than the list at that release's tag, or today's date. If there's no previous release, it must be at most 30 days old. *If it fails:* run `scripts/update-adult-domains.sh`, check its summary and commit the list; see [The adult-domain list](#the-adult-domain-list).

#### Generated files

Files generated from the code must match what's committed. The checks compare what the code generates now with the committed files, without rewriting them. Ignored output, such as `website/_generated/`, isn't compared.

- **Settings reference.** `node website/scripts/generate.mjs` runs without errors and changes no committed file. It writes the settings, presets and themes reference into `website/_generated/`. *If it fails:* fix what it reports, or commit what it changed.
- **Theme schema.** `schemas/vela-theme.schema.json` matches `vela-theme-tool schema`. *If it fails:* `swift run --package-path Packages/VelaKit vela-theme-tool schema > schemas/vela-theme.schema.json`, then commit it.
- **Theme token table.** The table between the `TOKEN TABLE` markers in `docs/THEMES.md` matches `vela-theme-tool tokens`. *If it fails:* replace it with the output of `swift run --package-path Packages/VelaKit vela-theme-tool tokens`, then commit it.
- **Media sites page.** `website/reference/media-sites.md` matches `vela-media-tool docs`. *If it fails:* `swift run --package-path Packages/VelaKit vela-media-tool docs --write website/reference/media-sites.md`, then commit it.

#### Alfred workflow

- **Bundled workflow.** `scripts/update-alfred-workflow.sh --check` passes: `Vela/Integrations/Vela.alfredworkflow` is a zip with the workflow's `info.plist`, and its SHA-256 and version are the ones `integrations/alfred-workflow.json` records. The line says where it came from, and notes a local build. *If it fails:* bundle it again with `scripts/update-alfred-workflow.sh --release <tag>` (or `--local`) and commit both files; never edit either by hand. See [The Alfred workflow](#the-alfred-workflow).

#### Tests, website and media sites

- **Package tests** (skipped for `--skip-tests`). `swift test --package-path Packages/VelaKit` passes, and every test target's run reaches its end: a test that quits the test process early can leave swift test reporting success with tests that never ran, and the check names the last test such a run started. It builds in `build/release-preflight/swift`, apart from Xcode's and your editor's builds, so the first run takes a few minutes. *If it fails:* the check shows the build errors or the failing tests; everything is in `build/release-preflight/swift-test.log`. Fix them, then commit, push and wait for CI.
- **Website.** In `website/`: `npm ci` if `node_modules` is missing, then `npm run docs:build` and `npm run docs:check`. *If it fails:* the check shows the errors; everything is in `build/release-preflight/website.log`. Fix them and check again with `(cd website && npm run docs:build && npm run docs:check)`.
- **Media sites** (skipped for `--skip-media-check`, and for `--adhoc` unless you add `--media-check`). `scripts/check-media-sites.sh` resolves every live sample link in `MediaSites.swift` against the real site and prints its report. *If it fails:* it names the broken sites; see [When the media check fails](#when-the-media-check-fails). If a site is only down for a while, `--skip-media-check` lets the release go ahead.

#### Scroll benchmark

Skipped for `--skip-scroll-benchmark`, and for `--adhoc` unless you add `--scroll-benchmark`.

- **Scroll benchmark.** `scripts/benchmark-scroll.sh --check` builds its own copy of Vela, scrolls a big channel in it three times in each mode, and compares the medians with `benchmarks/scroll-baseline.json` (see [Scroll benchmark](#scroll-benchmark)). It takes about 12 minutes. Its window is invisible and never takes the focus, so you can keep working; busy apps make the numbers noisier. It's skipped when there's no baseline yet, or when the baseline was recorded on another kind of Mac, display refresh rate, layout or window size, since the numbers wouldn't compare. *If it fails:*
  - **Over budget:** the check lists the numbers. Everything is in `build/release-preflight/scroll-benchmark.log`, and each run in `build/release-preflight/scroll-benchmark/`. Find the change that made scrolling cost more ([profile it](#profiling-a-run)) and fix it. If the cost is intended, record a new baseline and commit it.
  - **It didn't finish:** see the log, and run it again. To release anyway, `--skip-scroll-benchmark`.

### Post-build checks

Once the DMG is made, notarized and stapled, `scripts/verify-release.sh` mounts it read-only (out of sight, in a temporary folder), checks the `Vela.app` inside as users get it, and unmounts it:

| Check | Passes when | If it fails |
| --- | --- | --- |
| Disk image | The DMG mounts read-only. | Build it again. |
| Bundle id | It's exactly `io.github.r3volution11.Vela`, never the `.dev` one. | The app came from the Debug configuration; build with `scripts/release.sh`. |
| Version | `CFBundleShortVersionString` is the version and `CFBundleVersion` the build number. | The project changed while building, or the build isn't from it; build again. |
| Version label | `VelaVersionLabel` is empty (or missing) for a stable release, and `Beta <N>` for a beta, so the app reads "1.7.0 Beta 2". | For a stable release, check that `Vela/Info.plist`'s `VelaVersionLabel` is `$(VELA_VERSION_LABEL)`, not a fixed label. For a beta, check that it's there and build with `--channel beta`, which sets `VELA_VERSION_LABEL`. |
| Architectures | The app has both `arm64` and `x86_64`. | Check that the archive is for `generic/platform=macOS` with `ONLY_ACTIVE_ARCH=NO`, as the script does. |
| App Sandbox | The `com.apple.security.app-sandbox` entitlement is on. | Check that `scripts/release.sh` passes `VELA_ENTITLEMENTS=Vela/Vela.entitlements`. |
| Location | The `com.apple.security.personal-information.location` entitlement is on, and `Info.plist` has `NSLocationUsageDescription`, so Settings → Appearance → Your Location works for sunrise and sunset. | Check `Vela/Vela.entitlements` and `Vela/Info.plist`. |
| Privacy manifest | `Resources/PrivacyInfo.xcprivacy` is there, is a valid plist and says `NSPrivacyTracking` is false, and `Info.plist` has `ITSAppUsesNonExemptEncryption` = false. The App Store needs both; the DMG carries the same files. | Both come from the `Vela` folder (`Vela/PrivacyInfo.xcprivacy`, shared with the iPhone and iPad app, and `Vela/Info.plist`). Check the file is there and `plutil -lint` passes. |
| Updater entitlements | The app can reach the network and has the mach-lookup exception for Sparkle's installer (`io.github.r3volution11.Vela-spks` and `-spki`), and none of the local builds' exceptions (`disable-library-validation`, `get-task-allow`). | Build with `scripts/release.sh`, which signs with `Vela/Vela.entitlements`; keep the exception there. `--adhoc` allows the local entitlements. |
| Update settings | `Info.plist` has the feed `https://velairc.app/appcast.xml`, the installer service (`SUEnableInstallerLauncherService`), automatic checks on, a daily interval, no system profile, no downloader service, and verification before extraction. | Check `Vela/Info.plist`, and that the Release configuration's `INFOPLIST_FILE` is `Vela/Info.plist`. |
| Update key | `SUPublicEDKey` is a public key, not the placeholder. | See [The update signing key](#the-update-signing-key). `--adhoc` only notes it. |
| Sparkle | `Sparkle.framework` is the version `Package.resolved` pins, and it, `Installer.xpc`, `Downloader.xpc`, `Autoupdate` and `Updater.app` each verify, with the hardened runtime, a Developer ID certificate of the app's team and a secure timestamp (`--adhoc`: they verify). | Archive and export with `scripts/release.sh`. Never add `--deep` to the signing flags: Sparkle's services need their own signatures. |
| GIF key | `Info.plist` has `VelaKLIPYAPIKey`, and it's a KLIPY key: 64 letters and digits, not missing, empty or an unexpanded `$(VELA_KLIPY_API_KEY)`. The check says which, never the key. | Unlock 1Password, check that `scripts/klipy-key.sh --check` passes, and build with `scripts/release.sh`, which reads the key from 1Password. Check that `Vela/Info.plist` still has `VelaKLIPYAPIKey`. See [The GIF key](#the-gif-key). `--adhoc` only notes it. |
| Private Cloud Compute | The app doesn't offer it: the switch's title ("Use Private Cloud Compute for long catch-ups") isn't in its code, Catch Me Up's description in the App Intents metadata doesn't mention it, and it doesn't have the `com.apple.developer.private-cloud-compute` entitlement. It's only in development builds until Apple grants Vela the entitlement. | See [Private Cloud Compute](#private-cloud-compute). |
| App Shortcuts | The app's App Intents metadata (`Contents/Resources/Metadata.appintents/extract.actionsdata`) has as many App Shortcuts as `Vela/VelaShortcuts.swift` declares (7 today). | Xcode's App Intents metadata processor dropped some. Its lines are kept out of the build output but saved in `build/release/archive.log`: fix what they point at and build again. |
| App Intents actions | The metadata has **Catch Me Up** (`CatchMeUpIntent`) and **Open Channel** (`OpenChannelIntent`) from the VelaIntents module. | As for App Shortcuts. |
| App Intents text | No text in the metadata (an intent's description, title, search keywords or phrases) names Apple; only Apple's own `com.apple.…` identifiers may. App Store Connect rejects a build that does (ITMS-90626), even for TestFlight. | Reword it without "Apple": "on your device" stands for Apple Intelligence. |
| App Intents package | `extract.packagedata` includes `VelaIntentsPackage`, which brings in the VelaIntents package's intents. | Check that `VelaAppIntentsPackage` in `Vela/VelaShortcuts.swift` lists `VelaIntentsPackage`, then build again. |
| Alfred workflow | The app has `Contents/Resources/Vela.alfredworkflow`, with the SHA-256 `integrations/alfred-workflow.json` records. | Check that `Vela/Integrations/Vela.alfredworkflow` is committed and `scripts/update-alfred-workflow.sh --check` passes, then build again. |
| iCloud sync | The app has Vela's iCloud container (`iCloud.<bundle ID>`) and keychain group (`<team>.<bundle ID>.shared`) in its entitlements, `Info.plist`'s `VelaICloudContainer` names the same container, and a Developer ID provisioning profile is embedded (the check shows when it expires). `--adhoc`: not checked. | Build with `scripts/release.sh`, which passes `Vela/Vela.entitlements` and exports with automatic signing. If Xcode can't make the profiles, see [One-time setup](#one-time-setup), step 3. |
| Channel links | The app's associated domain is `applinks:velairc.app`, so `https://velairc.app/join/` links open it (velairc.app's `apple-app-site-association` file says which apps). `--adhoc`: not checked; ad hoc builds can't have one. | Build with `scripts/release.sh`, which passes `Vela/Vela.entitlements`; the App ID needs Associated Domains, which automatic signing turns on (step 3 of [One-time setup](#one-time-setup)). |
| Signature | `codesign --verify --deep --strict` passes. | A file changed after signing, or a nested binary isn't signed. Build again. |
| Developer ID | Signed with a Developer ID Application certificate of your Team ID, with a secure timestamp. | Check the certificate (see [If something goes wrong](#if-something-goes-wrong)) and `VELA_TEAM_ID`. |
| Gatekeeper | `spctl -a -vvv` on the app says "Notarized Developer ID". | Notarization or stapling didn't work; build again and read Apple's log. |
| Stapled ticket (app), (DMG) | `xcrun stapler validate` passes on the app and on the DMG. | As for Gatekeeper. |
| Applications link | The DMG has its Applications shortcut. | Build again. |
| Window layout | The DMG has its window background, layout (`.DS_Store`) and volume icon. | Build again with `scripts/release.sh`. |

`--skip-notarize` skips the Gatekeeper and stapled-ticket checks, and `--adhoc` also skips the Developer ID checks (for Sparkle's code too), allows the local entitlements and only notes a missing update key; the summary lists what was skipped. When a post-build check fails, `build/release/Vela.dmg` stays for you to look at, but `SHA256SUMS` isn't written.

To check a DMG again, such as the one you downloaded after publishing:

```sh
scripts/verify-release.sh build/release/Vela.dmg
scripts/verify-release.sh ~/Downloads/Vela.dmg --version 1.1.0 --build 2 --team <TEAMID>
```

It expects the project's version and build number unless you give `--version` and `--build`, and any Developer ID team unless you give `--team` (or set `VELA_TEAM_ID`). It expects a stable release unless you give `--channel beta --beta-number <N>`.

Once a release is out, `--published` also checks it as people get it:

```sh
scripts/verify-release.sh ~/Downloads/Vela.dmg --version 1.6.1 --build 6 --published
scripts/verify-release.sh ~/Downloads/Vela.dmg --version 1.7.0 --build 7 --channel beta --beta-number 2 --published
```

- **GitHub release.** The release of its tag is published. A stable release is Latest: `releases/latest/download/Vela.dmg` gives its `Vela.dmg`. A beta is a pre-release, and that link still gives a stable release's.
- **Update feed item.** `https://velairc.app/appcast.xml` (or the file or URL given with `--feed`) has this build's item, with this release's version ("1.7.0 Beta 2"), its channel (`<sparkle:channel>beta</sparkle:channel>` for a beta, none for a stable release), the enclosure of its tag with this DMG's length, and an EdDSA signature that's valid for this DMG and the app's `SUPublicEDKey`.

These need `gh`, signed in, and Node.js.

The App Intents checks are a function in `scripts/lib/release-checks.zsh`, so they also run on an app outside a disk image, such as the exported one:

```sh
zsh -c 'source scripts/lib/release-checks.zsh; check_app_intents build/release/export/Vela.app Vela/VelaShortcuts.swift'
```

### Options

| Option | What it does |
| --- | --- |
| `--channel <channel>` | `stable` (the default) or `beta`. A beta is built from `next`, tagged `v<version>-beta.<N>` and published as a pre-release; see [Beta Releases](#beta-releases). |
| `--beta-number <N>` | With `--channel beta`: which beta this is. Without it, the next number after the betas of this version tagged in your clone or on `origin`. |
| `--preflight` | Runs only the preflight checks and builds no release. It doesn't look for your certificate. The first thing to run when you prepare a release. |
| `--publish` | Publishes the release on GitHub once it's built and every check has passed: the tag, the release and a check of the download. See [Publishing](#publishing). It doesn't go with `--preflight`, `--adhoc`, `--skip-notarize`, `--skip-preflight` or `--allow-dirty`. |
| `--notes <file>` | With `--publish`: use this file as the release notes, instead of making them from `RELEASE-NOTES.md`. A relative path is from the folder you run the script in. |
| `--skip-notarize` | Signs with your Developer ID but doesn't notarize, for testing the pipeline. The post-build checks skip Gatekeeper and the stapled tickets. |
| `--adhoc` | No Developer ID at all, for testing on your own Mac only; other Macs will refuse the app. Skips the git, version and CI checks, the media check (add `--media-check` to run it) and the scroll benchmark (add `--scroll-benchmark`). The post-build checks that apply still run. |
| `--allow-dirty` | Lets uncommitted changes through the clean working tree check, for test builds. The check shows as skipped. |
| `--skip-tests` | Skips the package tests. |
| `--skip-ci-check` | Skips asking GitHub about CI, for instance when you're offline or GitHub is down. |
| `--skip-media-check` | Skips the media sites check. Use it when you've looked at the failure and it shouldn't hold up the release, such as a site that's down for an hour. |
| `--media-check` | Checks the media sites even with `--adhoc`. |
| `--skip-scroll-benchmark` | Skips the scroll benchmark, which takes about 12 minutes. Use it when you've looked at a failure and it shouldn't hold up the release, or when the Mac is busy with something else. |
| `--scroll-benchmark` | Runs the scroll benchmark even with `--adhoc`. |
| `--skip-preflight` | Skips every preflight check. **Only for emergencies, and for dry runs you won't ship**: it prints a warning at the start and the end, and the post-build checks still run. After an emergency release, run `scripts/release.sh --preflight` as soon as you can. |

`scripts/release-preflight.sh` takes `--channel`, `--beta-number`, `--adhoc`, `--allow-dirty`, `--skip-tests`, `--skip-ci-check`, `--skip-media-check`, `--media-check`, `--skip-scroll-benchmark` and `--scroll-benchmark` too, and `--help` lists them.

## Trying the build

The [post-build checks](#post-build-checks) have already checked the DMG's identity, version, architectures, sandbox, signature, notarization and stapling. What's left is to test what users will get, not your local build, with a real install.

With `--publish`, the release is public as soon as the checks pass, so do this right after, with the DMG from the release page. To try the build before anyone can download it, run `scripts/release.sh` without `--publish`, and [publish by hand](#publishing-by-hand) when you're happy with it.

1. Quit any running Vela and copy `Vela.app` from the DMG to `/Applications`.
2. Open it from there. On first launch, macOS asks for your Keychain password once per saved network password; see below.
3. Connect a network, and check inline media, the notification permission prompt, and **Catch Me Up** if Apple Intelligence is on.
4. Ideally, try it on a second Mac or a fresh user account with nothing of Vela's on it, opening the DMG from **Downloads** so Gatekeeper sees the quarantine flag.

### Upgrading from your local build

The release has the same bundle id as `build/Vela.app`, so it uses the same settings, networks and history. Your saved passwords stay in the Keychain, but they were created by a differently signed copy, so macOS asks once whether the release may use each one. Click **Always Allow**.

After you've switched, delete `build/Vela.app`, or at least don't keep both copies around. Two apps with the same bundle id confuse Siri, Shortcuts and Spotlight about which one to open.

## The disk image window

The DMG opens to a window drawn like the website in dark mode: its page colour (the night scene's ground, #10121a), a lilac and blue glow, a gradient "Vela", and an arrow from the app to the Applications folder. `scripts/make-dmg.sh` makes it, and `scripts/release.sh` runs it.

- **`scripts/dmg/layout.json`** sets the window size and where the two icons go. Both of the files below read it.
- **`scripts/dmg/background.swift`** draws the background at 1x and 2x. `make-dmg.sh` joins them into one TIFF.
- **`scripts/dmg/settings.py`** lays out the window for [dmgbuild](https://github.com/dmgbuild/dmgbuild). dmgbuild writes Finder's layout file itself, so nothing scripts Finder, nothing appears on screen, and there are no permission prompts.
- **The plates under the icons** are there because Finder draws the names "Vela" and "Applications" itself, and won't let a disk image choose their color. Over a background picture they're usually black, even in dark mode. The plates are a mid-tone that keeps black or white text readable.
- **dmgbuild and its two dependencies** are pinned with hashes in `scripts/dmg/requirements.txt`. They install into `build/dmg-venv` the first time, which needs Python 3.10 or later (`brew install python`).
  - To update them, pick versions that have been out for at least two weeks.
  - Copy each version's wheel hash from PyPI.

To try a change, build a DMG from any `Vela.app` and open it:

```sh
scripts/make-dmg.sh build/release/Vela.app /tmp/Vela-test.dmg "Vela test"
```

Finder caches window layouts by volume name, so give each try a new name.

## Publishing

`scripts/release.sh --publish` publishes the release once the build has passed every check, and never when one failed:

1. **Signs Vela.dmg for the updater.** `op read` pipes the [update signing key](#the-update-signing-key) from 1Password into Sparkle's `sign_update` (from the packages Xcode resolved for the archive, at the version `Package.resolved` pins). The key is never in a file or an argument. The signature is then checked against the `SUPublicEDKey` of the app that was built, as installed copies will check it.
2. **Adds the release to the update feed** with `website/scripts/appcast.mjs`: version, build, minimum macOS, the DMG's URL on GitHub, its length and signature, and this version's short notes from `RELEASE-NOTES.md` as release notes. It commits `website/public/appcast.xml` ("Appcast: Vela <version>") on top of the commit it built. See [The update feed](#the-update-feed).
3. **Tags** the commit it built as `v<version>`, with the message `Vela <version>`.
   - The tag is signed (`git tag -s`) when git has a signing key: `user.signingkey`, or `tag.gpgSign`. With an SSH key in 1Password, 1Password asks you to approve it.
   - Otherwise it's an annotated tag (`git tag -a`), and the script prints a note saying so.
4. **Pushes** the tag to `origin`.
5. **Creates the GitHub release** with `gh release create --verify-tag --latest`. It's titled `Vela <version>`, with the [release notes](#release-notes) and two files: `Vela.dmg` and `SHA256SUMS`.
6. **Checks the download.** `releases/latest/download/Vela.dmg` must redirect to `releases/download/v<version>/Vela.dmg`. It tries for about a minute, while GitHub catches up. Then the DMG downloaded from that link must match `SHA256SUMS`.
7. **Pushes the feed's commit** to `main`, which deploys velairc.app (the **Deploy Website** workflow). The feed goes last, so installed copies are never offered an update whose download isn't there yet.
8. **Checks the feed online.** It waits up to about 8 minutes for `https://velairc.app/appcast.xml` to list this build.

Each step adds a PASS or FAIL line to the summary, under **Publish**. Only a notarized build that passed every check is published, so `--publish` doesn't go with `--preflight`, `--adhoc`, `--skip-notarize`, `--skip-preflight` or `--allow-dirty`. It also stops before building if the checkout changes while the preflight checks run, so the tag is always on the commit that was built.

A beta (`--channel beta`) is published as a pre-release, with its feed item committed on `main` and merged into `next`; see [Publishing a Beta](#publishing-a-beta).

### When a publishing step fails

The script stops and deletes nothing: not the tag, and not the release. After the summary, under **Finish by hand**, it says what was done and prints the commands left, from the step that failed on. For example, if the push worked but creating the release didn't:

```text
==> Finish by hand
    v1.1.0 is on origin, but the GitHub release wasn't created. Nothing was deleted. To finish, run:

      cd '/Users/you/Projects/Vela IRC'
      gh release create v1.1.0 build/release/Vela.dmg build/release/SHA256SUMS --repo r3volution11/Vela-IRC --verify-tag --title 'Vela 1.1.0' --notes-file build/release/release-notes.md --latest
      curl -sS -o /dev/null -w '%{redirect_url}\n' https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg
      curl -sSL https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg | shasum -a 256

    The first curl should print https://github.com/r3volution11/Vela-IRC/releases/download/v1.1.0/Vela.dmg,
    and the second 5f3a…  - (Vela.dmg's line in build/release/SHA256SUMS).
```

Fix what the failed check says, then run the commands. If `gh` made the release but couldn't finish it (say, an upload failed), the commands upload the files again and publish it instead. When signing or the feed failed, nothing is public yet, and the commands start with signing the DMG and adding it to the feed by hand. The feed's commit is always pushed last, once the download works.

### Release notes

What people read about a release is short, and comes from `RELEASE-NOTES.md` (**Release notes are short** in [AGENTS.md](../AGENTS.md#rules-that-always-apply)): up to five highlights, a sentence each, then a **Fixes:** line, under the same `## <version> - <date>` headings as `CHANGELOG.md`, which keeps every detail for anyone working on Vela. The version's section is:

- velairc.app's [changelog](https://velairc.app/changelog) page, which shows the whole file;
- **What's New** in the app, which bundles the file (`Packages/VelaKit/Sources/VelaUI/Resources/RELEASE-NOTES.md` is a link to it) and shows the running version's section. Its **All Releases** button opens velairc.app/changelog;
- the update window's notes, in the [update feed](#the-update-feed);
- the GitHub release's notes (below);
- TestFlight's What to Test, unless you write it by hand ([TestFlight](#testflight));
- the App Store's What's New ([The App Store's What's New](#the-app-stores-whats-new)).

`scripts/release-notes.sh <version>` prints a version's section, and `--plain` prints it as plain text, for TestFlight and the App Store, which show text as it's written. How the scripts find each section, dated, under way or missing, is tested on sample files: `node --test scripts/release-notes.test.mjs`.

Without `--notes`, the GitHub release's notes are:

1. the body of this version's section in `RELEASE-NOTES.md`, without its `## <version>` heading (a beta's is the version's section under way, `## <version> - Unreleased` or else `## Unreleased`, and its footer is `scripts/release-notes-footer-beta.md`). Relative links, such as `ROADMAP.md`, point at the file on GitHub as of the tag;
2. then `scripts/release-notes-footer.md`: Requirements, Install, Update (with how to update from 1.0, which has no updater), Alfred and Raycast (**Settings → Integrations**) and Learn more, whose **Full changelog** is `CHANGELOG.md` on GitHub as of the tag (the footer links `blob/main/CHANGELOG.md`, and `release.sh` puts the tag in its place). It's the same for every release; edit it there.

They're written to `build/release/release-notes.md` when the build starts (after the preflight checks), so you can read them while Vela builds.

To write your own, pass the file: `scripts/release.sh --publish --notes ~/release-notes.md`. Keep them as short, link the [changelog](https://velairc.app/changelog), and don't commit the file. A `--notes` file changes only the GitHub release: the update window and What's New show `RELEASE-NOTES.md`'s section.

### Publishing by hand

If you built without `--publish`:

```sh
v=1.1.0   # the version you built
git tag -s "v$v" -m "Vela $v"     # tags HEAD, the commit you built; -a for an unsigned tag
git push origin "v$v"
gh release create "v$v" build/release/Vela.dmg build/release/SHA256SUMS \
  --verify-tag --title "Vela $v" --notes-file release-notes.md --latest
```

- **Release notes:** write `release-notes.md` from `scripts/release-notes.sh "$v"` and `scripts/release-notes-footer.md`, with its **Full changelog** link at the tag, or as you like (see [Release notes](#release-notes)). Don't commit it.
- **Don't** mark it as a pre-release: pre-releases aren't "latest", so the Download button would skip them. A beta is the opposite: tag it `v<version>-beta.<N>`, create it with `--prerelease --latest=false` instead of `--latest`, and add its feed item on `main` as [Publishing a Beta](#publishing-a-beta) describes (`appcast.mjs add … --channel beta --number <N>`).
- **The update feed**, once the release and its download work. Sparkle's tools are in `build/DerivedData-release/SourcePackages/artifacts/sparkle/Sparkle/bin` after the archive:

  ```sh
  tools=build/DerivedData-release/SourcePackages/artifacts/sparkle/Sparkle/bin
  signature=$(op --account my.1password.com read --no-newline "op://Personal/Vela - Sparkle - Mac Update Signing Key/password" \
    | $tools/sign_update --ed-key-file - -p build/release/Vela.dmg)
  scripts/release-notes.sh "$v" > build/release/appcast-notes.md
  node website/scripts/appcast.mjs add website/public/appcast.xml --version "$v" --build <build> --minimum-system 26.0 \
    --length $(stat -f %z build/release/Vela.dmg) --signature "$signature" --notes-file build/release/appcast-notes.md
  git commit -m "Appcast: Vela $v" -- website/public/appcast.xml
  git push origin main
  ```

## After publishing

1. **Check the download.** `--publish` has already checked that the website's link gives the new DMG and that it matches `SHA256SUMS`. After publishing by hand, check the link yourself:
   ```sh
   curl -sIL https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg | grep -i location
   ```
   It should end in `/download/v<version>/Vela.dmg`. Either way, download it with a browser, check it with `scripts/verify-release.sh ~/Downloads/Vela.dmg --version <version> --build <build>`, and install it once more (see [Trying the build](#trying-the-build)).
2. **Check the website:** the **Deploy Website** workflow runs on every push to `main`. Check that the changelog page shows the new version first, that velairc.app's Download button gets the new DMG, and that `https://velairc.app/appcast.xml` lists the new build (`--publish` checks this one).
3. **Check an update:** in the previous version, choose **Vela → Check for Updates…**. It should offer the new version with its release notes, and install it.
4. **Start the next cycle:** make sure `CHANGELOG.md` has an empty `## Unreleased` section.

## Beta Releases

Vela is one app with two update channels. People choose in **Settings → Updates → Get updates**: **Stable**, the default, or **Beta**, which also gets betas of the next version. A patch always goes [straight to stable](#before-each-release), and for now minor and major versions do too: they may have betas once there are testers besides the maintainer. The website's [Beta Versions](https://velairc.app/guide/beta) page is their side of it. Vela Dev stays the local development build, never distributed.

### Channels, Branches and Tags

| | Stable | Beta |
| --- | --- | --- |
| Built from | `main` | `next` |
| Command | `scripts/release.sh --publish` | `scripts/release.sh --publish --channel beta` |
| Tag | `v1.7.0` | `v1.7.0-beta.2` |
| The version people see | 1.7.0 | 1.7.0 Beta 2 |
| `VelaVersionLabel` in Info.plist | empty | `Beta 2` |
| GitHub release | Marked Latest: the website's Download button gives it | A pre-release, never Latest: the Download button keeps the stable release |
| Release notes | `RELEASE-NOTES.md`'s `## 1.7.0 - <date>` section and `scripts/release-notes-footer.md` | `RELEASE-NOTES.md`'s `## 1.7.0 - Unreleased` (or `## Unreleased`) and `scripts/release-notes-footer-beta.md` |
| Update feed item | No `<sparkle:channel>`: offered to everyone | `<sparkle:channel>beta</sparkle:channel>`: offered only to copies set to Beta |

- **The version.** A beta's `MARKETING_VERSION` is the version it leads to: 1.7.0's betas are 1.7.0 Beta 1, Beta 2…, and then 1.7.0 itself. Its number `<N>` is the next one after the betas of that version tagged in your clone or on `origin`, unless you give `--beta-number <N>`.
- **Build numbers rise across both channels.** Sparkle compares only `CURRENT_PROJECT_VERSION`, whatever the channel, so every build, beta or stable, needs a higher one than every build before it. 1.7.0 must have a higher build than its last beta, or Sparkle won't offer it to the people on that beta.
- **The label.** `scripts/release.sh` writes `VELA_VERSION_LABEL = Beta <N>` into the same private, temporary xcconfig as the [GIF key](#the-gif-key) (`umask 077`, deleted when the archive is done; the KLIPY key is in its own file there, which it includes). `Vela/Info.plist`'s `VelaVersionLabel` is `$(VELA_VERSION_LABEL)`, and the About window and **Settings → Updates** show it after the version. A stable release writes it empty. The preflight checks that `Vela/Info.plist` has the key, and the post-build checks check the label in the DMG.
- **Alpha** is not a channel yet. When there's a need, it would be another channel in `scripts/lib/release-channels.zsh` and `CHANNELS` in `website/scripts/appcast.mjs`, ranked before beta, with its own `--channel alpha`.

### Releasing a Beta

1. **On `next`, set the version.** For the first beta of a cycle, set `MARKETING_VERSION` to the version it leads to, such as 1.7.0. Bump `CURRENT_PROJECT_VERSION` for every beta.
2. **Write the version's section, `## 1.7.0 - Unreleased`,** in both files: in `CHANGELOG.md` with every detail, and in `RELEASE-NOTES.md` in short, as for a stable release. `RELEASE-NOTES.md`'s is the beta's release notes, in GitHub and in the update window. Each beta's notes are everything since the last stable release; don't date the sections yet. A section headed just `## Unreleased` works too, when a file has none named for the version; the version's own wins when there are both.
3. **Make sure `next` contains `main`.** After a stable release, `main` has its feed commit, which `next` doesn't: `git merge origin/main` on `next`.
4. **Commit, push `next` and wait for CI.**
5. **Check:** `scripts/release.sh --preflight --channel beta`. Its checks are the stable ones, with the differences in [Preflight checks](#preflight-checks): on `next`, **Includes main**, the beta's tag, the version against the previous stable release, the build number against the previous release in either channel, the version label, the version's section under way, and `origin/main`'s feed.
6. **Release:** `scripts/release.sh --publish --channel beta`.

The [data rule](#betas-and-saved-data) below applies to every beta.

### Publishing a Beta

`--publish --channel beta` builds, checks and signs the update as for a stable release, then:

1. **Adds the beta to the feed, on `main`.** The feed is `website/public/appcast.xml` on `main`, which velairc.app deploys, but the beta is built from `next`, and your checkout stays there. So the script (`beta_feed_commit` in `scripts/lib/release-channels.zsh`):
   1. fetches `origin/main`, and checks that `next` contains it and that `next`'s feed is the same as `main`'s;
   2. checks out `origin/main` in a temporary worktree (`git worktree add --detach`, in a temporary folder);
   3. adds the beta's item there with `appcast.mjs add --channel beta --number <N>` and commits it ("Appcast: Vela 1.7.0 Beta 2"), on top of `origin/main`;
   4. merges that commit into `next` in your checkout ("Merge the appcast for Vela 1.7.0 Beta 2 from main"), and removes the worktree.

   Nothing is pushed yet. The merge is what keeps `git fetch . next:main` a fast-forward at the next stable release: `main` gets a commit `next` didn't have, and merging it makes `main` an ancestor of `next` again.

   ```text
   main   M ─────────── A   Appcast: Vela 1.7.0 Beta 2
           \             \
   next     … ─ B ─────── X  Merge the appcast for Vela 1.7.0 Beta 2 from main
                └ tagged v1.7.0-beta.2 (the commit that was built)
   ```

2. **Tags** the commit that was built as `v1.7.0-beta.2` ("Vela 1.7.0 Beta 2"), signed like a stable tag, and pushes the tag.
3. **Creates the GitHub release** as a pre-release, never Latest: `gh release create --prerelease --latest=false`, titled "Vela 1.7.0 Beta 2", with `Vela.dmg` and `SHA256SUMS`.
4. **Checks it's a pre-release** and that `releases/latest/download/Vela.dmg`, the Download button, still gives a stable release's `Vela.dmg` (the **Pre-release** line).
5. **Checks the download** at the beta's own URL, `releases/download/v1.7.0-beta.2/Vela.dmg`, against `SHA256SUMS`.
6. **Pushes the feed's commit to `main`** (`git push origin <commit>:refs/heads/main`), which deploys velairc.app, **then `next`**, with the merge.
7. **Checks the feed online:** velairc.app serves the item, in the beta channel, with this DMG's length and signature.

If a step fails, it deletes nothing and prints the commands left, as for a stable release; for the feed, they make the temporary worktree by hand. If the merge into `next` fails, the worktree is kept, since it holds the feed's commit, and the commands say where it is.

Afterwards, check it as people get it: `scripts/verify-release.sh ~/Downloads/Vela.dmg --version 1.7.0 --build 7 --channel beta --beta-number 2 --published`, and update a copy set to Beta (**Vela → Check for Updates…**).

### From the Last Beta to the Stable Release

- **The stable release** is the usual one: on `next`, rename `## 1.7.0 - Unreleased` (or `## Unreleased`) to `## 1.7.0 - <date>` in `CHANGELOG.md` and `RELEASE-NOTES.md`, and bump the build once more; fast-forward `main` (`git fetch . next:main`); then `scripts/release.sh --publish` on `main`. People on a beta are offered it, since its build is higher, and the stable item is for everyone.
- **Then bring `main` back into `next`** (`git merge origin/main`, a fast-forward when nothing else landed), so the stable release's feed commit is there before the next beta.
- **A fix to the stable version while a beta is out** (say 1.6.2 during 1.7.0's betas) is fine for the feed: a stable release may follow any beta. Its build is higher than the beta's and it's in no channel, but Vela never offers a version older than the one it's running, whatever the build (`UpdateChoice`, in Sparkle's `bestValidUpdate(in:for:)`, from 1.6.1 on), so people on the beta stay on it. Ship a new beta with the fix after it, so they get it too. Today `main` only fast-forwards from `next`, so such a fix would need a release branch (such as `release/1.6`), which the scripts don't handle yet.

### Betas and Saved Data

People on a beta use their real networks, settings and history, and can go back to stable: they choose **Stable** and wait for a stable release that passes the beta, or install the stable version by hand. So a beta must never leave data that the previous stable release can't work with:

- **A migration that removes or rewrites data waits until the previous stable version can at least read the new form.** In a beta, add columns, tables and settings keys beside the old ones and keep writing what the stable version reads. Remove or rewrite the old form only in a version that comes after a stable release that already reads the new one.
- **Settings:** unknown keys in settings.json are kept and shown as "Unknown setting", so a beta-only setting is harmless in stable. Renaming or reinterpreting an existing key is a rewrite.
- **The history database:** if a stable version opens a database that a newer beta migrated, it doesn't write to it, and explains (GRDB's `hasBeenSuperseded`). That's the safety net, not a plan: a beta that triggers it for everyone going back to stable has broken this rule.

## If something goes wrong

- **A publishing step fails:** nothing is deleted. Fix what the summary says, then run the commands the script printed under **Finish by hand** (see [When a publishing step fails](#when-a-publishing-step-fails)). Running `scripts/release.sh --publish` again would build everything again, and once the tag exists, its preflight stops it.
- **A bad release:** don't delete the release. Ship a fixed version (bump the patch number) and mark it latest. If the build is harmful, delete only its DMG assets and say so in the release notes.
- **"No Developer ID Application certificate found":** the certificate isn't in the login keychain, or its private key is missing (it shows without a disclosure triangle in Keychain Access). Re-import your `.p12` backup.
- **"Notarization profile not found":** run the `store-credentials` step again.
- **Gatekeeper rejects the DMG on another Mac:** run `scripts/verify-release.sh` on that DMG. It runs `xcrun stapler validate` on both the DMG and the app inside it, and checks that `spctl` says "Notarized Developer ID".
- **A preflight or post-build check fails:** see [Release checks](#release-checks) for what each one needs.
- **A release went out with a broken updater:** the feed can't fix a copy that can't update. Ship a fixed version, say so in the release notes, and ask people to download it once from the website.
- **The feed lists a bad release:** add a fixed version (bump the build number); Sparkle offers the newest. Don't delete items from the feed by hand.
- **"Bundled workflow" fails:** the bundled Alfred workflow isn't the one its record describes. Bundle it again with `scripts/update-alfred-workflow.sh` (see [The Alfred workflow](#the-alfred-workflow)) and commit both files.

## The Alfred workflow

The Alfred workflow and the Raycast extension live in their own repositories, [vela-alfred-workflow](https://github.com/r3volution11/vela-alfred-workflow) and [vela-raycast-extension](https://github.com/r3volution11/vela-raycast-extension), which build, test and release them: the workflow's GitHub releases carry `Vela.alfredworkflow`, and the extension goes to the Raycast Store. Both are named **Vela IRC** there. The Alfred Gallery doesn't update from GitHub releases: every new version of the workflow needs an **Update Existing Workflow** issue on [alfredapp/gallery-edits](https://github.com/alfredapp/gallery-edits), and the first listing is a pull request plus a **Submit New Workflow** issue there, after the Alfred team invites it from the forum (the workflow's README has the steps). A Vela release carries neither.

The app carries a built copy of the workflow, which **Settings → Integrations → Install Workflow…** opens in Alfred:

- `Vela/Integrations/Vela.alfredworkflow` is the file; the Vela target copies it into the app's Resources.
- `integrations/alfred-workflow.json` records its `version`, `sha256`, `source` (the release's URL, or `local build` with the `commit`) and the date it was `updated`.

`scripts/update-alfred-workflow.sh` writes both:

```sh
scripts/update-alfred-workflow.sh --release latest   # the workflow's newest release (or --release v1.0.0)
scripts/update-alfred-workflow.sh --local            # build "Vela Alfred Workflow" next to your Vela checkout
scripts/update-alfred-workflow.sh --check            # the bundled file matches its record
```

`--release` checks the download against the release's `SHA256SUMS`, when it has one. `--local` builds with the workflow repository's `scripts/build.sh`, which tests it first (`--skip-tests` skips them). Every new file must be a zip with the workflow's `info.plist` and a version. Commit both files.

CI, the [preflight](#alfred-workflow) and the [post-build checks](#post-build-checks) fail when the bundled file doesn't match its record. Before a release, bundle a published release of the workflow rather than a local build, so what the app installs is what the Alfred Gallery has.

## Updates

Vela updates itself with [Sparkle 2](https://sparkle-project.org). Users' side of it is on the website: [Updates](https://velairc.app/guide/updates). This is how it fits together.

- **Sparkle is in the app target only**, added with Swift Package Manager and pinned to an exact version (2.10.1) in `Vela.xcodeproj`. `Vela/SparkleUpdater.swift` wraps it. VelaKit never imports it: VelaUI has an `AppUpdater` protocol (`Packages/VelaKit/Sources/VelaUI/Updates/`), which the About window, **Settings → Updates**, the Vela menu and the command palette use, and which tests drive with a fake.
- **Settings:** `updates.checkAutomatically` (on) and `updates.installAutomatically` (off) in settings.json are the source of truth. `UpdateSettingsSync` applies them to Sparkle before it starts, and again whenever they change; the update window's "Automatically download and install updates" box is written back to `updates.installAutomatically`.
- **Gentle reminders:** a check Sparkle runs on its own shows the update window only right after launch or when the Mac has been idle. Otherwise the update waits, shown in the About window and Settings, and is offered at the next launch. Sparkle's default would show the window when you switch back to Vela, where the next key you type could install it.
- **Info.plist:** the Release configuration merges `Vela/Info.plist` (`INFOPLIST_FILE`) into the Info.plist Xcode generates: the feed (`SUFeedURL`), the public key (`SUPublicEDKey`), automatic checks on (`SUEnableAutomaticChecks`, so Sparkle never asks), a daily interval, no system profile, the sandbox's installer service (`SUEnableInstallerLauncherService`) and verification before extraction (`SUVerifyUpdateBeforeExtraction`). `Vela/Info.plist` is excluded from the app's resources in the project.
- **Debug builds (Vela Dev) never update:** they don't get `Vela/Info.plist`, so they have no feed, and `VelaUpdater.make()` never creates a Sparkle updater in Debug. Demo runs, snapshots and the scroll benchmark get a stand-in that never goes online.
- **Local Release builds** (`scripts/run.sh`, the screenshots) have the release's identity. Once `Vela/Info.plist` has the real public key, a `build/Vela.app` checks the real feed like a release, and can update itself to one.
- **No system profile, ever.** `SUEnableSystemProfiling` is off, and a check sends only Sparkle's User-Agent (`Vela/<version> Sparkle/<version>`). The privacy page says so: [Privacy](https://velairc.app/help/privacy#updates).

### Entitlements

Vela is sandboxed, so Sparkle installs through its Installer XPC service (`SUEnableInstallerLauncherService`), and the app needs a temporary mach-lookup exception to talk to the installer: `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` and `-spki`. Vela already has `com.apple.security.network.client`, so it downloads updates itself and doesn't need Sparkle's Downloader service. Following [Sparkle's sandboxing guide](https://sparkle-project.org/documentation/sandboxing/):

- **`Vela/Vela.entitlements`** is what releases are signed with. `scripts/release.sh` passes it as `VELA_ENTITLEMENTS`, which the app target's `CODE_SIGN_ENTITLEMENTS` uses (`Config/Vela.xcconfig`; local builds get `Vela/Vela-Local.entitlements`). Passing `CODE_SIGN_ENTITLEMENTS` itself on the command line would apply it to every package target too, and the archive fails.
- **`Vela/Vela-Local.entitlements`** is the project's setting, for every local build: Xcode, `scripts/run.sh`, the scroll benchmark, the screenshots, `scripts/test-update.sh`. It's `Vela.entitlements` plus `com.apple.security.cs.disable-library-validation`: with the hardened runtime, macOS only loads frameworks signed by the app's own team, and an ad hoc build has none, so without it a local build couldn't load `Sparkle.framework` and would quit at launch. A release is signed with Developer ID, Sparkle included, so it keeps library validation; the post-build checks fail a release with the exception.
- **Keep the two files the same** apart from that exception and what needs a provisioning profile, which an ad hoc build has none of: iCloud sync's container and keychain group, and channel links' associated domain (`applinks:velairc.app`). macOS won't open an app that claims an associated domain without a profile, so it's only in `Vela.entitlements`, `Vela/Vela-Dev.entitlements` (Vela Dev signed with your team), `Vela-AppStore/Vela-AppStore.entitlements` and `Vela-iOS/Vela-iOS.entitlements`.
- **Signing:** `xcodebuild -exportArchive` with the `developer-id` method signs Sparkle's framework, its XPC services and helpers (`Installer.xpc`, `Downloader.xpc`, `Autoupdate`, `Updater.app`) with your Developer ID and the hardened runtime, and notarization accepts them. Never add `--deep` to the signing flags. The **Sparkle** post-build check verifies each one.

### The update signing key

Sparkle accepts an update only if it's signed with the EdDSA (ed25519) key whose public half the installed app has in `SUPublicEDKey`. The private half lives only in 1Password, like the SSH key that signs tags:

| | Default | Override |
| --- | --- | --- |
| 1Password account | `my.1password.com` | `VELA_OP_ACCOUNT`, or `--account` |
| Vault | `Personal` | `VELA_SPARKLE_VAULT`, or `--vault` |
| Item | `Vela - Sparkle - Mac Update Signing Key` | `VELA_SPARKLE_ITEM`, or `--item` |

The private key is the item's **password** field: the base64 of the key's 32-byte seed, Sparkle's own format (what `generate_keys -x` exports and `sign_update --ed-key-file` reads). The item also has the public key and a note. The name leaves room for an iOS version later.

```sh
scripts/sparkle-key.sh --create   # once: makes the key, stores it in 1Password, prints the public key
scripts/sparkle-key.sh --public   # prints the public key, read back from 1Password
scripts/sparkle-key.sh --check    # does Vela/Info.plist have that public key?
```

- **`--create`** makes the key with CryptoKit (`scripts/lib/sparkle-ed25519.swift`), in Sparkle's format, and pipes the new item straight into `op item create`. The key never touches a file, an argument or the Keychain, so unlike Sparkle's `generate_keys`, nothing is left in the Keychain to delete. It refuses if the item already exists. Then paste the public key over `SPARKLE_PUBLIC_KEY_PLACEHOLDER` in `Vela/Info.plist`, commit, and run `--check`.
- **Until the key is in `Vela/Info.plist`,** the app doesn't start Sparkle ("Updates aren't set up in this build"), and `scripts/release.sh`, the preflight and the post-build checks refuse a release.
- **`scripts/release.sh --publish`** runs `--check` before it builds, so 1Password asks for your approval then, and once more when it signs. It reads the key with `op read` into `sign_update`'s standard input.
- **Never commit or export the private key,** and keep 1Password's backup. If it's lost, installed copies can still move to a new key: ship one release signed with the *old* Developer ID certificate and a *new* key, in a Developer ID-signed DMG (Sparkle allows changing the key or the certificate, never both at once; see [rotating keys](https://sparkle-project.org/documentation/#rotating-signing-keys)). With `SUVerifyUpdateBeforeExtraction` on, a key change is only accepted from a Developer ID-signed disk image, which is what releases are.

### The update feed

`website/public/appcast.xml` is the feed, served at `https://velairc.app/appcast.xml` by the **Deploy Website** workflow (it's in `website/public`, which VitePress copies as is). `website/scripts/appcast.mjs` writes and checks it; never edit items by hand.

- **Each release is one `<item>`,** newest first, and earlier items stay: title, date, `sparkle:version` (the build number, which Sparkle compares), `sparkle:shortVersionString`, `sparkle:minimumSystemVersion` (from the app's `LSMinimumSystemVersion`), a link to the full changelog (Sparkle's **Version History** button, which opens the browser), and the enclosure: `https://github.com/r3volution11/Vela-IRC/releases/download/v<version>/Vela.dmg` with its length and EdDSA signature.
- **Release notes** are the version's section of `RELEASE-NOTES.md` as HTML in the item's `<description>`, so Sparkle's window shows them without loading anything; relative links point at the files as of the tag.
- **Betas:** an item with `<sparkle:channel>beta</sparkle:channel>` (`appcast.mjs add --channel beta --number 2`) is seen only by apps that allow that channel (`allowedChannels(for:)` in `SPUUpdaterDelegate`, from **Get updates: Beta**). Items without a channel are for everyone. A beta's title and version read "Vela 1.7.0 Beta 2", and its enclosure is `releases/download/v1.7.0-beta.2/Vela.dmg`. See [Beta Releases](#beta-releases).
- **The rules** `appcast.mjs check` enforces, since Sparkle offers the item with the highest build number among those the app's channels allow, whatever its version:
  1. Every build number is a whole number, in the feed once, and the items are newest first: build numbers strictly fall from the first item to the last, across both channels.
  2. A stable item has no `<sparkle:channel>` and a version like `1.7.0`; a beta has `<sparkle:channel>beta</sparkle:channel>` and a version like `1.7.0 Beta 2`. There's no other channel. The title is "Vela " and the version, the enclosure is the `Vela.dmg` of the release's tag, and no version is in the feed twice.
  3. Nothing released after a stable release (no item with a higher build) is that version or older: a later stable release is a newer version, and a later beta is a beta of a newer version. So a stable item never sits below a beta of the same version: 1.7.0 has a higher build than every 1.7.0 Beta. Otherwise Sparkle would offer the older release to people on the newer one.
  4. A beta released after another beta is a later beta of the same version or a beta of a newer version. A stable release may follow any beta: that version's final release, a newer one, or a fix to an older version.
- **Checks:** the preflight, `npm run docs:check` (on the built site) and `npm test` (`website/scripts/appcast.test.ts`) check the feed; `appcast.mjs check` lists any problem.

```sh
node website/scripts/appcast.mjs check website/public/appcast.xml
node website/scripts/appcast.mjs has website/public/appcast.xml --build 2   # exits 0 if build 2 is in it
node website/scripts/appcast.mjs can-add website/public/appcast.xml --version 1.7.0 --build 7 --channel beta --number 2
node website/scripts/appcast.mjs expect website/public/appcast.xml --build 7 --version 1.7.0 --channel beta --number 2
node website/scripts/appcast.mjs offer website/public/appcast.xml --build 6 --channel beta   # what Sparkle would offer build 6 on Beta
```

`can-add` says whether `add` would take a release (the preflight uses it), `expect` whether an item is the release given (`--publish` and `verify-release.sh --published`), and `offer` which item Sparkle would offer an installed build on a channel (`scripts/test-update.sh`).

### Testing an update

`scripts/test-update.sh` tests the whole update on your Mac, with nothing public: a throwaway key, Release builds as "Vela Update Test" (bundle id `io.github.r3volution11.Vela.updatetest`, its own container, so your Vela and Vela Dev are untouched), and feeds served from `localhost`. Every test app's feed is `http://localhost:<port>/appcast.xml`, and the script checks that before serving anything, so it never reaches velairc.app.

```sh
scripts/test-update.sh --prepare                    # builds, signs, checks and serves; opens nothing (several minutes)
scripts/test-update.sh                              # stable to stable: opens the old app and waits for it to update itself
scripts/test-update.sh --scenario stable-to-beta    # or beta, or beta-to-stable
scripts/test-update.sh --clean                      # deletes the test apps, their container and the throwaway key
```

It builds five versions: 1.0.0 (1), 99.0.0 (99), 100.0.0 Beta 1 (100) and Beta 2 (101), with `VELA_VERSION_LABEL` "Beta 1" and "Beta 2", and 100.0.0 (102). Each scenario installs one, serves a feed, and expects one update:

| Scenario | Installed | Feed, newest first | What you do | It must update to |
| --- | --- | --- | --- | --- |
| `stable` | 1.0.0 (1) | 100.0.0 Beta 1 (100), 99.0.0 (99) | Nothing: it stays on Stable | 99.0.0, never the beta |
| `stable-to-beta` | 1.0.0 (1) | 100.0.0 Beta 1 (100) | Set **Get updates** to **Beta** and check | 100.0.0 Beta 1 (on Stable, it's offered nothing) |
| `beta` | 100.0.0 Beta 1 (100) | 100.0.0 Beta 2 (101), Beta 1, 99.0.0 | Make sure **Get updates** is **Beta** and check | 100.0.0 Beta 2 |
| `beta-to-stable` | 100.0.0 Beta 2 (101) | 101.0.0 Beta 1 (103), 100.0.0 (102), the betas, 99.0.0 | Set **Get updates** to **Stable** and check | 100.0.0, not the newer beta |

- **`--prepare`** checks everything short of installing: every build, its label and signature, the DMGs (made by `scripts/make-dmg.sh`, as releases are), `sign_update` and `sign_update --verify`, the signatures against the old app's public key, that a DMG with one changed byte is refused, each scenario's feed, and which item Sparkle would offer each installed app on Stable and on Beta (`appcast.mjs offer`), including that a beta set back to Stable is offered nothing until a stable release passes it. Then it serves the scenario's feed (`--scenario`, `stable` by default) and checks that the feed and the DMG download intact.
- **Without it,** the scenario's app is installed in `build/update-test` with a fresh container, so it starts on its default channel, and opens, taking the focus. The script says what to do; choose **Install Update** when Sparkle offers the expected version (or **Vela Update Test → Check for Updates…** if nothing shows). It quits, installs and opens again; the script waits until the app is that version, running and correctly signed, and checks that it downloaded only that DMG. 101.0.0 Beta 1 (103) has no DMG, so a channel that lets it through fails the test.
- **The beta scenarios need the app's channel support:** `updates.channel`, **Settings → Updates → Get updates**, and `VelaVersionLabel` in `Vela/Info.plist`.
- **Run it** after changing anything about updates or channels, and after updating Sparkle. `--port` picks another port than 8723.

### Updating Sparkle

1. Pick a version that has been out for at least two weeks, from [Sparkle's releases](https://github.com/sparkle-project/Sparkle/releases), and read its release notes.
2. In Xcode → the Vela project → **Package Dependencies**, set Sparkle to that exact version. This updates `Vela.xcodeproj/project.pbxproj` and `Package.resolved`.
3. Build, run `scripts/test-update.sh`, then commit. The **Sparkle** post-build check compares the framework's version with `Package.resolved`.

## The Mac App Store Edition

From 2.0, Vela for Mac comes two ways: the direct download (`Vela.dmg`, everything above) and the Mac App Store edition. 2.0 comes out the same day on Mac, iPhone and iPad, and the store edition shares one App Store Connect record, "Vela IRC", with the iPhone and iPad app. The store edition is the same app with the same bundle id, `io.github.r3volution11.Vela`, so it uses the same container, settings, networks, history and Keychain items, and people can switch between the two by deleting one and installing the other. Users' side of it is on the website: [Install](https://velairc.app/guide/install#editions).

### The Vela-AppStore Target

The **Vela-AppStore** target and shared scheme build it: product `Vela.app`, bundle id `io.github.r3volution11.Vela`. It compiles the same sources as the Vela target, with these differences:

| | Vela (direct download) | Vela-AppStore |
| --- | --- | --- |
| Updates | Sparkle: links the Sparkle package and has `Vela/SparkleUpdater.swift` | The App Store: doesn't link Sparkle and leaves out `Vela/SparkleUpdater.swift`; `Vela-AppStore/AppStoreUpdater.swift` is its "no updater" |
| Info.plist | `Vela/Info.plist` | `Vela-AppStore/Info.plist`: the Mac one without Sparkle's `SU*` keys, plus `VelaEdition` = `appStore` |
| Entitlements | `Vela/Vela.entitlements` | `Vela-AppStore/Vela-AppStore.entitlements`: `Vela.entitlements` without Sparkle's mach-lookup exception |
| Alfred workflow | Bundles `Vela.alfredworkflow` for **Install Workflow…** | Doesn't bundle it: **Download Workflow** opens the workflow's latest GitHub release in the browser |
| Privacy manifest | `Vela/PrivacyInfo.xcprivacy` | The same file |
| Community Terms | Never shown | Shown once per device, at first launch |

- **Keep the copies in step.** `Vela-AppStore/Info.plist` and `Vela-AppStore/Vela-AppStore.entitlements` are the Mac app's files with those differences, so a new key or entitlement for the app goes in both. So do `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`: bump them in all three app targets, Vela, Vela-AppStore and Vela-iOS, in both configurations (`scripts/release-store.sh` refuses to build when they differ, and `verify-appstore.sh` fails a build whose version isn't the Vela target's). See [Build Numbers](#build-numbers).
- **The edition at runtime:** VelaKit reads `VelaEdition` from Info.plist into `AppEdition` (VelaFoundation), `.direct` or `.appStore`. A Mac build without the key is `.direct`; iPhone and iPad are always `.appStore`. In `.appStore`, there's no **Settings → Updates** pane, no **Check for Updates…** menu item, no update controls in the About window, no Beta channel and no update commands in the command palette, the settings editor leaves out the `updates.*` settings (settings.json keeps them), and Vela never checks velairc.app for updates. Settings → Integrations has **Download Workflow** for Alfred, and the palette **Integrations: Download Alfred Workflow**. The About window links to the Community Terms. `DisabledUpdater(reason: .appStore)` and `AppUpdates.isOffered` decide all of it in VelaUI.
- **Community Terms:** only App Store builds (iPhone, iPad and Vela-AppStore) show them, once per device, before anything else on a fresh install, and Vela connects to no network until they're agreed to. The agreement isn't synced. The direct download never shows them, so nobody updating it is stopped. The page they link to is `website/terms.md` (`https://velairc.app/terms`).
- **Signing:** its Release configuration uses automatic signing, with the team from `Config/Signing.xcconfig` (`VELA_DEV_TEAM`, which `scripts/dev-signing.sh` writes), so it builds in Xcode. `scripts/release-store.sh` gives the team itself, and lets Xcode make and renew the App Store profiles and turn on the App ID's capabilities, signed in with the App Store Connect API key; see [Store Releases](#store-releases). Automatic signing can create App IDs and provisioning profiles in the developer account, so only the account holder runs it, and no other script may. Its Debug configuration is the same as Vela Dev's, except that its product is `Vela-AppStore.app`, so it never replaces Vela Dev's `Vela.app` in the same derived data (a Debug build has Vela Dev's Info.plist, without `VelaEdition`: to try the store edition's behavior, use `--demo --edition app-store`, below).
- **CI:** the **Build & test** job also builds the Vela-AppStore scheme (Debug, unsigned), so it keeps compiling without Sparkle.
- **Trying it:** `--demo --edition app-store` runs the demo as the store edition on any Mac build (no Updates, Alfred's download link), and `--edition direct` the other way. Demo mode skips the Community Terms; `--demo --community-terms` shows them, and **Agree** isn't saved.

### Checking a Store Build

`scripts/verify-appstore.sh` checks a build for the App Store: the Mac App Store edition or the iPhone and iPad app. [`scripts/release-store.sh`](#store-releases) runs it on both exports, and nothing is uploaded unless both pass. What you give it says which app it checks:

```sh
scripts/verify-appstore.sh build/store/export-mac/Vela.pkg --team FPFFBK7K5A   # the Mac App Store package
scripts/verify-appstore.sh build/store/export-ios/Vela.ipa --team FPFFBK7K5A   # the iPhone and iPad app
scripts/verify-appstore.sh path/to/Vela.app --team FPFFBK7K5A                  # either app, unpacked
```

It expands a `.pkg` or unpacks an `.ipa` in a temporary folder, out of sight, and deletes it afterwards. To try the Mac checks on an unsigned build:

```sh
xcodebuild build -project Vela.xcodeproj -scheme Vela-AppStore -configuration Release \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath build/DerivedData-appstore
scripts/verify-appstore.sh --adhoc build/DerivedData-appstore/Build/Products/Release/Vela.app
```

Like the post-build checks, it prints PASS, FAIL or SKIP for each check, in this order, and a summary. For the **Mac App Store edition**:

| Check | Passes when | If it fails |
| --- | --- | --- |
| Package | Given a `.pkg`: it holds the app, installs it in `/Applications`, and is signed with the team's Mac installer certificate ("3rd Party Mac Developer Installer", also called Mac Installer Distribution). | Export the Vela-AppStore archive with method `app-store-connect`, as `scripts/release-store.sh` does. |
| Bundle id | It's exactly `io.github.r3volution11.Vela`, never the `.dev` one. | The app came from the Debug configuration; build the Release configuration of the Vela-AppStore scheme. |
| Version | `CFBundleShortVersionString` and `CFBundleVersion` are the **Vela** target's Release `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` (or `--version` and `--build`). | Each app target has its own version and build number: bump all three, in both configurations ([Build Numbers](#build-numbers)). |
| Edition | `Info.plist`'s `VelaEdition` is `appStore`, and there's no `VelaVersionLabel` (the store edition has no betas). | Check `Vela-AppStore/Info.plist`, and that the Release configuration's `INFOPLIST_FILE` is that file. Without the key, the app runs as the direct download. |
| No Sparkle | There's no `Contents/Frameworks/Sparkle.framework`, the executable doesn't link Sparkle or carry its code (`SparkleUpdater.swift`), and `Info.plist` has no `SU*` keys. | You built the Vela scheme, or the Vela-AppStore target links Sparkle or compiles `Vela/SparkleUpdater.swift`: check its package dependencies and its membership exceptions for the `Vela` folder. |
| No Alfred workflow | There's no `Contents/Resources/Vela.alfredworkflow`. | List `Integrations/Vela.alfredworkflow` in the target's membership exceptions for the `Vela` folder. |
| Architectures | The app has both `arm64` and `x86_64`, like the DMG. | Build or archive for `generic/platform=macOS` with `ONLY_ACTIVE_ARCH=NO`. |
| Privacy manifest | `Resources/PrivacyInfo.xcprivacy` is there, is a valid plist and says `NSPrivacyTracking` is false, and `Info.plist` has `ITSAppUsesNonExemptEncryption` = false. | Check that `Vela/PrivacyInfo.xcprivacy` is in the shared `Vela` folder and `plutil -lint` passes, and that `Vela-AppStore/Info.plist` has the encryption key. |
| Info.plist | It has `NSLocationUsageDescription` and `NSLocalNetworkUsageDescription`, `VelaICloudContainer` is `iCloud.io.github.r3volution11.Vela`, and the AppleScript dictionary (`Vela.sdef`) is there. | Keep `Vela-AppStore/Info.plist` in step with `Vela/Info.plist`, less the `SU*` keys. |
| Entitlements | The App Sandbox, outgoing connections, location, user-selected files, iCloud's container, the keychain group and channel links' associated domain (`applinks:velairc.app`, and no other) are there; Sparkle's mach-lookup exception, `disable-library-validation` and `get-task-allow` aren't. Read from the signature, or, for an unsigned build with `--adhoc`, from `Vela-AppStore/Vela-AppStore.entitlements`. | The Release configuration signs with `Vela-AppStore/Vela-AppStore.entitlements`: `Vela/Vela.entitlements` without Sparkle's exception. |
| GIF key | `Info.plist` has `VelaKLIPYAPIKey`, 64 letters and digits; the key is never printed. | As for the release's **GIF key** [post-build check](#post-build-checks). `--adhoc` only notes it. |
| Private Cloud Compute | The app doesn't offer it (its switch, Siri's description of Catch Me Up, or the entitlement). | See [Private Cloud Compute](#private-cloud-compute). |
| App Shortcuts, App Intents actions, App Intents text, App Intents package | The App Intents metadata has every App Shortcut in `Vela/VelaShortcuts.swift`, Catch Me Up and Open Channel, and the VelaIntents package, and its text doesn't name Apple (App Store Connect rejects it, ITMS-90626). | As for the release's checks of the same names. |
| Signature | A signed build: `codesign --verify --deep --strict` passes; it's signed for the App Store (Apple Distribution), by `--team` (or `VELA_TEAM_ID`) if given; and the embedded profile is an App Store profile for the bundle id: no devices (not a development or ad hoc profile), not for every device (not Developer ID), no `get-task-allow`, not expired. `--adhoc` skips it for an unsigned or ad hoc build. | Check the exported build, not the archive: the archive is signed for development, the export for the App Store, with the App Store profile Xcode makes (`scripts/release-store.sh`). |

For the **iPhone and iPad app**:

| Check | Passes when | If it fails |
| --- | --- | --- |
| Package | Given an `.ipa`: `Payload` holds one app. | Export it again with `scripts/release-store.sh`. |
| Bundle id, Version | As for the Mac: `io.github.r3volution11.Vela`, and the **Vela** target's version and build. | The app came from the Debug configuration (Vela Dev), or the Vela-iOS target's version differs: see [Build Numbers](#build-numbers). |
| Edition | It's named Vela (not Vela Dev), `VelaVersionLabel` is empty (the App Store has no betas), and it answers `vela://` links (not Vela Dev's `vela-dev://`) and `irc://` and `ircs://` links, nothing else. | Archive the Release configuration of the Vela-iOS scheme, which sets `VELA_URL_SCHEME` and the name. |
| Devices | `UIDeviceFamily` is iPhone and iPad (1 and 2), and the executable is `arm64`; it shows the minimum iOS. | Check the Vela-iOS target's `TARGETED_DEVICE_FAMILY` (`1,2`), and archive for `generic/platform=iOS`. |
| Privacy manifest | `PrivacyInfo.xcprivacy` is at the top of the app, valid, with `NSPrivacyTracking` false, and `ITSAppUsesNonExemptEncryption` is false. | As for the Mac; the encryption key is in `Vela-iOS/Info.plist`. |
| Info.plist | It has the location (when in use), local network and photo library (add) usage descriptions, `VelaICloudContainer` is `iCloud.io.github.r3volution11.Vela`, and `NSUbiquitousContainers` gives that container its "Vela" folder. | Check `Vela-iOS/Info.plist`. |
| App icon | The primary icon is `AppIcon` on iPhone and iPad, `Info.plist` lists the alternates the Vela-iOS target names (`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`: Midnight, Graphite, Sunrise, Paper and Vivid), and `Assets.car` has every one of them. | Check `Vela/AppIcon.icon`, `Vela-iOS/AlternateIcons` and the target's two icon settings. |
| Entitlements | Channel links' associated domain (`applinks:velairc.app`, and no other), iCloud's container and iCloud Documents, the keychain group, and what App Store signing adds (the application identifier, the team, `beta-reports-active`, iCloud's Production environment); nothing else, so no `get-task-allow`, Private Cloud Compute, push or any capability Vela doesn't use. Read from the signature, or with `--adhoc` from `Vela-iOS/Vela-iOS.entitlements`. | The Release configuration signs with `Vela-iOS/Vela-iOS.entitlements` (`VELA_IOS_ENTITLEMENTS`), and the export with an App Store profile. A new capability means a new entitlement here and in the check. |
| GIF key, Private Cloud Compute, App Shortcuts, App Intents actions, App Intents text, App Intents package | As for the Mac (the App Intents metadata is `Metadata.appintents` at the top of the app). | As for the Mac. |
| App extensions | None today. Any in `PlugIns` or `Extensions` must have a bundle id under the app's, the app's version and build, and the app's kind of signature with its own App Store profile. | Give the extension target the app's `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` and automatic signing. |
| Signature | As for the Mac: `codesign --verify --deep --strict`, Apple Distribution of the team, and an App Store profile (`embedded.mobileprovision`) for the bundle id, with no devices and no `get-task-allow`, unexpired. | As for the Mac. |

`--results <file>` appends each result to a file and leaves the summary to the caller, as `verify-release.sh` does for `release.sh`, and `--log <file>` names the build log a failed App Intents check points at.

## Store Releases

2.0 comes out on the App Store on the same day as the DMG: the iPhone and iPad app and the Mac App Store edition, in one App Store Connect record, "Vela IRC" (bundle id `io.github.r3volution11.Vela`, iOS and macOS, a universal purchase). `scripts/release-store.sh` builds both for App Store Connect, checks them, and with `--upload` uploads them and sends them to TestFlight. `scripts/release.sh` still builds the DMG; neither script needs the other.

```sh
scripts/release-store.sh                  # archive, export and check both; uploads nothing
scripts/release-store.sh --upload         # the same, then upload both and send them to TestFlight
scripts/release-store.sh --upload --notes whats-new.txt   # with What to Test from a file
scripts/release-store.sh --platform ios   # only the iPhone and iPad app (mac: only the Mac's)
scripts/testflight.sh --history           # the builds App Store Connect has
```

Uploading is never automatic: a build goes up when you run `--upload`, so a run whose tests took longer on one platform doesn't send a build before it's ready.

### Store Setup

Once, on top of the [one-time setup](#one-time-setup) for the DMG:

1. **Certificates.** In Xcode → Settings → Accounts → Manage Certificates…, make sure you have **Apple Development** (the archives are signed with it, as for the DMG), **Apple Distribution** (the exports) and **Mac Installer Distribution**, which the keychain calls "3rd Party Mac Developer Installer" (the Mac's `.pkg`). Check them with `security find-identity -v | grep -E 'Apple (Development|Distribution)|Installer'`. Without the two distribution certificates, Xcode signs the exports with cloud-managed ones, which the API key's Admin role allows. The first time `codesign` uses a new certificate's private key, macOS asks for your login keychain password: click **Always Allow**, or every build asks again.
2. **Devices.** The archives get development profiles, so this Mac and at least one iPhone or iPad must be registered in the developer account (Certificates, IDs & Profiles → Devices), as they are for Vela Dev.
3. **The App Store Connect API key.** At [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys**, click **+**, name it (say, "Vela Release") and give it the **Admin** role. Admin lets Xcode make and renew the profiles, turn on the App ID's capabilities and use cloud-managed certificates; a key with a lesser role can upload, but may not be allowed to do those. It's a separate key from the notarization one (Developer role), which `notarytool` keeps in your keychain. Download the `.p8` (you can only do it once) and save it in 1Password as an **API Credential** item:
   - title **App Store Connect API - Vela Release**, in the **Personal** vault of `my.1password.com`;
   - the Key ID in a field labeled **key id**, and the Issuer ID (above the list of keys) in one labeled **issuer id**;
   - the `.p8` file attached to the item (`AuthKey_<key id>.p8`, as App Store Connect names it). Then delete the download.

   `VELA_OP_ACCOUNT`, `VELA_ASC_VAULT`, `VELA_ASC_ITEM`, `VELA_ASC_KEY_ID_FIELD`, `VELA_ASC_ISSUER_ID_FIELD` and `VELA_ASC_KEY_FILE` (the attachment's name, when there's more than one `.p8`) override those; `scripts/lib/appstore-connect.zsh` has the defaults.
4. **The app record.** In App Store Connect, the app "Vela IRC" with the bundle id `io.github.r3volution11.Vela`, for iOS and macOS. Uploads go to it by bundle id.
5. **The GIF key** is the Mac's: the iPhone and iPad app gets the same one, from the same item ([The GIF key](#the-gif-key)).

### Build Numbers

- **One version and one build number for everything:** `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` of the Vela, Vela-AppStore and Vela-iOS targets, the same in all three and in both configurations. The DMG, the Mac App Store edition and the iPhone and iPad app built from one commit all have the same one, such as 2.0 (7). `scripts/release-store.sh` refuses to build when the targets differ, and `verify-appstore.sh` fails an app whose version isn't the Vela target's.
- **It only goes up.** App Store Connect takes each build number once per platform, and a Mac build's must be higher than every Mac build uploaded before; Sparkle needs the DMG's to rise too. So bump `CURRENT_PROJECT_VERSION` by 1, in all three targets, before every DMG release and before every upload, including a TestFlight-only upload between releases. Skipping numbers is fine: if TestFlight builds used 7 and 8, the next DMG can be 9.
- **The number uploaded is the one checked.** The export tells Xcode not to change it (`manageAppVersionAndBuildNumber` is off), so if App Store Connect already has it, the upload fails instead of quietly renumbering the build.
- **Bumping it:** in Xcode, each target → General → Build; or `sed -i '' 's/CURRENT_PROJECT_VERSION = 7;/CURRENT_PROJECT_VERSION = 8;/' Vela.xcodeproj/project.pbxproj`, after which `git diff` should show six lines (the UI test targets have their own number). Commit it before `--upload`.
- **Release day:** one commit and one number for the DMG (`scripts/release.sh --publish`) and the App Store (`scripts/release-store.sh --upload`), so the App Store build that goes to review is the DMG's version and build.
- **A build from before release day** (a TestFlight build, or one sent to review before the changelog is dated) carries its sections, in `CHANGELOG.md` and `RELEASE-NOTES.md`, as `## <version> - Unreleased`. What's New shows its notes under the version with no date, never "Unreleased"; a build from the dated commit shows the release date.

### Building for the Stores

`scripts/release-store.sh`:

1. Reads the version and build number and checks that the three targets agree, then checks what it needs before the long builds: the iOS platform in Xcode, the certificates, the [GIF key](#the-gif-key) and the API key in 1Password (1Password may ask you to approve), and for `--upload` a checkout with nothing uncommitted. Without the GIF key, it stops, as a DMG release does.
2. Writes the API key's `.p8` to a private temporary folder (`mktemp -d`, the file mode 600) for this run, and deletes it when the script ends, however it ends. The key ID and issuer ID go to `xcodebuild` on the command line (they identify the key; the `.p8` is the secret). Nothing prints any of them.
3. **Archives** the Vela-iOS scheme (Release, `generic/platform=iOS`) and the Vela-AppStore scheme (Release, universal: `arm64` and `x86_64`) into `build/store`, signed automatically for development, with the GIF key built in from a private xcconfig that's deleted as soon as the archives are done (as for the DMG). The build output is in `build/store/archive-ios.log` and `archive-mac.log`.
4. **Exports** each for App Store Connect (method `app-store-connect`, destination `export`): Xcode signs them with Apple Distribution and an App Store profile, and the Mac's package with the installer certificate. Nothing is sent to App Store Connect. The results are `build/store/export-ios/Vela.ipa` and `build/store/export-mac/Vela.pkg`; xcodebuild's output is in `export-ios.log` and `export-mac.log`.
5. **Checks** both exports with [`scripts/verify-appstore.sh`](#checking-a-store-build) (`--team` is your team), and stops if a check fails.
6. With `--upload`, **uploads** them: it prints a line naming the version, build and platforms it's uploading, exports both archives again with destination `upload`, which signs them the same way and sends them to App Store Connect, and prints a PASS or FAIL line for each platform (`build/store/upload-ios.log`, `upload-mac.log`). If one upload fails and the other goes through, run it again with `--platform` for the one that failed (with a new build number if App Store Connect got the build after all).
7. **Tags and sends** what it uploaded ([TestFlight](#testflight)): the commit gets the tag `testflight/<version>-<build>`, with What to Test as its message, and `scripts/testflight.sh` waits for Apple to process the builds, writes their What to Test and makes sure Vela Team has them. `--no-testflight` stops after the tag.
8. Prints a summary of every check.

Without `--upload`, it does everything but the upload, and says so: run it whenever you want to know a store build would go through. It does talk to the developer account, to make the profiles (below).

**In the developer account:** signed in with the API key, `-allowProvisioningUpdates` lets Xcode make and renew the profiles it needs, and turn on the App ID's capabilities the entitlements need (iCloud with the `iCloud.io.github.r3volution11.Vela` container, and Associated Domains) if they aren't on. The exports use "iOS Team Store Provisioning Profile: io.github.r3volution11.Vela" and "Mac Team Store Provisioning Profile: io.github.r3volution11.Vela", which the first run made, and the archives the development ones ("iOS Team Provisioning Profile: …" and "Mac Team Provisioning Profile: …"), which Xcode renews when the entitlements change. They're in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`.

**Nothing secret is left behind:** the `.p8` is gone when the script ends, the GIF key is only in the apps (as in every copy of Vela), and neither key is in `build/store`'s logs. Xcode keeps its own logs of each export in your temporary folder (the `.xcdistributionlogs` path at the top of `export-*.log`); they hold the short-lived sign-in tokens it made from the key (they expire after 20 minutes), never the key.

### TestFlight

`scripts/testflight.sh` sends an uploaded build to TestFlight, for the iPhone and iPad app and the Mac App Store edition. `release-store.sh --upload` runs it; run it yourself to send a build again, or one whose wait ran out:

```sh
scripts/testflight.sh                     # this checkout's version and build
scripts/testflight.sh --build 10          # another build of this version
scripts/testflight.sh --notes notes.txt   # What to Test from a file
scripts/testflight.sh --external "IRC Friends"  # also to IRC Friends, by way of Beta App Review
scripts/testflight.sh --history           # the newest 20 builds (--history 50 for more)
scripts/testflight.sh --testers           # who's in Vela Team: invited, accepted or installed
scripts/testflight.sh --add-tester <email>  # add an App Store Connect user to Vela Team
scripts/testflight.sh --dry-run           # what it would do, changing nothing
```

1. **Waits** for App Store Connect to list each build and finish processing it (up to an hour; `--wait <minutes>` changes that), and says when each one is processed. If Apple can't process one, it stops and says so, as the email does.
2. **What to Test.** It writes the build's What to Test (English, up to 4,000 characters), which testers see in the TestFlight app: `--notes`, else the message of the build's tag, else, for this checkout's build, its version's short notes from `RELEASE-NOTES.md` (below). It prints the notes first. Run again with the same notes, it changes nothing.
3. **Vela Team.** It makes sure the internal group **Vela Team** has the build (`--group` or `VELA_TESTFLIGHT_GROUP` names another). Vela Team gets every build on its own (its automatic distribution is on), so today this only checks; if that's ever turned off, the script adds the build itself.
4. **Says whether testers can install it**, or what TestFlight is waiting for (such as export compliance).
5. **An external group, if you name one.** `--external "IRC Friends"` (or `VELA_TESTFLIGHT_EXTERNAL`, which `release-store.sh --upload` passes on, as in `VELA_TESTFLIGHT_EXTERNAL="IRC Friends" scripts/release-store.sh --upload`) also adds the build to that external group, and sends it to Beta App Review when TestFlight needs that: a version's first build always does, and Apple often passes that version's later builds on their own. It says where each build stands: sent to Beta App Review, in review, ready for the group, or turned down (App Store Connect says why, and emails you when Apple decides). The group's testers can install it once Apple approves it, usually within a day for a first build. Run again, it adds and sends nothing twice. Without `--external`, no external group gets the build.

**Testers.** A build reaches only the people in the group. `--testers` lists them, and how far each has got (invited, accepted, installed), with the App Store Connect users who could join; an internal group takes only App Store Connect users. `--add-tester <email>` adds one, and Apple emails them the invitation. Each tester accepts it once, in TestFlight on an iPhone, iPad or Mac (TestFlight is in the App Store and the Mac App Store); Vela then shows in TestFlight on every device signed in to that Apple Account. On a Mac, the TestFlight build is the Mac App Store edition, with the same bundle id as the DMG's Vela: it replaces that copy and uses its data.

It signs in with the same App Store Connect API key as `release-store.sh` (the Admin role covers TestFlight), from 1Password, written to a private temporary folder for the run and deleted when it ends; `release-store.sh` hands it its own copy. The API calls are `scripts/lib/testflight.swift`'s. Exit status 3 means Apple was still processing the build when the wait ran out: run it again later.

**What to Test and the tags.** Every upload's commit gets an annotated tag, `testflight/<version>-<build>` (such as `testflight/2.0-10`), whose message is that build's What to Test. TestFlight keeps builds for 90 days; the tags keep the record for good, and `git tag -l 'testflight/*' -n99` reads it. Push them with `git push origin <tag>`; nothing runs on them (release scripts only look at `v*` tags). Without `--notes`, What to Test is the version's section of `RELEASE-NOTES.md` (`## 2.7 - Unreleased` until release day) as plain text, the same short highlights and fixes people read everywhere else (`scripts/lib/testflight.zsh`, `scripts/release-notes.sh --plain`). `release-store.sh --upload` reads it before it builds anything, and stops if the section is missing or empty. For a build people will try, write What to Test by hand, in the same format: what to try, as a few highlights of a sentence each, then a **Fixes:** line, with more words only where testers need them (something to do first, a setting that moved). Pass it with `--notes`.

### After Uploading

1. **Processing.** App Store Connect processes each build, usually within half an hour, and emails you when it's ready (or what's wrong with it, such as a missing privacy reason). It then shows under **TestFlight** for each platform. `release-store.sh` waits for it and sends it on ([TestFlight](#testflight)).
2. **Export compliance** is already answered: `ITSAppUsesNonExemptEncryption` = false in both apps' `Info.plist` means App Store Connect doesn't ask, and the build doesn't wait on it.
3. **Testers.** Vela Team (internal) can install a processed build right away. External testers, such as IRC Friends, need Beta App Review for the first build of a version: `scripts/testflight.sh --external "IRC Friends"` sends it ([TestFlight](#testflight)).
4. **The [real-device check](#real-device-check-before-a-release),** on the TestFlight build, before you submit it.
5. **Release.** In App Store Connect, add the build to version 2.0 of each platform (iOS and macOS; if App Store Connect started a new app's first version as 1.0, rename it 2.0 so it matches the builds), fill in what the listing needs, with [What's New](#the-app-stores-whats-new), and submit both for review. Release them by hand, on the same day as the DMG.
6. **Symbols** go up with each build (`uploadSymbols`), so crash reports in Xcode's Organizer are readable.

### The App Store's What's New

Each version's What's New on the App Store, for iOS and for macOS, is set in App Store Connect with the rest of the version's listing. It's the version's short notes, as everywhere else: `scripts/release-notes.sh --plain <version>` prints them as plain text ("•" before each highlight, no Markdown, and no `<` or `>`, which App Store Connect refuses). Give both platforms the same text, leaving out a highlight that's only for the other. Nothing in this repository uploads it.

### App Store Screenshots

The listing's screenshots are made from the app itself, in demo mode: ten for each of the Mac (2880 × 1800), iPhone (1320 × 2868) and iPad (2752 × 2064, landscape), each the real screen edge to edge under a caption band in Vela Night or Vela Day. `design/app-store/screenshots/render.sh` captures and renders them all, or one device at a time:

```sh
design/app-store/screenshots/render.sh                  # everything: build, capture, render
design/app-store/screenshots/render.sh iphone           # one device (mac, iphone or ipad)
design/app-store/screenshots/render.sh --render-only    # captions or band changed: render again
```

- **The captions and states** are `design/app-store/screenshots/frames.mjs`, in the order the App Store shows them; the band is `template.html`. Each caption must be true on its platform.
- **Captures** are demo mode's, at 9:41, with #vela's moon GIF on the real Moon's phase that day (`--demo-moon-today`), as on velairc.app (to retake a few frames beside ones taken on an earlier day, `VELA_MOON_DATE=2026-12-31` holds that day's Moon): the Mac offscreen with `scripts/demo-screenshot.sh`, as the Mac App Store edition, from a copy of the build with a bundle id of its own (so it never shares one with your Vela, or waits while TestFlight updates it); iPhone and iPad on Simulators of the run's own, deleted afterwards, as `website/scripts/screenshots-ios.sh` does.
- **Each frame is checked** in headless Chrome before it's saved: the caption fits its band (which grows to fit, the screen starting below it), it's all in Inter (`design/fonts/inter`), the title has at least 3:1 contrast with the band and the line 4.5:1, and nothing is scaled. Then each file is checked for its size and for no alpha channel.
- **The results** are `build/app-store/screenshots/{mac,iphone,ipad}/01.png`…`10.png`, with a contact sheet per device, each band at full size and `report.json` in `build/app-store/screenshots/review` (`--review <dir>` puts them elsewhere). They're uploaded by hand, in App Store Connect, never by the script.

### The Mac's App Previews

`design/app-store/previews/previews-mac.sh` makes the Mac page's three app previews (Make It Yours, Fast and Smart, Yours, Everywhere) in `build/app-store/previews/mac`, with a poster frame for each. It records Vela Dev's demo as the Mac App Store edition in the vela-27.0 VM, as the website's Mac clips are recorded, so nothing shows on your screen; each take is a function in `mac-takes.zsh`. Captions sit on a band in Vela Night's colors, laid over the shots, and each file is 1920×1080 at 30 fps, H.264 with a silent stereo AAC track, 15–30 seconds, as Apple asks. The iPhone and iPad previews are made the same way by `previews-ios.sh` and `compose.py`. The AI shots use the demo's canned Catch Me Up, Recap and translations, and Settings → iCloud Sync a folder standing in for iCloud Drive (`--icloud`).

```sh
design/app-store/previews/previews-mac.sh                  # build Vela Dev, record every take, compose
design/app-store/previews/previews-mac.sh --record editor  # record one take again, then compose
design/app-store/previews/previews-mac.sh --compose        # change captions or cuts: no recording
```

**Transitions.** Each shot in the lists (`preview_1`… in `previews-mac.sh`, `PREVIEWS` in `compose.py`) names how it comes in, with a comment on why, and the cut should make sense to someone watching:

- **A cut,** with no transition, where one take carries on and only the caption changes. Nothing overlaps, so time never runs back.
- **A dissolve** (never through black) for the same scene in another state: a layout, a message style, the same conversation.
- **A diagonal wipe** from the top left where the feature changes. It's the previews' character.
- **A clock wipe,** sweeping clockwise from 12, only where time is the subject, once or twice in all nine.

Only the end of each preview fades, to the band's color.

**Pace.** Someone seeing Vela for the first time has to be able to follow each step, so the takes act at a person's pace, not a script's:

- After a transition (or a caption change), the screen stays still for 0.8–1.0 seconds before anything moves. The stillness is recorded, not frozen: each Mac take starts with 1.6 seconds of still screen (`mac-takes.zsh`), and the iPhone and iPad shots wait in their UI tests (`Pace` in `AppPreviewTests.swift`), so the conversation keeps moving under it.
- Keys, clicks and taps come about 0.6–0.8 seconds apart, typing about 7 characters a second, and the pointer, scrolls and drags move slowly enough to follow.
- Each result (a palette opening, a summary, a theme changing) holds 1.2–1.6 seconds before the next step or the transition out, and a shot is rarely shorter than 3.5 seconds.

Apple allows 30 seconds, so when a preview runs over, merge moments into one take first (one take, the caption changing at a cut; on the Mac, ⌘K, ⇧⌘P and Catch Me Up are one palette take), then drop the least central one, rather than hurrying. Before uploading, check each preview in a contact sheet, a frame every half second (`--sheets <folder>` on the Mac, `VELA_PREVIEW_SHEETS` for iPhone and iPad), and in strips of frames around each transition.

**Smoothness.** A take recorded while the Mac is busy freezes for a tenth of a second or more (the demo's GIFs stall, a tile or a palette comes in late), so each recording goes through `website/scripts/video-tools/cadence.zsh`, as the site's clips do. `previews-mac.sh` keeps only the takes with no freezes (`VELA_PREVIEW_CADENCE=report` keeps them all, to judge whether a freeze is outside the part a preview uses, and `VELA_PREVIEW_RAW=<folder>` keeps each recording as it was made). With the Moon held, a Mac take's still screen before a click (the pointer rests a moment) or between typed characters is a freeze by the numbers, so `vinput` notes the time of every input it sends (a mouse button's down and up, a key, a typed character, a scroll's start), and the gate (`cadence.zsh --inputs`) doesn't count a freeze that ends within 60 ms after one: the app answered it at once. A freeze that ends later than that after an input, or with none near it, still counts. screencapture's first frame comes about a tenth of a second after it's started, a little differently in each take, so every take ends, after the last moment a shot uses, with three jumps of the pointer, which `previews-mac.sh` finds in the frames to put the inputs on the recording's clock, and only the flow before them is judged. A take whose jumps can't be found is judged without its inputs. In a take with under 3 seconds of motion, such as AI Privacy's short scroll, the share of hitches isn't judged, only printed: it's a share of too few frames to mean much, and its freezes still count. `previews-ios.sh` plays each take in a Simulator of its own and records a choppy one again. The Simulator drops frames from its recordings now and then, for a tenth of a second or more, as a menu opens, a palette comes in or a drag ends, while Vela and the Simulator's renderer go on drawing ([#307](https://github.com/r3volution11/Vela-IRC/issues/307)). It drops them far more often in a Simulator that has already played a take: on one Simulator, the iPad's commands shot froze 5 or 6 times in every take after the first, and in a new Simulator for each take, 0 to 6 times, one take in four with none. So the script sets up one Simulator for each device, shuts it down, and plays each test in a clone of it, booted for that take and deleted after. Every boot, a clone's too, goes on working for 30 to 40 seconds after `simctl bootstatus` says it's ready, at 10 to 15 cores (Shortcuts, wallpaper posters, Spotlight), so each take waits until the Simulator's own processes use under 40% of a core for 6 seconds, for up to 2 minutes (`VELA_PREVIEW_SIM_QUIET`, `VELA_PREVIEW_BOOT_SETTLE`). It checks each shot a take records, and plays the test again in a new clone, up to `VELA_PREVIEW_TAKES` takes (6), until each of its shots has passed in one take. Each shot is its own recording, so each keeps its own passing take. A shot that freezes at the same moments (within 0.2 s) in three takes in a row isn't played for again: that stall comes with the flow, like Vela applying a theme or opening a conversation for the first time, and another take won't change it. A stall that comes only the first time, such as the iPhone's first sidebar swipe, is paid in the test before it records, by doing it once; one that comes every time, such as a group of Settings rows scrolling into view, isn't helped by that, so the test records as it is. Before keeping a warm-up, compare the shot's first and last frames with an earlier take's: a warm-up by the palette left its recent commands and the keyboard on screen. A shot with no smooth take keeps the one with the fewest freezes (of those, the one whose longest freeze is shortest), and the script lists it at the end, saying which kind it is. If a run is stopped or fails, it still deletes its Simulators: zsh 5.9 skips the EXIT trap when `err_exit` or a signal ends a script from inside a function, so a failure and a signal clean up as they happen (`ZERR`, and the signal traps). Every take stays in `build/app-store/previews/takes/<device>/<test>-<take>/` so you can compare them, until the next run of that test, which also puts its own best in the shot's place, even when an earlier take was better: copy a shot you mean to keep, and its takes, aside first. The iPhone and the iPad record one after the other (`VELA_PREVIEW_PARALLEL=1` records them side by side, which is quicker and choppier). It judges hitches and freezes, not "late": the takes hold #vela's Moon on the real Moon's phase (`--demo-moon-today`), so a shot that's still but for the typing dots is mostly late by their own rhythm. A shot whose stills are held on purpose is in its `held_shots`, with why, and only there does a freeze that ends at one of the shot's own `simctl ui` requests not count: in `3-3-text`, the text size takes a step about every 0.3 seconds, and the still between steps is held on purpose. Any other freeze still fails. Record with nothing else running if you can: no build, no composing, no CI job's VM and no other Simulators. A Simulator is busy for its first minutes after it boots, so `previews-ios.sh` waits after booting its Simulators until the Mac's 1-minute load (`sysctl -n vm.loadavg`) is under its number of cores, for up to 20 minutes, and then records anyway (`VELA_PREVIEW_QUIET_LOAD`, `VELA_PREVIEW_SETTLE_MINUTES`). To pause a run between takes, say for a profile that needs a quiet Mac, create `build/app-store/previews/PAUSE`: the next take waits until it's deleted, then for the load again. Check the load before a Mac take too.

The script uploads nothing: the previews go to App Store Connect by hand, after review.

### If a Store Build Fails

- **The targets' versions differ:** set `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` to the same in all three targets ([Build Numbers](#build-numbers)).
- **1Password:** unlock it, and check the item's labels match (or set the `VELA_ASC_*` variables). The script says which field or file it couldn't read, never its value.
- **The export waits a long time:** macOS is probably asking for your login keychain password so `codesign` can use the Apple Distribution or installer certificate's key. Enter it and click **Always Allow**.
- **Sending to TestFlight fails:** the upload itself went through. `scripts/testflight.sh` prints App Store Connect's own words for what went wrong; fix it, then run `scripts/testflight.sh --build <n>`. If Apple couldn't process the build, its email says why, and the fix needs a new build number.
- **The archive or export fails on signing:** read `build/store/archive-*.log` or `export-*.log`. "No profiles" or "no devices" means this Mac or an iPhone or iPad isn't registered; an error about the API key means its role isn't Admin, or it was revoked.
- **The upload fails:** read `build/store/upload-*.log`. "The bundle version must be higher" or "Redundant Binary Upload" means App Store Connect already has this build number: bump it ([Build Numbers](#build-numbers)). "No suitable application records were found" means the app record, its bundle id or the platform isn't set up in App Store Connect.

## The GIF key

The [emoji and GIF picker](https://velairc.app/guide/emoji-and-gifs) searches KLIPY with Vela's own key, so GIFs work for everyone without setting anything up. GIF search is in every build and on by default (`gifs.enabled`). KLIPY requires its API to be called from the app itself, so the key is in every copy of Vela (`VelaKLIPYAPIKey` in `Info.plist`) and anyone with the app can read it. It's only kept out of the repository, and no script ever prints it.

- **Where it is:** the 1Password item "Vela - KLIPY - Mac API Credentials" (an API Credential, Personal vault, account `my.1password.com`), in its **credential** field. `VELA_OP_ACCOUNT`, `VELA_KLIPY_VAULT` and `VELA_KLIPY_ITEM` override those; `scripts/lib/klipy.zsh` has the defaults.
- **Release builds:** `scripts/release.sh` checks that it can read the key before building (1Password may ask you then), and so does the preflight's **GIF key** check. To archive, it writes the key to an xcconfig only you can read (`umask 077`, in a private temporary folder) and hands that file to `xcodebuild` with `-xcconfig`, so the key isn't on the command line or in the process list. `-quiet` keeps `xcodebuild` from printing the file's settings, so the key isn't in the output or `build/release/archive.log` either. The file is deleted as soon as the archive is done, or by the script's traps if the build fails or you stop it. The **GIF key** post-build check confirms it's in the app. `--adhoc` builds go on without it; their GIFs tab says GIFs aren't set up.
- **App Store builds:** the iPhone and iPad app and the Mac App Store edition use the same key, from the same item. `scripts/release-store.sh` builds it in the same way, for both archives, and stops before building if it can't read it; `scripts/verify-appstore.sh` checks it's in each export. See [Store Releases](#store-releases).
- **What a good key looks like:** 64 letters and digits. `scripts/lib/klipy.zsh` checks it the same way for `scripts/klipy-key.sh --check`, the preflight and the post-build check, and they say what's wrong (missing, empty, an unexpanded `$(VELA_KLIPY_API_KEY)`, the wrong length or other characters), never the key itself.
- **Local builds (Vela Dev):** `scripts/klipy-key.sh --local` writes the key to `Config/Secrets.xcconfig`, which git ignores and only you can read; `Config/Vela.xcconfig` includes it. `--remove` deletes it.
- **Limits:** KLIPY approved the key for production in November 2026, upgrading the same key in place, so it no longer has testing mode's limit of 100 requests an hour shared by everyone using Vela. Changing the key, such as if it's revoked, needs a new release.
- **KLIPY's Partner Panel:** ads are switched on per key there; keep them off for Vela's key. Vela asks for no ads and couldn't show one anyway.

## Private Cloud Compute

**For now, Private Cloud Compute for long catch-ups is only in development builds (Vela Dev).** Using it needs Apple's `com.apple.developer.private-cloud-compute` entitlement, which Vela doesn't have yet, so in a release every request would fall back to the Mac. `PrivateCloudComputeAvailability` leaves it out of release builds: no `intelligence.privateCloudCompute` in the settings catalog, no switch in **Settings → Intelligence** (compiled out with `#if DEBUG` in `IntelligenceCatchUpSection`), no cloud path for Catch Me Up (`IntelligenceServices`, `FoundationModelSummarizer`), and a description of **Catch Me Up** for Siri and Shortcuts that doesn't mention it (`CatchMeUpIntent`). The **Private Cloud Compute** post-build check fails a release that offers it, or that has the entitlement.

Once Apple grants the entitlement, add it to `Vela/Vela.entitlements`, flip `PrivateCloudComputeAvailability`, drop the `#if DEBUG` around the switch and the intent's description, update the post-build check, and update the website (Apple Intelligence, Siri & Shortcuts, Privacy, the settings reference), the README and the roadmap.

## When the media check fails

The check resolves each sample link in `Packages/VelaKit/Sources/VelaMedia/MediaSites.swift` the way Vela does, and fails a site when what it gets back isn't what the sample expects. The report (also in `build/media-sites/report.txt`) says what went wrong for each link, for example `✗ thumbnail: no thumbnail` or `✗ MP4 copy: HTTP 404`. Look at the failing link in a browser, then:

- **The sample is gone** (the video was deleted, the GIF taken down): pick a new sample that will last, replace it in `MediaSites.swift`, and run `scripts/check-media-sites.sh --site <id>`. Nothing about Vela is broken.
- **The site changed how it works** (a new address format, different page tags, a moved oEmbed endpoint): users are seeing it too. Fix the resolver in `VelaMedia`, with a unit test against a stubbed response, update the entry if the links or domains changed, and regenerate the docs page (see [CONTRIBUTING.md](../CONTRIBUTING.md#adding-or-changing-a-site)). Mention the fix in `CHANGELOG.md`.
- **The site is down or slow right now:** each failing link is already tried three times, a few seconds apart. Run the check again later, or release with `--skip-media-check` if it can't wait.
- **Every site fails:** check your connection. The check needs internet access.
- **Reddit in GitHub Actions:** Reddit refuses GitHub's hosted runners (HTTP 403, or an empty oEmbed answer) while answering people's Macs, so the **Media sites** workflow leaves `reddit-videos` and `reddit-posts` out (`--skip-site`) unless you name them when running it by hand. The release preflight checks them from your Mac.

A site that keeps failing for reasons Vela can't fix is better dropped from `MediaSites.swift` and the recognizers than left broken; say so in the changelog.

## Scroll benchmark

Vela must scroll smoothly on the slowest Macs it supports: 2019–2020 Intel MacBook Pros and iMacs, and an M1 with 8 GB. `scripts/benchmark-scroll.sh` measures scrolling the same way every time, so you can tell whether a change made it cheaper or dearer:

```sh
scripts/benchmark-scroll.sh                      # build, 3 runs per mode, compare with the baseline
scripts/benchmark-scroll.sh --update-baseline    # the same, then record the medians as the new baseline
scripts/benchmark-scroll.sh --modes normal --runs 5 -- --bench-scenarios sweep
scripts/benchmark-scroll.sh --no-build -- --preset classic --set chat.showAvatars=true
```

- **What runs.** An optimized Release build for this Mac's architecture, in `build/benchmark`, with a bundle id of its own (`io.github.r3volution11.Vela.bench`, named **Vela Bench**). It has its own sandbox, settings and Keychain, runs in demo mode and never touches your data or your running Vela. It's a background app (no Dock icon or menu bar), started from its executable rather than with `open`, and unregistered from LaunchServices afterwards.
- **The channel.** About 2,000 lines over five days, generated from a fixed seed (`ScrollBenchmarkContent`): one-liners, long wrapped messages, mentions, IRC formatting, emoji, replies, reactions, joins, parts and quits with a 96-line netsplit, day dividers, photos, animated GIFs (plain files and GIPHY's MP4s), YouTube players and link cards. Previews, pictures, GIFs and thumbnails come from local stand-ins (`ScrollBenchmarkMedia`), so nothing is fetched and every run sees the same thing. The theme is Palenight, in a 1280×800 window on the display with the menu bar.
- **The scrolling.** Synthetic trackpad swipes sent to the window (no accessibility permission needed), in five scenarios:
  - `slow`: short swipes up, with a pause after each, as when reading back;
  - `medium`: steady swipes that glide;
  - `fling`: hard flings up to the top, then down to the bottom;
  - `jump`: to the top and back to the bottom, as the Home and End keys do, three times;
  - `sweep`: exactly 48 points every frame, 24,000 points up and back down. However long a frame takes, the next moves the list the same distance, so the work done depends on Vela, not on how fast the Mac is. `sweep-a11y` does it again with SwiftUI's accessibility on (see below).

  Three more run only when named in `--bench-scenarios`: `resize` and `resize-pauses` move a tile divider (with `--bench-tiles`), and `restyle` switches the message layout by hand, a second a switch, six times at the newest line and six up the channel, and reports each switch's longest stall, its main thread time and instructions.

  A run takes about 100 seconds. **You won't see it or notice it:** the window is on screen and draws as usual, its display link ticking at the display's rate, but it's fully transparent and lets clicks through. Vela Bench is never activated and its window never becomes key, nothing is clicked, and the pointer stays where it is, so you can keep typing in another app. Runs measured this way do the same work as with the window showing (the same rows built, text drawn and instructions per frame, within 3%). To watch a run, pass `-- --bench-window visible`. (An inactive window gets no hover events, so hovering isn't measured; `-- --bench-pointer list` moves your pointer over the list anyway, and the script warns first.) Busy apps make the numbers noisier, so lighter work is better meanwhile. Plug in, and turn off Low Power Mode.
- **The modes.** `normal`, and `lowend`: under `taskpolicy -b`, background priority on the slowest cores, which runs CPU-bound code about 2.9 times slower on an M5 Pro. It stands in for the slowest supported Macs. (`taskpolicy -c background` slows it down too, but by anywhere from 1.6 to 3 times between runs.)
- **Accessibility.** As soon as any accessibility client asks the app anything, SwiftUI builds accessibility for every row it lays out, from then on: VoiceOver, but also window managers, launchers and menu bar tools such as BetterTouchTool, Bartender, Alfred or Raycast. Scrolling then costs more than twice as much (about 2.1 times the instructions per frame in `sweep`, on an M5 Pro, on macOS 26 and 27), and many people have such a tool running. `sweep-a11y` turns it on the way such a tool does: Vela Bench asks for its own window's elements through the Accessibility API, which needs no permission for an app's own windows. (Asking its views directly, as it did until December 2026, isn't enough: SwiftUI waits for a request that comes through AppKit, so those runs measured `sweep-a11y` with accessibility off, unless another app had happened to ask.) Another app can turn it on at any moment, though, so each scenario reports whether it was on (`a11y`), who turned it on and how often another app asked, and the summary leaves out every scenario another app changed and lists them, while the comparison says how many runs each number has. A scenario after `sweep-a11y`, or every one with `-- --bench-accessibility on`, is kept apart as `<name>-a11y`.
- **The numbers**, per scenario:
  - frame intervals while the list moves (p50, p95, p99), frames over 1.5 and 2 times the refresh interval, and hitch time per second (Apple's measure: under 5 ms/s is good, over 10 is bad);
  - CPU time per second, per 1,000 points scrolled and per frame the list moved in, and on Apple silicon instructions per frame. These depend least on the Mac and the display;
  - the main thread's share, and memory (`phys_footprint`, peak and at the end).
- **Results** go to `build/benchmark/results/<date-time>/`: each run's JSON and summary in `runs/`, and `summary.json` with the medians and the spread between runs.

### Budgets

`--check`, which the preflight check uses, fails when a median is over its budget against `benchmarks/scroll-baseline.json`. (Until a baseline is recorded, that file is a placeholder and the check is skipped.) The budgets are in `scripts/lib/benchmark-scroll.py`:

| Number | Scenarios | Fails when it's over | Why |
| --- | --- | --- | --- |
| Instructions per frame | `sweep`, `sweep-a11y` | the baseline + 15% | Between runs it differs by about 2% on a quiet Mac, and by up to 8% while other apps are building. Real regressions are bigger: a body re-evaluated every frame cost 30% more. |
| CPU time per frame | `sweep`, `sweep-a11y`, `normal` mode only | the baseline + 40% + 0.3 ms | The same work runs up to 30% slower when other apps are busy, and under `taskpolicy -b` it swings by a third, so `lowend` only reports it. Macs without instruction counts lean on this one. |
| Peak memory | every run | the baseline + 25% + 25 MB | It varies by a few percent with what's cached when. |

Hitches and frame times are compared and printed too, but never fail the check: they swing by half or more between runs whenever something else on the Mac wakes up. A baseline compares only with runs on the same kind of Mac, display refresh rate, layout and window size; otherwise the check is skipped and says why. To record one, run `scripts/benchmark-scroll.sh --update-baseline` on a quiet Mac, look at the summary, and commit `benchmarks/scroll-baseline.json`. Record a new one whenever a change is meant to cost more, or made scrolling cheaper, and say so in the commit.

### On iPhone and iPad

`scripts/benchmark-scroll-ios.sh` runs the same channel and scenarios on an iPhone or iPad, and compares the medians with `benchmarks/scroll-baseline-ios.json`:

```sh
scripts/benchmark-scroll-ios.sh --device Dradis                    # build, 3 runs, compare with the baseline
scripts/benchmark-scroll-ios.sh --device Dradis --update-baseline  # the same, then record the medians
scripts/benchmark-scroll-ios.sh --sim "iPhone 17" --runs 1         # the Simulator: checks that it works
```

- **What runs.** An optimized Release build with a bundle ID of its own: Vela Dev's, ending `.bench` instead of `.dev` (`io.github.r3volution11.Vela.bench`, named **Vela Bench**). It never touches Vela or Vela Dev, and the script removes it when it's done (`--keep` leaves it). The first build for a device registers the `.bench` bundle ID with your development team, as Xcode does for any new app.
- **The scrolling.** An app can't touch its own screen, so each scenario moves the list's scroll view itself, a little every frame, along the same swipes and glides as on the Mac, with UIKit's normal deceleration. It tells the scroll view a drag began and ended, as UIKit does for a touch, so the list takes the moves as the reader's: scrolled up, it stops following the newest line, as under a finger. (Before 2.5 it didn't, and the list kept pulling itself back, so runs from then measured more work, and the iPhone baseline wants recording again.) SwiftUI lays out, draws and loads what the list shows just as under a finger. There's no `sweep-a11y` (iOS turns accessibility on only for VoiceOver, Switch Control and the like, which each scenario reports), and no instruction counts, which iOS keeps from apps, so the CPU time per frame in `sweep` is the number the check leans on.
- **The device** stays in front for the runs, about 100 seconds each: keep it unlocked, on its charger, with Low Power Mode off, and leave it alone meanwhile.
- **60 Hz.** The runs are at the rate an iPhone app's frames come at unless it asks for more, which is also the rate of the slowest iPhones Vela supports, the iPhone 11 and SE (A13). The A13 runs single-threaded code roughly 1.7 times slower than an iPhone 15 Pro's A17 Pro, so on a 15 Pro a frame's CPU time in `sweep` should stay well under 10 ms of the 16.7 ms a frame has.
- **The Simulator** runs on the Mac's processor, so its numbers say nothing about an iPhone, and the script never compares them with the baseline. Use it to check that the benchmark works.
- **Results** go to `build/benchmark-ios/results/<date-time>/`, as on the Mac. The budgets are the Mac's, and a baseline compares only with runs on the same model of iPhone or iPad.

### Profiling a run

Every scenario is a Points of Interest interval, so a trace shows where each one is. Record the benchmark under Instruments with `xctrace` (Time Profiler, SwiftUI or Animation Hitches), launching the app bundle so xctrace can tell it from your Vela:

```sh
app=build/benchmark/DerivedData/Build/Products/Release/Vela.app
out=~/Library/Containers/io.github.r3volution11.Vela.bench/Data/tmp/profile.json
xcrun xctrace record --template 'Time Profiler' --output build/benchmark/time.trace --no-prompt \
  --launch -- "$app" --demo --scroll-benchmark --bench-output "$out" --bench-scenarios sweep,sweep-a11y
open build/benchmark/time.trace
```

## The adult-domain list

The adult-site filter blocks previews (never links) from domains on a list bundled in `Packages/VelaKit/Sources/VelaMedia/Resources/adult-domains.txt`. Vela doesn't download the list at runtime, so each release ships whatever was last committed. `scripts/update-adult-domains.sh` rebuilds it from [Sinfonietta/hostfiles](https://github.com/Sinfonietta/hostfiles) (MIT), at the latest upstream commit or at the one given with `--ref <sha>`.

- **Read the summary.** It shows which upstream entries were excluded and how many domains were added and removed. Small changes are listed in full.
- **Keep general-purpose sites off the list.** If upstream lists a social network, image host, CDN or other mainstream site, add it to `scripts/adult-domains-exclude.txt` and run the script again. Exclusions match exactly, so specific adult subdomains of a platform (such as one blog) stay listed.
- **Size checks.** The script refuses a list with fewer than 10,000 domains, or one under 70% of the current count. If upstream really did shrink, find out why, then rerun with `--force`.
- **License.** The script stops if the upstream license is no longer MIT. The notice is in the list's header and in `THIRD_PARTY_NOTICES.md`.

## Notes

- **Releases are universal.** They run on Apple silicon and Intel, and need macOS 26 or later.
- **The app is sandboxed and uses the hardened runtime.** Releases are signed with `Vela/Vela.entitlements`; the release script refuses a build without the App Sandbox entitlement. Local builds use `Vela/Vela-Local.entitlements`; see [Entitlements](#entitlements).
- **Notarization happens twice.** The app is notarized and stapled first, so it stays verifiable offline after it's copied out of the disk image. Then the DMG itself is notarized and stapled.
- **Vela updates itself** from 1.1, with Sparkle; see [Updates](#updates). From 2.0, the Mac App Store edition updates through the App Store instead; see [Store Releases](#store-releases).
