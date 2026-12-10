#!/bin/zsh
# Checks a built Vela disk image the way users get it. scripts/release.sh runs
# it on build/release/Vela.dmg once the DMG is made, notarized and stapled, and
# stops if a check fails. Run it on its own to check a DMG again, such as the
# one you downloaded from the release page.
#
#   scripts/verify-release.sh build/release/Vela.dmg
#   scripts/verify-release.sh ~/Downloads/Vela.dmg --version 0.2.0 --build 3
#   scripts/verify-release.sh ~/Downloads/Vela.dmg --version 1.7.0 --build 7 \
#       --channel beta --beta-number 2 --published
#
# It mounts the DMG read-only (out of sight, in a temporary folder), checks
# the Vela.app inside, and unmounts it:
#   • the bundle id is io.github.r3volution11.Vela (never the .dev one);
#   • CFBundleShortVersionString and CFBundleVersion are the version and build;
#   • its version label (VelaVersionLabel) is empty for a stable release, and
#     "Beta <N>" for a beta;
#   • it runs on Apple silicon and Intel (arm64 and x86_64);
#   • the App Sandbox entitlement is on;
#   • channel links open Vela: its associated domain is applinks:velairc.app
#     (not in ad hoc builds, which can't have one);
#   • the updater (Sparkle) can work and is safe (check_update_support in
#     scripts/lib/sparkle.zsh): the mach-lookup exception for its installer
#     and no local-build exceptions; its Info.plist keys (the velairc.app
#     feed, daily checks, the installer service, no system profile); a real
#     public key in SUPublicEDKey, not the placeholder; Sparkle is the
#     pinned version, and its framework, XPC services and helpers are
#     signed (Developer ID, hardened runtime, timestamp);
#   • the privacy manifest is in Resources (no tracking), and Info.plist
#     says ITSAppUsesNonExemptEncryption = false;
#   • GIF search's KLIPY key is in Info.plist (VelaKLIPYAPIKey, 64 letters
#     and digits; the key itself is never printed);
#   • no Private Cloud Compute (its Settings switch, its mention in Siri's
#     description of Catch Me Up, or the entitlement): it's in development
#     builds only for now;
#   • its App Intents metadata has every App Shortcut, Catch Me Up and Open
#     Channel, and the VelaIntents package, and its text doesn't name Apple
#     (check_app_intents in scripts/lib/release-checks.zsh);
#   • it carries the Alfred workflow Settings → Integrations installs
#     (Resources/Vela.alfredworkflow), the one integrations/alfred-workflow.json
#     records;
#   • codesign --verify --deep --strict passes;
#   • it's signed with a Developer ID Application certificate (of --team, if
#     given), with a secure timestamp;
#   • Gatekeeper (spctl) accepts it as "Notarized Developer ID";
#   • the notarization ticket is stapled to the app and to the DMG;
#   • the DMG has the Applications shortcut.
# With --published, it also checks the release as it's published:
#   • the GitHub release of its tag (v1.7.0, v1.7.0-beta.2) is published:
#     for a stable release marked Latest, so the website's Download button
#     gives it; for a beta a pre-release, with the Download button still on
#     the stable release (lib/release-channels.zsh, release_github_state);
#   • the update feed's item for its build is this release: its version
#     ("1.7.0 Beta 2"), its channel (<sparkle:channel>beta</sparkle:channel>
#     for a beta, none for a stable release), the enclosure of its tag with
#     this DMG's length, and an EdDSA signature that's valid for this DMG and
#     the app's SUPublicEDKey.
#
# Options:
#   --version <version>  The version to expect (default: MARKETING_VERSION of
#                        the Vela target's Release configuration).
#   --build <number>     The build number to expect (default: CURRENT_PROJECT_VERSION).
#   --channel <channel>  stable (the default) or beta: the channel it's for.
#   --beta-number <N>    With --channel beta: which beta it is ("Beta <N>").
#   --published          Also check the GitHub release and the update feed
#                        (needs gh, signed in, and Node.js).
#   --feed <file or URL> With --published: the feed to check (default:
#                        https://velairc.app/appcast.xml).
#   --team <id>          The Team ID to expect (default: VELA_TEAM_ID; with
#                        neither, any Developer ID team passes and is shown).
#   --skip-notarize      The build was signed but not notarized: skip the
#                        Gatekeeper and stapled-ticket checks.
#   --adhoc              An ad hoc build: also skip the Developer ID checks,
#                        allow the local entitlements, and only note a
#                        missing update key or GIF key.
#   --results <file>     Append each result to <file> and leave the summary to
#                        the caller (scripts/release.sh).
#
# Exits 0 when every check that ran passed, 1 when one failed, 2 for a usage
# error.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/release-channels.zsh
source scripts/lib/sparkle.zsh
source scripts/lib/klipy.zsh

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
needs_value() { [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "$1 needs a value"; exit 2; } }

bundle_id=io.github.r3volution11.Vela
github_repo=r3volution11/Vela-IRC
dmg=""
version=""
build_number=""
channel=stable
beta_number=""
published=0
feed="$sparkle_feed_url"
team="${VELA_TEAM_ID:-}"
notarized=1
adhoc=0
results=""
while (( $# )); do
  case "$1" in
    --version) needs_value "$@"; version="$2"; shift 2 ;;
    --build) needs_value "$@"; build_number="$2"; shift 2 ;;
    --channel)
      needs_value "$@"
      release_channel_is_valid "$2" || { print -u2 -r -- "--channel needs stable or beta"; exit 2; }
      channel="$2"; shift 2 ;;
    --beta-number)
      needs_value "$@"
      [[ "$2" =~ '^[1-9][0-9]*$' ]] || { print -u2 -r -- "--beta-number needs a whole number above 0"; exit 2; }
      beta_number="$2"; shift 2 ;;
    --published) published=1; shift ;;
    --feed) needs_value "$@"; feed="$2"; shift 2 ;;
    --team) needs_value "$@"; team="$2"; shift 2 ;;
    --skip-notarize) notarized=0; shift ;;
    --adhoc) adhoc=1; notarized=0; shift ;;
    --results) needs_value "$@"; results="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
    *) [[ -z "$dmg" ]] || { print -u2 "Give one disk image."; exit 2; }; dmg="$1"; shift ;;
  esac
done
[[ -n "$dmg" ]] || { usage >&2; exit 2; }
if [[ $channel == beta && -z "$beta_number" ]]; then
  print -u2 -r -- "--channel beta needs --beta-number"
  exit 2
elif [[ $channel != beta && -n "$beta_number" ]]; then
  print -u2 -r -- "--beta-number goes with --channel beta"
  exit 2
fi
[[ -n "$version" ]] || version=$(vela_setting Vela.xcodeproj/project.pbxproj Release MARKETING_VERSION || true)
[[ -n "$build_number" ]] || build_number=$(vela_setting Vela.xcodeproj/project.pbxproj Release CURRENT_PROJECT_VERSION || true)
# "Beta 2" for a beta, nothing for a stable release; its tag and how its
# version reads ("1.7.0 Beta 2").
expected_label=$(release_label "$channel" "$beta_number")
tag=$(release_tag "${version:-?}" "$channel" "$beta_number")
display_version=$(release_display_version "${version:-?}" "$channel" "$beta_number")

tmp=$(mktemp -d -t vela-verify)
mountpoint="$tmp/volume"
mounted=0
cleanup() {
  if (( mounted )); then
    hdiutil detach "$mountpoint" -quiet 2>/dev/null || hdiutil detach "$mountpoint" -force -quiet 2>/dev/null || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

if [[ -n "$results" ]]; then
  RELEASE_CHECKS_RESULTS="$results"
else
  RELEASE_CHECKS_RESULTS="$tmp/results"
fi
: >> "$RELEASE_CHECKS_RESULTS"

finish() {
  [[ -n "$results" ]] || print_check_summary "$RELEASE_CHECKS_RESULTS"
  if (( release_checks_failed )); then
    print -P "%F{red}✗ $release_checks_failed post-build check(s) failed for ${dmg:t}.%f"
    exit 1
  fi
  print -P "%F{green}✓ ${dmg:t} passed the post-build checks.%f"
  exit 0
}

check_section "Post-build checks"
mkdir -p "$mountpoint"
if [[ ! -f "$dmg" ]]; then
  check_fail "Disk image" "$dmg doesn't exist" "Build it with scripts/release.sh."
  finish
fi
if attach_output=$(hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mountpoint" 2>&1); then
  mounted=1
  check_pass "Disk image" "mounts read-only"
else
  check_fail "Disk image" "hdiutil couldn't mount it: ${attach_output//$'\n'/ }" "Rebuild it with scripts/release.sh."
  finish
fi

app="$mountpoint/Vela.app"
if [[ ! -d "$app" ]]; then
  check_fail "Vela.app" "the disk image has no Vela.app" "Rebuild it with scripts/release.sh."
  finish
fi
# tidy <output>: a tool's output on one line, without "Processing: …" lines
# or the path of the temporary mount folder.
tidy() {
  local -a lines=("${(@f)1}")
  lines=("${(@)lines:#Processing:*}")
  local text="${(j: :)lines}"
  print -r -- "${text//$mountpoint\//}"
}
info="$app/Contents/Info.plist"
plist_value() { plutil -extract "$1" raw -o - "$info" 2>/dev/null || true; }

found=$(plist_value CFBundleIdentifier)
if [[ "$found" == "$bundle_id" ]]; then
  check_pass "Bundle id" "$found"
else
  check_fail "Bundle id" "${found:-none}, expected $bundle_id" \
    "Only the Release configuration has the release bundle id; build with scripts/release.sh, not a Debug build."
fi

found_version=$(plist_value CFBundleShortVersionString)
found_build=$(plist_value CFBundleVersion)
if [[ -z "$version" || -z "$build_number" ]]; then
  check_fail "Version" "no version or build number to expect" "Give --version and --build."
elif [[ "$found_version" == "$version" && "$found_build" == "$build_number" ]]; then
  check_pass "Version" "$found_version ($found_build)"
else
  check_fail "Version" "the app is ${found_version:-?} (${found_build:-?}), expected $version ($build_number)" \
    "Rebuild from the committed project (MARKETING_VERSION and CURRENT_PROJECT_VERSION in both configurations)."
fi

# The label the About window and Settings show after the version
# (VelaVersionLabel, from the VELA_VERSION_LABEL scripts/release.sh sets):
# "Beta 2" for a beta, none for a stable release.
found_label=""
has_label=0
if plutil -extract VelaVersionLabel raw -o /dev/null "$info" >/dev/null 2>&1; then
  has_label=1
  found_label=$(plist_value VelaVersionLabel)
fi
if [[ $channel == stable ]]; then
  if [[ -z "$found_label" ]]; then
    label_note=""
    (( has_label )) || label_note=" (the app has no VelaVersionLabel)"
    check_pass "Version label" "none, a stable release$label_note"
    unset label_note
  else
    check_fail "Version label" "VelaVersionLabel is \"$found_label\", but a stable release has none" \
      "Build it with scripts/release.sh without --channel beta, which leaves VELA_VERSION_LABEL empty, and check that Vela/Info.plist's VelaVersionLabel is \$(VELA_VERSION_LABEL), not a fixed label."
  fi
elif [[ "$found_label" == "$expected_label" ]]; then
  check_pass "Version label" "\"$found_label\", so it reads $display_version"
elif (( ! has_label )); then
  check_fail "Version label" "the app has no VelaVersionLabel, so it wouldn't say it's \"$expected_label\"" \
    "Vela/Info.plist needs VelaVersionLabel = \$(VELA_VERSION_LABEL) (docs/RELEASING.md, \"Beta Releases\"), then build again."
else
  shown_label="\"$found_label\""
  [[ -n "$found_label" ]] || shown_label="empty"
  check_fail "Version label" "VelaVersionLabel is $shown_label, expected \"$expected_label\"" \
    "Build with scripts/release.sh --channel beta, which sets VELA_VERSION_LABEL in its private xcconfig."
fi
unset found_label has_label shown_label

executable="$app/Contents/MacOS/$(plist_value CFBundleExecutable)"
archs=$(lipo -archs "$executable" 2>/dev/null || true)
if [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]; then
  check_pass "Architectures" "$archs"
else
  check_fail "Architectures" "${archs:-none found}, expected arm64 and x86_64" \
    "Archive with ONLY_ACTIVE_ARCH=NO for generic/platform=macOS, as scripts/release.sh does."
fi

entitlements="$tmp/entitlements.plist"
codesign -d --entitlements - --xml "$app" > "$entitlements" 2>/dev/null || true
sandbox=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$entitlements" 2>/dev/null || true)
if [[ "$sandbox" == true ]]; then
  check_pass "App Sandbox" "on"
else
  check_fail "App Sandbox" "the com.apple.security.app-sandbox entitlement is missing" \
    "Check that scripts/release.sh passes VELA_ENTITLEMENTS=Vela/Vela.entitlements."
fi

# Day and night themes at sunrise and sunset can use the Mac's location
# (only when chosen). The sandbox blocks Core Location without this
# entitlement, and Info.plist needs the reason macOS shows when asking.
location=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.personal-information.location' "$entitlements" 2>/dev/null || true)
location_reason=$(/usr/libexec/PlistBuddy -c 'Print :NSLocationUsageDescription' "$app/Contents/Info.plist" 2>/dev/null || true)
if [[ "$location" != true ]]; then
  check_fail "Location" "the com.apple.security.personal-information.location entitlement is missing" \
    "Settings → Appearance → Your Location can't work without it (Vela/Vela.entitlements)."
elif [[ -z "$location_reason" ]]; then
  check_fail "Location" "Info.plist has no NSLocationUsageDescription" \
    "macOS shows it when asking for permission (Vela/Info.plist)."
else
  check_pass "Location" "entitlement and usage description present"
fi
unset location location_reason

# The privacy manifest (Vela/PrivacyInfo.xcprivacy, shared with the iPhone
# and iPad app) and export compliance: the App Store needs both, and the
# DMG carries the same files so the editions never drift apart.
manifest="$app/Contents/Resources/PrivacyInfo.xcprivacy"
encryption=$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$app/Contents/Info.plist" 2>/dev/null || true)
if [[ ! -f "$manifest" ]] || ! plutil -lint -s "$manifest" >/dev/null 2>&1; then
  check_fail "Privacy manifest" "Resources/PrivacyInfo.xcprivacy is missing or not a valid plist" \
    "It comes from Vela/PrivacyInfo.xcprivacy; check that the file is in the Vela folder and lints (plutil -lint)."
elif [[ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyTracking' "$manifest" 2>/dev/null)" != false ]]; then
  check_fail "Privacy manifest" "NSPrivacyTracking isn't false" "Vela never tracks (Vela/PrivacyInfo.xcprivacy)."
elif [[ "$encryption" != false ]]; then
  check_fail "Export compliance" "Info.plist's ITSAppUsesNonExemptEncryption is ${encryption:-missing}, expected false" \
    "Vela uses only Apple's TLS and SHA-256 hashes (Vela/Info.plist)."
else
  check_pass "Privacy manifest" "present, no tracking; ITSAppUsesNonExemptEncryption is false"
fi
unset manifest encryption

# iCloud sync: the container and keychain group in the entitlements, which
# Developer ID allows only with an embedded provisioning profile (Xcode's
# "Mac Team Direct" one, from the export). Without them the app still runs,
# but Settings → iCloud Sync says it isn't available. Ad hoc builds go
# without.
icloud_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null || true; }
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || true)
if (( adhoc )); then
  check_pass "iCloud sync" "not in ad hoc builds (Settings says it isn't available)"
else
  container=$(icloud_plist "com.apple.developer.icloud-container-identifiers:0" "$entitlements")
  keychain_group=$(icloud_plist "keychain-access-groups:0" "$entitlements")
  plist_container=$(icloud_plist "VelaICloudContainer" "$app/Contents/Info.plist")
  profile_plist="$tmp/profile.plist"
  security cms -D -i "$app/Contents/embedded.provisionprofile" > "$profile_plist" 2>/dev/null || true
  profile_all=$(icloud_plist "ProvisionsAllDevices" "$profile_plist")
  profile_expires=$(icloud_plist "ExpirationDate" "$profile_plist")
  if [[ $container != "iCloud.$bundle_id" ]]; then
    check_fail "iCloud sync" "the iCloud container entitlement is ${container:-missing}, expected iCloud.$bundle_id" \
      "Check that scripts/release.sh passes VELA_ENTITLEMENTS=Vela/Vela.entitlements and exports with automatic signing."
  elif [[ $keychain_group != *".$bundle_id.shared" ]]; then
    check_fail "iCloud sync" "the keychain group is ${keychain_group:-missing}, expected <team>.$bundle_id.shared" \
      "Passwords can't sync through iCloud Keychain without it (Vela/Vela.entitlements)."
  elif [[ $plist_container != "$container" ]]; then
    check_fail "iCloud sync" "Info.plist's VelaICloudContainer is ${plist_container:-missing}, but the entitlement is $container" \
      "VELA_ICLOUD_CONTAINER (Config/Vela.xcconfig) should name the same container in both."
  elif [[ $profile_all != true ]]; then
    check_fail "iCloud sync" "no Developer ID provisioning profile is embedded" \
      "The export makes one with automatic signing and -allowProvisioningUpdates (scripts/release.sh); macOS won't open the app without it."
  else
    check_pass "iCloud sync" "$container, keychain group $keychain_group, profile until ${profile_expires:-an unknown date}"
  fi
fi
unset container keychain_group plist_container profile_plist profile_all profile_expires

# Channel links: https://velairc.app/join/ links open Vela, as velairc.app's
# apple-app-site-association file says. Like iCloud sync's entitlements,
# Developer ID allows it only with the embedded profile; ad hoc builds go
# without (the links open the browser, whose page offers the vela:// link).
domains=$(/usr/libexec/PlistBuddy -c "Print :com.apple.developer.associated-domains" "$entitlements" 2>/dev/null \
  | sed -n 's/^[[:space:]]*\(applinks:[^[:space:]]*\)$/\1/p' | tr '\n' ' ' || true)
if (( adhoc )); then
  check_pass "Channel links" "not in ad hoc builds (links open the browser)"
elif [[ "$domains" == "applinks:velairc.app " ]]; then
  check_pass "Channel links" "associated domain applinks:velairc.app"
else
  check_fail "Channel links" "the associated domains are ${domains:-missing}, expected applinks:velairc.app" \
    "Check that scripts/release.sh passes VELA_ENTITLEMENTS=Vela/Vela.entitlements, and that the App ID has Associated Domains (automatic signing turns it on)."
fi
unset domains

# Updates: entitlements, Info.plist keys, the public key and Sparkle's
# signatures (lib/sparkle.zsh). Sparkle's code must be signed by the app's
# own team.
app_team=$(codesign -dvv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -n 1 || true)
[[ $app_team == "not set" ]] && app_team=""
check_update_support "$app" "$entitlements" "$adhoc" "${team:-$app_team}"

# GIF search: the KLIPY key scripts/release.sh reads from 1Password made it
# into Info.plist (lib/klipy.zsh says what a good one looks like). Only what's
# wrong with it is printed, never the key.
if plutil -extract VelaKLIPYAPIKey raw -o /dev/null "$info" >/dev/null 2>&1; then
  klipy_problem=$(klipy_key_problem "$(plist_value VelaKLIPYAPIKey)")
else
  klipy_problem="is missing"
fi
if [[ -z "$klipy_problem" ]]; then
  check_pass "GIF key" "VelaKLIPYAPIKey is a KLIPY key (64 letters and digits)"
elif (( adhoc )); then
  check_skip "GIF key" "VelaKLIPYAPIKey $klipy_problem; an ad hoc build can go without GIF search"
else
  check_fail "GIF key" "VelaKLIPYAPIKey $klipy_problem, so GIF search wouldn't work" \
    "Unlock 1Password, check that scripts/klipy-key.sh --check passes, and build with scripts/release.sh, which reads the key from 1Password. Check that Vela/Info.plist has VelaKLIPYAPIKey = \$(VELA_KLIPY_API_KEY) (docs/RELEASING.md, \"The GIF key\")."
fi
unset klipy_problem

# Private Cloud Compute is only in development builds for now
# (PrivateCloudComputeAvailability): Vela doesn't have Apple's
# com.apple.developer.private-cloud-compute entitlement yet, so a release
# leaves its switch out of Settings (compiled out, so its title isn't in the
# app's code) and doesn't promise it to Siri (Catch Me Up's description in
# the App Intents metadata).
pcc_entitlement=com.apple.developer.private-cloud-compute
pcc_switch="Use Private Cloud Compute for long catch-ups"
pcc_found=()
grep -rlaqF -- "$pcc_switch" "$app/Contents/MacOS" "$app/Contents/Frameworks" 2>/dev/null && pcc_found+=("the Settings switch")
grep -qF "Private Cloud Compute" "$app/Contents/Resources/Metadata.appintents/extract.actionsdata" 2>/dev/null \
  && pcc_found+=("Siri's description of Catch Me Up")
if /usr/libexec/PlistBuddy -c "Print :$pcc_entitlement" "$entitlements" >/dev/null 2>&1; then
  check_fail "Private Cloud Compute" "the app has the $pcc_entitlement entitlement, but releases leave Private Cloud Compute out" \
    "If Apple granted it, make it available in releases (PrivateCloudComputeAvailability, the switch in IntelligenceCatchUpSection, CatchMeUpIntent's description), then update this check and the website (docs/RELEASING.md, \"Private Cloud Compute\")."
elif (( ${#pcc_found} )); then
  check_fail "Private Cloud Compute" "the app offers it without the entitlement: ${(j:, :)pcc_found}" \
    "Keep it to development builds (PrivateCloudComputeAvailability; docs/RELEASING.md, \"Private Cloud Compute\")."
else
  check_pass "Private Cloud Compute" "not offered (development builds only until Apple grants the entitlement)"
fi
unset pcc_entitlement pcc_switch pcc_found

# Siri, Shortcuts and Spotlight: the App Intents metadata (lib/release-checks.zsh).
check_app_intents "$app" Vela/VelaShortcuts.swift

# The Alfred workflow Settings → Integrations opens in Alfred: the file
# integrations/alfred-workflow.json records (scripts/update-alfred-workflow.sh).
workflow="$app/Contents/Resources/Vela.alfredworkflow"
workflow_sha=$(plutil -extract sha256 raw -o - integrations/alfred-workflow.json 2>/dev/null || true)
workflow_version=$(plutil -extract version raw -o - integrations/alfred-workflow.json 2>/dev/null || true)
if [[ ! -f "$workflow" ]]; then
  check_fail "Alfred workflow" "the app has no Contents/Resources/Vela.alfredworkflow" \
    "Check that Vela/Integrations/Vela.alfredworkflow is committed; the Vela target copies it into the app."
elif [[ "$(shasum -a 256 "$workflow" | cut -d' ' -f1)" != "$workflow_sha" ]]; then
  check_fail "Alfred workflow" "the app's Vela.alfredworkflow isn't the one integrations/alfred-workflow.json records" \
    "Build from a checkout where scripts/update-alfred-workflow.sh --check passes."
else
  check_pass "Alfred workflow" "version $workflow_version, as integrations/alfred-workflow.json records"
fi
unset workflow workflow_sha workflow_version

if verify_output=$(codesign --verify --deep --strict "$app" 2>&1); then
  check_pass "Signature" "codesign --verify --deep --strict passes"
else
  check_fail "Signature" "$(tidy "$verify_output")" \
    "Rebuild with scripts/release.sh; a file changed after signing, or a nested binary isn't signed."
fi

signing=$(codesign -dvv "$app" 2>&1 || true)
if (( adhoc )); then
  check_skip "Developer ID" "ad hoc build"
else
  authority=$(print -r -- "$signing" | sed -n 's/^Authority=//p' | head -n 1)
  found_team=$(print -r -- "$signing" | sed -n 's/^TeamIdentifier=//p' | head -n 1)
  if [[ "$authority" != "Developer ID Application: "* ]] || ! print -r -- "$signing" | grep -q '^Authority=Developer ID Certification Authority$'; then
    if print -r -- "$signing" | grep -q '^Signature=adhoc'; then
      authority="an ad hoc signature"
    fi
    check_fail "Developer ID" "signed with ${authority:-no certificate}, not a Developer ID Application certificate" \
      "Release with your Developer ID certificate (scripts/release.sh, without --adhoc)."
  elif [[ -n "$team" && "$found_team" != "$team" ]]; then
    check_fail "Developer ID" "Team ID $found_team, expected $team" "Sign with your own team's certificate, or set VELA_TEAM_ID."
  elif [[ "$authority" != *"($found_team)" ]]; then
    check_fail "Developer ID" "the certificate ($authority) doesn't match Team ID $found_team" "Sign with your own team's certificate."
  elif ! print -r -- "$signing" | grep -q '^Timestamp='; then
    check_fail "Developer ID" "no secure timestamp" "Sign with --timestamp (OTHER_CODE_SIGN_FLAGS), as scripts/release.sh does."
  else
    check_pass "Developer ID" "$authority${team:+ (team as expected)}"
  fi
fi

if (( notarized )); then
  assessment=$(spctl -a -vvv "$app" 2>&1 || true)
  if print -r -- "$assessment" | grep -q 'source=Notarized Developer ID'; then
    check_pass "Gatekeeper" "accepted, Notarized Developer ID"
  else
    check_fail "Gatekeeper" "$(tidy "$assessment")" \
      "Notarize and staple the app (scripts/release.sh without --skip-notarize); see \"If something goes wrong\" in docs/RELEASING.md."
  fi
  for file label in "$app" "Stapled ticket (app)" "$dmg" "Stapled ticket (DMG)"; do
    if staple_output=$(xcrun stapler validate "$file" 2>&1); then
      check_pass "$label" "stapler validate passes"
    else
      check_fail "$label" "$(tidy "$staple_output")" "Notarize and staple it again: rerun scripts/release.sh."
    fi
  done
else
  if (( adhoc )); then reason="ad hoc build"; else reason="--skip-notarize"; fi
  check_skip "Gatekeeper" "not notarized ($reason)"
  check_skip "Stapled tickets" "not notarized ($reason)"
fi

if [[ -L "$mountpoint/Applications" && "$(readlink "$mountpoint/Applications")" == /Applications ]]; then
  check_pass "Applications link" "→ /Applications"
else
  check_fail "Applications link" "the DMG has no Applications shortcut" "Rebuild it with scripts/release.sh."
fi

backgrounds=("$mountpoint"/.background.*(N))
if [[ -f "$mountpoint/.DS_Store" && ${#backgrounds} -gt 0 && -f "$mountpoint/.VolumeIcon.icns" ]]; then
  check_pass "Window layout" "background, icon positions and volume icon"
else
  check_fail "Window layout" "the DMG's window has no background, layout or volume icon" "Rebuild it with scripts/release.sh, which makes it with scripts/make-dmg.sh."
fi

(( published )) || finish

# ---------------------------------------------------------------- published
# The release as people get it: its GitHub release (Latest, or a beta's
# pre-release), and the update feed's item for this build.
check_section "Published"
if ! command -v gh >/dev/null || ! gh auth status --hostname github.com >/dev/null 2>&1; then
  check_fail "GitHub release" "gh isn't installed or signed in" "brew install gh, then gh auth login."
elif release_github_state "$github_repo" "$tag" "$channel"; then
  check_pass "GitHub release" "$tag: $release_state"
elif [[ $channel == beta ]]; then
  check_fail "GitHub release" "$release_state" \
    "Make it a published pre-release that isn't Latest: gh release edit $tag --repo $github_repo --draft=false --prerelease --latest=false (and mark the newest stable release Latest again)."
else
  check_fail "GitHub release" "$release_state" \
    "Make it the published, Latest release: gh release edit $tag --repo $github_repo --draft=false --prerelease=false --latest."
fi

# The feed: velairc.app's, or the file or URL given with --feed.
feed_file="$tmp/appcast.xml"
feed_problem=""
if [[ "$feed" == http(s|)://* ]]; then
  curl -fsSL -o "$feed_file" "$feed?build=$build_number" 2>/dev/null || feed_problem="couldn't download $feed"
elif [[ -f "$feed" ]]; then
  cp "$feed" "$feed_file"
else
  feed_problem="$feed doesn't exist"
fi
feed_identity=(--version "$version" --build "$build_number")
[[ $channel == beta ]] && feed_identity+=(--channel beta --number "$beta_number")
if [[ -n "$feed_problem" ]]; then
  check_fail "Update feed item" "$feed_problem" "Check your connection, or give the feed with --feed <file or URL>."
elif ! command -v node >/dev/null; then
  check_fail "Update feed item" "node isn't installed" "Install Node.js 20 or later."
elif ! feed_output=$(node website/scripts/appcast.mjs expect "$feed_file" "${feed_identity[@]}" --length "$(stat -f %z "$dmg")" 2>&1); then
  check_fail "Update feed item" "${${feed_output//$feed_file: /}//$'\n'/; }" \
    "The feed's items are written by scripts/release.sh (website/scripts/appcast.mjs); if the release was published by hand, add its item as docs/RELEASING.md, \"Publishing by hand\", says."
else
  # The signature Sparkle checks before it installs: valid for this DMG and
  # the public key in the app.
  feed_signature=$(node website/scripts/appcast.mjs show "$feed_file" --build "$build_number" 2>/dev/null \
    | plutil -extract signature raw -o - - 2>/dev/null || true)
  if sparkle_verify_signature "$dmg" "$feed_signature" "$(plist_value SUPublicEDKey)" 2>/dev/null; then
    channel_note="no channel (stable, for everyone)"
    [[ $channel == beta ]] && channel_note="the beta channel"
    check_pass "Update feed item" "$display_version ($build_number) in $channel_note, with this DMG's length and a signature valid for it and the app's key"
    unset channel_note
  else
    check_fail "Update feed item" "the feed's signature for build $build_number isn't valid for this DMG and the app's SUPublicEDKey" \
      "Sparkle would refuse this update. Check that the DMG is the published one, and the key in 1Password is the one Vela/Info.plist has (scripts/sparkle-key.sh --check)."
  fi
fi

finish
