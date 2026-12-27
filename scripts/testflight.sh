#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Sends a build that's been uploaded to App Store Connect to TestFlight:
# waits for Apple to process it, writes its What to Test notes and adds it
# to the Vela Team group, for the iPhone and iPad app and the Mac App Store
# edition, and with --external to an external group such as IRC Friends,
# by way of Beta App Review. scripts/release-store.sh --upload runs it after
# uploading; run it yourself to send a build again, or one whose wait ran
# out.
#
#   scripts/testflight.sh                     # this checkout's version and build
#   scripts/testflight.sh --build 10          # another build of this version
#   scripts/testflight.sh --notes notes.txt   # What to Test from a file
#   scripts/testflight.sh --external "IRC Friends"  # also to IRC Friends
#   scripts/testflight.sh --history           # the builds App Store Connect has
#   scripts/testflight.sh --testers           # who's in the group, and who has accepted
#   scripts/testflight.sh --add-tester <email>  # add an App Store Connect user to the group
#   scripts/testflight.sh --dry-run           # what it would do, changing nothing
#
# What to Test (up to 4,000 characters) is --notes; else the message of the
# build's tag, testflight/<version>-<build>, which release-store.sh --upload
# makes; else, for this checkout's build, its version's short notes from
# RELEASE-NOTES.md, as plain text (scripts/lib/testflight.zsh). Notes
# written by hand follow the same format: a few highlights, a sentence
# each, then a Fixes line (docs/RELEASING.md, "TestFlight").
#
# Options:
#   --version <x.y>       Default: MARKETING_VERSION (the Vela target's Release)
#   --build <n>           Default: CURRENT_PROJECT_VERSION
#   --platform <ios|mac>  Only the iPhone and iPad app, or only the Mac's
#                         (default: both)
#   --notes <file>        What to Test
#   --group <name>        The internal TestFlight group (default: Vela Team,
#                         or VELA_TESTFLIGHT_GROUP)
#   --external <name>     Also add the build to this external group (or
#                         VELA_TESTFLIGHT_EXTERNAL's; default: none), and
#                         send it to Beta App Review when TestFlight needs
#                         that, as a version's first build always does. The
#                         group's testers get it once Apple approves it.
#   --wait <minutes>      How long to wait for processing (default: 60)
#   --history [<n>]       Instead, list the newest n builds (default: 20):
#                         version, platform, when, state, and whether
#                         they're in the group
#   --testers             Instead, list the group's testers (invited, accepted
#                         or installed) and the App Store Connect users who
#                         could join it
#   --add-tester <email>  Instead, add that App Store Connect user to the
#                         group; Apple emails them the invitation
#   --dry-run             Say what it would do; change and wait for nothing
#
# The App Store Connect API key is release-store.sh's, from 1Password
# (scripts/lib/appstore-connect.zsh): its .p8 is written to a private
# temporary folder for the run and deleted when the script ends. When
# release-store.sh runs this, it passes its own copy instead
# (VELA_ASC_KEY_PATH, VELA_ASC_KEY_ID and VELA_ASC_ISSUER_ID). Nothing
# prints any of them. The API calls are scripts/lib/testflight.swift's.
#
# Exit status: 0 sent, 1 failed, 2 wrong options, 3 still processing when
# the wait ran out (run it again later).
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/appstore-connect.zsh
source scripts/lib/release-notes.zsh
source scripts/lib/testflight.zsh

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
fail() { print -P "%F{red}error:%f $1" >&2; exit 1; }
wrong() { print -u2 -r -- "$1 (see --help)"; exit 2; }

project=Vela.xcodeproj/project.pbxproj
bundle_id=io.github.r3volution11.Vela
version="" build="" notes="" group="${VELA_TESTFLIGHT_GROUP:-Vela Team}" external="${VELA_TESTFLIGHT_EXTERNAL:-}"
wait_minutes=60 show_history=0 history_limit=20 dry_run=0 show_testers=0 add_tester=""
platforms=(ios mac)
while (( $# )); do
  case "$1" in
    --version) (( $# >= 2 )) || wrong "--version needs a version"; version=$2; shift 2 ;;
    --build) [[ $# -ge 2 && "$2" == <1-> ]] || wrong "--build needs a build number"; build=$2; shift 2 ;;
    --platform)
      [[ $# -ge 2 && ( "$2" == ios || "$2" == mac ) ]] || wrong "--platform needs ios or mac"
      platforms=("$2"); shift 2 ;;
    --notes) (( $# >= 2 )) || wrong "--notes needs a file"; notes=$2; shift 2 ;;
    --group) (( $# >= 2 )) || wrong "--group needs a name"; group=$2; shift 2 ;;
    --external) [[ $# -ge 2 && -n "$2" ]] || wrong "--external needs a group's name"; external=$2; shift 2 ;;
    --wait) [[ $# -ge 2 && "$2" == <-> ]] || wrong "--wait needs minutes"; wait_minutes=$2; shift 2 ;;
    --history)
      show_history=1; shift
      if [[ $# -ge 1 && "$1" == <1-> ]]; then history_limit=$1; shift; fi ;;
    --testers) show_testers=1; shift ;;
    --add-tester) (( $# >= 2 )) || wrong "--add-tester needs an email address"; add_tester=$2; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) wrong "Unknown option: $1" ;;
  esac
done

checkout_version=$(vela_setting "$project" Release MARKETING_VERSION) || checkout_version=""
checkout_build=$(vela_setting "$project" Release CURRENT_PROJECT_VERSION) || checkout_build=""
[[ -n "$version" ]] || version=$checkout_version
[[ -n "$build" ]] || build=$checkout_build
[[ -n "$version" && -n "$build" ]] || fail "Couldn't read the version and build number from $project; pass --version and --build."

# ---------------------------------------------------------------- the key
key_dir="" notes_file=""
cleanup() {
  if [[ -n "$key_dir" ]]; then rm -rf "$key_dir"; fi
  if [[ -n "$notes_file" ]]; then rm -f "$notes_file"; fi
  key_dir="" notes_file=""
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM HUP
if [[ -z "${VELA_ASC_KEY_PATH:-}" || -z "${VELA_ASC_KEY_ID:-}" || -z "${VELA_ASC_ISSUER_ID:-}" ]]; then
  command -v op >/dev/null \
    || fail "This needs the 1Password CLI (op) for the App Store Connect API key (docs/RELEASING.md, \"Store Setup\")."
  key_dir=$(umask 077; mktemp -d -t vela-asc)
  asc_prepare_key "$key_dir" || fail "$asc_key_problem"
  export VELA_ASC_KEY_PATH=$asc_key_file VELA_ASC_KEY_ID=$asc_key_id VELA_ASC_ISSUER_ID=$asc_issuer_id
fi
api=(swift scripts/lib/testflight.swift)

if [[ -n "$add_tester" ]]; then
  step "Adding a tester to $group"
  dry=()
  (( dry_run )) && dry=(--dry-run)
  "${api[@]}" add-tester --bundle-id "$bundle_id" --group "$group" --email "$add_tester" "${dry[@]}"
  exit 0
fi
if (( show_testers )); then
  step "TestFlight testers"
  "${api[@]}" testers --bundle-id "$bundle_id" --group "$group"
  exit 0
fi
if (( show_history )); then
  step "The builds App Store Connect has (newest first)"
  "${api[@]}" history --bundle-id "$bundle_id" --group "$group" --limit "$history_limit"
  exit 0
fi

# ---------------------------------------------------------------- What to Test
tag=$(testflight_tag "$version" "$build")
notes_file=$(mktemp -t vela-whats-new)
if [[ -n "$notes" ]]; then
  [[ -r "$notes" ]] || fail "Can't read $notes."
  cat -- "$notes" > "$notes_file"
  from="from $notes"
elif git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  git tag -l --format='%(contents)' "$tag" > "$notes_file"
  from="from the tag $tag"
elif [[ "$version" == "$checkout_version" && "$build" == "$checkout_build" ]]; then
  testflight_draft_notes "$version" > "$notes_file" \
    || fail "RELEASE-NOTES.md has no \"## $version\" section with notes to draft What to Test from. Write it (docs/RELEASING.md, \"TestFlight\"), or pass --notes."
  from="from RELEASE-NOTES.md's \"## $version\" section"
else
  fail "There's no tag $tag to take What to Test from, and $version ($build) isn't this checkout's build: pass --notes."
fi

typeset -A api_platform=(ios IOS mac MAC_OS)
typeset -A platform_name=(ios "iPhone and iPad" mac "Mac")
names=() wanted=()
for p in $platforms; do names+=("$platform_name[$p]"); wanted+=("$api_platform[$p]"); done

groups=$group
[[ -z "$external" ]] || groups="$group and $external"
step "Vela $version ($build) to TestFlight's $groups: ${(j: and :)names}"
send_options=()
if [[ -n "$external" ]]; then send_options+=(--external "$external"); fi
if (( dry_run )); then
  send_options+=(--dry-run)
  print "    A dry run: nothing changes."
fi
print "    What to Test, $from:"
sed 's/^/      /' "$notes_file"
print "    Waiting up to $wait_minutes minutes for Apple to process it…"
"${api[@]}" send --bundle-id "$bundle_id" --version "$version" --build "$build" \
  --platform "${(j:,:)wanted}" --group "$group" --notes "$notes_file" \
  --wait $(( wait_minutes * 60 )) "${send_options[@]}" && result=0 || result=$?
case $result in
  0)
    if (( ! dry_run )); then
      if [[ -n "$external" ]]; then
        print -P "%F{green}✓ Vela $version ($build) is in $group, with its What to Test, and on its way to $external (above).%f"
      else
        print -P "%F{green}✓ Vela $version ($build) is in $group, with its What to Test.%f"
      fi
    fi ;;
  3) print -P "%F{yellow}Apple is still processing it.%f Run scripts/testflight.sh --build $build again later."; exit 3 ;;
  *) exit "$result" ;;
esac
