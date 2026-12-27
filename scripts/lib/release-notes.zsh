# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Shared by scripts/release.sh, scripts/release-preflight.sh,
# scripts/release-store.sh, scripts/testflight.sh and
# scripts/release-notes.sh (sourced, not run): the short notes people read
# about each release, RELEASE-NOTES.md (AGENTS.md, "Release notes are
# short"). The GitHub release, the update window's notes, TestFlight's What
# to Test and the App Store's What's New come from its sections, as do
# What's New in the app and velairc.app/changelog. CHANGELOG.md, with every
# detail, is for anyone working on Vela, under the same headings.

release_notes_file=RELEASE-NOTES.md

# release_notes_section <version> [<file>]: the body of the file's
# "## <version> - …" section (default RELEASE-NOTES.md), without its heading
# or the blank lines before it; "Unreleased" for "## Unreleased". Prints
# nothing when the file or the section isn't there.
release_notes_section() {
  local file=${2:-$release_notes_file}
  [[ -f "$file" ]] || return 0
  awk -v version="$1" '
    /^## / {
      if (found) exit
      heading = $2
      gsub(/^\[|\]$/, "", heading)
      found = (heading == version)
      next
    }
    found && (NF || started) { started = 1; print }
  ' "$file"
}

# release_notes_has_entries: whether the Markdown on stdin has an entry.
# Headings, blank lines and HTML comments aren't entries.
release_notes_has_entries() {
  grep -qvE '^[[:space:]]*(#|<!--|$)'
}

# release_notes_plain: the Markdown on stdin as plain text, for TestFlight's
# What to Test and the App Store's What's New, which show text as it's
# written: "- " starts a line with "• ", and bold, code and links
# ([text](url)) keep only their text. Angle brackets go, since App Store
# Connect refuses text that looks like markup.
release_notes_plain() {
  sed -E \
    -e 's/^([[:space:]]*)[-*+] /\1• /' \
    -e 's/\[([^]]+)\]\([^)]+\)/\1/g' \
    -e 's/\*\*([^*]+)\*\*/\1/g' \
    -e 's/`([^`]+)`/\1/g' \
    -e 's/<[/]?kbd>//g' \
    -e 's/[<>]//g'
}
