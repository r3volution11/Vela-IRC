#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Signs Vela Dev (Debug builds) with your own certificate instead of ad hoc,
# so the Keychain stops asking for your password after every build.
#
#   scripts/dev-signing.sh                 # write Config/Signing.xcconfig
#   scripts/dev-signing.sh --make-profile  # also have Xcode make Vela Dev's
#                                          # provisioning profile, for iCloud sync
#   scripts/dev-signing.sh --remove        # delete it: Vela Dev is ad hoc again
#
# Why: Vela keeps passwords and channel keys in the login keychain, which
# lets an app read an item only if its code signature matches the one the
# item trusts. An ad hoc signature is a hash of the build itself, so every
# rebuild looks like a new app and macOS asks again, once per item. Signed
# with a certificate, every build has the same identity (your team), and
# "Always Allow" sticks.
#
# Uses the certificate Config/Signing.xcconfig already names, if it's still
# there (changing it would make the Keychain ask again), else your first
# "Apple Development" certificate, or else your "Developer ID Application"
# one. Config/Signing.xcconfig is git-ignored and holds only the
# certificate's name, its SHA-1, your team ID and a profile's name, nothing
# secret. Without it, Vela Dev is signed ad hoc, as on CI and in the test VMs.
#
# iCloud sync and channel links need more: entitlements only a provisioning
# profile allows (the iCloud container, and the associated domain
# applinks:velairc.app that lets https://velairc.app/join/ links open Vela
# Dev). How Vela Dev gets one depends on the certificate:
# - Apple Development: Xcode signs automatically and keeps the profile up to
#   date (--make-profile has it make the first one, turning on iCloud and
#   Associated Domains for the App ID). Your Mac must be registered in your
#   developer account and the account signed in to Xcode.
# - Developer ID: Xcode only manages Developer ID profiles for exports, so
#   make one yourself in your developer account (Profiles → + → Developer ID,
#   App ID io.github.r3volution11.Vela.dev with its iCloud container and
#   Associated Domains), download it and double-click it, then run this
#   again. A profile made before channel links has no Associated Domains:
#   edit it there (with Associated Domains on for the App ID), download it
#   again and run this again.
# With a profile, Vela Dev is built with Vela/Vela-Dev.entitlements;
# without one, iCloud sync says it isn't available in Vela Dev, and channel
# links open the browser (vela-dev:// links still work).
set -euo pipefail
cd "${0:A:h}/.."
file=Config/Signing.xcconfig

make_profile=0
case "${1:-}" in
  --remove)
    rm -f "$file"
    print -P "%F{green}✓%f Removed $file. Vela Dev is signed ad hoc again."
    exit 0
    ;;
  --make-profile) make_profile=1 ;;
  "") ;;
  *)
    print -u2 "Usage: scripts/dev-signing.sh [--make-profile | --remove]"
    exit 2
    ;;
esac

identities=$(security find-identity -v -p codesigning)
line=""
if [[ -f $file ]]; then
  current=$(sed -nE 's/^VELA_DEV_SIGN_IDENTITY = ([0-9A-F]{40})$/\1/p' "$file")
  [[ -z $current ]] && grep -q '^VELA_DEV_SIGN_IDENTITY = Apple Development$' "$file" \
    && current=$(print -r -- "$identities" | grep '"Apple Development: ' | head -1 | awk '{print $2}')
  [[ -n $current ]] && line=$(print -r -- "$identities" | grep " $current " | head -1 || true)
fi
[[ -n $line ]] || line=$(print -r -- "$identities" | grep '"Apple Development: ' | head -1 || true)
[[ -n $line ]] || line=$(print -r -- "$identities" | grep '"Developer ID Application: ' | head -1 || true)
if [[ -z $line ]]; then
  print -u2 "No Apple Development or Developer ID Application certificate in your keychain, so Vela Dev stays signed ad hoc."
  exit 1
fi
sha1=$(print -r -- "$line" | awk '{print $2}')
name=$(print -r -- "$line" | sed -E 's/.*"(.*)"/\1/')
team=$(security find-certificate -c "$name" -p | openssl x509 -noout -subject | sed -nE 's/.*OU=([A-Z0-9]{10}).*/\1/p')
[[ -n $team ]] || { print -u2 "Couldn't read the team ID from \"$name\"."; exit 1; }

bundle_id=io.github.r3volution11.Vela.dev
style=Manual
identity=$sha1
profile=""
profile_uuid=""
# Vela/Vela-Dev.entitlements needs a profile that allows both.
allows_dev_entitlements() {
  print -r -- "$1" | grep -q "iCloud.$bundle_id" && print -r -- "$1" | grep -q "com.apple.developer.associated-domains"
}
outdated=""
if [[ $name == "Developer ID Application: "* ]]; then
  # A Developer ID profile you made (not one of Xcode's: manual signing
  # can't use those) that allows Vela Dev's iCloud container and
  # associated domain.
  dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  for f in "$dir"/*.provisionprofile(N) "$HOME/Library/MobileDevice/Provisioning Profiles"/*.provisionprofile(N); do
    plist=$(security cms -D -i "$f" 2>/dev/null) || continue
    [[ $(print -r -- "$plist" | plutil -extract IsXcodeManaged raw - 2>/dev/null) == true ]] && continue
    [[ $(print -r -- "$plist" | plutil -extract ProvisionsAllDevices raw - 2>/dev/null) == true ]] || continue
    print -r -- "$plist" | grep -q "<string>$team.$bundle_id</string>" || continue
    if ! allows_dev_entitlements "$plist"; then
      # One from before channel links: iCloud, but no Associated Domains.
      print -r -- "$plist" | grep -q "iCloud.$bundle_id" && outdated=$(print -r -- "$plist" | plutil -extract Name raw -)
      continue
    fi
    profile=$(print -r -- "$plist" | plutil -extract Name raw -)
    # By its UUID, not its name: a profile edited in your developer
    # account keeps its name, and the old one, still installed, would
    # match the name too.
    profile_uuid=$(print -r -- "$plist" | plutil -extract UUID raw -)
    break
  done
else
  # Xcode signs automatically and makes the profile itself.
  style=Automatic
  identity="Apple Development"
  if (( make_profile )); then
    print "Having Xcode make Vela Dev's provisioning profile (a build of Vela Dev)…"
    xcodebuild -project Vela.xcodeproj -scheme Vela -configuration Debug -destination 'platform=macOS' \
      -derivedDataPath build/DerivedData CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$team" \
      CODE_SIGN_IDENTITY="Apple Development" VELA_ENTITLEMENTS=Vela/Vela-Dev.entitlements \
      -allowProvisioningUpdates -quiet build 2>&1 | grep -E "error:" || true
  fi
  # Xcode's profile for Vela Dev, once it has made one with iCloud and
  # Associated Domains.
  for f in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.provisionprofile(N); do
    plist=$(security cms -D -i "$f" 2>/dev/null) || continue
    [[ $(print -r -- "$plist" | plutil -extract Name raw - 2>/dev/null) == "Mac Team Provisioning Profile: $bundle_id" ]] || continue
    allows_dev_entitlements "$plist" && profile=automatic && break
  done
fi

{
  print -r -- "// Written by scripts/dev-signing.sh: signs Vela Dev (Debug builds) with"
  print -r -- "// \"$name\","
  print -r -- "// so the Keychain trusts every build. Git-ignored. Delete this file, or run"
  print -r -- "// scripts/dev-signing.sh --remove, to sign Vela Dev ad hoc again."
  print -r -- "VELA_DEV_SIGN_IDENTITY = $identity"
  print -r -- "VELA_DEV_SIGN_STYLE = $style"
  print -r -- "VELA_DEV_TEAM = $team"
  if [[ -n $profile ]]; then
    print -r -- "// iCloud sync's entitlements, which the provisioning profile allows."
    print -r -- "// Debug only: a local Release build is signed ad hoc, which can't carry them."
    print -r -- "VELA_ENTITLEMENTS[config=Debug] = Vela/Vela-Dev.entitlements"
    if [[ $profile != automatic ]]; then
      print -r -- "// \"$profile\", by its UUID."
      print -r -- "VELA_DEV_PROFILE = $profile_uuid"
    fi
  fi
} > "$file"

print -P "%F{green}✓%f Wrote $file: Vela Dev is signed with \"$name\"."
if [[ $profile == automatic ]]; then
  print "  Signed automatically with its provisioning profile: iCloud sync and channel links work in Vela Dev."
elif [[ -n $profile ]]; then
  print "  With \"$profile\": iCloud sync and channel links work in Vela Dev."
elif [[ $style == Automatic ]]; then
  print "  iCloud sync and channel links need a provisioning profile: scripts/dev-signing.sh"
  print "  --make-profile has Xcode make one."
elif [[ -n $outdated ]]; then
  print "  \"$outdated\" has no Associated Domains (it's from before channel links), so Vela Dev"
  print "  is built without it for now: no iCloud sync. In your developer account, turn on"
  print "  Associated Domains for $bundle_id, edit the profile and save it, download it,"
  print "  double-click it, and run this again."
else
  print "  iCloud sync needs a Developer ID provisioning profile for $bundle_id,"
  print "  which you make in your developer account (see the top of this script)."
fi
if [[ ${current:-} != "$sha1" ]]; then
  print "  Build and open Vela Dev again (scripts/run.sh --dev). The Keychain asks once more"
  print "  for each saved password; choose Always Allow, and later builds won't ask."
fi
