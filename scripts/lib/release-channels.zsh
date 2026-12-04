# Shared by scripts/release.sh, scripts/release-preflight.sh and
# scripts/verify-release.sh (sourced, not run): Vela's release channels, and
# the git and GitHub steps a beta needs (docs/RELEASING.md, "Beta Releases").
#
#   Stable  Built from main and tagged v1.7.0. A normal GitHub release,
#           marked Latest, which the website's Download button gives
#           (releases/latest/download/Vela.dmg). Its update-feed item has no
#           <sparkle:channel>, so every copy of Vela is offered it. Its
#           Info.plist's VelaVersionLabel is empty.
#   Beta    Built from next and tagged v1.7.0-beta.2. A GitHub pre-release,
#           never Latest. Its update-feed item is in the beta channel, as
#           "1.7.0 Beta 2", so only copies set to Get Updates: Beta are
#           offered it. Its VelaVersionLabel is "Beta 2" (VELA_VERSION_LABEL,
#           which scripts/release.sh passes in its private xcconfig).
#
# Build numbers (CURRENT_PROJECT_VERSION) rise across both channels: Sparkle
# compares only those. The update feed (website/public/appcast.xml) is one
# file, on main, for both; website/scripts/appcast.mjs has the same names and
# checks the feed's order.

# release_channel_is_valid <channel>: stable or beta.
release_channel_is_valid() {
  [[ $1 == (stable|beta) ]]
}

# release_branch <channel>: the branch a channel's releases are built from.
release_branch() {
  if [[ $1 == beta ]]; then print -r -- next; else print -r -- main; fi
}

# release_tag <version> <channel> [<number>]: v1.7.0, or v1.7.0-beta.2.
release_tag() {
  if [[ $2 == stable ]]; then print -r -- "v$1"; else print -r -- "v$1-$2.$3"; fi
}

# release_label <channel> [<number>]: what follows the version for people,
# and VelaVersionLabel: nothing for stable, "Beta 2" for a beta.
release_label() {
  [[ $1 == stable ]] || print -r -- "${(C)1} $2"
}

# release_display_version <version> <channel> [<number>]: "1.7.0", or
# "1.7.0 Beta 2" (the release's title, and the version in the update feed).
release_display_version() {
  local label
  label=$(release_label "$2" "${3:-}")
  print -r -- "$1${label:+ $label}"
}

# next_beta_number <version> <remote>: the number of the next beta of
# <version>: one more than the highest v<version>-beta.<N> tagged here or on
# <remote>, or 1 for the first. Fails, printing nothing, when <remote> can't
# be asked.
next_beta_number() {
  local version=$1 remote=$2 remote_tags name
  local -i highest=0
  remote_tags=$(git ls-remote --tags --refs "$remote" "refs/tags/v$version-beta.*" 2>/dev/null) || return 1
  for name in ${${(f)remote_tags}##*/} $(git tag --list "v$version-beta.*"); do
    name=${name#v$version-beta.}
    if [[ $name == <-> ]] && (( name > highest )); then
      highest=$name
    fi
  done
  print -r -- $(( highest + 1 ))
}

# release_github_state <repository> <tag> <channel>: whether the GitHub
# release for <tag> is published the way its channel needs:
#   stable  published (not a draft or a pre-release) and Latest:
#           releases/latest/download/Vela.dmg, the website's Download
#           button, gives its Vela.dmg;
#   beta    published as a pre-release, and the Download button still gives
#           a stable release's Vela.dmg.
# Sets release_state to what it found, and returns 1 when that's wrong.
# Needs gh, signed in, and curl.
release_github_state() {
  local repository=$1 tag=$2 channel=$3 flags location latest_tag=""
  typeset -g release_state=""
  if ! flags=$(gh release view "$tag" --repo "$repository" --json isDraft,isPrerelease --jq '"\(.isDraft) \(.isPrerelease)"' 2>&1); then
    release_state="gh can't find the release $tag: ${flags//$'\n'/ }"
    return 1
  fi
  location=$(curl -sS -o /dev/null -w '%{redirect_url}' "https://github.com/$repository/releases/latest/download/Vela.dmg" 2>&1 || true)
  if [[ $location =~ '/releases/download/([^/]+)/Vela\.dmg$' ]]; then
    latest_tag=$match[1]
  fi
  local download
  if [[ -n $latest_tag ]]; then
    download="releases/latest/download/Vela.dmg gives $latest_tag's Vela.dmg"
  else
    download="releases/latest/download/Vela.dmg doesn't give a release's Vela.dmg (${${location//$'\n'/ }:-no redirect})"
  fi
  if [[ $flags == "true "* ]]; then
    release_state="$tag is still a draft, not published"
    return 1
  fi
  if [[ $channel == stable ]]; then
    if [[ $flags == *" true" ]]; then
      release_state="$tag is marked as a pre-release, so the Download button skips it"
      return 1
    elif [[ $latest_tag != "$tag" ]]; then
      release_state="$tag is published, but $download, not $tag's"
      return 1
    fi
    release_state="published and Latest: $download"
    return 0
  fi
  if [[ $flags != *" true" ]]; then
    release_state="$tag isn't marked as a pre-release, so it can become Latest and the Download button's release"
    return 1
  elif [[ $latest_tag == "$tag" || -z $latest_tag || $latest_tag == *-* ]]; then
    release_state="$tag is a pre-release, but $download: the Download button must give the newest stable release"
    return 1
  fi
  release_state="a pre-release, never Latest; $download"
  return 0
}

# beta_feed_commit <remote> <branch> <built commit> <feed> <message>
#     <merge message> <appcast.mjs add options…>
# A beta is built from next, but the update feed lives on main, which the
# website deploys. This adds the beta's item to <remote>/main's copy of
# <feed> and commits it there, then merges that commit into <branch> (the
# checkout, next, at the commit that was built), so a later
# `git fetch . next:main` stays a fast-forward. Your checkout never leaves
# <branch>: main is checked out in a temporary worktree, which is removed
# afterwards. Nothing is pushed. It refuses, changing nothing, when the
# checkout isn't <branch> at <built commit> with no changes, when
# <remote>/main has commits <branch> doesn't, or when <branch>'s <feed>
# isn't main's (only the release script writes it).
# Sets:
#   feed_commit    the commit on top of <remote>/main: push it to main
#   feed_merge     <branch>'s new HEAD (the merge, or feed_commit itself
#                  when <branch> was main): push it to <branch>
#   feed_worktree  the temporary worktree, kept only when the merge failed
#                  (it holds feed_commit)
#   feed_problem   what went wrong, when it fails
beta_feed_commit() {
  local remote=$1 branch=$2 built=$3 feed=$4 message=$5 merge_message=$6
  shift 6
  local output base current dir
  typeset -g feed_commit="" feed_merge="" feed_worktree="" feed_problem=""
  current=$(git symbolic-ref --short -q HEAD || true)
  if [[ $current != "$branch" || $(git rev-parse HEAD) != "$built" ]]; then
    feed_problem="the checkout is ${current:-a detached HEAD} at $(git rev-parse --short HEAD), not $branch at ${built[1,7]}, the commit that was built"
    return 1
  fi
  if [[ -n $(git status --porcelain --untracked-files=no) ]]; then
    feed_problem="$branch has uncommitted changes"
    return 1
  fi
  if ! output=$(git fetch --quiet "$remote" main 2>&1); then
    feed_problem="couldn't fetch $remote/main: ${output//$'\n'/ }"
    return 1
  fi
  base=$(git rev-parse "refs/remotes/$remote/main")
  if ! git merge-base --is-ancestor "$base" "$built"; then
    feed_problem="$remote/main has commits $branch doesn't, so the feed can't go from main into $branch as a fast-forward later: merge $remote/main into $branch first"
    return 1
  fi
  if ! git diff --quiet "$base" "$built" -- "$feed"; then
    feed_problem="$branch's $feed isn't $remote/main's (only scripts/release.sh changes it): git checkout $remote/main -- $feed, and commit that"
    return 1
  fi
  if ! dir=$(mktemp -d -t vela-release-main 2>&1); then
    feed_problem="couldn't make a temporary folder: $dir"
    return 1
  fi
  feed_worktree="$dir/main"
  if ! output=$(git worktree add --quiet --detach "$feed_worktree" "$base" 2>&1); then
    feed_problem="couldn't check out $remote/main in $feed_worktree: ${output//$'\n'/ }"
    rmdir "$dir" 2>/dev/null || true
    feed_worktree=""
    return 1
  fi
  if ! output=$(node website/scripts/appcast.mjs add "$feed_worktree/$feed" "$@" 2>&1); then
    feed_problem=${output//$'\n'/ }
    _beta_feed_remove_worktree
    return 1
  fi
  if command -v xmllint >/dev/null && ! xmllint --noout "$feed_worktree/$feed" 2>/dev/null; then
    feed_problem="xmllint finds the new $feed malformed"
    _beta_feed_remove_worktree
    return 1
  fi
  if ! output=$(git -C "$feed_worktree" commit --quiet -m "$message" -- "$feed" 2>&1); then
    feed_problem="couldn't commit the feed on main: ${output//$'\n'/ }"
    _beta_feed_remove_worktree
    return 1
  fi
  feed_commit=$(git -C "$feed_worktree" rev-parse HEAD)
  if ! output=$(git merge --quiet --no-edit -m "$merge_message" "$feed_commit" 2>&1); then
    git merge --abort >/dev/null 2>&1 || true
    feed_problem="committed the feed on main as ${feed_commit[1,7]} (in $feed_worktree), but couldn't merge it into $branch: ${output//$'\n'/ }"
    return 1
  fi
  feed_merge=$(git rev-parse HEAD)
  _beta_feed_remove_worktree
}

# Removes beta_feed_commit's temporary worktree and its folder.
_beta_feed_remove_worktree() {
  [[ -n $feed_worktree ]] || return 0
  git worktree remove --force "$feed_worktree" >/dev/null 2>&1 || true
  rmdir "${feed_worktree:h}" 2>/dev/null || true
  feed_worktree=""
}
