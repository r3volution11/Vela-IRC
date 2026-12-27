#!/bin/zsh
# Builds Vela for the App Store: the iPhone and iPad app and the Mac App
# Store edition, exported for App Store Connect and checked, and with
# --upload, uploaded. The direct download (Vela.dmg) is scripts/release.sh's.
#
#   scripts/release-store.sh                  # archive, export and check both; uploads nothing
#   scripts/release-store.sh --upload         # the same, then upload both to App Store Connect
#   scripts/release-store.sh --platform ios   # only the iPhone and iPad app (mac: only the Mac's)
#   scripts/release-store.sh --upload --notes whats-new.txt   # with What to Test from a file
#
# Both are Vela <version> (<build>): the MARKETING_VERSION and
# CURRENT_PROJECT_VERSION of the Vela, Vela-AppStore and Vela-iOS targets,
# which must be the same in all three, in both configurations. App Store
# Connect takes each build number only once per platform, so every upload
# needs a new one: bump CURRENT_PROJECT_VERSION in all three targets first
# (docs/RELEASING.md, "Store Releases").
#
# What it does:
#   1. Checks what it needs before the long builds: the versions, the iOS
#      platform, the certificates, the GIF key and the App Store Connect API
#      key (both in 1Password), and for --upload a clean checkout.
#   2. Archives the Vela-iOS scheme (Release, generic/platform=iOS) and the
#      Vela-AppStore scheme (Release, universal: arm64 and x86_64) into
#      build/store, signed automatically for development, with the GIF key
#      built in from a private xcconfig that's deleted as soon as the
#      archives are done (as scripts/release.sh does).
#   3. Exports each for App Store Connect (method app-store-connect,
#      destination export), signed with Apple Distribution and an App Store
#      profile: build/store/export-ios/Vela.ipa, and
#      build/store/export-mac/Vela.pkg, signed with the Mac installer
#      certificate too. Nothing is sent to App Store Connect.
#   4. Checks both with scripts/verify-appstore.sh, and stops if a check
#      fails.
#   5. With --upload, exports both again with destination upload, which
#      sends them to App Store Connect, and says what it uploaded.
#   6. After an upload, tags the commit testflight/<version>-<build>, with
#      the build's What to Test as the tag's message (--notes, else the
#      version's short notes from RELEASE-NOTES.md, as plain text), and runs
#      scripts/testflight.sh: it waits for Apple to process the builds
#      (usually within half an hour), writes their What to Test and adds
#      them to Vela Team, and with VELA_TESTFLIGHT_EXTERNAL set (such as to
#      "IRC Friends") to that external group too, by way of Beta App
#      Review. --no-testflight leaves that for later.
# A summary of every check ends the output.
#
# Signing is automatic: xcodebuild signs in to App Store Connect with the
# API key (-authenticationKeyPath, -authenticationKeyID and
# -authenticationKeyIssuerID), and -allowProvisioningUpdates lets it make
# and renew the App Store profiles, and turn on the capabilities the
# entitlements need (iCloud, Associated Domains) for the App ID, in the
# developer account.
#
# Requirements (one-time, see docs/RELEASING.md, "Store Releases"):
#   • Xcode with the iOS platform (Xcode → Settings → Components)
#   • An "Apple Development" certificate in your login keychain (the archives
#     are signed with it), and this Mac and an iPhone or iPad registered in
#     the developer account, for the archives' development profiles
#   • "Apple Distribution" and "3rd Party Mac Developer Installer" (Mac
#     Installer Distribution) certificates for the exports; without them,
#     Xcode signs with cloud-managed ones, which the Admin key allows
#   • The App Store Connect API key in 1Password: the API Credential item
#     "App Store Connect API - Vela Release" (Personal vault), with "key id"
#     and "issuer id" fields and the .p8 file attached. A team key with the
#     Admin role
#   • The GIF key (KLIPY) in 1Password: scripts/klipy-key.sh --check
#   • The 1Password CLI (op), signed in (1Password may ask you to approve)
#   • For --upload: the "Vela IRC" app in App Store Connect, with the bundle
#     id io.github.r3volution11.Vela, for iOS and macOS
#
# Options:
#   --upload              Also upload to App Store Connect, once every check
#                         has passed. Needs a clean checkout.
#   --platform <ios|mac>  Only the iPhone and iPad app, or only the Mac App
#                         Store edition (default: both).
#   --notes <file>        With --upload: What to Test, for TestFlight and the
#                         tag (default: the version's section of
#                         RELEASE-NOTES.md, as scripts/testflight.sh drafts
#                         it). Write it in the same short format.
#   --no-testflight       With --upload: tag the commit, but don't wait for
#                         processing or send the build to Vela Team; run
#                         scripts/testflight.sh for that later.
#
# Environment overrides:
#   VELA_TEAM_ID          Apple Developer Team ID (default: from the Apple
#                         Distribution certificate, else the Developer ID one)
#   VELA_OP_ACCOUNT       The 1Password account (default: my.1password.com)
#   VELA_ASC_VAULT, VELA_ASC_ITEM
#                         Where the API key is (default: Personal,
#                         "App Store Connect API - Vela Release")
#   VELA_ASC_KEY_ID_FIELD, VELA_ASC_ISSUER_ID_FIELD
#                         Its fields' labels (default: "key id", "issuer id")
#   VELA_ASC_KEY_FILE     Its .p8 attachment (default: the only one)
#   VELA_KLIPY_VAULT, VELA_KLIPY_ITEM
#                         Where the GIF key is (scripts/lib/klipy.zsh)
#
# No key is ever printed or logged. The API key's .p8 file is written to a
# private temporary folder (mode 600) for the run, and deleted when the
# script ends, however it ends.
#
# Output (build/store, git-ignored): Vela-iOS.xcarchive,
# Vela-AppStore.xcarchive, export-ios/Vela.ipa, export-mac/Vela.pkg, and
# the logs: archive-ios.log, archive-mac.log, export-ios.log,
# export-mac.log, and with --upload upload-ios.log and upload-mac.log.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/klipy.zsh
source scripts/lib/appstore-connect.zsh
source scripts/lib/release-notes.zsh
source scripts/lib/testflight.zsh

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
fail() { print -P "%F{red}error:%f $1" >&2; exit 1; }
note() { print -P "    %F{yellow}note:%f $1"; }

upload=0
testflight=1
notes=""
platforms=(ios mac)
while (( $# )); do
  case "$1" in
    --upload) upload=1; shift ;;
    --notes)
      (( $# >= 2 )) || { print -u2 -r -- "--notes needs a file."; exit 2; }
      notes=$2; shift 2 ;;
    --no-testflight) testflight=0; shift ;;
    --platform)
      [[ $# -ge 2 && ( "$2" == ios || "$2" == mac ) ]] || { print -u2 -r -- "--platform needs ios or mac."; exit 2; }
      platforms=("$2"); shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
  esac
done

# What to Test is read now: build/store is emptied before the builds.
notes_text=""
if [[ -n "$notes" ]]; then
  (( upload )) || fail "--notes goes with --upload: it's the uploaded build's What to Test."
  [[ -r "$notes" ]] || fail "Can't read $notes (--notes)."
  notes_text=$(<"$notes")
  [[ -n "${notes_text//[[:space:]]/}" ]] || fail "$notes is empty (--notes)."
fi

project=Vela.xcodeproj/project.pbxproj
bundle_id=io.github.r3volution11.Vela
out=build/store
derived_data=build/DerivedData-store
typeset -A scheme=(ios Vela-iOS mac Vela-AppStore)
typeset -A destination=(ios 'generic/platform=iOS' mac 'generic/platform=macOS')
typeset -A platform_name=(ios "iPhone and iPad" mac "Mac")
typeset -A product=(ios Vela.ipa mac Vela.pkg)
names=()
for p in $platforms; do names+=("$platform_name[$p]"); done

# ---------------------------------------------------------------- version
# One version and build number for the direct download, the Mac App Store
# edition and the iPhone and iPad app.
version=$(vela_setting "$project" Release MARKETING_VERSION) || version=""
build_number=$(vela_setting "$project" Release CURRENT_PROJECT_VERSION) || build_number=""
[[ -n "$version" && -n "$build_number" ]] \
  || fail "Couldn't read MARKETING_VERSION and CURRENT_PROJECT_VERSION of the Vela target's Release configuration in $project."
drift=()
for target in Vela Vela-AppStore Vela-iOS; do
  for configuration in Debug Release; do
    found_version=$(vela_target_setting "$project" "$target" "$configuration" MARKETING_VERSION) || found_version="no version"
    found_build=$(vela_target_setting "$project" "$target" "$configuration" CURRENT_PROJECT_VERSION) || found_build="no build"
    if [[ "$found_version" != "$version" || "$found_build" != "$build_number" ]]; then
      drift+=("$target's $configuration is $found_version ($found_build)")
    fi
  done
done
(( ${#drift} == 0 )) \
  || fail "The targets' versions differ: the Vela target's Release is $version ($build_number), but ${(j:, :)drift}. Set MARKETING_VERSION and CURRENT_PROJECT_VERSION to the same in the Vela, Vela-AppStore and Vela-iOS targets, in both configurations (docs/RELEASING.md, \"Store Releases\")."
[[ "$build_number" =~ '^[1-9][0-9]*$' ]] \
  || fail "The build number, $build_number, isn't a positive whole number (CURRENT_PROJECT_VERSION)."
[[ "$version" =~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' ]] \
  || fail "The version, $version, isn't <major>.<minor> or <major>.<minor>.<patch> (MARKETING_VERSION)."
# Without --notes, an upload's What to Test is the version's short notes,
# read now, before the long builds.
if (( upload )) && [[ -z "$notes_text" ]]; then
  notes_text=$(testflight_draft_notes "$version") \
    || fail "RELEASE-NOTES.md has no \"## $version\" section with notes to make What to Test from. Write it (docs/RELEASING.md, \"TestFlight\"), or pass --notes <file>."
fi

step "Vela $version ($build_number) for the App Store: ${(j: and :)names}"
if (( upload )); then
  print "    upload:       to App Store Connect, once every check has passed"
else
  print "    upload:       none (this builds, exports and checks; --upload uploads)"
fi

# ---------------------------------------------------------------- git
# An upload is a build of a commit, with nothing uncommitted.
commit=$(git rev-parse --short HEAD 2>/dev/null || echo "an unknown commit")
if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
  (( ! upload )) \
    || fail "The checkout has uncommitted changes. Commit them first, so the upload is a build of a commit, then run this again."
  note "the checkout has uncommitted changes, so this build isn't $commit alone (--upload refuses that)."
else
  print "    commit:       $commit"
fi

# ---------------------------------------------------------------- tools
command -v xcodebuild >/dev/null || fail "This needs Xcode: install it, then run sudo xcode-select -s /Applications/Xcode.app."
if (( ${platforms[(Ie)ios]} )); then
  xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 \
    || fail "Xcode has no iOS platform. Install it in Xcode → Settings → Components (or xcodebuild -downloadPlatform iOS)."
fi
command -v op >/dev/null \
  || fail "This needs the 1Password CLI (op): brew install 1password-cli, then turn on 1Password → Settings → Developer → Integrate with 1Password CLI."
command -v jq >/dev/null || fail "This needs jq (macOS 15 and later have it in /usr/bin)."

# ---------------------------------------------------------------- certificates
# The archives are signed for development, as Xcode does; the exports with
# Apple Distribution and, for the Mac's package, the installer certificate.
identities=$(security find-identity -v -p codesigning 2>/dev/null || true)
print -r -- "$identities" | grep -q '"Apple Development: ' \
  || fail "No \"Apple Development\" certificate found. The archives are signed with it before the export signs them for the App Store: create one in Xcode → Settings → Accounts → Manage Certificates (docs/RELEASING.md, \"Store Releases\")."
distribution=$(print -r -- "$identities" | sed -nE 's/.*"(Apple Distribution: .*)"$/\1/p' | head -n 1)
team="${VELA_TEAM_ID:-}"
[[ -n "$team" ]] || team=$(print -r -- "$distribution" | sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p')
[[ -n "$team" ]] || team=$(print -r -- "$identities" | sed -nE 's/.*"Developer ID Application: .*\(([A-Z0-9]{10})\)"$/\1/p' | head -n 1)
[[ -n "$team" ]] || fail "Couldn't determine the Team ID; set VELA_TEAM_ID."
print "    team:         $team"
distribution=$(print -r -- "$identities" | sed -nE "s/.*\"(Apple Distribution: .*\\($team\\))\"\$/\\1/p" | head -n 1)
if [[ -n "$distribution" ]]; then
  print "    distribution: $distribution"
else
  note "no \"Apple Distribution\" certificate of team $team in the keychain, so Xcode signs the exports with a cloud-managed one."
fi
if (( ${platforms[(Ie)mac]} )); then
  installer=$(security find-identity -v 2>/dev/null \
    | sed -nE "s/.*\"((3rd Party Mac Developer Installer|Mac Installer Distribution): .*\\($team\\))\"\$/\\1/p" | head -n 1 || true)
  if [[ -n "$installer" ]]; then
    print "    installer:    $installer"
  else
    note "no Mac installer certificate (\"3rd Party Mac Developer Installer\") of team $team in the keychain, so Xcode signs the Mac's package with a cloud-managed one."
  fi
fi

# ---------------------------------------------------------------- the private files
# The API key's .p8 and the GIF key's xcconfig each go in a private
# temporary folder, deleted when the script ends (and the xcconfig's as soon
# as the archives are done). The summary of every check is printed last.
key_dir=""
xcconfig_dir=""
results=$(mktemp -t vela-store-checks)
remove_xcconfig() {
  [[ -n "$xcconfig_dir" ]] && rm -rf "$xcconfig_dir"
  xcconfig_dir=""
}
remove_private_files() {
  remove_xcconfig
  [[ -n "$key_dir" ]] && rm -rf "$key_dir"
  key_dir=""
}
show_summary() {
  [[ -f "$results" ]] || return 0
  print_check_summary "$results"
  rm -f "$results"
}
trap 'remove_private_files; show_summary' EXIT
trap 'remove_private_files; exit 130' INT
trap 'remove_private_files; exit 143' TERM HUP

# ---------------------------------------------------------------- GIF key
# A store build can't ship without it, as a release can't
# (docs/RELEASING.md, "The GIF key").
scripts/klipy-key.sh --check >/dev/null 2>&1 \
  || fail "The KLIPY key (GIF search) couldn't be read from 1Password. Unlock 1Password, check that scripts/klipy-key.sh --check passes, and run this again (docs/RELEASING.md, \"The GIF key\")."
print "    GIF key:      \"$klipy_item\" ($klipy_vault, $klipy_op_account)"

# ---------------------------------------------------------------- API key
# lib/appstore-connect.zsh: the key ID, the issuer ID and the .p8, checked
# without printing any of them.
key_dir=$(umask 077; mktemp -d -t vela-asc)
asc_prepare_key "$key_dir" || fail "$asc_key_problem"
key_file=$asc_key_file
key_id=$asc_key_id
issuer_id=$asc_issuer_id
auth=(-authenticationKeyPath "$key_file" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer_id")
print "    API key:      \"$asc_item\" ($asc_vault, $asc_op_account), for this run only"

# ---------------------------------------------------------------- archive
rm -rf "$out"
mkdir -p "$out"
# The build's private settings, in an xcconfig only you can read, not on
# the command line: no beta label (the stores have no betas), and the
# KLIPY key in its own file, so it stays out of the process list. -quiet
# keeps xcodebuild from printing the settings, so the key isn't in the
# output or the logs either.
xcconfig_dir=$(umask 077; mktemp -d -t vela-store)
(
  umask 077
  {
    print -r -- "// scripts/release-store.sh: Vela $version ($build_number), deleted once the archives are done."
    print -r -- "VELA_VERSION_LABEL ="
    print -r -- '#include "klipy.xcconfig"'
  } > "$xcconfig_dir/store.xcconfig"
)
klipy_write_xcconfig "$xcconfig_dir/klipy.xcconfig" \
  || fail "Couldn't read the KLIPY key from 1Password. Unlock 1Password, check that scripts/klipy-key.sh --check passes, and run this again."

for p in $platforms; do
  step "Archiving for $platform_name[$p] ($scheme[$p], Release)"
  archive="$out/$scheme[$p].xcarchive"
  log="$out/archive-$p.log"
  settings=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$team")
  # The Mac App Store edition is universal, like the DMG.
  [[ $p == mac ]] && settings+=(ONLY_ACTIVE_ARCH=NO)
  xcodebuild archive \
    -project Vela.xcodeproj \
    -scheme "$scheme[$p]" \
    -configuration Release \
    -destination "$destination[$p]" \
    -archivePath "$archive" \
    -derivedDataPath "$derived_data" \
    -xcconfig "$xcconfig_dir/store.xcconfig" \
    "${settings[@]}" \
    -allowProvisioningUpdates "${auth[@]}" \
    -quiet 2>&1 | tee "$log" | grep -vE "CoreSimulator|appintentsmetadataprocessor" || true
  # The App Intents metadata processor's lines are kept out of the way above
  # but stay in the log; verify-appstore.sh looks at what it wrote.
  [[ -d "$archive/Products/Applications/Vela.app" ]] \
    || fail "The archive for $platform_name[$p] failed; $log has the build's output."
  print "    $archive"
done
remove_xcconfig

# ---------------------------------------------------------------- export
# For App Store Connect, signed by Xcode with Apple Distribution and App
# Store profiles. The build number stays the one that's checked: Xcode
# doesn't manage it (manageAppVersionAndBuildNumber).
export_options() { # <file> <destination: export or upload>
  cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$2</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
  <key>testFlightInternalTestingOnly</key><false/>
</dict>
</plist>
PLIST
}
export_options "$out/ExportOptions.plist" export
for p in $platforms; do
  step "Exporting for $platform_name[$p] (App Store Connect, not uploaded)"
  # The first time codesign uses a certificate's private key, macOS asks for
  # the login keychain password, and the export waits until it's answered.
  print "    If macOS asks for your login keychain password so codesign can sign, enter it and click Always Allow."
  log="$out/export-$p.log"
  if ! xcodebuild -exportArchive \
      -archivePath "$out/$scheme[$p].xcarchive" \
      -exportOptionsPlist "$out/ExportOptions.plist" \
      -exportPath "$out/export-$p" \
      -allowProvisioningUpdates "${auth[@]}" > "$log" 2>&1; then
    grep -iE 'error|failed' "$log" | tail -n 10 | sed 's/^/    /' >&2 || true
    fail "The export for $platform_name[$p] failed; $log has xcodebuild's output."
  fi
  [[ -f "$out/export-$p/$product[$p]" ]] \
    || fail "The export for $platform_name[$p] made no $product[$p]; $log has xcodebuild's output."
  print "    $out/export-$p/$product[$p]"
done

# ---------------------------------------------------------------- checks
# What the App Store and App Store Connect need, on the exported .ipa and
# .pkg (scripts/verify-appstore.sh; docs/RELEASING.md, "Checking a Store
# Build").
verify_failed=0
for p in $platforms; do
  scripts/verify-appstore.sh "$out/export-$p/$product[$p]" --team "$team" \
    --version "$version" --build "$build_number" --log "$out/archive-$p.log" --results "$results" \
    || verify_failed=1
done
if (( verify_failed )); then
  show_summary
  print
  fail "A check failed, so nothing was uploaded. Fix what the summary lists, then run this again."
fi

if (( ! upload )); then
  show_summary
  print
  print -P "%F{green}✓ Vela $version ($build_number) is built and checked for App Store Connect:%f"
  for p in $platforms; do print "    $out/export-$p/$product[$p]"; done
  print "  Nothing was uploaded. scripts/release-store.sh --upload builds it again and uploads it."
  exit 0
fi

# ---------------------------------------------------------------- upload
# The same archives, exported again with destination upload: Xcode signs
# them the same way and sends them to App Store Connect.
RELEASE_CHECKS_RESULTS="$results"
check_section "Upload"
print -P "    %B%F{cyan}Uploading Vela $version ($build_number) to App Store Connect (Vela IRC, $bundle_id) for ${(j: and :)names}.%f%b"
print "    Build $build_number can't be uploaded again for these platforms once App Store Connect has it."
export_options "$out/ExportOptions-upload.plist" upload
uploaded=()
uploaded_platforms=()
for p in $platforms; do
  log="$out/upload-$p.log"
  print "    Uploading for $platform_name[$p] (xcodebuild's output goes to $log)…"
  if xcodebuild -exportArchive \
      -archivePath "$out/$scheme[$p].xcarchive" \
      -exportOptionsPlist "$out/ExportOptions-upload.plist" \
      -exportPath "$out/upload-$p" \
      -allowProvisioningUpdates "${auth[@]}" > "$log" 2>&1; then
    check_pass "$platform_name[$p]" "Vela $version ($build_number) uploaded to App Store Connect"
    uploaded+=("$platform_name[$p]")
    uploaded_platforms+=("$p")
  else
    reason=$(grep -iE 'error' "$log" | tail -n 3 | tr '\n' ' ' | sed 's/ *$//' || true)
    check_fail "$platform_name[$p]" "the upload failed${reason:+: $reason}" \
      "Read $log. If App Store Connect already has build $build_number for this platform, bump CURRENT_PROJECT_VERSION in the Vela, Vela-AppStore and Vela-iOS targets, commit, and run this again; to upload only this one, add --platform $p."
  fi
done

# ---------------------------------------------------------------- TestFlight
# The commit's tag, testflight/<version>-<build>, keeps What to Test in git
# (lib/testflight.zsh); scripts/testflight.sh waits for Apple to process
# the builds, writes What to Test and adds them to Vela Team, signed in
# with this run's copy of the API key.
sent=none
if (( ${#uploaded_platforms} )); then
  check_section "TestFlight"
  tag=$(testflight_tag "$version" "$build_number")
  notes_file="$out/whats-new.txt"
  print -r -- "$notes_text" > "$notes_file"
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    check_skip "Tag" "$tag is already there, so it's kept"
  elif git tag -a "$tag" -F "$notes_file" HEAD 2>/dev/null; then
    check_pass "Tag" "$tag on $commit, with What to Test as its message (git push origin $tag)"
  else
    check_fail "Tag" "couldn't make $tag" "git tag -a $tag -F $notes_file $commit"
  fi
  if (( ! testflight )); then
    check_skip "Vela Team" "--no-testflight: scripts/testflight.sh --build $build_number sends it once Apple has processed it"
    sent=later
  else
    only=()
    (( ${#uploaded_platforms} == ${#platforms} && ${#platforms} == 2 )) || only=(--platform "$uploaded_platforms[1]")
    if VELA_ASC_KEY_PATH=$key_file VELA_ASC_KEY_ID=$key_id VELA_ASC_ISSUER_ID=$issuer_id \
        scripts/testflight.sh --version "$version" --build "$build_number" "${only[@]}" --notes "$notes_file"; then
      check_pass "Vela Team" "Vela $version ($build_number) is in TestFlight, with What to Test"
      sent=yes
    elif (( $? == 3 )); then
      check_skip "Vela Team" "Apple was still processing it after an hour: run scripts/testflight.sh --build $build_number later"
      sent=later
    else
      check_fail "Vela Team" "sending it to TestFlight failed (above)" \
        "Run scripts/testflight.sh --build $build_number once it's fixed; the upload itself went through."
      sent=failed
    fi
  fi
fi

show_summary
print
if (( ${#uploaded} == ${#platforms} )); then
  print -P "%F{green}✓ Uploaded Vela $version ($build_number) to App Store Connect for ${(j: and :)names}.%f"
  case $sent in
    yes) print "  It's in TestFlight's Vela Team, with What to Test." ;;
    later) print "  scripts/testflight.sh --build $build_number sends it to Vela Team once Apple has processed it." ;;
    failed) print "  It isn't in Vela Team yet: scripts/testflight.sh --build $build_number, once the failure above is fixed." ;;
  esac
  print "  Export compliance is already answered: Info.plist says ITSAppUsesNonExemptEncryption = false."
  [[ $sent == failed ]] && exit 1
  exit 0
fi
if (( ${#uploaded} )); then
  print -P "%F{red}✗ Uploaded for ${(j: and :)uploaded} only; the other upload failed (above).%f"
else
  print -P "%F{red}✗ Nothing was uploaded (above).%f"
fi
exit 1
