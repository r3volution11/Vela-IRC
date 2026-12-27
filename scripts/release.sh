#!/bin/zsh
# Builds a signed, notarized, stapled Vela.dmg ready for a GitHub release, and
# with --publish, publishes it.
#
#   scripts/release.sh --preflight          # only the release checks; builds no release
#   scripts/release.sh --publish            # the whole release: build, check, tag, publish
#   scripts/release.sh --publish --channel beta   # a beta, from next (see below)
#   scripts/release.sh                      # Developer ID sign + notarize + staple
#   scripts/release.sh --skip-notarize      # sign only (for testing the pipeline)
#   scripts/release.sh --adhoc              # no Developer ID at all (local testing)
#
# Channels (docs/RELEASING.md, "Beta Releases"; scripts/lib/release-channels.zsh):
#   stable (the default)  Built from main, tagged v<version>, a GitHub release
#                         marked Latest, and an update-feed item for everyone.
#   beta                  Built from next, tagged v<version>-beta.<N>, a GitHub
#                         pre-release (never Latest), and an update-feed item
#                         in the beta channel ("1.7.0 Beta 2"). <N> is the next
#                         number after the betas of <version> tagged here or
#                         on origin, unless --beta-number gives it. The app
#                         gets VELA_VERSION_LABEL = "Beta <N>" (Info.plist's
#                         VelaVersionLabel); a stable release gets it empty.
#                         The release notes are RELEASE-NOTES.md's section
#                         for the version under way, "## <version> -
#                         Unreleased" (or, if there's none, "## Unreleased"),
#                         and scripts/release-notes-footer-beta.md.
#                         The feed lives on main: --publish commits the item on
#                         top of origin/main in a temporary worktree (your
#                         checkout stays on next), merges that commit into
#                         next, and pushes main, then next.
#
# Before archiving (after the quick certificate checks), it runs the preflight
# checks (scripts/release-preflight.sh): git, version, changelog and release
# notes, CI, the GIF key, the adult-domain list, generated files, the bundled
# Alfred workflow, the package tests, the website, the media sites
# (scripts/check-media-sites.sh) and the scroll benchmark
# (scripts/benchmark-scroll.sh). If one fails, no release is built. Once the DMG is made, notarized and stapled, scripts/verify-release.sh
# checks the app inside it, and a failure there stops the release too. A
# summary of every check ends the output. See docs/RELEASING.md,
# "Release checks", for what each check needs.
#
# With --publish, once every check has passed, it signs Vela.dmg for the
# in-app updater (Sparkle's sign_update, with the EdDSA key read from
# 1Password into a pipe), adds the release to the update feed
# (website/public/appcast.xml) and commits it, tags the commit it built as
# v<version>, pushes the tag to origin, creates the GitHub release with
# Vela.dmg and SHA256SUMS, marked Latest, checks that
# the website's download link (releases/latest/download/Vela.dmg) gives this
# DMG, then pushes the feed's commit to main and waits for velairc.app to
# serve it. The feed goes last, so the updater never offers a release whose download isn't there
# yet. The tag is signed when git has a signing key (user.signingkey or
# tag.gpgSign), and annotated otherwise. The release notes are the short
# notes people read, RELEASE-NOTES.md's section for the version, followed by
# scripts/release-notes-footer.md (whose "Full changelog" link is to the
# detailed CHANGELOG.md as of the tag), written to
# build/release/release-notes.md, unless --notes gives a file; the feed
# shows the same section. Whether gh and the 1Password CLI are ready, the
# update key in 1Password matches Vela/Info.plist, and there are notes is
# checked before anything is built. If a publishing step fails, nothing is
# deleted: it prints the commands left to finish by hand. See
# docs/RELEASING.md, "Publishing" and "Updates".
#
# Options:
#   --channel <channel>  stable (the default) or beta (see Channels above).
#   --beta-number <N>    With --channel beta: which beta of the version this
#                        is, instead of the next one.
#   --preflight          Run only the preflight checks, and build no release.
#   --publish            Publish the release on GitHub once it's built and
#                        checked (see above). Doesn't go with --preflight,
#                        --adhoc, --skip-notarize, --skip-preflight or
#                        --allow-dirty.
#   --notes <file>       With --publish: the release notes, instead of the ones
#                        made from RELEASE-NOTES.md.
#   --skip-notarize      Sign, but don't notarize (for testing the pipeline).
#   --adhoc              No Developer ID at all (local testing). Skips the git,
#                        version and CI checks, the media check and the scroll
#                        benchmark.
#   --allow-dirty        Let uncommitted changes through (for testing).
#   --skip-tests         Don't run the package tests.
#   --skip-ci-check      Don't ask GitHub whether CI passed.
#   --skip-media-check   Don't check the media sites (say, a site is down for an afternoon).
#   --media-check        Check them even with --adhoc, which otherwise skips it.
#   --skip-scroll-benchmark  Don't run the scroll benchmark (it takes about 12
#                        minutes).
#   --scroll-benchmark   Run it even with --adhoc, which otherwise skips it.
#   --skip-preflight     Skip every preflight check. Only for emergencies, and
#                        for dry runs you won't ship.
#
# Requirements (one-time, see docs/RELEASING.md):
#   • A "Developer ID Application" certificate in your login keychain, and an
#     "Apple Development" one, with this Mac registered in the developer
#     account and the account signed in to Xcode: Xcode makes the profiles
#     iCloud sync's entitlements need
#   • Notarization credentials stored as the "vela-notary" profile, from an
#     App Store Connect API team key (recommended) or an app-specific password:
#       xcrun notarytool store-credentials vela-notary --key AuthKey_….p8 --key-id … --issuer …
#       xcrun notarytool store-credentials vela-notary --apple-id … --team-id …
#   • For --publish: the GitHub CLI (gh), signed in (gh auth login)
#   • For --publish: the 1Password CLI (op) and the update signing key in
#     1Password (scripts/sparkle-key.sh --create, once), and Node.js
#   • A real update key in Vela/Info.plist (SUPublicEDKey): a release refuses
#     the placeholder (only --adhoc builds go without)
#   • The GIF key (KLIPY) in 1Password, and the 1Password CLI (op) to read it:
#     scripts/klipy-key.sh --check. It's built into the app through a private
#     xcconfig that's deleted as soon as the archive is done, and never
#     printed (only --adhoc builds go without)
#
# Environment overrides:
#   VELA_TEAM_ID         Apple Developer Team ID (auto-detected from the certificate)
#   VELA_NOTARY_PROFILE  notarytool keychain profile (default: vela-notary)
#   VELA_OP_ACCOUNT, VELA_SPARKLE_VAULT, VELA_SPARKLE_ITEM
#                        Where the update signing key is in 1Password
#                        (default: my.1password.com, Personal,
#                        "Vela - Sparkle - Mac Update Signing Key")
#   VELA_KLIPY_VAULT, VELA_KLIPY_ITEM
#                        Where the GIF key is in 1Password (default:
#                        Personal, "Vela - KLIPY - Mac API Credentials")
#
# The app carries the Alfred workflow (Vela/Integrations/Vela.alfredworkflow,
# which the preflight checks against integrations/alfred-workflow.json); the
# workflow's own repository publishes its releases, so a Vela release has
# just the DMG.
#
# Output: build/release/Vela.dmg (+ SHA256SUMS),
# and with --publish (without --notes) build/release/release-notes.md, plus
# build/release/appcast-notes.md (the feed's release notes) and a commit of
# website/public/appcast.xml (a beta: on main, merged into next)
set -euo pipefail
invoked_from=$PWD
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/release-channels.zsh
source scripts/lib/release-notes.zsh
source scripts/lib/sparkle.zsh
source scripts/lib/klipy.zsh

channel=stable
beta_number=""
notarize=1
adhoc=0
preflight_only=0
skip_preflight=0
allow_dirty=0
publish=0
notes_file=""
preflight_options=()
unpublishable=()
while (( $# )); do
  case "$1" in
    --skip-notarize) notarize=0; unpublishable+=("$1") ;;
    --adhoc) adhoc=1; notarize=0; unpublishable+=("$1") ;;
    --preflight) preflight_only=1; unpublishable+=("$1") ;;
    --skip-preflight) skip_preflight=1; unpublishable+=("$1") ;;
    --allow-dirty) allow_dirty=1; preflight_options+=("$1"); unpublishable+=("$1") ;;
    --publish) publish=1 ;;
    --notes)
      [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "--notes needs a file."; exit 2; }
      notes_file="$2"; shift ;;
    --channel)
      [[ $# -ge 2 ]] && release_channel_is_valid "$2" || { print -u2 -r -- "--channel needs stable or beta."; exit 2; }
      channel="$2"; shift ;;
    --beta-number)
      [[ $# -ge 2 && "$2" =~ '^[1-9][0-9]*$' ]] || { print -u2 -r -- "--beta-number needs a whole number above 0."; exit 2; }
      beta_number="$2"; shift ;;
    --skip-tests|--skip-ci-check|--skip-media-check|--media-check|--skip-scroll-benchmark|--scroll-benchmark) preflight_options+=("$1") ;;
    *) print -u2 -r -- "Unknown option: $1"; exit 2 ;;
  esac
  shift
done
if (( preflight_only && skip_preflight )); then
  echo "--preflight and --skip-preflight don't go together." >&2
  exit 2
fi
# Only a notarized build that passed every check is published.
if (( publish && ${#unpublishable} )); then
  print -u2 -r -- "--publish doesn't go with ${(j:, :)${(@u)unpublishable}}: only a notarized build that passed every check can be published."
  exit 2
fi
if [[ -n "$notes_file" ]] && (( ! publish )); then
  print -u2 -r -- "--notes goes with --publish."
  exit 2
fi
if [[ -n "$beta_number" && $channel != beta ]]; then
  print -u2 -r -- "--beta-number goes with --channel beta."
  exit 2
fi
# An ad hoc build is for trying things on this Mac, not for shipping: the
# preflight skips the git, version, CI and media checks and the scroll benchmark.
if (( adhoc )); then
  preflight_options+=(--adhoc)
fi

profile="${VELA_NOTARY_PROFILE:-vela-notary}"
out="build/release"
project=Vela.xcodeproj/project.pbxproj
version=$(vela_setting "$project" Release MARKETING_VERSION) || version=""
build_number=$(vela_setting "$project" Release CURRENT_PROJECT_VERSION) || build_number=""
fail() { print -P "%F{red}error:%f $1" >&2; exit 1; }
[[ -n "$version" && -n "$build_number" ]] \
  || fail "Couldn't read MARKETING_VERSION and CURRENT_PROJECT_VERSION of the Vela target's Release configuration in $project."

# Publishing (--publish). The website's Download button links to
# releases/latest/download/Vela.dmg on this repository.
github_repo=r3volution11/Vela-IRC
remote=origin
# The channel (lib/release-channels.zsh): a beta's number is the next one
# after the betas of this version tagged here or on origin, unless given.
beta_number_note=""
if [[ $channel == beta && -z "$beta_number" ]]; then
  beta_number=$(next_beta_number "$version" "$remote") \
    || fail "Couldn't ask $remote which betas of $version are tagged, to number this one. Check your connection, or give the number with --beta-number <N>."
  beta_number_note=" (the next one; --beta-number gives another)"
fi
branch=$(release_branch "$channel")
tag=$(release_tag "$version" "$channel" "$beta_number")
# "Beta 2" for a beta, built into the app as VELA_VERSION_LABEL; empty for a
# stable release.
version_label=$(release_label "$channel" "$beta_number")
display_version=$(release_display_version "$version" "$channel" "$beta_number")
release_title="Vela $display_version"
notes_footer=scripts/release-notes-footer.md
[[ $channel == beta ]] && notes_footer=scripts/release-notes-footer-beta.md
release_notes=""
# This release's short notes, from RELEASE-NOTES.md (lib/release-notes.zsh):
# a stable release's are its version's section; a beta's, the version's
# section under way, "## <version> - Unreleased" or else "## Unreleased":
# everything since the last stable release. notes_heading names it.
notes_heading=$version
if [[ $channel == beta ]]; then
  notes_heading=$(release_notes_upcoming "$version" || true)
fi
this_release_notes() {
  if [[ $channel == beta ]]; then
    release_notes_upcoming_section "$version"
  else
    release_notes_section "$version"
  fi
}
built_commit=""
# The in-app updater's feed, and where Xcode puts Sparkle's tools.
appcast=website/public/appcast.xml
appcast_notes=""
derived_data=build/DerivedData-release

# Every check's result, for the summary printed once, when the script ends
# (however it ends) or just before it stops on a failed check.
results=$(mktemp -t vela-release-checks)
show_summary() {
  [[ -f "$results" ]] || return 0
  print_check_summary "$results"
  rm -f "$results"
  if (( skip_preflight )); then
    print -P "%F{red}%B    This run skipped every preflight check (--skip-preflight).%b%f"
  fi
}
trap show_summary EXIT

step "Vela $display_version ($build_number)"
if [[ $channel == beta ]]; then
  print "    channel:  beta, from $branch: tag $tag$beta_number_note, a GitHub pre-release"
  preflight_options+=(--channel beta --beta-number "$beta_number")
fi
# The commands to run again, for this channel.
channel_option=""
[[ $channel == beta ]] && channel_option=" --channel beta"
publish_command="scripts/release.sh --publish$channel_option"

if (( preflight_only )); then
  if scripts/release-preflight.sh "${preflight_options[@]}" --results "$results"; then
    show_summary
    print
    if (( adhoc )); then
      print -P "%F{green}✓ The checks for an ad hoc build passed (git, version and CI aren't checked for one).%f"
    else
      print -P "%F{green}✓ Ready to release Vela $display_version ($build_number): run $publish_command.%f"
    fi
    exit 0
  fi
  show_summary
  print
  print -P "%F{red}✗ Not ready to release Vela $display_version ($build_number). Fix the failed checks, then run scripts/release.sh --preflight$channel_option again.%f"
  exit 1
fi

if (( skip_preflight || adhoc || allow_dirty )) && [[ -n "$(git status --porcelain)" ]]; then
  print -P "%F{yellow}warning:%f the working tree has uncommitted changes"
fi

# ---------------------------------------------------------------- update key
# Installed copies of Vela only accept updates signed with the key whose
# public half is in Vela/Info.plist, so a release can't ship the placeholder.
public_key=$(sparkle_public_key)
if ! sparkle_key_is_valid "$public_key"; then
  if (( adhoc )); then
    print -P "    %F{yellow}note:%f $sparkle_info_plist has no update key yet, so this build's updater is off."
  else
    fail "$sparkle_info_plist has no update key yet (SUPublicEDKey is ${public_key:-missing}). Create it once with scripts/sparkle-key.sh --create and paste the public key it prints (docs/RELEASING.md, \"The update signing key\")."
  fi
fi

# ---------------------------------------------------------------- GIF key
# GIF search's KLIPY key comes from 1Password (lib/klipy.zsh) and is built
# into the app. A release can't ship without it, so 1Password is asked now,
# not after the long build (the preflight's GIF key check asks too, and
# covers --preflight). Ad hoc builds go on without it: their GIFs tab says
# GIFs aren't set up.
klipy_ready=0
if command -v op >/dev/null && scripts/klipy-key.sh --check >/dev/null 2>&1; then
  klipy_ready=1
elif (( adhoc )); then
  print -P "    %F{yellow}note:%f the KLIPY key couldn't be read from 1Password, so this build has no GIF search."
else
  fail "The KLIPY key (GIF search) couldn't be read from 1Password. Unlock 1Password, check that scripts/klipy-key.sh --check passes, and run this again (docs/RELEASING.md, \"The GIF key\")."
fi

# ---------------------------------------------------------------- signing setup
if (( adhoc )); then
  identity="-"
  team=""
else
  identity_line=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 || true)
  [[ -n "$identity_line" ]] || fail "No \"Developer ID Application\" certificate found. See docs/RELEASING.md, or use --adhoc."
  identity=$(echo "$identity_line" | sed -E 's/.*"(.*)"/\1/')
  team="${VELA_TEAM_ID:-$(echo "$identity" | sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p')}"
  [[ -n "$team" ]] || fail "Couldn't determine the Team ID; set VELA_TEAM_ID."
  security find-identity -v -p codesigning | grep -q '"Apple Development: ' \
    || fail "No \"Apple Development\" certificate found. The archive is signed with it so Xcode can make the provisioning profiles iCloud sync needs: create one in Xcode → Settings → Accounts → Manage Certificates. See docs/RELEASING.md."
  print "    identity: $identity"
  print "    team:     $team"
  if (( notarize )); then
    xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 \
      || fail "Notarization profile \"$profile\" not found. Store one with an App Store Connect API team key: xcrun notarytool store-credentials $profile --key <AuthKey_….p8> --key-id <key id> --issuer <issuer id> (or --apple-id <email> --team-id $team with an app-specific password). See docs/RELEASING.md."
  fi
fi

# ---------------------------------------------------------------- publishing setup
# What --publish needs is checked now, before the long build: gh, signed in,
# and the release notes.
if (( publish )); then
  command -v gh >/dev/null \
    || fail "--publish needs the GitHub CLI (gh): brew install gh, then gh auth login."
  gh auth status --hostname github.com >/dev/null 2>&1 \
    || fail "--publish needs gh signed in to GitHub: run gh auth login."
  # The notes: this_release_notes (above), or a file given with --notes.
  if [[ -n "$notes_file" ]]; then
    [[ "$notes_file" == /* ]] || notes_file="$invoked_from/$notes_file"
    notes_file=${notes_file:a}
    [[ -f "$notes_file" && -s "$notes_file" ]] || fail "The release notes file $notes_file is missing or empty."
    notes_from="given with --notes"
  else
    release_notes=$(this_release_notes)
    if ! print -r -- "$release_notes" | release_notes_has_entries; then
      if [[ $channel == beta && -z "$notes_heading" ]]; then
        fail "$release_notes_file has no \"## $version - Unreleased\" or \"## Unreleased\" section to make the beta's release notes from. Write what's new since the last stable release under \"## $version - Unreleased\" at the top, in short (docs/RELEASING.md, \"Beta Releases\"), or give the notes with --notes <file>."
      elif [[ $channel == beta ]]; then
        fail "$release_notes_file's \"## $notes_heading\" section has no entries to make the beta's release notes from. Write what's new since the last stable release there, in short (docs/RELEASING.md, \"Beta Releases\"), or give the notes with --notes <file>."
      fi
      fail "$release_notes_file has no \"## $version\" section with entries to make the release notes from. Write it (docs/RELEASING.md, \"Before each release\"), or give the notes with --notes <file>."
    fi
    [[ -s "$notes_footer" ]] \
      || fail "$notes_footer, the end of the release notes, is missing. Restore it from git, or give the notes with --notes <file>."
    notes_file="$out/release-notes.md"
    notes_from="$release_notes_file's \"## $notes_heading\" section and $notes_footer, written when the build starts"
  fi
  # The update: the key in 1Password must be the one Vela/Info.plist trusts
  # (1Password asks now, not after the long build), and the feed must take
  # this build.
  command -v op >/dev/null \
    || fail "--publish needs the 1Password CLI (op) to sign the update: brew install 1password-cli, then turn on 1Password → Settings → Developer → Integrate with 1Password CLI."
  command -v node >/dev/null \
    || fail "--publish needs Node.js to add the release to the update feed (the website needs it too)."
  scripts/sparkle-key.sh --check >/dev/null \
    || fail "The update signing key in 1Password isn't ready (see above). docs/RELEASING.md, \"The update signing key\"."
  # The feed is main's: the checkout's for a stable release, built on main;
  # origin/main's for a beta, built on next (the preflight checks that next's
  # copy is the same, and the feed is fetched again when the item is added).
  appcast_to_check=$appcast
  feed_where=""
  if [[ $channel == beta ]]; then
    feed_where=" on $remote/main"
    appcast_to_check=$(mktemp -t vela-appcast-main)
    { git fetch --quiet "$remote" main && git show "refs/remotes/$remote/main:$appcast" > "$appcast_to_check"; } \
      || fail "Couldn't read $appcast from $remote/main, where a beta's feed item goes. Check your connection and that git fetch $remote main works."
  fi
  node website/scripts/appcast.mjs check "$appcast_to_check" \
    || fail "$appcast$feed_where has problems (above). Fix them first (docs/RELEASING.md, \"Updates\")."
  appcast_identity=(--version "$version" --build "$build_number")
  [[ $channel == beta ]] && appcast_identity+=(--channel beta --number "$beta_number")
  node website/scripts/appcast.mjs can-add "$appcast_to_check" "${appcast_identity[@]}" \
    || fail "$appcast$feed_where doesn't take $display_version ($build_number) (above). If the build is already in it, bump CURRENT_PROJECT_VERSION."
  [[ $channel == beta ]] && rm -f "$appcast_to_check"
  # The feed shows the same short notes (or, without them, the --notes file).
  appcast_notes=$(this_release_notes)
  if ! print -r -- "$appcast_notes" | release_notes_has_entries; then
    [[ -f "$notes_file" ]] || fail "$release_notes_file has no \"## ${notes_heading:-$version - Unreleased}\" section with notes for the update feed's release notes."
    appcast_notes=$(<"$notes_file")
  fi
  if [[ $channel == beta ]]; then
    print "    update:   signed with \"$sparkle_item\" ($sparkle_vault, $sparkle_op_account); feed $appcast on $remote/main, in the beta channel"
  else
    print "    update:   signed with \"$sparkle_item\" ($sparkle_vault, $sparkle_op_account); feed $appcast"
  fi
  # A signed tag when git has a signing key (as with 1Password's SSH signing),
  # an annotated one otherwise.
  if [[ -n "$(git config --get user.signingkey || true)" || "$(git config --bool --get tag.gpgSign || true)" == true ]]; then
    tag_flag=-s
    tag_kind="signed"
    print "    tag:      $tag, signed"
  else
    tag_flag=-a
    tag_kind="annotated, not signed"
    print "    tag:      $tag, annotated, not signed (git has no signing key)"
  fi
  if [[ $channel == beta ]]; then
    print "    publish:  github.com/$github_repo, a pre-release, never Latest (the Download button keeps the stable release)"
  else
    print "    publish:  github.com/$github_repo, marked Latest"
  fi
  print "    notes:    $notes_file ($notes_from)"
fi

# The disk image's tools (dmgbuild, scripts/make-dmg.sh), set up now so a
# missing Python stops the release before the long build, not after it.
if (( ! preflight_only )); then
  scripts/make-dmg.sh --prepare \
    || fail "Couldn't set up the disk image tools (scripts/make-dmg.sh --prepare); see its message above."
fi

# ---------------------------------------------------------------- preflight
# Git, version and changelog, CI, the adult-domain list, generated files, the
# bundled Alfred workflow, the tests, the website, the media sites and the
# scroll benchmark (docs/RELEASING.md, "Release checks").
if (( publish )); then
  built_commit=$(git rev-parse HEAD)
fi
if (( skip_preflight )); then
  print
  print -P "%F{red}%B!!! --skip-preflight: NONE of the release checks run. !!!%b%f"
  print -P "%F{red}    Nothing checks the branch, a clean and pushed tree, the version, the changelog, CI,%f"
  print -P "%F{red}    the adult-domain list, the generated files, the tests, the website, the media sites%f"
  print -P "%F{red}    or the scroll benchmark.%f"
  print -P "%F{red}    Use it only in an emergency or for a build you won't ship. After an emergency release,%f"
  print -P "%F{red}    run scripts/release.sh --preflight as soon as you can.%f"
  print
  RELEASE_CHECKS_RESULTS="$results"
  check_section "Preflight"
  check_skip "Every preflight check" "--skip-preflight"
elif ! scripts/release-preflight.sh "${preflight_options[@]}" --results "$results"; then
  show_summary
  print
  fail "The preflight checks failed, so no release was built. Fix what the summary lists, then run scripts/release.sh again (docs/RELEASING.md, \"Release checks\")."
fi
# --publish tags the commit that was built, so the checkout must still be the
# commit the preflight checked, with nothing changed.
if (( publish )) && [[ "$(git rev-parse HEAD)" != "$built_commit" || -n "$(git status --porcelain --untracked-files=all)" ]]; then
  show_summary
  print
  fail "The checkout changed while the preflight checks ran (they checked ${built_commit[1,7]}), so nothing was built or published. Run $publish_command again."
fi

rm -rf "$out"
mkdir -p "$out"

# The release notes for --publish: RELEASE-NOTES.md's section for this
# version, with its relative links (such as ROADMAP.md) pointing at the files
# on GitHub as of the tag, then the standard footer, whose "Full changelog"
# (blob/main/CHANGELOG.md) is the detailed changelog as of the tag too.
# Written now, so they can be read while the release builds.
if (( publish )) && [[ -n "$release_notes" ]]; then
  step "Writing the release notes"
  {
    print -r -- "$release_notes" \
      | sed -E "s|\]\(([^):/#[:space:]][^):[:space:]]*)\)|](https://github.com/$github_repo/blob/$tag/\1)|g"
    print
    sed "s|/$github_repo/blob/main/CHANGELOG.md|/$github_repo/blob/$tag/CHANGELOG.md|g" "$notes_footer"
  } > "$notes_file"
  print "    $notes_file"
fi

# ---------------------------------------------------------------- archive
step "Archiving (Release, universal)"
sign_settings=(CODE_SIGN_IDENTITY="$identity")
provisioning=()
if (( ! adhoc )); then
  # Vela/Vela.entitlements, not the local builds' Vela-Local.entitlements:
  # Developer ID signs Sparkle too, so library validation stays on. It's
  # VELA_ENTITLEMENTS (Config/Vela.xcconfig), which only the app target uses:
  # CODE_SIGN_ENTITLEMENTS on the command line would apply to every package
  # target too, which have no such file.
  #
  # Its iCloud container and keychain group (iCloud sync) need a
  # provisioning profile, which Xcode makes and keeps up to date: the
  # archive is signed automatically for development (Xcode's "Mac Team
  # Provisioning Profile", for this Mac), and the export below re-signs it
  # with Developer ID and Xcode's "Mac Team Direct Provisioning Profile".
  # Both need this Mac registered in the developer account and the account
  # signed in to Xcode (docs/RELEASING.md).
  sign_settings=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$team" CODE_SIGN_IDENTITY="Apple Development" VELA_ENTITLEMENTS=Vela/Vela.entitlements)
  provisioning=(-allowProvisioningUpdates)
fi
# The build's private settings go to xcodebuild in an xcconfig only you can
# read, in a private temporary folder, not on the command line:
#   • VELA_VERSION_LABEL, the label Info.plist's VelaVersionLabel shows after
#     the version: "Beta 2" for a beta, empty for a stable release;
#   • the KLIPY key, in its own file that release.xcconfig includes, so it
#     stays out of the process list. -quiet keeps it out of the output and
#     archive.log: without it, xcodebuild prints every setting an -xcconfig
#     file sets.
# The folder is deleted as soon as the archive is done, and by the traps if
# the build fails or is interrupted first.
xcconfig_dir=""
remove_release_xcconfig() {
  [[ -n "$xcconfig_dir" ]] && rm -rf "$xcconfig_dir"
  xcconfig_dir=""
}
trap 'remove_release_xcconfig; show_summary' EXIT
trap 'remove_release_xcconfig; exit 130' INT
trap 'remove_release_xcconfig; exit 143' TERM HUP
xcconfig_dir=$(umask 077; mktemp -d -t vela-release)
(
  umask 077
  {
    print -r -- "// scripts/release.sh: Vela $display_version, deleted once the archive is done."
    print -r -- "VELA_VERSION_LABEL = $version_label"
  } > "$xcconfig_dir/release.xcconfig"
)
if (( klipy_ready )); then
  klipy_write_xcconfig "$xcconfig_dir/klipy.xcconfig" \
    || fail "Couldn't read the KLIPY key from 1Password. Unlock 1Password, check that scripts/klipy-key.sh --check passes, and run this again."
  print -r -- '#include "klipy.xcconfig"' >> "$xcconfig_dir/release.xcconfig"
fi
print "    version label: ${version_label:-none (a stable release)}"
xcodebuild archive \
  -project Vela.xcodeproj \
  -scheme Vela \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$out/Vela.xcarchive" \
  -derivedDataPath "$derived_data" \
  -xcconfig "$xcconfig_dir/release.xcconfig" \
  ONLY_ACTIVE_ARCH=NO \
  "${sign_settings[@]}" \
  "${provisioning[@]}" \
  -quiet 2>&1 | tee "$out/archive.log" | grep -vE "CoreSimulator|appintentsmetadataprocessor" || true
remove_release_xcconfig
trap show_summary EXIT
trap - INT TERM HUP
# The App Intents metadata processor's lines are kept out of the way above but
# stay in archive.log; the post-build checks look at what it wrote.
[[ -d "$out/Vela.xcarchive/Products/Applications/Vela.app" ]] || fail "Archive failed."

app="$out/Vela.app"
if (( adhoc )); then
  cp -R "$out/Vela.xcarchive/Products/Applications/Vela.app" "$app"
else
  step "Exporting with Developer ID"
  cat > "$out/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive \
    -archivePath "$out/Vela.xcarchive" \
    -exportOptionsPlist "$out/ExportOptions.plist" \
    -exportPath "$out/export" \
    -allowProvisioningUpdates \
    -quiet
  cp -R "$out/export/Vela.app" "$app"
fi

step "Verifying the app signature"
codesign --verify --deep --strict --verbose=2 "$app"
lipo -archs "$app/Contents/MacOS/Vela" | sed 's/^/    architectures: /'
codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert xml1 -o - - 2>/dev/null \
  | grep -q "com.apple.security.app-sandbox" && print "    sandbox: on" || fail "App sandbox entitlement missing."

notarize_file() {
  local file="$1"
  step "Notarizing $(basename "$file") (this can take a few minutes)"
  local result
  result=$(xcrun notarytool submit "$file" --keychain-profile "$profile" --wait --output-format json)
  local submission_status submission_id
  submission_status=$(echo "$result" | plutil -extract status raw - 2>/dev/null || echo "unknown")
  submission_id=$(echo "$result" | plutil -extract id raw - 2>/dev/null || echo "")
  print "    status: $submission_status"
  if [[ "$submission_status" != "Accepted" ]]; then
    [[ -n "$submission_id" ]] && xcrun notarytool log "$submission_id" --keychain-profile "$profile" >&2
    fail "Notarization of $(basename "$file") was not accepted."
  fi
}

if (( notarize )); then
  # Notarize and staple the app itself, so it stays verifiable offline after
  # it's copied out of the disk image.
  ditto -c -k --keepParent "$app" "$out/Vela-notarize.zip"
  notarize_file "$out/Vela-notarize.zip"
  xcrun stapler staple "$app"
  rm -f "$out/Vela-notarize.zip"
fi

# ---------------------------------------------------------------- disk image
step "Creating the disk image"
# Vela.app and an Applications shortcut, in a window drawn like the website's
# dark mode (scripts/make-dmg.sh, scripts/dmg/). Every release is Vela.dmg, the
# name the website's Download button links to. The mounted disk is "Vela", with
# the major version from 2 on ("Vela 2"), like the app names of Bartender 5 or
# Alfred 5: a new number marks a major release.
major=${version%%.*}
volume_name="Vela"
if [[ "$major" == <-> ]] && (( major >= 2 )); then
  volume_name="Vela $major"
fi
scripts/make-dmg.sh "$app" "$out/Vela.dmg" "$volume_name"
if (( ! adhoc )); then
  codesign --sign "$identity" --timestamp "$out/Vela.dmg"
fi

if (( notarize )); then
  notarize_file "$out/Vela.dmg"
  xcrun stapler staple "$out/Vela.dmg"
  step "Gatekeeper assessment"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$out/Vela.dmg"
  spctl --assess --type execute --verbose=2 "$app"
fi

# ---------------------------------------------------------------- post-build checks
# The app inside the DMG, as users get it: identity, version and its label,
# architectures, sandbox, signature, notarization (docs/RELEASING.md,
# "Release checks").
verify_options=(--version "$version" --build "$build_number" --channel "$channel" --results "$results")
if [[ $channel == beta ]]; then
  verify_options+=(--beta-number "$beta_number")
fi
if (( adhoc )); then
  verify_options+=(--adhoc)
elif (( ! notarize )); then
  verify_options+=(--skip-notarize)
fi
if [[ -n "$team" ]]; then
  verify_options+=(--team "$team")
fi
if ! scripts/verify-release.sh "$out/Vela.dmg" "${verify_options[@]}"; then
  show_summary
  print
  fail "$out/Vela.dmg failed the post-build checks, so SHA256SUMS wasn't written. Fix what the summary lists, then build again."
fi

(cd "$out" && shasum -a 256 Vela.dmg > SHA256SUMS)
step "Done"
print "    $out/Vela.dmg"
sed 's/^/    /' "$out/SHA256SUMS"

# ---------------------------------------------------------------- publish
# With --publish: tag the commit that was built, push the tag, create the
# GitHub release (stable: marked Latest; beta: a pre-release, never Latest),
# check its download, then push the update feed (docs/RELEASING.md,
# "Publishing" and "Beta Releases"). If a step fails, nothing is deleted:
# the summary is followed by the commands left to finish by hand.
(( publish )) || exit 0

if grep -q '^FAIL' "$results"; then
  show_summary
  print
  fail "A check failed, so Vela $display_version wasn't published."
fi

release_url="https://github.com/$github_repo/releases/tag/$tag"
latest_url="https://github.com/$github_repo/releases/latest/download/Vela.dmg"
expected_location="https://github.com/$github_repo/releases/download/$tag/Vela.dmg"
expected_sha=$(awk '$2 == "Vela.dmg" || $2 == "*Vela.dmg" { print $1 }' "$out/SHA256SUMS")
assets=("$out/Vela.dmg" "$out/SHA256SUMS")
# A stable release is Latest, so the Download button (releases/latest) gives
# it, and its download is checked there. A beta is a pre-release, never
# Latest: the Download button keeps the stable release, and the beta's
# download is checked at its own URL. A beta's feed commit is on main and
# merged into next, so pushing next is one more step.
if [[ $channel == beta ]]; then
  release_flags=(--prerelease --latest=false)
  release_kind="a pre-release, never Latest"
  download_url=$expected_location
  publish_steps=(sign appcast tag push release link checksum feed next served)
else
  release_flags=(--latest)
  release_kind="marked Latest"
  download_url=$latest_url
  publish_steps=(sign appcast tag push release link checksum feed served)
fi
typeset -A publish_check=(
  sign "Update signature"
  appcast "Update feed item"
  tag "Tag $tag"
  push "Push $tag"
  release "GitHub release"
  link "Download link"
  checksum "Download checksum"
  feed "Push the update feed"
  next "Push $branch"
  served "Update feed online"
)
[[ $channel == beta ]] && publish_check[link]="Pre-release"
appcast_message="Appcast: Vela $display_version"
merge_message="Merge the appcast for Vela $display_version from main"
# The stable release the Download button keeps giving while a beta is out.
latest_stable=$(git describe --tags --abbrev=0 --match 'v[0-9]*' --exclude 'v*-*' --exclude "$tag" "$built_commit" 2>/dev/null || true)
# For the update: Sparkle's tools (as Package.resolved pins them, from the
# archive's packages), the app's minimum macOS, and the feed's release notes
# (appcast.mjs points their relative links at the files as of the tag).
sparkle_tools=$(sparkle_bin "$derived_data" || true)
minimum_system=$(plutil -extract LSMinimumSystemVersion raw -o - "$app/Contents/Info.plist" 2>/dev/null || true)
appcast_notes_file="$out/appcast-notes.md"
print -r -- "$appcast_notes" > "$appcast_notes_file"
signature=""
dmg_length=$(stat -f %z "$out/Vela.dmg")
appcast_commit=""
next_commit=""
feed_url="$sparkle_feed_url"


# skip_after <step> <why>: SKIP lines for the publishing steps after <step>.
skip_after() {
  local -i i=${publish_steps[(i)$1]}
  local name
  for name in "${(@)publish_steps[i+1,-1]}"; do
    check_skip "$publish_check[$name]" "$2"
  done
}

# finish_by_hand <step> <what happened>: prints the summary, what happened,
# and the commands left to finish by hand from <step> on, then stops.
# <step> is a publishing step; finish-release for a release gh made but
# didn't finish; or merge for a beta whose feed commit is made on top of
# main but isn't merged into next yet.
finish_by_hand() {
  local first=$1 what=$2
  local -a commands=("cd ${(q-)PWD}")
  local signature_argument=${signature:-'"$signature"'}
  local add_options="${(j: :)${(@q-)appcast_identity}} --minimum-system ${minimum_system:-26.0} --length $dmg_length --signature $signature_argument --notes-file $appcast_notes_file"
  if [[ $first == merge ]]; then
    commands+=(
      "git merge --no-edit -m ${(q-)merge_message} $appcast_commit"
      "git worktree remove --force ${(q-)feed_worktree}"
    )
    first=tag
  fi
  case $first in
    sign)
      commands+=("signature=\$(op --account ${(q-)sparkle_op_account} read --no-newline ${(q-)$(sparkle_secret_reference)} | ${(q-)${sparkle_tools:-<Sparkle tools>}}/sign_update --ed-key-file - -p $out/Vela.dmg)") ;&
    appcast)
      if [[ $channel == beta ]]; then
        # The item goes on main, in a temporary worktree, and into next.
        commands+=(
          "git fetch $remote main"
          "worktree=\$(mktemp -d -t vela-release-main)/main"
          "git worktree add --detach \"\$worktree\" $remote/main"
          "node website/scripts/appcast.mjs add \"\$worktree/$appcast\" $add_options"
          "git -C \"\$worktree\" commit -m ${(q-)appcast_message} -- $appcast"
          "appcast_commit=\$(git -C \"\$worktree\" rev-parse HEAD)"
          "git merge --no-edit -m ${(q-)merge_message} \"\$appcast_commit\""
          "git worktree remove \"\$worktree\""
        )
      else
        commands+=(
          "git checkout -- $appcast"
          "node website/scripts/appcast.mjs add $appcast $add_options"
          "git commit -m ${(q-)appcast_message} -- $appcast"
        )
      fi ;&
    tag)
      commands+=("git tag $tag_flag -m ${(q-)release_title} $tag $built_commit") ;&
    push)
      commands+=("git push $remote refs/tags/$tag") ;&
    release)
      commands+=("gh release create $tag ${(j: :)${(@q-)assets}} --repo $github_repo --verify-tag --title ${(q-)release_title} --notes-file ${(q-)notes_file} ${release_flags[*]}") ;;
    finish-release)
      commands+=(
        "gh release upload $tag ${(j: :)${(@q-)assets}} --repo $github_repo --clobber"
        "gh release edit $tag --repo $github_repo --draft=false ${release_flags[*]}"
      ) ;;
    link)
      commands+=("gh release edit $tag --repo $github_repo ${release_flags[*]}")
      if [[ $channel == beta && -n "$latest_stable" ]]; then
        commands+=("gh release edit $latest_stable --repo $github_repo --latest")
      fi ;;
  esac
  local download_checks=0
  if [[ $first != (feed|next|served) ]]; then
    download_checks=1
    commands+=("curl -sS -o /dev/null -w '%{redirect_url}\n' $latest_url")
    if [[ $channel == beta ]]; then
      commands+=("gh release view $tag --repo $github_repo --json isPrerelease --jq .isPrerelease")
    fi
    commands+=("curl -sSL $download_url | shasum -a 256")
  fi
  # The feed goes last, once the download works. A beta's goes to main, and
  # then next gets the merge.
  case $first in
    served) ;;
    next)
      commands+=("git push $remote ${next_commit:-$branch}:refs/heads/$branch") ;;
    *)
      if [[ $channel == beta ]]; then
        commands+=(
          "git push $remote ${appcast_commit:-\"\$appcast_commit\"}:refs/heads/main"
          "git push $remote ${next_commit:-$branch}:refs/heads/$branch"
        )
      else
        commands+=("git push $remote HEAD:refs/heads/main")
      fi ;;
  esac
  commands+=("curl -fsSL '$feed_url?release=$build_number' | grep -c '<sparkle:version>$build_number</sparkle:version>'")
  show_summary
  print
  step "Finish by hand"
  print -r -- "    $what Nothing was deleted. To finish, run:"
  print
  print -rl -- "      "${^commands}
  print
  if (( download_checks )); then
    if [[ $channel == beta ]]; then
      local stable_download="the newest stable release's Vela.dmg"
      [[ -n "$latest_stable" ]] && stable_download="releases/download/$latest_stable/Vela.dmg"
      print -r -- "    The first curl should print $stable_download, never this beta's;"
      print -r -- "    gh should print true, and the second curl $expected_sha  - (Vela.dmg's line in $out/SHA256SUMS)."
    else
      print -r -- "    The first curl should print $expected_location,"
      print -r -- "    and the second $expected_sha  - (Vela.dmg's line in $out/SHA256SUMS)."
    fi
  fi
  if [[ $first == checksum ]]; then
    print -r -- "    If the second still differs, upload this DMG again:"
    print -r -- "      gh release upload $tag $out/Vela.dmg --repo $github_repo --clobber"
  fi
  print -r -- "    Push the feed's commit only once the download works. The last curl prints 1 once velairc.app"
  print -r -- "    serves the feed with this release (the Deploy Website workflow takes a few minutes: gh run watch)."
  exit 1
}

RELEASE_CHECKS_RESULTS="$results"
check_section "Publish"

# The update's EdDSA signature: the private key goes from 1Password to
# sign_update through a pipe, and the signature is checked against the
# public key in the app that was built, as Sparkle will check it.
print "    Signing Vela.dmg for the updater (1Password asks to read the key)…"
if [[ -z "$sparkle_tools" ]]; then
  check_fail "$publish_check[sign]" "Sparkle's sign_update isn't in $derived_data/SourcePackages/artifacts" \
    "Resolve the packages (xcodebuild -resolvePackageDependencies -project Vela.xcodeproj -derivedDataPath $derived_data), then finish by hand (below)."
  skip_after sign "the update isn't signed"
  finish_by_hand sign "Vela.dmg isn't signed for the updater, so nothing was tagged or published."
fi
app_key=$(sparkle_public_key "$app/Contents/Info.plist")
signature=$(sparkle_read_private_key | "$sparkle_tools/sign_update" --ed-key-file - -p "$out/Vela.dmg" 2>/dev/null || true)
# Never print what sign_update said when it fails: its errors can quote the key.
if [[ ! "$signature" =~ '^[A-Za-z0-9+/]{86}==$' ]]; then
  signature=""
  check_fail "$publish_check[sign]" "couldn't sign Vela.dmg with the key in 1Password" \
    "Check that 1Password is unlocked and scripts/sparkle-key.sh --check passes, then finish by hand (below)."
  skip_after sign "the update isn't signed"
  finish_by_hand sign "Vela.dmg isn't signed for the updater, so nothing was tagged or published."
elif ! sparkle_verify_signature "$out/Vela.dmg" "$signature" "$app_key"; then
  check_fail "$publish_check[sign]" "the signature doesn't match the app's SUPublicEDKey (${app_key[1,8]}…)" \
    "The key in 1Password isn't the one Vela/Info.plist trusts: compare scripts/sparkle-key.sh --public with SUPublicEDKey, fix it, and build again."
  skip_after sign "the update's signature is wrong"
  finish_by_hand sign "Vela.dmg's update signature doesn't match the app, so nothing was tagged or published."
else
  check_pass "$publish_check[sign]" "EdDSA, valid for the app's SUPublicEDKey (${app_key[1,8]}…); $dmg_length bytes"
fi

# The feed's item (newest first, earlier ones kept). It's pushed last, once
# the download works.
if [[ $channel == beta ]]; then
  # A beta's item goes on main, where the feed is: it's committed on top of
  # origin/main in a temporary worktree, so your checkout stays on next,
  # and that commit is merged into next, so `git fetch . next:main` stays
  # a fast-forward (lib/release-channels.zsh, beta_feed_commit).
  if [[ -z "$minimum_system" ]]; then
    check_fail "$publish_check[appcast]" "couldn't read LSMinimumSystemVersion from the app" \
      "Fix what it says, then finish by hand (below)."
    skip_after appcast "the feed has no item for $display_version"
    finish_by_hand appcast "The feed has no item for Vela $display_version, so nothing was tagged or published."
  fi
  print "    Committing the feed on $remote/main and merging it into $branch (1Password asks to sign both)…"
  if beta_feed_commit "$remote" "$branch" "$built_commit" "$appcast" "$appcast_message" "$merge_message" \
      "${appcast_identity[@]}" --minimum-system "$minimum_system" --length "$dmg_length" \
      --signature "$signature" --notes-file "$appcast_notes_file"; then
    appcast_commit=$feed_commit
    next_commit=$feed_merge
    check_pass "$publish_check[appcast]" "Vela $display_version ($build_number) in the beta channel, minimum macOS $minimum_system: ${appcast_commit[1,7]} on $remote/main, merged into $branch (${next_commit[1,7]})"
  elif [[ -n "$feed_commit" ]]; then
    appcast_commit=$feed_commit
    check_fail "$publish_check[appcast]" "$feed_problem" \
      "Merge it into $branch by hand, then finish (below)."
    skip_after appcast "the feed's commit isn't in $branch"
    finish_by_hand merge "The feed's commit ${appcast_commit[1,7]} is made on top of $remote/main, but $branch doesn't have it, so nothing was tagged or published."
  else
    check_fail "$publish_check[appcast]" "$feed_problem" \
      "Fix what it says, then finish by hand (below)."
    skip_after appcast "the feed has no item for $display_version"
    finish_by_hand appcast "The feed has no item for Vela $display_version, so nothing was tagged or published."
  fi
else
  # A stable release's item is committed on top of the commit that was built.
  appcast_ok=0
  if [[ -z "$minimum_system" ]]; then
    output="couldn't read LSMinimumSystemVersion from the app"
  elif output=$(node website/scripts/appcast.mjs add "$appcast" --version "$version" --build "$build_number" \
      --minimum-system "$minimum_system" --length "$dmg_length" --signature "$signature" --notes-file "$appcast_notes_file" 2>&1); then
    if command -v xmllint >/dev/null && ! xmllint --noout "$appcast" 2>/dev/null; then
      output="xmllint finds $appcast malformed"
    elif output=$(git commit --quiet -m "$appcast_message" -- "$appcast" 2>&1); then
      appcast_ok=1
    fi
  fi
  if (( appcast_ok )); then
    appcast_commit=$(git rev-parse HEAD)
    check_pass "$publish_check[appcast]" "Vela $version ($build_number), minimum macOS $minimum_system, committed as ${appcast_commit[1,7]}"
  else
    git checkout -q -- "$appcast" 2>/dev/null || true
    check_fail "$publish_check[appcast]" "${output//$'\n'/ }" \
      "Fix what it says, then finish by hand (below)."
    skip_after appcast "the feed has no item for $version"
    finish_by_hand appcast "The feed has no item for Vela $version, so nothing was tagged or published."
  fi
fi

# The tag, on the commit that was built.
if [[ $tag_flag == -a ]]; then
  print -P "    %F{yellow}note:%f git has no signing key (user.signingkey or tag.gpgSign), so $tag is an annotated tag, not a signed one."
fi
if output=$(git tag "$tag_flag" -m "$release_title" "$tag" "$built_commit" 2>&1); then
  check_pass "$publish_check[tag]" "$tag_kind, on ${built_commit[1,7]}"
else
  check_fail "$publish_check[tag]" "git tag failed: ${output//$'\n'/ }" \
    "Fix what git says (for a signing problem, tag with -a instead of -s), then finish by hand (below)."
  skip_after tag "tagging failed"
  finish_by_hand tag "Tagging failed, so nothing was pushed or published."
fi

if output=$(git push "$remote" "refs/tags/$tag" 2>&1); then
  check_pass "$publish_check[push]" "to $remote"
else
  check_fail "$publish_check[push]" "git push failed: ${output//$'\n'/ }" \
    "Fix what git says, then finish by hand (below)."
  skip_after push "the tag isn't on $remote"
  finish_by_hand push "$tag is tagged here but isn't on $remote, so nothing was published."
fi

print "    Creating the release, with Vela.dmg and SHA256SUMS…"
if output=$(gh release create "$tag" "${assets[@]}" --repo "$github_repo" --verify-tag \
    --title "$release_title" --notes-file "$notes_file" "${release_flags[@]}" 2>&1); then
  check_pass "$publish_check[release]" "$release_url, $release_kind, notes from $notes_file"
else
  check_fail "$publish_check[release]" "gh release create failed: ${output//$'\n'/ }" \
    "Fix what gh says, then finish by hand (below)."
  skip_after release "the release wasn't published"
  if gh release view "$tag" --repo "$github_repo" >/dev/null 2>&1; then
    finish_by_hand finish-release "$tag is on $remote, and gh made the release but didn't finish it."
  else
    finish_by_hand release "$tag is on $remote, but the GitHub release wasn't created."
  fi
fi

if [[ $channel == beta ]]; then
  # A pre-release, never Latest: the website's Download button
  # (releases/latest) must still give the stable release.
  print "    Checking that it's a pre-release and the Download button still gives the stable release…"
  state_ok=0
  for attempt in {1..3}; do
    if release_github_state "$github_repo" "$tag" beta; then
      state_ok=1
      break
    fi
    if (( attempt < 3 )); then
      sleep 10
    fi
  done
  if (( state_ok )); then
    check_pass "$publish_check[link]" "$release_state"
  else
    check_fail "$publish_check[link]" "$release_state" \
      "Make it a pre-release that isn't Latest (gh release edit $tag --repo $github_repo --prerelease --latest=false)${latest_stable:+ and $latest_stable Latest again}, then finish by hand (below)."
    skip_after link "it isn't a pre-release that leaves the Download button alone"
    finish_by_hand link "The beta is published, but not as a pre-release that leaves the Download button on the stable release."
  fi
else
  # The website's Download button: GitHub can take a moment to point
  # releases/latest at the new release, so try for about a minute.
  print "    Checking the download link…"
  location=""
  for attempt in {1..6}; do
    location=$(curl -sS -o /dev/null -w '%{redirect_url}' "$latest_url" 2>&1 || true)
    if [[ "$location" == "$expected_location" ]]; then
      break
    fi
    if (( attempt < 6 )); then
      sleep 10
    fi
  done
  if [[ "$location" == "$expected_location" ]]; then
    check_pass "$publish_check[link]" "releases/latest/download/Vela.dmg goes to releases/download/$tag/Vela.dmg"
  else
    if [[ "$location" == http* ]]; then
      location="releases/latest/download/Vela.dmg goes to $location, not to releases/download/$tag/Vela.dmg"
    elif [[ -n "$location" ]]; then
      location="couldn't check releases/latest/download/Vela.dmg: ${location//$'\n'/ }"
    else
      location="releases/latest/download/Vela.dmg doesn't redirect anywhere"
    fi
    check_fail "$publish_check[link]" "$location" \
      "Check that $tag is marked Latest and has Vela.dmg (gh release view $tag), then finish by hand (below)."
    skip_after link "the download link isn't this release's"
    finish_by_hand link "The release is published, but the website's download link doesn't give this DMG yet."
  fi
fi

curl_errors=$(mktemp -t vela-release-download)
download_problem=""
if downloaded=$(curl -fsSL --retry 3 "$download_url" 2>"$curl_errors" | shasum -a 256); then
  downloaded=${downloaded%% *}
  if [[ "$downloaded" == "$expected_sha" ]]; then
    check_pass "$publish_check[checksum]" "the downloaded Vela.dmg matches SHA256SUMS"
  else
    download_problem="the Vela.dmg downloaded from it doesn't match SHA256SUMS"
    check_fail "$publish_check[checksum]" "the downloaded Vela.dmg is $downloaded, SHA256SUMS says $expected_sha" \
      "Download it again (below); if it still differs, upload the DMG again."
  fi
else
  download_problem="its Vela.dmg couldn't be downloaded to check it"
  check_fail "$publish_check[checksum]" "couldn't download it: $(tr '\n' ' ' < "$curl_errors" | sed 's/ *$//')" \
    "Check your connection, then check the download by hand (below)."
fi
rm -f "$curl_errors"
if [[ -n "$download_problem" ]]; then
  finish_by_hand checksum "The release is published, but $download_problem."
fi

# The feed, now that the download works: pushing to main deploys velairc.app
# (the Deploy Website workflow), and updaters find the release there. A
# stable release pushes the checkout (main, with the feed's commit); a beta
# pushes the feed's commit on top of origin/main.
feed_ref=HEAD
[[ $channel == beta ]] && feed_ref=$appcast_commit
if output=$(git push "$remote" "${feed_ref}:refs/heads/main" 2>&1); then
  check_pass "$publish_check[feed]" "${appcast_commit[1,7]} is on $remote/main"
else
  if [[ $channel == beta ]]; then
    check_fail "$publish_check[feed]" "git push failed: ${output//$'\n'/ }" \
      "If $remote/main moved on since the feed's commit was made, merge ${appcast_commit[1,7]} into it (in a worktree of $remote/main) and push that; then finish by hand (below)."
  else
    check_fail "$publish_check[feed]" "git push failed: ${output//$'\n'/ }" \
      "If $remote/main moved on, git pull --rebase $remote main first; then finish by hand (below)."
  fi
  skip_after feed "the feed's commit isn't on $remote"
  finish_by_hand feed "The release is published and downloadable, but the update feed isn't pushed, so the updater doesn't offer it yet."
fi

# A beta: next gets the merge of the feed's commit, so it contains main
# again and `git fetch . next:main` stays a fast-forward.
if [[ $channel == beta ]]; then
  if output=$(git push "$remote" "${next_commit}:refs/heads/$branch" 2>&1); then
    check_pass "$publish_check[next]" "${next_commit[1,7]} is on $remote/$branch, which contains $remote/main"
  else
    check_fail "$publish_check[next]" "git push failed: ${output//$'\n'/ }" \
      "If $remote/$branch moved on, git pull --no-rebase $remote $branch (don't rebase the merge); then finish by hand (below)."
    skip_after next "$branch isn't pushed"
    finish_by_hand next "The beta is published and the feed is on main, but $remote/$branch doesn't have the feed's commit yet."
  fi
fi

# velairc.app serves the new feed once the Deploy Website workflow is done
# (a few minutes). Try for about 8 minutes, then check the item as it's
# served: this release, in its channel, with this DMG's length and signature.
print "    Waiting for velairc.app to serve the feed with $display_version (the Deploy Website workflow takes a few minutes)…"
served=0
served_feed=$(mktemp -t vela-release-feed)
for attempt in {1..24}; do
  if curl -fsSL -o "$served_feed" "$feed_url?release=$build_number&try=$attempt" 2>/dev/null \
      && grep -q "<sparkle:version>$build_number</sparkle:version>" "$served_feed"; then
    served=1
    break
  fi
  if (( attempt < 24 )); then
    sleep 20
  fi
done
if (( served )) && output=$(node website/scripts/appcast.mjs expect "$served_feed" "${appcast_identity[@]}" \
    --length "$dmg_length" --signature "$signature" 2>&1); then
  rm -f "$served_feed"
  served_detail="$feed_url offers $display_version ($build_number)"
  [[ $channel == beta ]] && served_detail+=" in the beta channel"
  check_pass "$publish_check[served]" "$served_detail"
elif (( served )); then
  rm -f "$served_feed"
  check_fail "$publish_check[served]" "$feed_url has build $build_number, but not as expected: ${${output//$served_feed: /}//$'\n'/; }" \
    "Compare its item with $appcast on $remote/main, which appcast.mjs wrote; fix the feed with a new release, never by hand."
  finish_by_hand served "The release is published and the feed is pushed, but velairc.app serves a different item for it."
else
  rm -f "$served_feed"
  check_fail "$publish_check[served]" "$feed_url doesn't have build $build_number yet" \
    "Check the Deploy Website workflow (gh run list --workflow deploy-site.yml --repo $github_repo), then check the feed again (below)."
  finish_by_hand served "The release is published and the feed is pushed, but velairc.app doesn't serve it yet."
fi

show_summary
print
print -P "%F{green}✓ Vela $display_version is published: $release_url%f"
if [[ $channel == beta ]]; then
  print -r -- "  Copies set to Get Updates: Beta are offered it; the Download button still gives ${latest_stable:-the stable release}."
fi
