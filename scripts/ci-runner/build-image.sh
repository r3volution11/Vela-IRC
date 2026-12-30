#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Builds vela-ci, the Tart image the local CI runner clones for each job,
# made as close as it can be to GitHub's xcode-27 runner image.
#
#   scripts/ci-runner/build-image.sh                 # build (or rebuild) vela-ci
#   scripts/ci-runner/build-image.sh --keep          # keep the build VM if something fails
#
# It starts from Cirrus Labs' Xcode image for the Xcode GitHub's image uses
# by default (ghcr.io/cirruslabs/macos-golden-gate-xcode:27.1: macOS 27.0
# and Xcode 27.1, pulled the first time, about 80 GB), clones it to
# vela-ci-build, and boots that with no window. Then image-setup.sh, run in
# the VM, adds what the Mac jobs need:
#
# - the iOS Simulator runtime GitHub's image runs the iOS jobs on (iOS 27.2,
#   build 24B8117), and the iPhones and iPads it has for it;
# - the system packages of the newest Xcode on GitHub's image (27.3), so the
#   Simulator service is the same version as there: they're copied from
#   that Xcode on this Mac, when it has it, and left out (with a warning)
#   when it doesn't;
# - Reduce Motion and Reduce Transparency on, as on GitHub's Mac, Automation
#   Mode without a password, and no sleep, Spotlight indexing or software
#   updates;
# - Node 24, and the GitHub Actions runner, checked against GitHub's checksum.
#
# Xcode 27.1 won't download the iOS 27.2 runtime, so this Mac does
# (xcodebuild -downloadPlatform, from Apple's public downloads) and shares it
# with the VM, read-only, from ~/Library/Caches/vela-ci/share. That also
# installs the runtime on this Mac if it doesn't have it yet.
#
# After a restart, it checks all of that, and only then replaces vela-ci with
# the new image. Job VMs already running carry on with the old one. Nothing
# secret goes in: no gh token, no Config/*.xcconfig, no Apple ID.
#
# It takes about 30 minutes after the first pull, and one of the two VMs a
# Mac may run at once: it waits while two are running.
#
# Options:
#   --from <image>         The image to start from (default above).
#   --xcode <version>      The Xcode it must have, and selects (default 27.1).
#   --ios <build>          The iOS Simulator runtime's build (default 24B8117, iOS 27.2).
#   --packages-from <ver>  The Xcode whose system packages to install (default
#                          27.3); "none" leaves the image's own.
#   --runner <version>     The Actions runner (default: the newest release).
#   --name <name>          The image to make (default vela-ci).
#   --keep                 Keep vela-ci-build if the build fails, to look into it.
#
# Exit codes: 0 built; 1 failed; 2 bad option.
set -euo pipefail

script="${0:A}"
cd "${0:A:h}/.."
source lib/ci-runner.zsh
zmodload zsh/datetime

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
fail() { print -u2 -r -- "error: $1"; exit 1; }
step() { print -r -- "==> $1"; }

from=ghcr.io/cirruslabs/macos-golden-gate-xcode:27.1
xcode=27.1
ios=24B8117
packages_from=27.3
runner=""
name=$ci_base
keep=0
while (( $# )); do
  case "$1" in
    --from|--xcode|--ios|--packages-from|--runner|--name)
      [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "$1 needs a value"; exit 2; }
      case "$1" in
        --from) from=$2 ;;
        --xcode) xcode=$2 ;;
        --ios) ios=$2 ;;
        --packages-from) packages_from=$2 ;;
        --runner) runner=${2#v} ;;
        --name) name=$2 ;;
      esac
      shift 2 ;;
    --keep) keep=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 -r -- "unknown option: $1 (see --help)"; exit 2 ;;
  esac
done

for tool in tart gh jq; do
  command -v $tool > /dev/null || fail "$tool isn't installed (see scripts/ci-runner/README.md)"
done
build=$name-build
[[ $build != $ci_prefix* ]] || fail "--name can't start with $ci_prefix"

# The runner: its version and the checksum GitHub publishes for its Mac build.
step "The Actions runner"
if [[ -n $runner ]]; then
  release=$(gh api "repos/actions/runner/releases/tags/v$runner")
else
  release=$(gh api repos/actions/runner/releases/latest)
fi
runner=$(jq -r '.tag_name | ltrimstr("v")' <<< "$release")
asset="actions-runner-osx-arm64-$runner.tar.gz"
sha=$(jq -r --arg asset "$asset" '.assets[] | select(.name == $asset) | .digest // "" | ltrimstr("sha256:")' <<< "$release")
[[ $sha =~ ^[0-9a-f]{64}$ ]] || sha=$(jq -r '.body' <<< "$release" | grep -o "<!-- BEGIN SHA osx-arm64 -->[0-9a-f]*" | sed 's/.*-->//')
[[ $sha =~ ^[0-9a-f]{64}$ ]] || fail "couldn't find the checksum of $asset"
print -r -- "    $runner ($asset, sha256 $sha)"

integer vm_pid=0
cleanup() {
  local code=$?
  trap - EXIT INT TERM HUP
  if (( vm_pid )); then
    tart stop "$build" --timeout 30 > /dev/null 2>&1 || true
    wait $vm_pid 2> /dev/null || true
  fi
  if (( code != 0 )); then
    if (( keep )); then
      print -u2 -r -- "Kept $build to look into: tart run $build (delete it with tart delete $build)."
    else
      tart delete "$build" > /dev/null 2>&1 || true
    fi
  fi
  exit $code
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

share="$HOME/Library/Caches/vela-ci/share"

# The iOS runtime, exported where the VM can read it.
step "The iOS Simulator runtime $ios"
mkdir -p "$share"
bundle=("$share"/iphonesimulator_*_$ios.exportedBundle(N))
if (( ! ${#bundle} )); then
  (cd "$share" && xcodebuild -downloadPlatform iOS -buildVersion "$ios" -exportPath "$share" 2>&1 | tr '\r' '\n' | grep -v '%') || true
  bundle=("$share"/iphonesimulator_*_$ios.exportedBundle(N))
  (( ${#bundle} )) || fail "couldn't download the iOS Simulator runtime $ios"
fi
print -r -- "    ${bundle[1]:t}"

# The system packages of the newest Xcode on GitHub's image, from that Xcode here.
step "System packages from Xcode $packages_from"
rm -rf "$share/packages"
if [[ $packages_from != none ]]; then
  for app in /Applications/Xcode*.app(N); do
    [[ $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist" 2> /dev/null) == $packages_from ]] || continue
    mkdir -p "$share/packages"
    cp "$app"/Contents/Resources/Packages/*.pkg "$share/packages/"
    print -r -- "    from $app ($(/usr/libexec/PlistBuddy -c 'Print ProductBuildVersion' "$app/Contents/version.plist"))"
    break
  done
  [[ -d $share/packages ]] || print -r -- "    warning: no Xcode $packages_from in /Applications; the image keeps Xcode $xcode's Simulator service"
fi

boot() {
  tart run "$build" --no-graphics --no-audio --no-clipboard --dir="share:${share}:ro" > "$ci_logs/build-image.tart.log" 2>&1 &
  vm_pid=$!
  integer start=$EPOCHSECONDS
  until tart exec "$build" /usr/bin/true > /dev/null 2>&1; do
    kill -0 $vm_pid 2> /dev/null || fail "the VM stopped while booting (see $ci_logs/build-image.tart.log)"
    (( EPOCHSECONDS - start < 300 )) || fail "the VM didn't boot in 5 minutes"
    sleep 3
  done
}

shutdown_vm() {
  tart stop "$build" --timeout 60 > /dev/null 2>&1 || true
  wait $vm_pid 2> /dev/null || true
  vm_pid=0
}

wait_for_a_slot() {
  local ours others
  while true; do
    read -r ours others <<< "$(ci_running_counts)"
    (( ours + others < ci_vm_limit )) && return 0
    print -r -- "    Two VMs are running (Apple's limit); waiting for one to stop…"
    sleep 30
  done
}

mkdir -p "$ci_logs"
step "Cloning $from to $build"
if tart get "$build" > /dev/null 2>&1; then
  tart stop "$build" --timeout 10 > /dev/null 2>&1 || true
  tart delete "$build"
fi
tart clone "$from" "$build"
tart set "$build" --cpu $ci_cpu --memory $ci_memory --display 1024x768px --random-mac

step "Setting it up"
wait_for_a_slot
boot
tart exec -i "$build" /bin/zsh -s -- setup "$xcode" "$ios" "$runner" "$sha" < ci-runner/image-setup.sh
shutdown_vm

step "Checking it after a restart"
wait_for_a_slot
boot
tart exec -i "$build" /bin/zsh -s -- check "$xcode" "$ios" "$runner" "$sha" < ci-runner/image-setup.sh
shutdown_vm

step "Replacing $name"
if tart get "$name" > /dev/null 2>&1; then
  tart delete "$name"
fi
tart rename "$build" "$name"
print -r -- "Built $name: $(tart get "$name" --format json | jq -r '"\(.CPU) CPUs, \(.Memory / 1024) GB, display \(.Display), \(.Size) GB on disk"')."
