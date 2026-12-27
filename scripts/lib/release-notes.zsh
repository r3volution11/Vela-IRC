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
# "## <version> - …" section (default RELEASE-NOTES.md), dated or
# "## <version> - Unreleased", without its heading or the blank lines before
# it; "Unreleased" for "## Unreleased". Prints nothing when the file or the
# section isn't there.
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

# release_notes_upcoming <version> [<file>]: the heading, without "## ", of
# the section for the version under way (default RELEASE-NOTES.md), which a
# beta of <version> takes its notes from: "## <version> - Unreleased", as
# CHANGELOG.md and RELEASE-NOTES.md name it until release day, or else
# "## Unreleased". Brackets ("## [Unreleased]") and the case of "Unreleased"
# don't matter. Prints nothing, and fails, when the file has neither.
release_notes_upcoming() {
  local file=${2:-$release_notes_file} heading
  [[ -f "$file" ]] || return 1
  heading=$(awk -v version="$1" '
    /^## / {
      heading = substr($0, 4)
      sub(/[[:space:]]+$/, "", heading)
      key = tolower(heading)
      gsub(/\[/, "", key)
      gsub(/\]/, "", key)
      if (version != "" && key == tolower(version) " - unreleased") { print heading; named = 1; exit }
      if (key == "unreleased" && plain == "") plain = heading
    }
    END { if (!named && plain != "") print plain }
  ' "$file")
  [[ -n "$heading" ]] || return 1
  print -r -- "$heading"
}

# release_notes_upcoming_section <version> [<file>]: the body of that
# section, as release_notes_section prints one: a beta's notes. Prints
# nothing when the file has no such section.
release_notes_upcoming_section() {
  local file=${2:-$release_notes_file} heading
  heading=$(release_notes_upcoming "$1" "$file") || return 0
  awk -v want="$heading" '
    /^## / {
      if (found) exit
      heading = substr($0, 4)
      sub(/[[:space:]]+$/, "", heading)
      found = (heading == want)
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

# release_notes_entry_count: how many entries the Markdown on stdin has, as
# release_notes_has_entries counts them.
release_notes_entry_count() {
  local count
  count=$(grep -cvE '^[[:space:]]*(#|<!--|$)') || true
  print -r -- "${count:-0}"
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
