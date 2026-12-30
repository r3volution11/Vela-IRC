#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Runs inside the VM that becomes vela-ci: build-image.sh pipes it in, with
#
#   tart exec -i <vm> /bin/zsh -s -- setup <Xcode> <iOS build> <runner> <runner sha256>
#   tart exec -i <vm> /bin/zsh -s -- check <Xcode> <iOS build> <runner> <runner sha256>
#
# with the host's ~/Library/Caches/vela-ci/share shared read-only as "share":
# the iOS runtime build-image.sh exported, and the system packages of a
# newer Xcode, if it found one.
#
# setup makes a Cirrus Labs Xcode image look like GitHub's xcode-27 runner
# image where Vela's Mac jobs can tell (the settings and the steps follow
# actions/runner-images' images/macos/scripts/build, configure-system.sh and
# configure-machine.sh). check, after a restart, says whether it all took.
# It runs as the image's user (admin, which has sudo without a password)
# and never sees a token or a secret.
set -euo pipefail

mode=$1 xcode=$2 ios=$3 runner=$4 runner_sha=$5
step() { print -r -- "==> $1"; }
fail() { print -u2 -r -- "error: $1"; exit 1; }
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# The device set GitHub's image has for its newest iOS runtime.
devices=(
  "iPhone 17" "iPhone 17e" "iPhone 18 Pro" "iPhone 18 Pro Max" "iPhone Air"
  "iPad (A16)" "iPad Air 11-inch (M4)" "iPad Air 13-inch (M4)" "iPad mini (A20 Pro)"
  "iPad Pro 11-inch (M5)" "iPad Pro 13-inch (M5)"
)
share="/Volumes/My Shared Files/share"

# The runtime with that build: "<identifier> <version>", or nothing.
runtime_of_build() {
  xcrun simctl list runtimes -j | python3 -c "
import json, sys
for r in json.load(sys.stdin)['runtimes']:
    if r['buildversion'] == '$ios' and r['isAvailable']: print(r['identifier'], r['version'])
"
}

# The Simulators the iOS jobs pick, by the same rules as ci.yml's steps.
pick_core() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in devices if re.search(r"\.iOS-\d+-\d+$", r)), reverse=True)
print(next(d["udid"] for r in runtimes for d in devices[r] if d["name"].startswith("iPhone")))
'
}
pick_audit() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in devices if re.search(r"\.iOS-\d+-\d+$", r)), reverse=True)
phones = [d for r in runtimes for d in devices[r] if d["name"].startswith("iPhone")]
pro = [d for d in phones if re.fullmatch(r"iPhone \d+ Pro", d["name"])]
print((pro or phones)[0]["udid"])
'
}
device_name() { xcrun simctl list devices -j | python3 -c "
import json, sys
for ds in json.load(sys.stdin)['devices'].values():
    for d in ds:
        if d['udid'] == '$1': print(d['name'])
"; }

setup() {
  step "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), as $(id -un)"

  step "Xcode $xcode, at GitHub's path"
  local app="/Applications/Xcode_$xcode.app" found=""
  if [[ ! -d $app ]]; then
    for found in /Applications/Xcode*.app(N); do
      [[ -L $found ]] && continue
      [[ $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$found/Contents/Info.plist") == $xcode ]] && break
      found=""
    done
    [[ -n $found ]] || fail "no Xcode $xcode in /Applications"
    sudo mv "$found" "$app"
  fi
  sudo rm -f /Applications/Xcode.app
  sudo ln -s "$app" /Applications/Xcode.app
  sudo xcode-select -s "$app/Contents/Developer"
  sudo xcodebuild -license accept
  sudo xcodebuild -runFirstLaunch
  xcodebuild -version

  step "The iOS Simulator runtime $ios"
  if [[ -z $(runtime_of_build) ]]; then
    local -a bundle
    bundle=("$share"/iphonesimulator_*_$ios.exportedBundle(N))
    (( ${#bundle} )) || fail "no iphonesimulator_*_$ios.exportedBundle in the share"
    xcrun simctl runtime add "${bundle[1]}"
  fi
  local runtime_id runtime_version
  read -r runtime_id runtime_version <<< "$(runtime_of_build)"
  [[ -n $runtime_id ]] || fail "the runtime $ios didn't install"
  xcrun simctl list runtimes

  # GitHub's image has newer Xcodes too, and so their Simulator service.
  local pkg
  if [[ -d $share/packages ]]; then
    step "System packages from a newer Xcode"
    for pkg in MobileDevice MobileDeviceDevelopment CoreTypes XcodeSystemResources; do
      [[ -f $share/packages/$pkg.pkg ]] || continue
      pkgutil --check-signature "$share/packages/$pkg.pkg" | grep -q 'signed Apple Software' || fail "$pkg.pkg isn't signed by Apple"
      sudo installer -pkg "$share/packages/$pkg.pkg" -target / > /dev/null
      print -r -- "    $pkg"
    done
    # The old Simulator service is still running: it stalls simctl until it goes.
    killall -9 com.apple.CoreSimulator.CoreSimulatorService 2> /dev/null || true
    sleep 2
  fi
  print -r -- "    Simulator service $(defaults read /Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/Info.plist CFBundleVersion)"

  step "GitHub's Simulators for iOS $runtime_version"
  local udid name
  for udid in $(xcrun simctl list devices -j | python3 -c "
import json, sys
print(' '.join(d['udid'] for d in json.load(sys.stdin)['devices'].get('$runtime_id', [])))
"); do
    xcrun simctl delete "$udid"
  done
  for name in $devices; do
    xcrun simctl create "$name" "$name" "$runtime_id" > /dev/null || print -r -- "    (no $name device type in this Xcode)"
  done
  # Boot the ones the iOS jobs pick once, so a job's first boot isn't a cold one.
  local -a picks
  picks=($(pick_core) $(pick_audit))
  for udid in ${(u)picks}; do
    print -r -- "    warming $(device_name $udid) ($udid)"
    xcrun simctl bootstatus "$udid" -b > /dev/null
    xcrun simctl shutdown "$udid"
  done

  step "Settings, as on GitHub's runner"
  defaults write com.apple.universalaccess reduceMotion -bool true
  defaults write com.apple.universalaccess reduceTransparency -bool true
  defaults write com.apple.coreservices.useractivityd ActivityReceivingEnabled -bool false
  defaults write com.apple.coreservices.useractivityd ActivityAdvertisingAllowed -bool false
  defaults write NSGlobalDomain NSAppSleepDisabled -bool YES
  defaults -currentHost write com.apple.screensaver idleTime -int 0
  sudo pmset -a sleep 0 disksleep 0 displaysleep 0 hibernatemode 0
  sudo rm -f /var/vm/sleepimage
  sudo /usr/sbin/DevToolsSecurity --enable
  sudo automationmodetool enable-automationmode-without-authentication
  sudo mdutil -a -i off > /dev/null
  sudo softwareupdate --schedule off > /dev/null 2>&1 || true
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled -bool false
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool false
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate CriticalUpdateInstall -bool false
  sudo defaults write /Library/Preferences/com.apple.commerce AutoUpdate -bool false
  # The host's DNS forwarder has timed out in Tart VMs; ask public resolvers.
  local service
  service=$(networksetup -listallnetworkservices | sed -n '2,$p' | grep -v '^\*' | head -1)
  sudo networksetup -setdnsservers "$service" 1.1.1.1 8.8.8.8

  step "Node (GitHub's image has Node 24)"
  if [[ $(node --version 2> /dev/null) != v24.* ]]; then
    brew install node@24
    brew link --overwrite --force node@24
  fi
  node --version

  step "The Actions runner $runner"
  rm -rf ~/actions-runner
  mkdir -p ~/actions-runner
  cd ~/actions-runner
  curl -fsSL --retry 3 -o runner.tar.gz \
    "https://github.com/actions/runner/releases/download/v$runner/actions-runner-osx-arm64-$runner.tar.gz"
  [[ $(shasum -a 256 runner.tar.gz | awk '{ print $1 }') == $runner_sha ]] || fail "the runner's checksum doesn't match"
  tar xzf runner.tar.gz
  rm runner.tar.gz
  ./bin/Runner.Listener --version

  step "Cleaning up"
  rm -rf ~/Library/Caches/Homebrew/downloads/* ~/.npm/_cacache 2> /dev/null || true
  sudo rm -rf /private/tmp/* 2> /dev/null || true
  df -h / | tail -1
}

check() {
  integer failed=0
  ok() { print -r -- "    ok    $1"; }
  bad() { print -r -- "    FAIL  $1"; failed+=1; }

  [[ $(sw_vers -productVersion) == 27.0* ]] && ok "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))" || bad "macOS $(sw_vers -productVersion), not 27.0.x"
  local xv
  xv=$(xcodebuild -version | tr '\n' ' ')
  [[ $xv == "Xcode $xcode "* ]] && ok "$xv, at $(xcode-select -p)" || bad "$xv, not Xcode $xcode"
  local runtime_id runtime_version
  read -r runtime_id runtime_version <<< "$(runtime_of_build)"
  [[ -n $runtime_id ]] && ok "iOS $runtime_version Simulator runtime ($ios), Simulator service $(defaults read /Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/Info.plist CFBundleVersion)" \
    || bad "no iOS Simulator runtime $ios"
  local newest
  newest=$(xcrun simctl list runtimes -j | python3 -c "
import json, re, sys
ids = sorted((r['identifier'] for r in json.load(sys.stdin)['runtimes'] if re.search(r'\.iOS-\d+-\d+$', r['identifier'])), reverse=True)
print(ids[0] if ids else '')
")
  [[ $newest == $runtime_id ]] && ok "it's the newest iOS runtime, which the iOS jobs pick" || bad "the iOS jobs would pick $newest"
  local core audit
  core=$(pick_core 2> /dev/null || true)
  audit=$(pick_audit 2> /dev/null || true)
  [[ -n $core ]] && ok "iOS core picks $(device_name $core)" || bad "no iPhone for iOS core"
  [[ $(device_name $audit 2> /dev/null) == "iPhone 18 Pro" ]] && ok "the iOS audit picks iPhone 18 Pro" \
    || bad "the iOS audit picks ${audit:+$(device_name $audit)}${audit:-nothing}, not iPhone 18 Pro"
  # What apps see, not just the preference.
  local seen
  seen=$(swift -e 'import AppKit; let w = NSWorkspace.shared; print(w.accessibilityDisplayShouldReduceMotion, w.accessibilityDisplayShouldReduceTransparency)' 2> /dev/null || true)
  [[ $seen == "true true" ]] && ok "Reduce Motion and Reduce Transparency on" || bad "Reduce Motion, Reduce Transparency: ${seen:-unknown}"
  [[ $(automationmodetool 2>&1) == *"DOES NOT REQUIRE"* ]] && ok "Automation Mode without a password" || bad "Automation Mode asks for a password"
  [[ $(node --version 2> /dev/null) == v24.* ]] && ok "Node $(node --version)" || bad "no Node 24"
  [[ $(~/actions-runner/bin/Runner.Listener --version 2> /dev/null) == $runner ]] && ok "Actions runner $runner" || bad "no Actions runner $runner"
  [[ $(mdutil -s / 2>&1) == *disabled* ]] && ok "Spotlight indexing off" || bad "Spotlight indexing on"
  [[ $(pmset -g | awk '$1 == "sleep" { print $2 }') == 0 ]] && ok "never sleeps" || bad "sleeps"
  local free
  free=$(df -g / | awk 'NR == 2 { print $4 }')
  (( free >= 30 )) && ok "$free GB free" || bad "only $free GB free"
  local http
  http=$(curl -fsS -m 10 -o /dev/null -w '%{http_code}' https://api.github.com 2> /dev/null || true)
  [[ $http == 200 ]] && ok "reaches GitHub" || bad "can't reach api.github.com"
  (( failed == 0 )) || fail "$failed check(s) failed"
}

case $mode in
  setup) setup ;;
  check) check ;;
  *) fail "unknown mode: $mode" ;;
esac
