#!/bin/zsh
# Checks a build of Vela for the App Store: the Mac App Store edition (the
# Vela-AppStore target) or the iPhone and iPad app (the Vela-iOS target).
# It checks what makes it the App Store's and not the direct download's or
# Vela Dev's, and what App Store Connect needs. scripts/release-store.sh
# runs it on both exports before an upload; run it on its own on any build
# of either target.
#
#   scripts/verify-appstore.sh build/store/export-mac/Vela.pkg --team <TEAMID>
#   scripts/verify-appstore.sh build/store/export-ios/Vela.ipa --team <TEAMID>
#   scripts/verify-appstore.sh path/to/Vela.app --team <TEAMID>
#   scripts/verify-appstore.sh build/DerivedData-appstore/Build/Products/Release/Vela.app --adhoc
#
# What it's given says which app it checks: the Mac App Store edition for
# a .pkg (expanded in a temporary folder, out of sight) or a Mac app, and
# the iPhone and iPad app for an .ipa (unpacked the same way) or an iOS app.
#
# To make an unsigned Mac build to check (it never touches signing,
# certificates or provisioning profiles):
#
#   xcodebuild build -project Vela.xcodeproj -scheme Vela-AppStore -configuration Release \
#     -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath build/DerivedData-appstore
#
# The Mac App Store edition:
#   • a .pkg: it holds the app, installs it in /Applications, and is signed
#     with the team's Mac installer certificate (3rd Party Mac Developer
#     Installer, or Mac Installer Distribution);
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
#     Channel, and the VelaIntents package, and its text doesn't name Apple,
#     which App Store Connect rejects (lib/release-checks.zsh);
#   • when it's signed: codesign --verify --deep --strict passes, it's
#     signed for the App Store (Apple Distribution, of --team if given), and
#     its embedded profile is an App Store profile for the bundle id (no
#     devices, not Developer ID), unexpired.
#
# The iPhone and iPad app:
#   • an .ipa: the app is in Payload;
#   • the bundle id, and the version and build, as for the Mac;
#   • it's the App Store's Vela: named Vela (not Vela Dev), with no beta
#     label (VelaVersionLabel is empty), and answers vela:// links, not
#     Vela Dev's vela-dev://, and irc:// and ircs:// links;
#   • it's for iPhone and iPad (UIDeviceFamily 1 and 2), and arm64;
#   • the privacy manifest (no tracking), and ITSAppUsesNonExemptEncryption
#     = false;
#   • Info.plist has the location, local network and photo library usage
#     descriptions, and iCloud sync's container (VelaICloudContainer and
#     NSUbiquitousContainers);
#   • the app icon: AppIcon for iPhone and iPad, the alternate icons the
#     Vela-iOS target lists (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES),
#     and all of them in Assets.car;
#   • the entitlements: channel links' associated domain
#     (applinks:velairc.app, and no other), iCloud's container and iCloud
#     Documents, the keychain group, and what App Store signing adds (the
#     application identifier, the team, beta-reports-active, iCloud's
#     Production environment); nothing else, so no get-task-allow, Private
#     Cloud Compute, push or other capability Vela doesn't use. From the
#     signature, or, for an unsigned build, from
#     Vela-iOS/Vela-iOS.entitlements;
#   • the GIF key, Private Cloud Compute and the App Intents metadata, as
#     for the Mac;
#   • app extensions (PlugIns, Extensions), if it has any: each one's bundle
#     id is under the app's, it has the app's version and build, and it's
#     signed like the app, with its own App Store profile;
#   • when it's signed: codesign --verify --deep --strict passes, it's
#     signed with Apple Distribution (of --team, if given), and its
#     embedded.mobileprovision is an App Store profile for the bundle id
#     (no devices, no get-task-allow), unexpired.
#
# Options:
#   --version <version>  The version to expect (default: MARKETING_VERSION of
#                        the Vela target's Release configuration).
#   --build <number>     The build number to expect (default: CURRENT_PROJECT_VERSION).
#   --team <id>          The Team ID to expect of a signed build (default:
#                        VELA_TEAM_ID; with neither, any team passes).
#   --adhoc              An unsigned or ad hoc build, such as the one above:
#                        skip the signature checks, read the entitlements
#                        from the target's entitlements file, and only note
#                        a missing GIF key.
#   --log <file>         The build's log, which a failed App Intents check
#                        points at (default: build/release/archive.log).
#   --results <file>     Append each result to <file> and leave the summary to
#                        the caller.
#
# Exits 0 when every check that ran passed, 1 when one failed, 2 for a usage
# error.
set -euo pipefail
script="${0:A}"
invoked_from=$PWD
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/klipy.zsh

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
needs_value() { [[ $# -ge 2 && -n "$2" ]] || { print -u2 -r -- "$1 needs a value"; exit 2; } }

project=Vela.xcodeproj/project.pbxproj
expected_bundle_id=io.github.r3volution11.Vela
given=""
version=""
build_number=""
team="${VELA_TEAM_ID:-}"
adhoc=0
log=build/release/archive.log
results=""
while (( $# )); do
  case "$1" in
    --version) needs_value "$@"; version="$2"; shift 2 ;;
    --build) needs_value "$@"; build_number="$2"; shift 2 ;;
    --team) needs_value "$@"; team="$2"; shift 2 ;;
    --adhoc) adhoc=1; shift ;;
    --log) needs_value "$@"; log="$2"; shift 2 ;;
    --results) needs_value "$@"; results="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
    *) [[ -z "$given" ]] || { print -u2 "Give one app, .pkg or .ipa."; exit 2; }; given="${1%/}"; shift ;;
  esac
done
[[ -n "$given" ]] || { usage >&2; exit 2; }
# A relative path is the caller's, not the repository's.
if [[ "$given" != /* && -e "$invoked_from/$given" ]]; then
  given="$invoked_from/$given"
fi
[[ -n "$version" ]] || version=$(vela_setting "$project" Release MARKETING_VERSION || true)
[[ -n "$build_number" ]] || build_number=$(vela_setting "$project" Release CURRENT_PROJECT_VERSION || true)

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
    print -P "%F{red}✗ $release_checks_failed App Store check(s) failed for ${given:t}.%f"
    exit 1
  fi
  print -P "%F{green}✓ ${given:t} passed the App Store checks ($platform_title).%f"
  exit 0
}

# ---------------------------------------------------------------- what was given
# A .pkg or a Mac app is the Mac App Store edition; an .ipa or an app with
# its Info.plist at the top (not in Contents) is the iPhone and iPad app.
app=""
platform=mac
case "$given" in
  *.pkg) platform=mac ;;
  *.ipa) platform=ios ;;
  *) app="$given"; [[ -f "$app/Info.plist" && ! -d "$app/Contents" ]] && platform=ios ;;
esac
if [[ $platform == ios ]]; then
  platform_title="the iPhone and iPad app"
  check_section "iPhone and iPad app"
  source_entitlements=Vela-iOS/Vela-iOS.entitlements
  ios_target=Vela-iOS
else
  platform_title="the Mac App Store edition"
  check_section "Mac App Store edition"
  source_entitlements=Vela-AppStore/Vela-AppStore.entitlements
fi

if [[ "$given" == *.pkg ]]; then
  # The package App Store Connect gets: the app, installed in /Applications,
  # and the installer certificate's signature.
  if [[ ! -f "$given" ]]; then
    check_fail "Package" "$given doesn't exist" "Export it with scripts/release-store.sh."
    finish
  fi
  if ! pkgutil --expand-full "$given" "$tmp/package" >/dev/null 2>&1; then
    check_fail "Package" "pkgutil couldn't expand it" "Export it again with scripts/release-store.sh."
    finish
  fi
  app=$(find "$tmp/package" -maxdepth 4 -type d -name '*.app' -prune 2>/dev/null | head -n 1 || true)
  if [[ -z "$app" ]]; then
    check_fail "Package" "it has no app" "Export it again with scripts/release-store.sh."
    finish
  fi
  package_problems=()
  package_infos=("$tmp/package"/**/PackageInfo(N.))
  (( ${#package_infos} )) && grep -qs 'install-location="/Applications"' "${package_infos[@]}" \
    || package_problems+=("it doesn't install in /Applications")
  unset package_infos
  package_signature=$(pkgutil --check-signature "$given" 2>&1 || true)
  installer=$(print -r -- "$package_signature" | sed -nE 's/^[[:space:]]*1\. (.*)$/\1/p' | head -n 1)
  if print -r -- "$package_signature" | grep -q 'Status: no signature'; then
    (( adhoc )) || package_problems+=("it isn't signed")
  elif [[ "$installer" != (3rd Party Mac Developer Installer|Mac Installer Distribution):* ]]; then
    package_problems+=("it's signed with ${installer:-an unknown certificate}, not a Mac installer certificate")
  elif [[ -n "$team" && "$installer" != *"($team)" ]]; then
    package_problems+=("it's signed by another team ($installer), not $team")
  fi
  if (( ${#package_problems} )); then
    check_fail "Package" "${(j:; :)package_problems}" \
      "Export the Vela-AppStore archive with method app-store-connect (scripts/release-store.sh), which signs the package with the Mac installer certificate."
  else
    check_pass "Package" "${app:t}, installed in /Applications${installer:+, signed with $installer}"
  fi
  unset package_problems package_signature
elif [[ "$given" == *.ipa ]]; then
  if [[ ! -f "$given" ]]; then
    check_fail "Package" "$given doesn't exist" "Export it with scripts/release-store.sh."
    finish
  fi
  if ! ditto -x -k "$given" "$tmp/ipa" 2>/dev/null; then
    check_fail "Package" "it couldn't be unpacked" "Export it again with scripts/release-store.sh."
    finish
  fi
  apps=("$tmp/ipa"/Payload/*.app(N/))
  if (( ${#apps} != 1 )); then
    check_fail "Package" "Payload has ${#apps} apps, expected 1" "Export it again with scripts/release-store.sh."
    finish
  fi
  app=${apps[1]}
  check_pass "Package" "Payload/${app:t}"
  unset apps
fi

if [[ $platform == ios ]]; then
  info="$app/Info.plist"
else
  info="$app/Contents/Info.plist"
fi
if [[ ! -d "$app" || ! -f "$info" ]]; then
  if [[ $platform == ios ]]; then
    check_fail "Vela.app" "$app isn't an app" "Archive the Vela-iOS scheme (Release) and export it, then give its .ipa (see --help)."
  else
    check_fail "Vela.app" "$app isn't an app" "Build the Vela-AppStore scheme (Release), then give its Vela.app (see --help)."
  fi
  finish
fi
plist_value() { plutil -extract "$1" raw -o - "$info" 2>/dev/null || true; }
plist_has() { plutil -extract "$1" raw -o /dev/null "$info" >/dev/null 2>&1; }

# ---------------------------------------------------------------- shared checks
found=$(plist_value CFBundleIdentifier)
if [[ "$found" == "$expected_bundle_id" ]]; then
  check_pass "Bundle id" "$found"
else
  check_fail "Bundle id" "${found:-none}, expected $expected_bundle_id" \
    "Only the Release configuration has the App Store's bundle id; build the ${ios_target:-Vela-AppStore} scheme with -configuration Release."
fi

found_version=$(plist_value CFBundleShortVersionString)
found_build=$(plist_value CFBundleVersion)
if [[ -z "$version" || -z "$build_number" ]]; then
  check_fail "Version" "no version or build number to expect" "Give --version and --build."
elif [[ "$found_version" == "$version" && "$found_build" == "$build_number" ]]; then
  check_pass "Version" "$found_version ($found_build), the same as the direct download"
else
  check_fail "Version" "the app is ${found_version:-?} (${found_build:-?}), expected $version ($build_number)" \
    "Set the ${ios_target:-Vela-AppStore} target's MARKETING_VERSION and CURRENT_PROJECT_VERSION to the Vela target's, in both configurations."
fi

executable="$app/$(plist_value CFBundleExecutable)"
[[ $platform == mac ]] && executable="$app/Contents/MacOS/$(plist_value CFBundleExecutable)"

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
# The associated domains, space-separated ("applinks:velairc.app ").
associated_domains() {
  /usr/libexec/PlistBuddy -c "Print :com.apple.developer.associated-domains" "$entitlements" 2>/dev/null \
    | sed -n 's/^[[:space:]]*\(applinks:[^[:space:]]*\)$/\1/p' | tr '\n' ' ' || true
}

# profile_problems <profile> <expected application identifier>: checks an
# embedded provisioning profile is an App Store one for the app, setting
# profile_name and profile_issues (empty when it's fine).
typeset -g profile_name=""
typeset -ga profile_issues=()
profile_problems() {
  local profile=$1 expected_id=$2 decoded="$tmp/profile.plist" found_id expires now found_team
  profile_name=""
  profile_issues=()
  if [[ ! -f "$profile" ]]; then
    profile_issues+=("no provisioning profile is embedded")
    return 0
  fi
  if ! security cms -D -i "$profile" > "$decoded" 2>/dev/null; then
    profile_issues+=("the embedded profile can't be read")
    return 0
  fi
  profile_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$decoded" 2>/dev/null || true; }
  profile_name=$(profile_value Name)
  found_id=$(profile_value Entitlements:application-identifier)
  [[ -n "$found_id" ]] || found_id=$(profile_value Entitlements:com.apple.application-identifier)
  [[ "$found_id" == "$expected_id" ]] || profile_issues+=("the profile is for ${found_id:-no app id}, not $expected_id")
  found_team=$(profile_value TeamIdentifier:0)
  [[ -z "$team" || "$found_team" == "$team" ]] || profile_issues+=("the profile is team ${found_team:-?}'s, not $team's")
  if /usr/libexec/PlistBuddy -c "Print :ProvisionedDevices" "$decoded" >/dev/null 2>&1; then
    profile_issues+=("the profile lists devices (a development or ad hoc profile, not an App Store one)")
  fi
  [[ "$(profile_value ProvisionsAllDevices)" != true ]] \
    || profile_issues+=("the profile is for every device (Developer ID or in-house, not an App Store one)")
  if [[ "$(profile_value Entitlements:get-task-allow)" == true || "$(profile_value Entitlements:com.apple.security.get-task-allow)" == true ]]; then
    profile_issues+=("the profile allows get-task-allow (a development profile)")
  fi
  expires=$(plutil -extract ExpirationDate raw -o - "$decoded" 2>/dev/null || true)
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  [[ -n "$expires" && "$expires" > "$now" ]] || profile_issues+=("the profile expired${expires:+ on $expires}")
  return 0
}

# check_signature <app> <profile>: codesign --verify, Apple Distribution of
# the team, and an App Store profile.
check_signature() {
  local target=$1 profile=$2 sign authority found_team verify_output id
  sign=$(codesign -dvv "$target" 2>&1 || true)
  authority=$(print -r -- "$sign" | sed -n 's/^Authority=//p' | head -n 1)
  found_team=$(print -r -- "$sign" | sed -n 's/^TeamIdentifier=//p' | head -n 1)
  id=$(print -r -- "$sign" | sed -n 's/^Identifier=//p' | head -n 1)
  if ! verify_output=$(codesign --verify --deep --strict "$target" 2>&1); then
    signature_problem="${verify_output//$'\n'/ }"
    signature_fix="A file changed after signing, or a nested binary isn't signed. Export it again."
  elif [[ "$authority" != (Apple Distribution|iPhone Distribution|3rd Party Mac Developer Application):* ]]; then
    signature_problem="signed with ${authority:-no certificate}, not for the App Store (Apple Distribution)"
    signature_fix="Check the exported build, not the archive: the archive is signed for development, the export with Apple Distribution (scripts/release-store.sh)."
  elif [[ -n "$team" && "$found_team" != "$team" ]]; then
    signature_problem="Team ID $found_team, expected $team"
    signature_fix="Sign with your own team, or set VELA_TEAM_ID."
  else
    profile_problems "$profile" "$found_team.$id"
    if (( ${#profile_issues} )); then
      signature_problem="${(j:; :)profile_issues}"
      signature_fix="Export with method app-store-connect and automatic signing (scripts/release-store.sh), which makes the App Store profile."
    else
      signature_problem=""
      signature_detail="$authority, profile \"$profile_name\""
    fi
  fi
}

# GIF search: the KLIPY key (lib/klipy.zsh says what a good one looks
# like). Only what's wrong with it is printed, never the key.
check_gif_key() {
  local info_source=$1 klipy_problem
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
      "Build with the key from 1Password (scripts/klipy-key.sh --check, then scripts/release-store.sh), and check that $info_source has VelaKLIPYAPIKey = \$(VELA_KLIPY_API_KEY)."
  fi
}

# Private Cloud Compute: development builds only, as in the direct download.
check_private_cloud_compute() {
  local metadata=$1
  local -a pcc_found=()
  grep -rlaqF -- "Use Private Cloud Compute for long catch-ups" "$executable" "$app/Frameworks" "$app/Contents/MacOS" 2>/dev/null \
    && pcc_found+=("the Settings switch")
  grep -qF "Private Cloud Compute" "$metadata/extract.actionsdata" 2>/dev/null \
    && pcc_found+=("Siri's description of Catch Me Up")
  [[ -z "$(entitlement com.apple.developer.private-cloud-compute)" ]] || pcc_found+=("the entitlement")
  if (( ${#pcc_found} )); then
    check_fail "Private Cloud Compute" "the app has ${(j:, :)pcc_found}" \
      "Keep it to development builds (PrivateCloudComputeAvailability; docs/RELEASING.md, \"Private Cloud Compute\")."
  else
    check_pass "Private Cloud Compute" "not offered (development builds only)"
  fi
}

# check_privacy_manifest <manifest> <Info.plist source>: the privacy
# manifest (Vela/PrivacyInfo.xcprivacy, shared by every Vela app) and export
# compliance: App Store Connect needs both.
check_privacy_manifest() {
  local manifest=$1 info_source=$2 encryption
  encryption=$(plist_value ITSAppUsesNonExemptEncryption)
  if [[ ! -f "$manifest" ]] || ! plutil -lint -s "$manifest" >/dev/null 2>&1; then
    check_fail "Privacy manifest" "${manifest#$app/} is missing or not a valid plist" \
      "It comes from Vela/PrivacyInfo.xcprivacy, in the Vela folder the target shares; check it's there and lints (plutil -lint)."
  elif [[ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyTracking' "$manifest" 2>/dev/null)" != false ]]; then
    check_fail "Privacy manifest" "NSPrivacyTracking isn't false" "Vela never tracks (Vela/PrivacyInfo.xcprivacy)."
  elif [[ "$encryption" != false ]]; then
    check_fail "Export compliance" "Info.plist's ITSAppUsesNonExemptEncryption is ${encryption:-missing}, expected false" \
      "Vela uses only Apple's TLS and SHA-256 hashes ($info_source)."
  else
    check_pass "Privacy manifest" "present, no tracking; ITSAppUsesNonExemptEncryption is false"
  fi
}

# ---------------------------------------------------------------- iPhone and iPad
if [[ $platform == ios ]]; then
  # The App Store's Vela, not Vela Dev: its name, no beta label, and vela://
  # links (Vela Dev answers vela-dev://), plus irc:// and ircs:// links.
  edition_problems=()
  name=$(plist_value CFBundleDisplayName)
  [[ "$name" == Vela ]] || edition_problems+=("its name is ${name:-missing}, not Vela")
  label=$(plist_value VelaVersionLabel)
  [[ -z "$label" ]] || edition_problems+=("VelaVersionLabel is \"$label\", but the App Store has no betas")
  schemes=$(plutil -extract CFBundleURLTypes json -o - "$info" 2>/dev/null | jq -r '.[].CFBundleURLSchemes[]?' 2>/dev/null | tr '\n' ' ' || true)
  [[ "$schemes" == "vela irc ircs " ]] || edition_problems+=("it answers ${schemes:-no} links, expected vela, irc and ircs")
  if (( ${#edition_problems} )); then
    check_fail "Edition" "${(j:; :)edition_problems}" \
      "Archive the Release configuration of the Vela-iOS scheme (VELA_URL_SCHEME vela, CFBundleDisplayName Vela), with VELA_VERSION_LABEL empty."
  else
    check_pass "Edition" "Vela, no beta label, vela://, irc:// and ircs:// links"
  fi
  unset edition_problems name label schemes

  families=$(plutil -extract UIDeviceFamily json -o - "$info" 2>/dev/null | jq -r '.[]' 2>/dev/null | sort | tr '\n' ' ' || true)
  minimum=$(plist_value MinimumOSVersion)
  archs=$(lipo -archs "$executable" 2>/dev/null || true)
  if [[ "$families" != "1 2 " ]]; then
    check_fail "Devices" "UIDeviceFamily is ${families:-missing}, expected 1 and 2 (iPhone and iPad)" \
      "The Vela-iOS target's TARGETED_DEVICE_FAMILY should be 1,2."
  elif [[ "$archs" != arm64 ]]; then
    check_fail "Devices" "the executable is ${archs:-missing}, expected arm64" \
      "Archive for generic/platform=iOS, as scripts/release-store.sh does."
  else
    check_pass "Devices" "iPhone and iPad, arm64, iOS ${minimum:-?} and later"
  fi
  unset families minimum archs

  check_privacy_manifest "$app/PrivacyInfo.xcprivacy" Vela-iOS/Info.plist

  # What iOS shows when asking, and iCloud sync's container.
  plist_problems=()
  for key in NSLocationWhenInUseUsageDescription NSLocalNetworkUsageDescription NSPhotoLibraryAddUsageDescription; do
    [[ -n "$(plist_value $key)" ]] || plist_problems+=("no $key")
  done
  [[ "$(plist_value VelaICloudContainer)" == "iCloud.$expected_bundle_id" ]] \
    || plist_problems+=("VelaICloudContainer is ${$(plist_value VelaICloudContainer):-missing}, expected iCloud.$expected_bundle_id")
  # Key paths can't name a key with dots, so jq reads this one.
  plutil -extract NSUbiquitousContainers json -o - "$info" 2>/dev/null \
    | jq -e --arg c "iCloud.$expected_bundle_id" '.[$c].NSUbiquitousContainerName == "Vela"' >/dev/null 2>&1 \
    || plist_problems+=("NSUbiquitousContainers has no \"Vela\" folder for iCloud.$expected_bundle_id")
  if (( ${#plist_problems} )); then
    check_fail "Info.plist" "${(j:; :)plist_problems}" "Check Vela-iOS/Info.plist."
  else
    check_pass "Info.plist" "usage descriptions (location, local network, photos), iCloud container and folder"
  fi
  unset plist_problems key

  # The icon: the primary one on iPhone and iPad, the alternates Settings →
  # Appearance offers, and every one of them in the asset catalog.
  icon_problems=()
  primary=$(plist_value CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName)
  primary_ipad=$(plist_value "CFBundleIcons~ipad.CFBundlePrimaryIcon.CFBundleIconName")
  [[ "$primary" == AppIcon ]] || icon_problems+=("the iPhone icon is ${primary:-missing}, expected AppIcon")
  [[ "$primary_ipad" == AppIcon ]] || icon_problems+=("the iPad icon is ${primary_ipad:-missing}, expected AppIcon")
  expected_alternates=(${=$(vela_target_setting "$project" Vela-iOS Release ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES 2>/dev/null || true)})
  alternates=("${(@f)$(plutil -extract CFBundleIcons.CFBundleAlternateIcons json -o - "$info" 2>/dev/null | jq -r 'keys[]' 2>/dev/null || true)}")
  alternates=("${(@)alternates:#}")
  missing_alternates=("${(@)expected_alternates:|alternates}")
  (( ${#missing_alternates} == 0 )) || icon_problems+=("Info.plist lacks the alternate icons ${(j:, :)missing_alternates}")
  if [[ ! -f "$app/Assets.car" ]]; then
    icon_problems+=("there's no Assets.car")
  else
    catalog_names=("${(@f)$(xcrun --sdk iphoneos assetutil --info "$app/Assets.car" 2>/dev/null | jq -r '.[].Name // empty' 2>/dev/null | sort -u || true)}")
    for icon in AppIcon $expected_alternates; do
      (( ${catalog_names[(Ie)$icon]} )) || icon_problems+=("Assets.car has no $icon")
    done
  fi
  if (( ${#icon_problems} )); then
    check_fail "App icon" "${(j:; :)icon_problems}" \
      "Check Vela/AppIcon.icon and Vela-iOS/AlternateIcons, and the Vela-iOS target's ASSETCATALOG_COMPILER_APPICON_NAME and ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES."
  else
    check_pass "App icon" "AppIcon for iPhone and iPad, and ${#expected_alternates} alternates (${(j:, :)${(@)expected_alternates#AppIcon}}), in Assets.car"
  fi
  unset icon_problems primary primary_ipad alternates missing_alternates catalog_names icon

  # The entitlements: what Vela uses, what App Store signing adds, nothing
  # else.
  entitlement_problems=()
  if [[ ! -s "$entitlements" ]]; then
    entitlement_problems+=("the app has no entitlements")
  else
    allowed=(com.apple.developer.associated-domains com.apple.developer.icloud-container-identifiers
      com.apple.developer.ubiquity-container-identifiers com.apple.developer.icloud-services keychain-access-groups
      application-identifier com.apple.developer.team-identifier beta-reports-active get-task-allow
      com.apple.developer.icloud-container-environment)
    keys=("${(@f)$(plutil -convert json -o - "$entitlements" 2>/dev/null | jq -r 'keys[]' 2>/dev/null || true)}")
    keys=("${(@)keys:#}")
    unexpected=("${(@)keys:|allowed}")
    (( ${#unexpected} == 0 )) || entitlement_problems+=("it has ${(j:, :)unexpected}, which Vela doesn't use")
    domains=$(associated_domains)
    [[ "$domains" == "applinks:velairc.app " ]] || entitlement_problems+=("the associated domains are ${domains:-missing}, expected applinks:velairc.app")
    container=$(entitlement "com.apple.developer.icloud-container-identifiers:0")
    ubiquity=$(entitlement "com.apple.developer.ubiquity-container-identifiers:0")
    keychain_group=$(entitlement "keychain-access-groups:0")
    services=$(entitlement com.apple.developer.icloud-services)
    [[ "$services" == *CloudDocuments* ]] || entitlement_problems+=("iCloud Documents (CloudDocuments) is missing")
    [[ "$(entitlement get-task-allow)" != true ]] || (( adhoc )) || entitlement_problems+=("it has get-task-allow (a development signature)")
    if [[ "$entitlements_source" == "the signature" ]]; then
      [[ "$container" == "iCloud.$expected_bundle_id" ]] || entitlement_problems+=("the iCloud container is ${container:-missing}")
      [[ "$ubiquity" == "iCloud.$expected_bundle_id" ]] || entitlement_problems+=("the iCloud Documents container is ${ubiquity:-missing}")
      [[ "$keychain_group" == *".$expected_bundle_id.shared" ]] || entitlement_problems+=("the keychain group is ${keychain_group:-missing}")
      app_identifier=$(entitlement application-identifier)
      [[ "$app_identifier" == *".$expected_bundle_id" ]] || entitlement_problems+=("the application identifier is ${app_identifier:-missing}")
      environment=$(entitlement com.apple.developer.icloud-container-environment)
      [[ -z "$environment" || "$environment" == Production ]] || entitlement_problems+=("iCloud's environment is $environment, not Production")
      if (( ! adhoc )); then
        [[ "$(entitlement beta-reports-active)" == true ]] \
          || entitlement_problems+=("beta-reports-active is missing (it isn't signed for the App Store and TestFlight)")
      fi
    else
      [[ "$container" == '$(VELA_ICLOUD_CONTAINER)' ]] || entitlement_problems+=("the iCloud container is ${container:-missing}")
      [[ "$keychain_group" == '$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER).shared' ]] || entitlement_problems+=("the keychain group is ${keychain_group:-missing}")
    fi
  fi
  if (( ${#entitlement_problems} )); then
    check_fail "Entitlements" "${(j:; :)entitlement_problems} (from $entitlements_source)" \
      "The Release configuration signs with $source_entitlements (VELA_IOS_ENTITLEMENTS), and the export with an App Store profile (scripts/release-store.sh)."
  else
    check_pass "Entitlements" "applinks:velairc.app, iCloud container and Documents, keychain group; nothing Vela doesn't use (from $entitlements_source)"
  fi
  unset entitlement_problems allowed keys unexpected domains container ubiquity keychain_group services app_identifier environment

  check_gif_key Vela-iOS/Info.plist
  check_private_cloud_compute "$app/Metadata.appintents"
  check_app_intents "$app" Vela/VelaShortcuts.swift "$log"

  # App extensions: none yet; each one would need its own bundle id, the
  # app's version and build, and its own App Store profile.
  extensions=("$app"/PlugIns/*.appex(N/) "$app"/Extensions/*.appex(N/))
  if (( ${#extensions} == 0 )); then
    check_pass "App extensions" "none"
  else
    extension_problems=()
    for extension in $extensions; do
      extension_info="$extension/Info.plist"
      extension_id=$(plutil -extract CFBundleIdentifier raw -o - "$extension_info" 2>/dev/null || true)
      extension_version=$(plutil -extract CFBundleShortVersionString raw -o - "$extension_info" 2>/dev/null || true)
      extension_build=$(plutil -extract CFBundleVersion raw -o - "$extension_info" 2>/dev/null || true)
      [[ "$extension_id" == "$expected_bundle_id."* ]] \
        || extension_problems+=("${extension:t}'s bundle id is ${extension_id:-missing}, not under $expected_bundle_id")
      [[ "$extension_version" == "$found_version" && "$extension_build" == "$found_build" ]] \
        || extension_problems+=("${extension:t} is ${extension_version:-?} (${extension_build:-?}), the app ${found_version:-?} (${found_build:-?})")
      if (( signed && ! adhoc )); then
        check_signature "$extension" "$extension/embedded.mobileprovision"
        [[ -z "$signature_problem" ]] || extension_problems+=("${extension:t}: $signature_problem")
      fi
    done
    if (( ${#extension_problems} )); then
      check_fail "App extensions" "${(j:; :)extension_problems}" \
        "Give each extension a bundle id under the app's, the app's MARKETING_VERSION and CURRENT_PROJECT_VERSION, and automatic signing."
    else
      check_pass "App extensions" "${#extensions}: ${(j:, :)${(@)extensions:t}}, in step with the app"
    fi
    unset extension_problems extension extension_info extension_id extension_version extension_build
  fi
  unset extensions

  if (( ! signed )) || print -r -- "$signing" | grep -q '^Signature=adhoc'; then
    if (( adhoc )); then
      check_skip "Signature" "not signed with a certificate (--adhoc)"
    else
      check_fail "Signature" "the app isn't signed with a certificate" \
        "Check the exported .ipa, or give --adhoc for a local, unsigned build."
    fi
  else
    check_signature "$app" "$app/embedded.mobileprovision"
    if [[ -n "$signature_problem" ]]; then
      check_fail "Signature" "$signature_problem" "$signature_fix"
    else
      check_pass "Signature" "$signature_detail"
    fi
  fi
  finish
fi

# ---------------------------------------------------------------- Mac App Store edition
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

check_privacy_manifest "$app/Contents/Resources/PrivacyInfo.xcprivacy" Vela-AppStore/Info.plist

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
  domains=$(associated_domains)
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

check_gif_key Vela-AppStore/Info.plist
check_private_cloud_compute "$app/Contents/Resources/Metadata.appintents"

# Siri, Shortcuts and Spotlight: the App Intents metadata.
check_app_intents "$app" Vela/VelaShortcuts.swift "$log"

# The signature: only a signed build has one to check.
if (( ! signed )) || print -r -- "$signing" | grep -q '^Signature=adhoc'; then
  if (( adhoc )); then
    check_skip "Signature" "not signed with a certificate (--adhoc)"
  else
    check_fail "Signature" "the app isn't signed with a certificate" \
      "Check the exported build, or give --adhoc for a local, unsigned one."
  fi
else
  check_signature "$app" "$app/Contents/embedded.provisionprofile"
  if [[ -n "$signature_problem" ]]; then
    check_fail "Signature" "$signature_problem" "$signature_fix"
  else
    check_pass "Signature" "$signature_detail"
  fi
fi

finish
