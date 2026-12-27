#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Prints a release's short notes, its section of RELEASE-NOTES.md without
# the heading: as Markdown, or with --plain as plain text for TestFlight's
# What to Test and the App Store's What's New (docs/RELEASING.md, "Release
# notes"). It changes nothing.
#
#   scripts/release-notes.sh               # this checkout's version (MARKETING_VERSION)
#   scripts/release-notes.sh 2.7           # another version's
#   scripts/release-notes.sh --plain 2.7   # as plain text
#
# Options:
#   --plain     Plain text: "• " for each highlight, and bold, code and
#               links reduced to their text (scripts/lib/release-notes.zsh).
#   -h, --help  This text.
#
# Exits 0 when it printed the notes, 1 when RELEASE-NOTES.md has no section
# with notes for the version, 2 for wrong options.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/release-notes.zsh

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

plain=0
version=""
while (( $# )); do
  case "$1" in
    --plain) plain=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
    *)
      [[ -z "$version" ]] || { print -u2 -r -- "One version at most (see --help)"; exit 2; }
      version=$1; shift ;;
  esac
done
if [[ -z "$version" ]]; then
  version=$(vela_setting Vela.xcodeproj/project.pbxproj Release MARKETING_VERSION) || {
    print -u2 -r -- "Couldn't read MARKETING_VERSION from Vela.xcodeproj: give the version."
    exit 1
  }
fi

notes=$(release_notes_section "$version")
if ! print -r -- "$notes" | release_notes_has_entries; then
  print -u2 -r -- "$release_notes_file has no \"## $version\" section with notes."
  exit 1
fi
if (( plain )); then
  print -r -- "$notes" | release_notes_plain
else
  print -r -- "$notes"
fi
