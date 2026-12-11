# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Shared by scripts/testflight.sh and scripts/release-store.sh (sourced, not
# run): the tag that marks each upload, and What to Test drafted from git.
#
# Each upload's commit gets an annotated tag, testflight/<version>-<build>,
# whose message is that build's What to Test. Git keeps the record that
# TestFlight doesn't (its builds expire after 90 days), and the next build's
# notes start where the last one's tag is.

# testflight_tag <version> <build>: the tag's name.
testflight_tag() { print -r -- "testflight/$1-$2"; }

# What isn't the app: a commit that changes only these is left out of
# drafted notes.
typeset -ga testflight_not_app=(
  ':(exclude)website' ':(exclude)docs' ':(exclude)design' ':(exclude)benchmarks'
  ':(exclude)scripts' ':(exclude).github' ':(exclude)Packages/VelaKit/Tests'
  ':(exclude)Vela-iOSUITests' ':(exclude)Vela-macOSUITests' ':(exclude)*.md'
)

# testflight_draft_notes [<commit>]: What to Test for a build of <commit>
# (default HEAD), drafted from the subjects of the commits since the last
# build's tag that change the app, newest first. The build-number commits
# ("Build 10: …") are left out, since they only bump the number, and so are
# the site's ("Site: …") and demo mode's ("Demo: …"), which change only
# what screenshots show.
testflight_draft_notes() {
  local end=${1:-HEAD} since range
  local -a subjects
  since=$(git describe --tags --abbrev=0 --match 'testflight/*' "$end^" 2>/dev/null) || since=""
  if [[ -n "$since" ]]; then
    range="$since..$end"
    print -r -- "Changes since ${${since#testflight/}/-/ (}):"
  else
    range=$end
    print -r -- "The latest changes:"
  fi
  subjects=("${(@f)$(git log --no-merges -n 40 --format='• %s' -E --invert-grep --grep='^Build [0-9]+:' --grep='^Site' --grep='^Demo' \
    "$range" -- . "${testflight_not_app[@]}")}")
  subjects=("${(@)subjects:#}")
  if (( ${#subjects} )); then
    print -rl -- "${subjects[@]}"
  else
    print -r -- "• Nothing in the app itself (only the site, docs, tests or scripts)."
  fi
}
