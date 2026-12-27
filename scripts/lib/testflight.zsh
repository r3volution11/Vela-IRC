# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Shared by scripts/testflight.sh and scripts/release-store.sh (sourced, not
# run, after scripts/lib/release-notes.zsh): the tag that marks each upload,
# and What to Test drafted from RELEASE-NOTES.md.
#
# Each upload's commit gets an annotated tag, testflight/<version>-<build>,
# whose message is that build's What to Test. Git keeps the record that
# TestFlight doesn't (its builds expire after 90 days).

# testflight_tag <version> <build>: the tag's name.
testflight_tag() { print -r -- "testflight/$1-$2"; }

# testflight_draft_notes <version>: What to Test for a build of <version>,
# drafted from its section of RELEASE-NOTES.md ("## 2.7 - Unreleased" until
# its release day), as plain text: the same short highlights and fixes
# people read everywhere else (AGENTS.md, "Release notes are short"). Fails,
# printing nothing, when the section is missing or has no notes: write it,
# or give What to Test by hand with --notes.
testflight_draft_notes() {
  local notes
  notes=$(release_notes_section "$1")
  print -r -- "$notes" | release_notes_has_entries || return 1
  print -r -- "$notes" | release_notes_plain
}
