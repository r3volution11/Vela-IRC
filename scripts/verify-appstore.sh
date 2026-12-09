#!/bin/zsh
# Checks a built Mac App Store edition of Vela (the Vela-AppStore target):
# what makes it the App Store's and not the direct download's, and what App
# Store Connect needs. The store release script (to come) runs it before an
# upload; run it on its own on any build of the target.
#
#   scripts/verify-appstore.sh build/DerivedData-appstore/Build/Products/Release/Vela.app --adhoc
#   scripts/verify-appstore.sh path/to/exported/Vela.app --team <TEAMID>
#
# To make an unsigned build to check (it never touches signing, certificates
# or provisioning profiles):
#
#   xcodebuild build -project Vela.xcodeproj -scheme Vela-AppStore -configuration Release \
#     -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath build/DerivedData-appstore
#
# Checks:
#   • the bundle id is io.github.r3volution11.Vela (never the .dev one);
#   • CFBundleShortVersionString and CFBundleVersion are the Vela target's
#     (the direct download's) version and build, so the editions stay in step;
#   • it's the App Store edition: Info.plist's VelaEdition is appStore, and
#     it has no beta label (VelaVersionLabel);
#   • no Sparkle at all: no Contents/Frameworks/Sparkle.framework, the
#     executable doesn't link it or carry its code, and Info.plist has no
#     SU* keys;
#   • no Alfred workflow in Resources (the App Store edition offers it as a
#     download);
#   • it runs on Apple silicon and Intel (arm64 and x86_64);
#   • the privacy manifest is in Resources (no tracking), and Info.plist
#     says ITSAppUsesNonExemptEncryption = false;
#   • Info.plist has the location and local network usage descriptions, and
#     iCloud sync's container (VelaICloudContainer);
#   • the entitlements: the App Sandbox, outgoing connections, location,
#     user-selected files, iCloud's container, the keychain group and
#     channel links' associated domain (applinks:velairc.app); none
#     of Sparkle's mach-lookup exceptions, and none of the local builds'
#     (disable-library-validation, get-task-allow). From the signature, or,
#     for an unsigned build, from Vela-AppStore/Vela-AppStore.entitlements,
#     which a signed build gets;
#   • GIF search's KLIPY key is in Info.plist (VelaKLIPYAPIKey, 64 letters
#     and digits; the key itself is never printed);
#   • no Private Cloud Compute (development builds only for now);
#   • its App Intents metadata has every App Shortcut, Catch Me Up and Open
#     Channel, and the VelaIntents package (lib/release-checks.zsh);
#   • when it's signed: codesign --verify --deep --strict passes, with a
#     certificate of --team, if given, and a provisioning profile is
#     embedded.
#
# Options:
#   --version <version>  The version to expect (default: MARKETING_VERSION of
#                        the Vela target's Release configuration).
#   --build <number>     The build number to expect (default: CURRENT_PROJECT_VERSION).
#   --team <id>          The Team ID to expect of a signed build (default:
#                        VELA_TEAM_ID; with neither, any team passes).
#   --adhoc              An unsigned or ad hoc build, such as the one above:
#                        skip the signature checks, read the entitlements
#                        from Vela-AppStore/Vela-AppStore.entitlements, and
#                        only note a missing GIF key.
#   --results <file>     Append each result to <file> and leave the summary to
#                        the caller.
#
# Exits 0 when every check that ran passed, 1 when one failed, 2 for a usage
# error.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/klipy.zsh

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
needs_value() { [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "$1 needs a value"; exit 2; } }

expected_bundle_id=io.github.r3volution11.Vela
source_entitlements=Vela-AppStore/Vela-AppStore.entitlements
app=""
version=""
build_number=""
team="${VELA_TEAM_ID:-}"
adhoc=0
results=""
while (( $# )); do
  case "$1" in
    --version) needs_value "$@"; version="$2"; shift 2 ;;
    --build) needs_value "$@"; build_number="$2"; shift 2 ;;
    --team) needs_value "$@"; team="$2"; shift 2 ;;
    --adhoc) adhoc=1; shift ;;
    --results) needs_value "$@"; results="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
    *) [[ -z "$app" ]] || { print -u2 "Give one app."; exit 2; }; app="${1%/}"; shift ;;
  esac
done
[[ -n "$app" ]] || { usage >&2; exit 2; }
[[ -n "$version" ]] || version=$(vela_setting Vela.xcodeproj/project.pbxproj Release MARKETING_VERSION || true)
[[ -n "$build_number" ]] || build_number=$(vela_setting Vela.xcodeproj/project.pbxproj Release CURRENT_PROJECT_VERSION || true)

tmp=$(mktemp -d -t vela-verify-appstore)
trap 'rm -rf "$tmp"' EXIT
if [[ -n "$results" ]]; then
  RELEASE_CHECKS_RESULTS="$results"
else
  RELEASE_CHECKS_RESULTS="$tmp/results"
fi
: >> "$RELEASE_CHECKS_RESULTS"

finish() {
  [[ -n "$results" ]] || print_check_summary "$RELEASE_CHECKS_RESULTS"
  if (( release_checks_failed )); then
    print -P "%F{red}✗ $release_checks_failed App Store check(s) failed for ${app:t}.%f"
    exit 1
  fi
  print -P "%F{green}✓ ${app:t} passed the App Store edition's checks.%f"
  exit 0
}

check_section "App Store edition"
info="$app/Contents/Info.plist"
if [[ ! -d "$app" || ! -f "$info" ]]; then
  check_fail "Vela.app" "$app isn't an app" \
    "Build the Vela-AppStore scheme (Release), then give its Vela.app (see --help)."
  finish
fi
plist_value() { plutil -extract "$1" raw -o - "$info" 2>/dev/null || true; }
plist_has() { plutil -extract "$1" raw -o /dev/null "$info" >/dev/null 2>&1; }

found=$(plist_value CFBundleIdentifier)
if [[ "$found" == "$expected_bundle_id" ]]; then
  check_pass "Bundle id" "$found"
else
  check_fail "Bundle id" "${found:-none}, expected $expected_bundle_id" \
    "Only the Release configuration has the App Store's bundle id; build the Vela-AppStore scheme with -configuration Release."
fi

found_version=$(plist_value CFBundleShortVersionString)
found_build=$(plist_value CFBundleVersion)
if [[ -z "$version" || -z "$build_number" ]]; then
  check_fail "Version" "no version or build number to expect" "Give --version and --build."
elif [[ "$found_version" == "$version" && "$found_build" == "$build_number" ]]; then
  check_pass "Version" "$found_version ($found_build), the same as the direct download"
else
  check_fail "Version" "the app is ${found_version:-?} (${found_build:-?}), expected $version ($build_number)" \
    "Set the Vela-AppStore target's MARKETING_VERSION and CURRENT_PROJECT_VERSION to the Vela target's, in both configurations."
fi

# The edition VelaKit reads at runtime (AppEdition): without it, the app
# would offer Sparkle's updates, the Beta channel and the bundled workflow.
edition=$(plist_value VelaEdition)
label=$(plist_value VelaVersionLabel)
if [[ "$edition" != appStore ]]; then
  check_fail "Edition" "Info.plist's VelaEdition is ${edition:-missing}, expected appStore" \
    "Vela-AppStore/Info.plist needs VelaEdition = appStore, and the Release configuration's INFOPLIST_FILE must be Vela-AppStore/Info.plist."
elif [[ -n "$label" ]]; then
  check_fail "Edition" "VelaVersionLabel is \"$label\", but the App Store edition has no betas" \
    "Leave VelaVersionLabel out of Vela-AppStore/Info.plist."
else
  check_pass "Edition" "VelaEdition is appStore, no beta label"
fi
unset edition label

# No Sparkle: the framework, the link, its code and its Info.plist keys.
executable="$app/Contents/MacOS/$(plist_value CFBundleExecutable)"
sparkle_problems=()
[[ ! -e "$app/Contents/Frameworks/Sparkle.framework" ]] || sparkle_problems+=("Contents/Frameworks/Sparkle.framework is there")
if [[ -f "$executable" ]]; then
  links=$(otool -L "$executable" 2>/dev/null || true)
  [[ "$links" != *Sparkle* ]] || sparkle_problems+=("the executable links Sparkle")
  unset links
  grep -aqE 'SPUStandardUpdaterController|SPUUpdater' "$executable" && sparkle_problems+=("the executable has Sparkle's code (SparkleUpdater.swift)")
else
  sparkle_problems+=("there's no executable at Contents/MacOS")
fi
su_keys=("${(@f)$(plutil -convert xml1 -o - "$info" 2>/dev/null | sed -n 's/^[[:space:]]*<key>\(SU[A-Za-z]*\)<\/key>$/\1/p')}")
su_keys=("${(@)su_keys:#}")
(( ${#su_keys} == 0 )) || sparkle_problems+=("Info.plist has ${(j:, :)su_keys}")
if (( ${#sparkle_problems} )); then
  check_fail "No Sparkle" "${(j:; :)sparkle_problems}" \
    "The Vela-AppStore target must not link the Sparkle package or build Vela/SparkleUpdater.swift (its membership exceptions in the project), and Vela-AppStore/Info.plist has no SU* keys."
else
  check_pass "No Sparkle" "no framework, link, code or SU* keys"
fi
unset sparkle_problems su_keys

# The App Store edition offers the workflow as a download
# (AlfredWorkflow.downloadURL) and doesn't carry it.
if [[ -e "$app/Contents/Resources/Vela.alfredworkflow" ]]; then
  check_fail "No Alfred workflow" "Contents/Resources/Vela.alfredworkflow is there" \
    "List Integrations/Vela.alfredworkflow in the Vela-AppStore target's membership exceptions for the Vela folder."
else
  check_pass "No Alfred workflow" "Settings → Integrations offers the download"
fi

archs=$(lipo -archs "$executable" 2>/dev/null || true)
if [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]; then
  check_pass "Architectures" "$archs"
else
  check_fail "Architectures" "${archs:-none found}, expected arm64 and x86_64" \
    "Build or archive for generic/platform=macOS with ONLY_ACTIVE_ARCH=NO."
fi

# The privacy manifest (Vela/PrivacyInfo.xcprivacy, shared by every Vela
# app) and export compliance: App Store Connect needs both.
manifest="$app/Contents/Resources/PrivacyInfo.xcprivacy"
encryption=$(plist_value ITSAppUsesNonExemptEncryption)
if [[ ! -f "$manifest" ]] || ! plutil -lint -s "$manifest" >/dev/null 2>&1; then
  check_fail "Privacy manifest" "Resources/PrivacyInfo.xcprivacy is missing or not a valid plist" \
    "It comes from Vela/PrivacyInfo.xcprivacy, in the Vela folder the target shares; check it's there and lints (plutil -lint)."
elif [[ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyTracking' "$manifest" 2>/dev/null)" != false ]]; then
  check_fail "Privacy manifest" "NSPrivacyTracking isn't false" "Vela never tracks (Vela/PrivacyInfo.xcprivacy)."
elif [[ "$encryption" != false ]]; then
  check_fail "Export compliance" "Info.plist's ITSAppUsesNonExemptEncryption is ${encryption:-missing}, expected false" \
    "Vela uses only Apple's TLS and SHA-256 hashes (Vela-AppStore/Info.plist)."
else
  check_pass "Privacy manifest" "present, no tracking; ITSAppUsesNonExemptEncryption is false"
fi
unset manifest encryption

# What macOS shows when asking, and iCloud sync's container.
plist_problems=()
[[ -n "$(plist_value NSLocationUsageDescription)" ]] || plist_problems+=("no NSLocationUsageDescription")
[[ -n "$(plist_value NSLocalNetworkUsageDescription)" ]] || plist_problems+=("no NSLocalNetworkUsageDescription")
[[ "$(plist_value VelaICloudContainer)" == "iCloud.$expected_bundle_id" ]] \
  || plist_problems+=("VelaICloudContainer is ${$(plist_value VelaICloudContainer):-missing}, expected iCloud.$expected_bundle_id")
[[ "$(plist_value OSAScriptingDefinition)" == Vela.sdef && -f "$app/Contents/Resources/Vela.sdef" ]] \
  || plist_problems+=("the AppleScript dictionary (Vela.sdef) is missing")
if (( ${#plist_problems} )); then
  check_fail "Info.plist" "${(j:; :)plist_problems}" "Keep Vela-AppStore/Info.plist in step with Vela/Info.plist (less the SU* keys)."
else
  check_pass "Info.plist" "usage descriptions, iCloud container, AppleScript dictionary"
fi
unset plist_problems

# The entitlements: from the signature, or the file an unsigned build would
# be signed with.
signing=$(codesign -dvv "$app" 2>&1 || true)
signed=1
print -r -- "$signing" | grep -q 'not signed at all' && signed=0
entitlements="$tmp/entitlements.plist"
entitlements_source="the signature"
if (( signed )); then
  codesign -d --entitlements - --xml "$app" > "$entitlements" 2>/dev/null || true
fi
if [[ ! -s "$entitlements" ]] && (( adhoc )); then
  cp "$source_entitlements" "$entitlements"
  entitlements_source="$source_entitlements (the app isn't signed)"
fi
entitlement() { /usr/libexec/PlistBuddy -c "Print :$1" "$entitlements" 2>/dev/null || true; }
entitlement_problems=()
if [[ ! -s "$entitlements" ]]; then
  entitlement_problems+=("the app has no entitlements")
else
  for key in com.apple.security.app-sandbox com.apple.security.network.client \
    com.apple.security.personal-information.location com.apple.security.files.user-selected.read-write; do
    [[ "$(entitlement $key)" == true ]] || entitlement_problems+=("no $key")
  done
  container=$(entitlement "com.apple.developer.icloud-container-identifiers:0")
  keychain_group=$(entitlement "keychain-access-groups:0")
  if [[ "$entitlements_source" == "the signature" ]]; then
    [[ "$container" == "iCloud.$expected_bundle_id" ]] || entitlement_problems+=("the iCloud container is ${container:-missing}")
    [[ "$keychain_group" == *".$expected_bundle_id.shared" ]] || entitlement_problems+=("the keychain group is ${keychain_group:-missing}")
  else
    [[ "$container" == '$(VELA_ICLOUD_CONTAINER)' ]] || entitlement_problems+=("the iCloud container is ${container:-missing}")
    [[ "$keychain_group" == '$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER).shared' ]] || entitlement_problems+=("the keychain group is ${keychain_group:-missing}")
  fi
  # Channel links: https://velairc.app/join/ opens Vela (and only that domain).
  domains=$(/usr/libexec/PlistBuddy -c "Print :com.apple.developer.associated-domains" "$entitlements" 2>/dev/null \
    | sed -n 's/^[[:space:]]*\(applinks:[^[:space:]]*\)$/\1/p' | tr '\n' ' ' || true)
  [[ "$domains" == "applinks:velairc.app " ]] || entitlement_problems+=("the associated domains are ${domains:-missing}, expected applinks:velairc.app")
  [[ -z "$(entitlement com.apple.security.temporary-exception.mach-lookup.global-name)" ]] \
    || entitlement_problems+=("it has Sparkle's mach-lookup exception")
  [[ -z "$(entitlement com.apple.security.cs.disable-library-validation)" ]] \
    || entitlement_problems+=("it has disable-library-validation (local builds only)")
  [[ -z "$(entitlement com.apple.security.get-task-allow)" || "$(entitlement com.apple.security.get-task-allow)" == false ]] \
    || (( adhoc )) || entitlement_problems+=("it has get-task-allow (a development signature)")
fi
if (( ${#entitlement_problems} )); then
  check_fail "Entitlements" "${(j:; :)entitlement_problems} (from $entitlements_source)" \
    "The Release configuration signs with $source_entitlements: Vela/Vela.entitlements without Sparkle's exception."
else
  check_pass "Entitlements" "sandbox, network, location, files, iCloud, keychain group and applinks:velairc.app; no Sparkle or local-build exceptions (from $entitlements_source)"
fi
unset entitlement_problems container keychain_group key domains

# GIF search: the KLIPY key (lib/klipy.zsh says what a good one looks
# like). Only what's wrong with it is printed, never the key.
if plist_has VelaKLIPYAPIKey; then
  klipy_problem=$(klipy_key_problem "$(plist_value VelaKLIPYAPIKey)")
else
  klipy_problem="is missing"
fi
if [[ -z "$klipy_problem" ]]; then
  check_pass "GIF key" "VelaKLIPYAPIKey is a KLIPY key (64 letters and digits)"
elif (( adhoc )); then
  check_skip "GIF key" "VelaKLIPYAPIKey $klipy_problem; a local build can go without GIF search"
else
  check_fail "GIF key" "VelaKLIPYAPIKey $klipy_problem, so GIF search wouldn't work" \
    "Build with the key from 1Password (scripts/klipy-key.sh), and check that Vela-AppStore/Info.plist has VelaKLIPYAPIKey = \$(VELA_KLIPY_API_KEY)."
fi
unset klipy_problem

# Private Cloud Compute: development builds only, as in the direct download.
pcc_found=()
grep -rlaqF -- "Use Private Cloud Compute for long catch-ups" "$app/Contents/MacOS" 2>/dev/null && pcc_found+=("the Settings switch")
grep -qF "Private Cloud Compute" "$app/Contents/Resources/Metadata.appintents/extract.actionsdata" 2>/dev/null \
  && pcc_found+=("Siri's description of Catch Me Up")
[[ -z "$(entitlement com.apple.developer.private-cloud-compute)" ]] || pcc_found+=("the entitlement")
if (( ${#pcc_found} )); then
  check_fail "Private Cloud Compute" "the app has ${(j:, :)pcc_found}" \
    "Keep it to development builds (PrivateCloudComputeAvailability; docs/RELEASING.md, \"Private Cloud Compute\")."
else
  check_pass "Private Cloud Compute" "not offered (development builds only)"
fi
unset pcc_found

# Siri, Shortcuts and Spotlight: the App Intents metadata.
check_app_intents "$app" Vela/VelaShortcuts.swift

# The signature: only a signed build has one to check.
if (( ! signed )) || print -r -- "$signing" | grep -q '^Signature=adhoc'; then
  if (( adhoc )); then
    check_skip "Signature" "not signed with a certificate (--adhoc)"
  else
    check_fail "Signature" "the app isn't signed with a certificate" \
      "Check an archived or exported build, or give --adhoc for a local, unsigned one."
  fi
else
  authority=$(print -r -- "$signing" | sed -n 's/^Authority=//p' | head -n 1)
  found_team=$(print -r -- "$signing" | sed -n 's/^TeamIdentifier=//p' | head -n 1)
  if ! verify_output=$(codesign --verify --deep --strict "$app" 2>&1); then
    check_fail "Signature" "${verify_output//$'\n'/ }" "A file changed after signing, or a nested binary isn't signed. Build again."
  elif [[ -n "$team" && "$found_team" != "$team" ]]; then
    check_fail "Signature" "Team ID $found_team, expected $team" "Sign with your own team (Config/Signing.xcconfig), or set VELA_TEAM_ID."
  elif [[ ! -f "$app/Contents/embedded.provisionprofile" ]]; then
    check_fail "Signature" "no provisioning profile is embedded" \
      "The App Store needs one; Xcode embeds it with automatic signing when you archive and export."
  else
    check_pass "Signature" "$authority, with a provisioning profile"
  fi
fi

finish
