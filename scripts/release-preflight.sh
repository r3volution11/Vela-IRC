#!/bin/zsh
# Checks that everything is ready for a Vela release. scripts/release.sh runs
# it before archiving and stops if a check fails; run it on its own (or as
# scripts/release.sh --preflight) while you prepare a release. It builds no
# app (other than the scroll benchmark's own copy, in build/benchmark) and
# doesn't touch your files or branches: besides fetching main and the tags
# from origin, it writes only to ignored folders (build/, website/node_modules,
# the website's build output).
#
#   scripts/release-preflight.sh                  # every check
#   scripts/release-preflight.sh --skip-tests     # every check but swift test
#   scripts/release-preflight.sh --channel beta   # the checks for a beta (built from next)
#
# Checks (docs/RELEASING.md, "Release checks", says what to do when one fails):
#   Git            On main (a beta: next); the working tree is clean
#                  (untracked files count, ignored ones don't); HEAD is on
#                  origin/main (a beta: origin/next, which must also contain
#                  origin/main); the tag v<version> (a beta: v<version>-beta.<N>)
#                  doesn't exist here or on origin.
#   Version        MARKETING_VERSION is the same in the Vela target's Debug and
#                  Release configurations and newer than the previous stable
#                  release's; CURRENT_PROJECT_VERSION is a positive integer, the
#                  same in both, and higher than the previous release's in
#                  either channel. CHANGELOG.md's newest version section is
#                  "## <version> - <yyyy-mm-dd>" and has entries, and
#                  "## Unreleased", if there is one, has none.
#                  RELEASE-NOTES.md, the short notes people read, has the
#                  same heading, with notes, and no entries under
#                  "## Unreleased". A beta's notes are instead its version's
#                  section under way, "## <version> - Unreleased" (or, if
#                  there's none, "## Unreleased"), which must have entries in
#                  both files, and its version has no dated section yet;
#                  Vela/Info.plist has VelaVersionLabel = $(VELA_VERSION_LABEL)
#                  for its label.
#   Updates        Vela/Info.plist has the update signing key's public half
#                  (SUPublicEDKey), not the placeholder; website/public/appcast.xml
#                  is a valid feed that takes this release (appcast.mjs
#                  can-add: a new, higher build, in order). A beta's feed is
#                  origin/main's, and next's copy must be the same.
#   CI             The CI workflow passed for HEAD's commit, and so did the
#                  Media sites workflow if it ran for it (needs gh, signed in).
#   GIF key        scripts/klipy-key.sh --check: GIF search's KLIPY key can be
#                  read from 1Password (which may ask you to approve) and is
#                  64 letters and digits. The key is never printed.
#   Adult domains  adult-domains.txt was refreshed since the previous stable
#                  release (no release yet: in the last 30 days).
#   Generated      The settings reference generator changes no committed file;
#                  the theme schema, the token table in docs/THEMES.md and the
#                  supported media sites page match what the code generates.
#   Alfred         The Alfred workflow bundled with the app
#                  (Vela/Integrations/Vela.alfredworkflow) is a valid workflow
#                  and matches integrations/alfred-workflow.json, its SHA-256
#                  and version (scripts/update-alfred-workflow.sh --check).
#   Tests          swift test --package-path Packages/VelaKit
#   Website        npm ci (only if node_modules is missing), npm run docs:build,
#                  npm run docs:check
#   Media sites    scripts/check-media-sites.sh
#   Scroll         scripts/benchmark-scroll.sh --check: scrolling costs no more
#                  than benchmarks/scroll-baseline.json allows (about 12 minutes;
#                  its window is invisible and never takes the focus).
#
# Every check runs, even after one fails, so you see everything to fix at once.
#
# Options:
#   --channel <channel>  stable (the default) or beta: which channel the
#                        release is for (docs/RELEASING.md, "Beta Releases").
#   --beta-number <N>    With --channel beta: which beta it is. Without it,
#                        the next one: one more than the highest
#                        v<version>-beta.<N> tag here or on origin.
#   --adhoc              For an ad hoc build (scripts/release.sh --adhoc): skip the
#                        git, version and CI checks, the media check unless
#                        --media-check is given, and the scroll benchmark unless
#                        --scroll-benchmark is given. A GIF key that can't be
#                        read is only noted.
#   --allow-dirty        Let uncommitted changes through (for testing the pipeline).
#   --skip-tests         Don't run swift test.
#   --skip-ci-check      Don't ask GitHub about CI.
#   --skip-media-check   Don't check the media sites.
#   --media-check        Check the media sites even with --adhoc.
#   --skip-scroll-benchmark  Don't run the scroll benchmark.
#   --scroll-benchmark   Run the scroll benchmark even with --adhoc.
#   --results <file>     Append each result to <file> and leave the summary to the
#                        caller (scripts/release.sh).
#
# Logs: build/release-preflight/ (swift test, the website build, the generators,
# the scroll benchmark).
# SwiftPM builds in build/release-preflight/swift, away from Xcode's and your
# editor's builds.
#
# Exits 0 when every check that ran passed, 1 when one failed, 2 for an
# unknown option.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/release-channels.zsh
source scripts/lib/release-notes.zsh
source scripts/lib/sparkle.zsh
source scripts/lib/klipy.zsh

remote=origin
channel=stable
beta_number=""
adhoc=0
allow_dirty=0
run_tests=1
ci_check=1
media_check_option=""
scroll_benchmark_option=""
results=""

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

while (( $# )); do
  case "$1" in
    --channel)
      [[ $# -ge 2 ]] && release_channel_is_valid "$2" || { print -u2 -r -- "--channel needs stable or beta"; exit 2; }
      channel=$2; shift 2 ;;
    --beta-number)
      [[ $# -ge 2 && "$2" =~ '^[1-9][0-9]*$' ]] || { print -u2 -r -- "--beta-number needs a whole number above 0"; exit 2; }
      beta_number=$2; shift 2 ;;
    --adhoc) adhoc=1; shift ;;
    --allow-dirty) allow_dirty=1; shift ;;
    --skip-tests) run_tests=0; shift ;;
    --skip-ci-check) ci_check=0; shift ;;
    --skip-media-check) media_check_option=0; shift ;;
    --media-check) media_check_option=1; shift ;;
    --skip-scroll-benchmark) scroll_benchmark_option=0; shift ;;
    --scroll-benchmark) scroll_benchmark_option=1; shift ;;
    --results)
      [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "--results needs a file"; exit 2; }
      results="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
  esac
done
if [[ -n $beta_number && $channel != beta ]]; then
  print -u2 -r -- "--beta-number goes with --channel beta"
  exit 2
fi
# Stable releases are built from main, betas from next.
branch=$(release_branch "$channel")
# An ad hoc build is for trying things on this Mac, not for shipping.
media_check=${media_check_option:-$(( adhoc ? 0 : 1 ))}
scroll_benchmark=${scroll_benchmark_option:-$(( adhoc ? 0 : 1 ))}

work="$PWD/build/release-preflight"
swift_scratch="$work/swift"
mkdir -p "$work"
tmp=$(mktemp -d -t vela-preflight)
trap 'rm -rf "$tmp"' EXIT

if [[ -n "$results" ]]; then
  RELEASE_CHECKS_RESULTS="$results"
else
  RELEASE_CHECKS_RESULTS="$tmp/results"
fi
: >> "$RELEASE_CHECKS_RESULTS"

project=Vela.xcodeproj/project.pbxproj
changelog=CHANGELOG.md
adult_list=Packages/VelaKit/Sources/VelaMedia/Resources/adult-domains.txt
version=$(vela_setting "$project" Release MARKETING_VERSION || true)
build_number=$(vela_setting "$project" Release CURRENT_PROJECT_VERSION || true)
head_sha=$(git rev-parse HEAD)
short_sha=${head_sha[1,7]}
today=$(date +%Y-%m-%d)

# A beta's number: given, or the next one after the betas of this version
# that are tagged here or on origin.
if [[ $channel == beta && -z $beta_number && -n $version ]]; then
  if ! beta_number=$(next_beta_number "$version" "$remote"); then
    print -u2 -r -- "Couldn't ask $remote which betas of $version are tagged, to number this one. Check your connection, or give the number with --beta-number <N>."
    exit 1
  fi
fi
# This release's tag (v1.7.0, v1.7.0-beta.2) and how its version reads
# ("1.7.0 Beta 2").
this_tag=$(release_tag "${version:-?}" "$channel" "$beta_number")
display_version=$(release_display_version "${version:-?}" "$channel" "$beta_number")

# The stable release before this one: the newest v<major>.<minor>[.<patch>]
# tag in HEAD's history, other than this release's own. Betas' tags
# (v1.7.0-beta.2) don't count: a version is newer than the last stable one.
previous_tag() {
  git describe --tags --abbrev=0 --match 'v[0-9]*' --exclude 'v*-*' --exclude "$this_tag" HEAD 2>/dev/null || true
}

# The release before this one in either channel: the newest v* tag in HEAD's
# history, stable or beta, other than this release's own. Build numbers
# rise across both channels, since Sparkle compares only those.
previous_release_tag() {
  git describe --tags --abbrev=0 --match 'v[0-9]*' --exclude "$this_tag" HEAD 2>/dev/null || true
}

# Text from a log, colors removed, that says why swift (build or test) failed.
swift_failures() {
  local clean errors
  clean=$(sed $'s/\x1b\\[[0-9;]*m//g' "$1")
  errors=$(print -r -- "$clean" | grep -E '^/.*: error: ' | sort -u | head -n 20 || true)
  if [[ -n "$errors" ]]; then
    print "Build errors:"
    print -r -- "$errors"
    return
  fi
  # Swift Testing marks lines with SF Symbols, so match the words: "Test x()
  # recorded an issue at …", "… failed after …"; and XCTest's "error: -[…]".
  errors=$(print -r -- "$clean" | grep -E '(recorded an issue|failed after|error: -\[|: error: )' | head -n 40 || true)
  if [[ -n "$errors" ]]; then
    print -r -- "$errors"
  else
    print -r -- "$clean" | tail -n 25
  fi
}

indent() { sed 's/^/          /'; }

# plural <n> <word>: "1 line", "2 lines".
plural() { if [[ $1 == 1 ]]; then print -r -- "1 $2"; else print -r -- "$1 ${2}s"; fi; }

print -P "%F{magenta}==>%f %BRelease preflight for Vela $display_version (${build_number:-?}) at $short_sha%b"
if [[ $channel == beta ]]; then
  print -r -- "    A beta: built from $branch, tagged $this_tag, in the beta channel."
fi

# ---------------------------------------------------------------- git
check_git() {
  check_section "Git"
  if (( adhoc )); then
    check_skip "Git checks" "ad hoc build"
    return
  fi

  local current changes count unpushed fetch_output local_tag remote_status
  current=$(git symbolic-ref --short -q HEAD || true)
  if [[ "$current" == "$branch" ]]; then
    check_pass "On $branch"
  elif [[ $channel == beta ]]; then
    check_fail "On $branch" "on ${current:-a detached HEAD}" \
      "Betas are built from $branch: git switch $branch. (A stable release is built from main: leave out --channel beta.)"
  else
    check_fail "On $branch" "on ${current:-a detached HEAD}" \
      "Releases are built from $branch: git switch $branch (and merge your work into it first). (A beta is built from next: --channel beta.)"
  fi

  changes=$(git status --porcelain=v1 --untracked-files=all)
  if [[ -z "$changes" ]]; then
    check_pass "Clean working tree"
  else
    count=$(print -r -- "$changes" | wc -l | tr -d ' ')
    if (( allow_dirty )); then
      check_skip "Clean working tree" "$(plural $count "uncommitted change") let through by --allow-dirty"
    else
      check_fail "Clean working tree" "$(plural $count "uncommitted change") (untracked files included)" \
        "Commit them, stash them (git stash -u) or delete stray files; see git status. For a test build, add --allow-dirty."
      print -r -- "$changes" | head -n 10 | indent
      (( count > 10 )) && print "          … and $(( count - 10 )) more"
    fi
  fi

  # A beta's feed goes on main (scripts/release.sh merges it back into next),
  # so a beta fetches main too.
  local -a fetch_branches=("$branch")
  [[ $channel == beta ]] && fetch_branches+=(main)
  local fetched=0
  if fetch_output=$(git fetch --quiet --tags "$remote" "${fetch_branches[@]}" 2>&1); then
    fetched=1
    if git merge-base --is-ancestor HEAD "refs/remotes/$remote/$branch" 2>/dev/null; then
      check_pass "Pushed" "$remote/$branch contains $short_sha"
    else
      unpushed=$(git rev-list --count "refs/remotes/$remote/$branch..HEAD" 2>/dev/null || print "?")
      if [[ "$unpushed" == 1 ]]; then unpushed="1 commit isn't"; else unpushed="$unpushed commits aren't"; fi
      check_fail "Pushed" "$unpushed on $remote/$branch" \
        "Push them (git push $remote $branch) and wait for CI. If $remote/$branch has moved on, pull first."
    fi
  else
    check_fail "Pushed" "couldn't fetch $remote: ${fetch_output//$'\n'/ }" \
      "Check your connection and that git fetch $remote works."
  fi

  # A beta: next must contain everything on main (such as the last stable
  # release's feed commit), so the beta's feed commit on main merges back
  # into next and `git fetch . next:main` stays a fast-forward.
  if [[ $channel == beta ]]; then
    local behind
    if (( ! fetched )); then
      check_fail "Includes main" "couldn't fetch $remote/main" "Check your connection and that git fetch $remote main works."
    elif git merge-base --is-ancestor "refs/remotes/$remote/main" HEAD 2>/dev/null; then
      check_pass "Includes main" "$branch contains $remote/main"
    else
      behind=$(git rev-list --count "HEAD..refs/remotes/$remote/main" 2>/dev/null || print "?")
      check_fail "Includes main" "$remote/main has $(plural $behind commit) $branch doesn't" \
        "Bring them into $branch (git merge $remote/main), push $branch and wait for CI. A beta's feed commit goes on main and is merged back into $branch, which needs $branch to contain main."
    fi
  fi

  if [[ -z "$version" ]]; then
    check_fail "Tag is new" "no version to check" "See the Version checks."
    return
  fi
  local local_tag=0 where="" undo=""
  git rev-parse -q --verify "refs/tags/$this_tag" >/dev/null && local_tag=1
  remote_status=0
  git ls-remote --exit-code --tags "$remote" "refs/tags/$this_tag" >/dev/null 2>&1 || remote_status=$?
  if (( remote_status != 0 && remote_status != 2 )); then
    check_fail "Tag $this_tag is new" "couldn't ask $remote about $this_tag" "Check your connection and that git ls-remote $remote works."
    return
  fi
  if (( local_tag )); then
    where="here"
    undo="git tag -d $this_tag"
  fi
  if (( remote_status == 0 )); then
    where+="${where:+ and }on $remote"
    undo+="${undo:+, }git push $remote :refs/tags/$this_tag"
  fi
  # A beta of a version that's already out as stable would come too late.
  local stable_tag="v$version" released=""
  if [[ $channel == beta ]]; then
    if git rev-parse -q --verify "refs/tags/$stable_tag" >/dev/null \
        || git ls-remote --exit-code --tags "$remote" "refs/tags/$stable_tag" >/dev/null 2>&1; then
      released=$stable_tag
    fi
  fi
  if [[ -n "$released" ]]; then
    check_fail "Tag $this_tag is new" "$version is already released ($released), so a beta of it would come after it" \
      "Set MARKETING_VERSION to the version this beta leads to, such as the next minor version."
  elif [[ -z "$where" ]]; then
    check_pass "Tag $this_tag is new" "not here, not on $remote"
  elif [[ $channel == beta ]]; then
    check_fail "Tag $this_tag is new" "$this_tag already exists $where" \
      "If that beta was released, leave out --beta-number to take the next number. If the tag was made by mistake and nothing was published, delete it: $undo."
  else
    check_fail "Tag $this_tag is new" "$this_tag already exists $where" \
      "If $version was released, bump MARKETING_VERSION and the changelog. If the tag was made by mistake and nothing was published, delete it: $undo."
  fi
}

# ---------------------------------------------------------------- version
check_version() {
  check_section "Version"
  if (( adhoc )); then
    check_skip "Version checks" "ad hoc build"
    return
  fi

  # The version must be newer than the previous stable release's; the build
  # number higher than the previous release's in either channel.
  local debug_version debug_build tag previous_version="" build_tag previous_build="" tag_project
  debug_version=$(vela_setting "$project" Debug MARKETING_VERSION || true)
  debug_build=$(vela_setting "$project" Debug CURRENT_PROJECT_VERSION || true)
  tag=$(previous_tag)
  [[ -n "$tag" ]] && previous_version=${tag#v}
  build_tag=$(previous_release_tag)
  if [[ -n "$build_tag" ]]; then
    tag_project="$tmp/previous.pbxproj"
    if git show "$build_tag:$project" > "$tag_project" 2>/dev/null; then
      previous_build=$(vela_setting "$tag_project" Release CURRENT_PROJECT_VERSION || true)
    fi
  fi

  local edit_fix="Set it in Xcode (Vela target → General → Version and Build), which changes both configurations, or in $project."
  if [[ -z "$version" || -z "$debug_version" ]]; then
    check_fail "Version" "couldn't read MARKETING_VERSION from the Vela target in $project" "$edit_fix"
  elif [[ "$version" != "$debug_version" ]]; then
    check_fail "Version" "Debug has $debug_version, Release has $version" "$edit_fix"
  elif [[ ! "$version" =~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' ]]; then
    check_fail "Version" "$version isn't <major>.<minor> or <major>.<minor>.<patch>" "$edit_fix"
  elif [[ -n "$previous_version" && ( "$previous_version" == "$version" || "$(print -l -- "$previous_version" "$version" | sort -V | tail -n 1)" != "$version" ) ]]; then
    if [[ $channel == beta ]]; then
      check_fail "Version" "$version isn't newer than the previous stable release, $tag" \
        "A beta's version is the one it leads to: set MARKETING_VERSION to the next version (docs/RELEASING.md, \"Beta Releases\"). $edit_fix"
    else
      check_fail "Version" "$version isn't newer than the previous release, $tag" \
        "Pick the next version (docs/RELEASING.md, \"Before each release\"). $edit_fix"
    fi
  else
    check_pass "Version" "$version in Debug and Release${tag:+ (previous stable release $tag)}"
  fi

  if [[ -z "$build_number" || -z "$debug_build" ]]; then
    check_fail "Build number" "couldn't read CURRENT_PROJECT_VERSION from the Vela target" "$edit_fix"
  elif [[ "$build_number" != "$debug_build" ]]; then
    check_fail "Build number" "Debug has $debug_build, Release has $build_number" "$edit_fix"
  elif [[ ! "$build_number" =~ '^[1-9][0-9]*$' ]]; then
    check_fail "Build number" "$build_number isn't a positive whole number" "$edit_fix"
  elif [[ -n "$build_tag" && -z "$previous_build" ]]; then
    check_fail "Build number" "couldn't read the build number of $build_tag" \
      "Check that $build_tag is a release tag and that git show $build_tag:$project works."
  elif [[ -n "$previous_build" ]] && (( build_number <= previous_build )); then
    check_fail "Build number" "$build_number isn't higher than $build_tag's $previous_build" \
      "Set it to $(( previous_build + 1 )): build numbers rise across stable releases and betas. $edit_fix"
  else
    check_pass "Build number" "$build_number${previous_build:+ (previous release $build_tag, $previous_build)}"
  fi

  if [[ $channel == beta ]]; then
    check_version_label
  fi
  check_changelog
  check_release_notes
}

# A beta's label ("Beta 2") reaches the app through VELA_VERSION_LABEL, which
# scripts/release.sh sets, and Vela/Info.plist's VelaVersionLabel, which the
# About window and Settings → Updates show.
check_version_label() {
  local found
  found=$(plutil -extract VelaVersionLabel raw -o - "$sparkle_info_plist" 2>/dev/null || true)
  if [[ "$found" == '$(VELA_VERSION_LABEL)' ]]; then
    check_pass "Version label" "$sparkle_info_plist's VelaVersionLabel is \$(VELA_VERSION_LABEL), which this beta sets to \"$(release_label beta "$beta_number")\""
  else
    check_fail "Version label" "$sparkle_info_plist's VelaVersionLabel is ${found:-missing}, not \$(VELA_VERSION_LABEL)" \
      "Vela/Info.plist needs <key>VelaVersionLabel</key><string>\$(VELA_VERSION_LABEL)</string>, so the app shows \"$display_version\": a beta needs a Vela that has it."
  fi
}

# read_sections <file>: reads CHANGELOG.md or RELEASE-NOTES.md, its
# "## Unreleased" section and its newest version section, into the caller's
# newest (that section's heading, without "## "), newest_entries,
# has_unreleased and unreleased_entries. Headings, blank lines and HTML
# comments aren't entries.
read_sections() {
  local line section=""
  newest="" newest_entries=0 has_unreleased=0 unreleased_entries=0
  for line in "${(@f)$(<$1)}"; do
    if [[ "$line" == '## '* ]]; then
      if [[ "${line:l}" == '## unreleased'* || "${line:l}" == '## [unreleased]'* ]]; then
        section=unreleased
        has_unreleased=1
      elif [[ -z "$newest" ]]; then
        newest=${line#'## '}
        section=newest
      else
        break
      fi
      continue
    fi
    [[ -z "${line//[[:space:]]/}" || "$line" == '#'* || "$line" == '<!--'* ]] && continue
    case $section in
      unreleased) unreleased_entries+=1 ;;
      newest) newest_entries+=1 ;;
    esac
  done
}

# check_beta_notes <check> <file> <what they are> <what to write>: a beta's
# notes are <file>'s section for the version under way, "## <version> -
# Unreleased" or else "## Unreleased" (release_notes_upcoming,
# lib/release-notes.zsh), which must have entries, while a "## Unreleased"
# beside "## <version> - Unreleased" has none. The caller's newest and
# unreleased_entries (read_sections) say what else the file has.
check_beta_notes() {
  local name=$1 file=$2 what=$3 write=$4 heading
  local -i entries
  if ! heading=$(release_notes_upcoming "$version" "$file"); then
    check_fail "$name" "$file has no \"## ${version:-<version>} - Unreleased\" or \"## Unreleased\" section${newest:+ (the newest is \"## $newest\")}, and a beta's release notes are made from it" \
      "Under \"## ${version:-<version>} - Unreleased\" at the top of $file, write $write. If the section is there under another version's heading, fix the heading."
    return
  fi
  entries=$(release_notes_upcoming_section "$version" "$file" | release_notes_entry_count)
  if (( entries > 0 && unreleased_entries > 0 )) && [[ "${${heading:l}//[\[\]]/}" != unreleased ]]; then
    check_fail "$name" "$file's \"## Unreleased\" has $(plural $unreleased_entries line), which this build includes but the beta's notes, \"## $heading\", don't" \
      "Move them into \"## $heading\" and leave \"## Unreleased\" empty."
  elif (( entries > 0 )); then
    check_pass "$name" "\"## $heading\", $(plural $entries line), $what"
  else
    check_fail "$name" "$file's \"## $heading\" has no entries, and a beta's release notes are made from it" \
      "Under \"## $heading\" in $file, write $write."
  fi
}

# Reads CHANGELOG.md: its "## Unreleased" section and its newest version
# section. A beta's notes are its version's section under way
# (check_beta_notes).
check_changelog() {
  local newest="" heading_fix
  local -i newest_entries=0 unreleased_entries=0 has_unreleased=0
  if [[ ! -f "$changelog" ]]; then
    check_fail "Changelog" "$changelog is missing" "Restore it from git."
    return
  fi
  read_sections "$changelog"

  # A beta: its release notes are its version's section under way, and the
  # section's date waits for the stable release.
  if [[ $channel == beta ]]; then
    check_beta_notes "Changelog Unreleased" "$changelog" "the beta's release notes" \
      "what's new since the last stable release, with every detail"
    if [[ -n "$newest" && "${newest%% *}" == "$version" && "${newest:l}" == *' - unreleased'* ]]; then
      check_pass "Changelog section" "\"## $newest\", not dated yet"
    elif [[ -n "$newest" && "${newest%% *}" == "$version" ]]; then
      check_fail "Changelog section" "\"## $newest\" is already dated, but $version is only in beta" \
        "Keep the heading \"## $version - Unreleased\" until its stable release (take the date back off), or release $version as stable, from main."
    else
      check_pass "Changelog section" "no dated \"## $version\" section yet${newest:+ (the newest is \"## $newest\")}"
    fi
    return
  fi

  heading_fix="Rename \"## Unreleased\" to \"## ${version:-<version>} - $today\" (the release date) and start a new, empty \"## Unreleased\" above it."
  local date=""
  if [[ "$newest" =~ '^([^ ]+) - ([0-9]{4}-[0-9]{2}-[0-9]{2})$' ]]; then
    date=$match[2]
    [[ "$(date -j -f %Y-%m-%d "$date" +%Y-%m-%d 2>/dev/null || true)" == "$date" ]] || date=""
  fi
  if [[ -z "$newest" ]]; then
    check_fail "Changelog section" "$changelog has no version section" "$heading_fix"
  elif [[ "${newest%% *}" != "$version" ]]; then
    check_fail "Changelog section" "the newest section is \"## $newest\", not $version" \
      "$heading_fix If $version is already in the changelog under another heading, fix the heading."
  elif [[ -z "$date" ]]; then
    check_fail "Changelog section" "\"## $newest\" should be \"## $version - <yyyy-mm-dd>\"" \
      "Write the heading as \"## $version - $today\", with the release date."
  elif (( newest_entries == 0 )); then
    check_fail "Changelog section" "\"## $newest\" has no entries" \
      "Move this release's entries from \"## Unreleased\" into it."
  else
    check_pass "Changelog section" "\"## $newest\", $(plural $newest_entries line)"
  fi

  if (( ! has_unreleased )); then
    check_pass "Changelog Unreleased" "no Unreleased section"
  elif (( unreleased_entries == 0 )); then
    check_pass "Changelog Unreleased" "empty"
  else
    check_fail "Changelog Unreleased" "\"## Unreleased\" has $(plural $unreleased_entries line), which this build includes but its version section doesn't" \
      "Move them into \"## ${version:-<version>} - <date>\" and leave \"## Unreleased\" empty."
  fi
}

# Reads RELEASE-NOTES.md, the short notes people read (velairc.app, the
# GitHub release, the update window, What's New, TestFlight and the App
# Store): this version's section has the same heading as CHANGELOG.md's,
# release date and all, and notes, and "## Unreleased" has none. A beta's
# notes are its version's section under way (check_beta_notes).
check_release_notes() {
  local newest="" changelog_newest="" fix
  local -i newest_entries=0 unreleased_entries=0 has_unreleased=0
  if [[ ! -f "$release_notes_file" ]]; then
    check_fail "Release notes" "$release_notes_file is missing" "Restore it from git."
    return
  fi
  if [[ -f "$changelog" ]]; then
    read_sections "$changelog"
    changelog_newest=$newest
  fi
  read_sections "$release_notes_file"
  local format="up to five highlights, a sentence each, then a Fixes line (AGENTS.md, \"Release notes are short\")"

  if [[ $channel == beta ]]; then
    check_beta_notes "Release notes Unreleased" "$release_notes_file" "the beta's short notes" \
      "what's new since the last stable release, in short: $format"
    return
  fi

  fix="Write $version's short notes at the top of $release_notes_file, under the same heading as in $changelog (\"## ${changelog_newest:-${version:-<version>} - $today}\"): $format."
  if [[ -z "$newest" ]]; then
    check_fail "Release notes section" "$release_notes_file has no version section" "$fix"
  elif [[ "${newest%% *}" != "$version" ]]; then
    check_fail "Release notes section" "the newest section is \"## $newest\", not $version" "$fix"
  elif [[ -n "$changelog_newest" && "$newest" != "$changelog_newest" ]]; then
    check_fail "Release notes section" "\"## $newest\", but $changelog has \"## $changelog_newest\"" \
      "Give both the same heading, with the release date: \"## $version - $today\" on release day."
  elif (( newest_entries == 0 )); then
    check_fail "Release notes section" "\"## $newest\" has no notes" "$fix"
  else
    check_pass "Release notes section" "\"## $newest\", $(plural $newest_entries line), as in $changelog"
  fi

  if (( ! has_unreleased )); then
    check_pass "Release notes Unreleased" "no Unreleased section"
  elif (( unreleased_entries == 0 )); then
    check_pass "Release notes Unreleased" "empty"
  else
    check_fail "Release notes Unreleased" "\"## Unreleased\" has $(plural $unreleased_entries line), which this build includes but its version section doesn't" \
      "Move them into \"## ${version:-<version>} - <date>\" in $release_notes_file and leave \"## Unreleased\" empty."
  fi
}

# ---------------------------------------------------------------- updates
# The in-app updater: the public key releases are checked against, and the
# feed --publish adds this release to (docs/RELEASING.md, "Updates").
check_updates() {
  check_section "Updates"
  local key appcast=website/public/appcast.xml output
  key=$(sparkle_public_key)
  if sparkle_key_is_valid "$key"; then
    check_pass "Update key" "$sparkle_info_plist has a public key (${key[1,8]}…)"
  elif (( adhoc )); then
    check_skip "Update key" "$sparkle_info_plist has no public key yet (ad hoc build)"
  else
    check_fail "Update key" "$sparkle_info_plist's SUPublicEDKey is ${key:-missing}, not a public key" \
      "Create the key once with scripts/sparkle-key.sh --create, paste the public key it prints into $sparkle_info_plist and commit it (docs/RELEASING.md, \"The update signing key\")."
  fi

  # The feed this release goes into: the checkout's, which is main's, for a
  # stable release; origin/main's for a beta, built from next (its item is
  # committed on main), whose own copy must be the same.
  local feed="$appcast" feed_name="$appcast" fetch_output
  local -a identity=(--version "$version" --build "$build_number")
  [[ $channel == beta ]] && identity+=(--channel beta --number "$beta_number")
  if ! command -v node >/dev/null; then
    check_fail "Update feed" "node isn't installed" "Install Node.js 20 or later (the website needs it too)."
    return
  fi
  if [[ $channel == beta ]]; then
    feed="$tmp/appcast-main.xml"
    feed_name="$remote/main's $appcast"
    if ! fetch_output=$(git fetch --quiet "$remote" main 2>&1); then
      check_fail "Update feed" "couldn't fetch $remote/main, where the feed is: ${fetch_output//$'\n'/ }" \
        "Check your connection and that git fetch $remote main works."
      return
    fi
    if ! git show "refs/remotes/$remote/main:$appcast" > "$feed" 2>/dev/null; then
      check_fail "Update feed" "$remote/main has no $appcast" "Restore it on main from git."
      return
    fi
    if ! cmp -s "$feed" "$appcast"; then
      check_fail "Update feed" "$branch's $appcast isn't the same as $feed_name" \
        "Only scripts/release.sh changes the feed, and a beta's feed commit goes on main: bring main into $branch (git merge $remote/main), or restore the file (git checkout $remote/main -- $appcast) and commit it."
      return
    fi
  fi
  if ! output=$(node website/scripts/appcast.mjs check "$feed" 2>&1); then
    check_fail "Update feed" "$feed_name has problems: ${${output//$feed/$feed_name}//$'\n'/; }" \
      "Fix them (docs/RELEASING.md, \"Updates\"). website/scripts/appcast.mjs writes the items; don't edit them by hand."
  elif [[ -z "$version" || -z "$build_number" ]]; then
    check_fail "Update feed" "no version or build number to check it with" "See the Version checks."
  elif ! output=$(node website/scripts/appcast.mjs can-add "$feed" "${identity[@]}" 2>&1); then
    check_fail "Update feed" "$feed_name doesn't take $display_version ($build_number): ${${output//$feed: /}//$'\n'/; }" \
      "Bump CURRENT_PROJECT_VERSION if this build is already in it: every release needs a new build number, higher than every one in the feed (betas included), or Sparkle won't offer it."
  else
    check_pass "Update feed" "$feed_name is valid, and takes $display_version ($build_number)"
  fi
}

# ---------------------------------------------------------------- GIF key
# GIF search's KLIPY key, which scripts/release.sh reads from 1Password and
# builds into the app (lib/klipy.zsh; docs/RELEASING.md, "The GIF key").
# klipy-key.sh --check says what's wrong, never the key.
check_gif_key() {
  check_section "GIF key"
  local where="\"$klipy_item\" ($klipy_vault, $klipy_op_account)" why
  if ! command -v op >/dev/null; then
    if (( adhoc )); then
      check_skip "GIF key" "the 1Password CLI (op) isn't installed; an ad hoc build goes without GIF search"
    else
      check_fail "GIF key" "the 1Password CLI (op) isn't installed, so the KLIPY key can't be read" \
        "brew install 1password-cli, then turn on 1Password → Settings → Developer → Integrate with 1Password CLI, and unlock 1Password."
    fi
    return
  fi
  if why=$(scripts/klipy-key.sh --check 2>&1 >/dev/null); then
    check_pass "GIF key" "the KLIPY key in $where can be read (64 letters and digits)"
    return
  fi
  why=$(print -r -- "$why" | sed $'s/\x1b\\[[0-9;]*m//g' | sed -n 's/^error: //p' | tail -n 1)
  if (( adhoc )); then
    check_skip "GIF key" "the KLIPY key can't be read from 1Password; an ad hoc build goes without GIF search"
  else
    check_fail "GIF key" "${why:-the KLIPY key can't be read from $where}" \
      "Unlock 1Password (it may ask you to approve), then check with scripts/klipy-key.sh --check. See docs/RELEASING.md, \"The GIF key\"."
  fi
}

# ---------------------------------------------------------------- CI
# workflow_name <file in .github/workflows>: the workflow's name: line.
workflow_name() {
  sed -n 's/^name: *//p' ".github/workflows/$1" 2>/dev/null | head -n 1 | tr -d "\"'"
}

# ci_status <workflow name>: "none", or the newest run of that workflow for
# HEAD as status<TAB>conclusion<TAB>url<TAB>id. Fails (with gh's message) if
# gh does. It filters by name rather than asking for the workflow file, which
# GitHub only knows once it's on the default branch.
ci_status() {
  local out
  out=$(gh run list --commit "$head_sha" --limit 100 \
    --json workflowName,status,conclusion,url,databaseId \
    --jq "[.[] | select(.workflowName == \"$1\")] | .[0] // empty | [.status, (.conclusion // \"\"), .url, (.databaseId | tostring)] | @tsv" 2>&1) || {
    print -r -- "${out//$'\n'/ }"
    return 1
  }
  print -r -- "${out:-none}"
}

check_ci() {
  check_section "CI"
  if (( adhoc )); then
    check_skip "CI checks" "ad hoc build"
    return
  fi
  if (( ! ci_check )); then
    check_skip "CI checks" "--skip-ci-check"
    return
  fi
  if ! command -v gh >/dev/null; then
    check_fail "CI workflow" "the GitHub CLI (gh) isn't installed" \
      "brew install gh, then gh auth login. Or rerun with --skip-ci-check."
    return
  fi
  if ! gh auth status >/dev/null 2>&1; then
    check_fail "CI workflow" "gh isn't signed in to GitHub" "Run gh auth login. Or rerun with --skip-ci-check."
    return
  fi

  local workflow label name run
  local -a fields
  for workflow label in ci.yml "CI workflow" media-sites.yml "Media sites workflow"; do
    name=$(workflow_name "$workflow")
    if [[ -z "$name" ]]; then
      if [[ $workflow == ci.yml ]]; then
        check_fail "$label" ".github/workflows/$workflow is missing or has no name" "Restore it from git."
      else
        check_skip "$label" "no .github/workflows/$workflow"
      fi
      continue
    fi
    if ! run=$(ci_status "$name"); then
      check_fail "$label" "couldn't list the runs for $short_sha: $run" \
        "Check that gh works here (gh run list --commit $head_sha), or rerun with --skip-ci-check."
      continue
    fi
    if [[ "$run" == none ]]; then
      if [[ $workflow == ci.yml ]]; then
        check_fail "$label" "no run for $short_sha yet" \
          "Push it (git push $remote $branch), wait for CI to finish (gh run watch), then run this again."
      else
        check_pass "$label" "didn't run for $short_sha (it runs when media code changes)"
      fi
      continue
    fi
    fields=("${(@ps:\t:)run}")
    if [[ "$fields[1]" != completed ]]; then
      check_fail "$label" "still running for $short_sha ($fields[3])" \
        "Wait for it to finish (gh run watch $fields[4]), then run this again."
    elif [[ "$fields[2]" == success ]]; then
      check_pass "$label" "passed for $short_sha"
    else
      local outcome
      case "$fields[2]" in
        failure|"") outcome="failed" ;;
        cancelled) outcome="was cancelled" ;;
        timed_out) outcome="timed out" ;;
        *) outcome="ended with ${fields[2]}" ;;
      esac
      check_fail "$label" "$outcome for $short_sha: $fields[3]" \
        "Open the run and fix what failed, then push and wait for CI again. If it was a fluke: gh run rerun $fields[4] --failed."
    fi
  done
}

# ---------------------------------------------------------------- adult domains
# Compared with the previous stable release's list (previous_tag), for a
# beta too: each stable release ships a fresher list than the last one.
check_adult_domains() {
  check_section "Adult-domain list"
  local name="Adult-domain list" fix="Run scripts/update-adult-domains.sh, check its summary and commit the list (docs/RELEASING.md, \"The adult-domain list\")."
  local date commit tag tag_header tag_date tag_commit now then_ age
  if [[ ! -f "$adult_list" ]]; then
    check_fail "$name" "$adult_list is missing" "$fix"
    return
  fi
  date=$(sed -n '1,40s/^# Date: *\([0-9-]*\).*/\1/p' "$adult_list" | head -n 1)
  commit=$(sed -n '1,40s/^# Commit: *\([0-9a-f]*\).*/\1/p' "$adult_list" | head -n 1)
  if [[ ! "$date" =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' ]]; then
    check_fail "$name" "its header has no \"# Date:\" line" "$fix"
    return
  fi
  local refreshed="refreshed $date${commit:+ (upstream ${commit[1,7]})}"
  tag=$(previous_tag)
  if [[ -n "$tag" ]]; then
    tag_header=$(git show "$tag:$adult_list" 2>/dev/null | head -n 40 || true)
    tag_date=$(print -r -- "$tag_header" | sed -n 's/^# Date: *\([0-9-]*\).*/\1/p' | head -n 1)
    tag_commit=$(print -r -- "$tag_header" | sed -n 's/^# Commit: *\([0-9a-f]*\).*/\1/p' | head -n 1)
    if [[ -z "$tag_date" ]]; then
      check_pass "$name" "$refreshed; $tag had no dated list"
    elif [[ "$date" > "$tag_date" || "$commit" != "$tag_commit" || "$date" == "$(date -u +%Y-%m-%d)" ]]; then
      check_pass "$name" "$refreshed; $tag shipped the one from $tag_date"
    else
      check_fail "$name" "last refreshed $date, the same list $tag shipped" "$fix"
    fi
  else
    now=$(date -u +%s)
    then_=$(date -j -u -f '%Y-%m-%d %H:%M:%S' "$date 00:00:00" +%s 2>/dev/null || print 0)
    age=$(( (now - then_) / 86400 ))
    if (( age <= 30 )); then
      check_pass "$name" "$refreshed, $age days ago"
    else
      check_fail "$name" "last refreshed $date, $age days ago (no release yet, so it must be at most 30 days old)" "$fix"
    fi
  fi
}

# ---------------------------------------------------------------- generated files
# A fingerprint of everything git would report: tracked changes and untracked
# files that aren't ignored.
tree_state() {
  { git status --porcelain=v1 --untracked-files=all; git diff HEAD --no-ext-diff --binary; } | shasum | cut -d' ' -f1
}

check_generated() {
  check_section "Generated files"
  local log="$work/generators.log" before after changed bin
  : > "$log"

  if ! command -v node >/dev/null; then
    check_fail "Settings reference" "node isn't installed" "Install Node 20 or later (nvm install 22)."
  else
    before=$(tree_state)
    if node website/scripts/generate.mjs >> "$log" 2>&1; then
      after=$(tree_state)
      if [[ "$before" == "$after" ]]; then
        check_pass "Settings reference" "website/scripts/generate.mjs changes no committed file"
      else
        changed=$(git status --porcelain=v1 --untracked-files=all | head -n 10)
        check_fail "Settings reference" "website/scripts/generate.mjs changed committed files" \
          "Review the changes it made (git status, git diff) and commit them."
        print -r -- "$changed" | indent
      fi
    else
      check_fail "Settings reference" "website/scripts/generate.mjs failed" \
        "Fix what it reports (node website/scripts/generate.mjs; full output in ${log#$PWD/})."
      grep '^generate:' "$log" | head -n 10 | indent || true
    fi
  fi

  print "    Building vela-theme-tool and vela-media-tool…"
  if ! { swift build --package-path Packages/VelaKit --scratch-path "$swift_scratch" --product vela-theme-tool \
         && swift build --package-path Packages/VelaKit --scratch-path "$swift_scratch" --product vela-media-tool; } >> "$log" 2>&1; then
    local why="couldn't build vela-theme-tool and vela-media-tool"
    local fix="Fix the build errors (full output in ${log#$PWD/})."
    check_fail "Theme schema" "$why" "$fix"
    check_fail "Theme token table" "$why" "$fix"
    check_fail "Media sites page" "$why" "$fix"
    swift_failures "$log" | indent
    return
  fi
  bin=$(swift build --package-path Packages/VelaKit --scratch-path "$swift_scratch" --show-bin-path)

  local schema=schemas/vela-theme.schema.json
  if "$bin/vela-theme-tool" schema > "$tmp/schema.json" 2>> "$log" && cmp -s "$tmp/schema.json" "$schema"; then
    check_pass "Theme schema" "$schema is up to date"
  else
    check_fail "Theme schema" "$schema doesn't match the token registry" \
      "swift run --package-path Packages/VelaKit vela-theme-tool schema > $schema, then commit it."
  fi

  local themes_doc=docs/THEMES.md
  sed -n '/^<!-- BEGIN TOKEN TABLE -->$/,/^<!-- END TOKEN TABLE -->$/p' "$themes_doc" | sed '1d;$d' > "$tmp/tokens-committed.md"
  if "$bin/vela-theme-tool" tokens > "$tmp/tokens.md" 2>> "$log" && [[ -s "$tmp/tokens-committed.md" ]] \
     && cmp -s "$tmp/tokens.md" "$tmp/tokens-committed.md"; then
    check_pass "Theme token table" "$themes_doc is up to date"
  else
    check_fail "Theme token table" "the token table in $themes_doc doesn't match the token registry" \
      "Replace everything between the TOKEN TABLE markers in $themes_doc with the output of: swift run --package-path Packages/VelaKit vela-theme-tool tokens. Then commit it."
  fi

  local page=website/reference/media-sites.md
  cp "$page" "$tmp/media-sites.md"
  if "$bin/vela-media-tool" docs --write "$tmp/media-sites.md" >> "$log" 2>&1 && cmp -s "$tmp/media-sites.md" "$page"; then
    check_pass "Media sites page" "$page is up to date"
  else
    check_fail "Media sites page" "$page doesn't match MediaSites.swift" \
      "swift run --package-path Packages/VelaKit vela-media-tool docs --write $page, then commit it."
  fi
}

# ---------------------------------------------------------------- Alfred workflow
# The workflow Settings → Integrations installs: the committed file must be
# the one its record describes (docs/RELEASING.md, "The Alfred workflow").
check_alfred_workflow() {
  check_section "Alfred workflow"
  local output
  if output=$(scripts/update-alfred-workflow.sh --check 2>&1); then
    output=${output#*: }
    if [[ "$output" == *"from local build" ]]; then
      check_pass "Bundled workflow" "${output%, from local build}, a local build (scripts/update-alfred-workflow.sh --release bundles a published one)"
    else
      check_pass "Bundled workflow" "$output"
    fi
  else
    check_fail "Bundled workflow" "$(print -r -- "$output" | sed $'s/\x1b\\[[0-9;]*m//g; s/^error: //' | tr '\n' ' ' | sed 's/ *$//')" \
      "Bundle the workflow again with scripts/update-alfred-workflow.sh --release <tag> (or --local) and commit both files (docs/RELEASING.md, \"The Alfred workflow\")."
  fi
}

# ---------------------------------------------------------------- tests
check_tests() {
  check_section "Tests"
  if (( ! run_tests )); then
    check_skip "Package tests" "--skip-tests"
    return
  fi
  local log="$work/swift-test.log" summary unfinished
  print "    Running swift test (the first run builds everything and takes a few minutes)…"
  if swift test --package-path Packages/VelaKit --scratch-path "$swift_scratch" > "$log" 2>&1; then
    # Each test target's run starts with "Test run started." and ends with
    # "Test run with N tests in M suites passed". A run with no end means the
    # test process quit early (a test exited it), which swift test can still
    # report as success. Name the last test each such run started.
    unfinished=$(sed $'s/\x1b\\[[0-9;]*m//g' "$log" | awk '
      /Test run started/ { if (open) print (last == "" ? "?" : last); open = 1; last = ""; next }
      /Test run with [0-9]+ tests? in [0-9]+ suites? (passed|failed)/ { open = 0; next }
      /Test .* started\.$/ { last = $0; sub(/^.*Test /, "", last); sub(/ started\.$/, "", last) }
      END { if (open) print (last == "" ? "?" : last) }' | paste -sd , - | sed 's/,/, /g')
    summary=$(awk '/Test run with [0-9]+ tests? in [0-9]+ suites? passed/ {
        for (i = 1; i < NF; i++) { if ($i == "with") tests += $(i + 1); if ($i == "in") suites += $(i + 1) }
      } END { if (tests) print tests " tests in " suites " suites" }' "$log")
    if [[ -n "$unfinished" ]]; then
      check_fail "Package tests" "swift test passed, but a test run never finished; the last test it started: $unfinished" \
        "That test (or one near it) ends the test process early, so the tests after it never ran. Fix it, then run swift test again (output in ${log#$PWD/})."
    else
      check_pass "Package tests" "${summary:+$summary passed}"
    fi
  else
    check_fail "Package tests" "swift test failed" \
      "Fix the failing tests (the output above; all of it in ${log#$PWD/}), then commit, push and wait for CI."
    swift_failures "$log" | indent
  fi
}

# ---------------------------------------------------------------- website
check_website() {
  check_section "Website"
  local log="$work/website.log" summary
  if ! command -v npm >/dev/null; then
    check_fail "Website" "npm isn't installed" "Install Node 20 or later (nvm install 22)."
    return
  fi
  print "    Building the website…"
  if (
    cd website
    if [[ ! -d node_modules ]]; then npm ci; fi
    npm run docs:build && npm run docs:check
  ) > "$log" 2>&1; then
    summary=$(grep '^check-site:' "$log" | tail -n 1 || true)
    check_pass "Website" "builds; ${summary#check-site: }"
  else
    check_fail "Website" "the website doesn't build or check out" \
      "Fix what the log says (${log#$PWD/}), then check with: (cd website && npm run docs:build && npm run docs:check)."
    sed $'s/\x1b\\[[0-9;]*m//g' "$log" | grep -E 'error|Error|check-site:|generate:|✖' | head -n 20 | indent || true
    if ! grep -qE 'error|Error|check-site:|generate:|✖' "$log"; then tail -n 15 "$log" | indent; fi
  fi
}

# ---------------------------------------------------------------- media sites
check_media_sites() {
  check_section "Media sites"
  if (( ! media_check )); then
    if [[ "$media_check_option" == 0 ]]; then
      check_skip "Media sites" "--skip-media-check"
    else
      check_skip "Media sites" "ad hoc build (add --media-check to check)"
    fi
    return
  fi
  # Every live sample in MediaSites.swift must still resolve against the real
  # site (docs/RELEASING.md, "When the media check fails").
  local failed_sites="$tmp/failed-sites" broken
  if scripts/check-media-sites.sh --scratch-path "$swift_scratch" --failed-sites-file "$failed_sites"; then
    check_pass "Media sites" "every site works"
  else
    broken=$(paste -sd , - < "$failed_sites" 2>/dev/null | sed 's/,/, /g' || true)
    check_fail "Media sites" "the check failed${broken:+ for $broken}" \
      "Update the site's sample or fix its resolver (see \"When the media check fails\" in docs/RELEASING.md), or rerun with --skip-media-check."
  fi
}

# ---------------------------------------------------------------- scroll benchmark
# Scrolling must cost no more than the baseline allows (the budgets are in
# scripts/lib/benchmark-scroll.py). The benchmark builds its own copy of Vela
# (build/benchmark) and compares the medians of its runs with the baseline,
# which only means something on the kind of Mac and display it was recorded on.
check_scroll_benchmark() {
  check_section "Scroll benchmark"
  if (( ! scroll_benchmark )); then
    if [[ "$scroll_benchmark_option" == 0 ]]; then
      check_skip "Scroll benchmark" "--skip-scroll-benchmark"
    else
      check_skip "Scroll benchmark" "ad hoc build (add --scroll-benchmark to run it)"
    fi
    return
  fi
  local baseline=benchmarks/scroll-baseline.json log="$work/scroll-benchmark.log" why
  local -i scroll_status=0
  if [[ ! -f "$baseline" ]] || grep -q '"placeholder": true' "$baseline"; then
    check_skip "Scroll benchmark" "no baseline recorded in $baseline yet (scripts/benchmark-scroll.sh --update-baseline records one)"
    return
  fi
  print "    Running scripts/benchmark-scroll.sh (about 12 minutes; its window is invisible and never takes the focus)…"
  scripts/benchmark-scroll.sh --check --out "$work/scroll-benchmark" > "$log" 2>&1 || scroll_status=$?
  case $scroll_status in
    0)
      check_pass "Scroll benchmark" "every budgeted number is within $baseline's budget" ;;
    3)
      why=$(grep -m 1 -E 'recorded on a different setup|No baseline' "$log" | sed 's/, so nothing is checked.*//' || print "nothing to compare with")
      check_skip "Scroll benchmark" "${why%.}" ;;
    1)
      if grep -q '^Over budget' "$log"; then
        check_fail "Scroll benchmark" "scrolling costs more than $baseline allows" \
          "Find the change that made it slower (docs/RELEASING.md, \"Scroll benchmark\"; everything is in ${log#$PWD/}). If the cost is intended, record a new baseline with scripts/benchmark-scroll.sh --update-baseline and commit it."
        sed -n '/^Over budget/,$p' "$log" | sed 1d | head -n 12 | indent
      else
        check_fail "Scroll benchmark" "the benchmark didn't finish" \
          "See ${log#$PWD/}, or run scripts/benchmark-scroll.sh on its own. To release anyway, rerun with --skip-scroll-benchmark."
        tail -n 8 "$log" | indent
      fi ;;
    *)
      check_fail "Scroll benchmark" "scripts/benchmark-scroll.sh exited with $scroll_status" \
        "See ${log#$PWD/}. To release anyway, rerun with --skip-scroll-benchmark."
      tail -n 8 "$log" | indent ;;
  esac
}

check_git
check_version
check_updates
check_gif_key
check_ci
check_adult_domains
check_generated
check_alfred_workflow
check_tests
check_website
check_media_sites
check_scroll_benchmark

# With --results, the caller prints the summary and the verdict.
if [[ -n "$results" ]]; then
  if (( release_checks_failed )); then exit 1; fi
  exit 0
fi
print_check_summary "$RELEASE_CHECKS_RESULTS"
print
if (( release_checks_failed )); then
  print -P "%F{red}✗ $release_checks_failed preflight check(s) failed. Fix them and run the checks again.%f"
  exit 1
fi
if (( adhoc )); then
  print -P "%F{green}✓ The checks for an ad hoc build passed (git, version and CI aren't checked for one).%f"
else
  print -P "%F{green}✓ Ready to release Vela $display_version (${build_number:-?}).%f"
fi
