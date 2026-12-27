#!/bin/zsh
# Tests the in-app updater end to end on this Mac: an older Vela finds a
# newer one in a local update feed, downloads it, checks its signature,
# installs it and relaunches, the way users get updates, with everything
# local. It never touches your Vela or Vela Dev (the test app has its own
# bundle id, container and settings), velairc.app, GitHub or 1Password:
# every test app's feed is http://localhost:<port>/appcast.xml, and the
# script checks that before it serves anything.
#
#   scripts/test-update.sh                       # stable to stable: opens the old app (ask first: it takes the focus)
#   scripts/test-update.sh --scenario beta       # another scenario (below)
#   scripts/test-update.sh --prepare             # everything short of opening an app, for every scenario; safe any time
#   scripts/test-update.sh --clean               # delete the test apps, their data and the test key
#
# Scenarios (docs/RELEASING.md, "Testing an update"): which app is installed,
# what the feed has, newest first, and what it must update to. Betas are in
# the beta channel, which the app gets only with Settings → Updates → Get
# Updates set to Beta (updates.channel).
#   stable           1.0.0 (1), on Stable. Feed: 100.0.0 Beta 1 (100),
#                    99.0.0 (99). Updates to 99.0.0, never to the beta.
#   stable-to-beta   1.0.0 (1). Feed: 100.0.0 Beta 1 (100). On Stable it's
#                    offered nothing; after you choose Beta, it updates to
#                    100.0.0 Beta 1.
#   beta             100.0.0 Beta 1 (100), on Beta. Feed: 100.0.0 Beta 2
#                    (101), Beta 1, 99.0.0. Updates to 100.0.0 Beta 2.
#   beta-to-stable   100.0.0 Beta 2 (101). Feed: 101.0.0 Beta 1 (103, never
#                    downloadable), 100.0.0 (102), the betas, 99.0.0. After
#                    you choose Stable, it updates to 100.0.0, the stable
#                    release that passes it, not to the newer beta. Before
#                    100.0.0 is out, Stable offers it nothing: it stays on
#                    the beta.
#
# What it does (docs/RELEASING.md, "Testing an update"):
#   1. Makes a throwaway EdDSA key for this test only, in build/update-test.
#   2. Builds Release as "Vela Update Test" (bundle id
#      io.github.r3volution11.Vela.updatetest), once per version above:
#      1.0.0 (1), 99.0.0 (99), 100.0.0 Beta 1 (100) and Beta 2 (101) (their
#      VELA_VERSION_LABEL is "Beta 1", "Beta 2"), and 100.0.0 (102). Each
#      has Vela/Info.plist's update settings, with the test key's public
#      half and a feed on http://localhost:<port>/appcast.xml instead.
#   3. Puts each update in a Vela.dmg made by scripts/make-dmg.sh, as
#      releases are, signs it with Sparkle's sign_update, checks the
#      signature with sign_update --verify and against the old app's public
#      key, and writes each scenario's feed with website/scripts/appcast.mjs
#      (betas with --channel beta), release notes from RELEASE-NOTES.md included.
#      For each scenario it checks which item Sparkle would offer the
#      installed app on Stable and on Beta (appcast.mjs offer).
#   4. Serves the scenario's feed and the DMGs on localhost:<port>, and
#      checks that both download.
#   5. Without --prepare: installs the scenario's app in build/update-test,
#      with a fresh container (so it starts on its default channel), and
#      opens it. It says what to do (such as setting Get Updates to Beta and
#      choosing Check for Updates), then waits until the app there is the
#      expected version, running and correctly signed, having downloaded
#      only that DMG.
#
# Options:
#   --scenario <name>  stable (the default), stable-to-beta, beta or
#                      beta-to-stable: the one to serve and run.
#   --port <port>      The local server's port (default: 8723).
#   --no-build         Reuse the apps from the last run.
#
# Needs Xcode, Python 3.10 or later (for scripts/make-dmg.sh and the local
# server) and Node.js (for the feeds).
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."
source scripts/lib/release-checks.zsh
source scripts/lib/sparkle.zsh

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

mode=full
port=8723
build=1
scenario=stable
while (( $# )); do
  case "$1" in
    --prepare) mode=prepare; shift ;;
    --clean) mode=clean; shift ;;
    --no-build) build=0; shift ;;
    --scenario)
      [[ $# -ge 2 && "$2" == (stable|stable-to-beta|beta|beta-to-stable) ]] \
        || { print -u2 -r -- "--scenario needs stable, stable-to-beta, beta or beta-to-stable."; exit 2; }
      scenario=$2; shift 2 ;;
    --port)
      [[ $# -ge 2 && "$2" == <1024-65535> ]] || { print -u2 "--port needs a port number (1024–65535)."; exit 2; }
      port=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
  esac
done

bundle_id=io.github.r3volution11.Vela.updatetest
display_name="Vela Update Test"
work=build/update-test
derived="$work/DerivedData"
site="$work/site"
feeds="$work/feeds"
apps="$work/apps"
old_app="$work/$display_name.app"
key_file="$work/test-key"
feed="$site/appcast.xml"
feed_url="http://localhost:$port/appcast.xml"
container="$HOME/Library/Containers/$bundle_id"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# The test's versions: build → version, and the beta number of each beta.
typeset -A versions=(1 1.0.0 99 99.0.0 100 100.0.0 101 100.0.0 102 100.0.0 103 101.0.0)
typeset -A beta_numbers=(100 1 101 2 103 1)
built_builds=(1 99 100 101 102)
update_builds=(99 100 101 102)
# Each scenario: the installed build, the feed's builds (oldest first), what
# to do, and the build it must update to. 103 is never built: if it's
# offered, its download fails, and the test with it.
typeset -A installed=(stable 1 stable-to-beta 1 beta 100 beta-to-stable 101)
typeset -A feed_builds=(
  stable "99 100"
  stable-to-beta "100"
  beta "99 100 101"
  beta-to-stable "99 100 101 102 103"
)
typeset -A expected=(stable 99 stable-to-beta 100 beta 101 beta-to-stable 102)
scenarios=(stable stable-to-beta beta beta-to-stable)

# shown <build>: how that build's version reads ("100.0.0 Beta 2").
shown() {
  print -r -- "$versions[$1]${beta_numbers[$1]:+ Beta $beta_numbers[$1]}"
}

if [[ $mode == clean ]]; then
  pkill -f "$PWD/$old_app/Contents/MacOS/" 2>/dev/null || true
  for app in "$old_app" "$apps"/*/"$display_name.app"(N); do
    [[ -d "$app" ]] && "$lsregister" -u "$app" 2>/dev/null || true
  done
  rm -rf "$work"
  # The test app's own sandbox container: its settings and Sparkle's state.
  # Only this test makes that bundle id, so nothing else lives there.
  [[ -d "$container" ]] && rm -rf "$container"
  print "Deleted $work and $container."
  exit 0
fi

results="$work/results"
mkdir -p "$work" "$site" "$feeds" "$apps"
: > "$results"
RELEASE_CHECKS_RESULTS="$results"
server_pid=""
cleanup() {
  [[ -n $server_pid ]] && kill "$server_pid" 2>/dev/null || true
}
trap cleanup EXIT
finish() {
  print_check_summary "$results"
  print
  if (( release_checks_failed )); then
    print -P "%F{red}✗ The update test failed: $release_checks_failed check(s).%f"
    exit 1
  fi
  print -P "%F{green}✓ $1%f"
  exit 0
}

# ---------------------------------------------------------------- key
check_section "Test key"
if [[ ! -s "$key_file" ]]; then
  # A throwaway key that signs nothing but this test's DMGs. It's in a file
  # (in build/, ignored by git) only because it's worthless.
  keys=$(swift "$sparkle_ed25519" generate)
  print -r -- "${keys%%$'\n'*}" > "$key_file"
  chmod 600 "$key_file"
fi
test_public_key=$(swift "$sparkle_ed25519" public < "$key_file")
check_pass "Throwaway key" "public key ${test_public_key[1,8]}… (in $key_file)"

# ---------------------------------------------------------------- builds
# build_test_app <build>: builds that version into $apps/<build>.
build_test_app() {
  local build_number=$1 version=$versions[$1] label=""
  local plist="$work/Info-$1.plist" log="$work/build-$1.log" destination="$apps/$1/$display_name.app"
  [[ -n ${beta_numbers[$1]:-} ]] && label="Beta $beta_numbers[$1]"
  # Vela/Info.plist's update settings with the test key and the local feed.
  cp "$sparkle_info_plist" "$plist"
  /usr/libexec/PlistBuddy -c "Set :SUFeedURL $feed_url" -c "Set :SUPublicEDKey $test_public_key" "$plist"
  # Plain http to localhost is fine for a local test (App Transport
  # Security): Vela/Info.plist already allows it (NSAllowsLocalNetworking,
  # for AI servers such as Ollama), so the copy needs nothing more.
  /usr/libexec/PlistBuddy -c "Print :NSAppTransportSecurity:NSAllowsLocalNetworking" "$plist" >/dev/null 2>&1 \
    || /usr/libexec/PlistBuddy -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$plist"
  print "    Building $display_name $(shown $1) ($build_number)…"
  if ! xcodebuild build \
      -project Vela.xcodeproj -scheme Vela -configuration Release \
      -destination 'platform=macOS' -derivedDataPath "$derived" \
      ONLY_ACTIVE_ARCH=YES \
      PRODUCT_BUNDLE_IDENTIFIER=$bundle_id \
      INFOPLIST_KEY_CFBundleDisplayName="$display_name" \
      INFOPLIST_FILE="${plist:A}" \
      MARKETING_VERSION=$version CURRENT_PROJECT_VERSION=$build_number \
      VELA_VERSION_LABEL="$label" \
      -quiet > "$log" 2>&1; then
    grep -E ': error: ' "$log" | sort -u | head -n 20 >&2 || tail -n 20 "$log" >&2
    return 1
  fi
  rm -rf "$destination"
  mkdir -p "${destination:h}"
  ditto "$derived/Build/Products/Release/Vela.app" "$destination"
}

check_section "Builds"
if (( build )); then
  pkill -f "$PWD/$old_app/Contents/MacOS/" 2>/dev/null || true
  for build_number in $built_builds; do
    build_test_app $build_number || { check_fail "$(shown $build_number) ($build_number)" "the build failed" "See $work/build-$build_number.log."; finish; }
  done
fi
for build_number in $built_builds; do
  app="$apps/$build_number/$display_name.app"
  info="$app/Contents/Info.plist"
  label="$(shown $build_number) ($build_number)"
  found="$(plutil -extract CFBundleShortVersionString raw -o - "$info" 2>/dev/null || true) ($(plutil -extract CFBundleVersion raw -o - "$info" 2>/dev/null || true))"
  found_label=$(plutil -extract VelaVersionLabel raw -o - "$info" 2>/dev/null || true)
  expected_label=""
  [[ -n ${beta_numbers[$build_number]:-} ]] && expected_label="Beta $beta_numbers[$build_number]"
  if [[ ! -d "$app" ]]; then
    check_fail "$label" "$app is missing" "Run without --no-build."
  elif [[ "$found" != "$versions[$build_number] ($build_number)" ]]; then
    check_fail "$label" "it's $found" "Run without --no-build."
  elif [[ $(sparkle_public_key "$info") != "$test_public_key" || $(plutil -extract SUFeedURL raw -o - "$info") != "$feed_url" ]]; then
    check_fail "$label" "its feed or key isn't this test's (another --port, or a new key)" "Run without --no-build."
  elif [[ "$found_label" != "$expected_label" ]]; then
    check_fail "$label" "its VelaVersionLabel is \"$found_label\", expected \"$expected_label\"" \
      "Vela/Info.plist needs VelaVersionLabel = \$(VELA_VERSION_LABEL), the app's version label (docs/RELEASING.md, \"Beta Releases\")."
  elif ! output=$(codesign --verify --deep --strict "$app" 2>&1); then
    check_fail "$label" "codesign --verify --deep --strict: ${output//$'\n'/ }" "Build it again."
  else
    check_pass "$label" "feed $feed_url, ${expected_label:-no label}, signature verifies"
  fi
done
if (( release_checks_failed )); then
  finish
fi

# ---------------------------------------------------------------- the updates
check_section "Updates"
sparkle_tools=$(sparkle_bin "$derived") || { check_fail "Sparkle's tools" "sign_update isn't in $derived" "Run without --no-build."; finish; }
old_key=$(sparkle_public_key "$apps/1/$display_name.app/Contents/Info.plist")
typeset -A signatures lengths
print "    Making the updates' disk images…"
for build_number in $update_builds; do
  dmg="$site/$build_number/Vela.dmg"
  mkdir -p "${dmg:h}"
  if ! output=$(scripts/make-dmg.sh "$apps/$build_number/$display_name.app" "$dmg" "Vela Update Test $build_number" 2>&1); then
    check_fail "Disk image $build_number" "scripts/make-dmg.sh failed: ${output//$'\n'/ }" "Run scripts/make-dmg.sh --prepare, then try again."
    finish
  fi
  signature=$("$sparkle_tools/sign_update" --ed-key-file - -p "$dmg" < "$key_file" 2>/dev/null || true)
  if [[ "$signature" =~ '^[A-Za-z0-9+/]{86}==$' ]] \
      && "$sparkle_tools/sign_update" --ed-key-file - --verify "$dmg" "$signature" < "$key_file" >/dev/null 2>&1 \
      && sparkle_verify_signature "$dmg" "$signature" "$old_key"; then
    signatures[$build_number]=$signature
    lengths[$build_number]=$(stat -f %z "$dmg")
  else
    check_fail "Signature $build_number" "sign_update couldn't sign it, or the signature doesn't verify" "Delete $key_file and run again."
    finish
  fi
done
check_pass "Disk images" "${(j:, :)${(@)update_builds/%//Vela.dmg}}, made by scripts/make-dmg.sh"
check_pass "Signatures" "sign_update signed each; sign_update --verify and the old app's public key accept them"
# A changed byte must fail.
tampered="$work/tampered.dmg"
cp "$site/99/Vela.dmg" "$tampered"
printf 'x' | dd of="$tampered" bs=1 seek=4096 conv=notrunc 2>/dev/null
if sparkle_verify_signature "$tampered" "$signatures[99]" "$test_public_key"; then
  check_fail "Tampered update" "a changed DMG still verifies" "Something is wrong with signature checking; don't release."
else
  check_pass "Tampered update" "a DMG with one byte changed is refused"
fi
rm -f "$tampered"

# ---------------------------------------------------------------- the feeds
# Each scenario's feed, and the item Sparkle would offer its installed app on
# each channel: what the scenario expects on its channel, and on the other
# one what shows the channel matters.
check_section "Feeds"
notes="$work/notes.md"
# The first section of the release notes with entries (Unreleased, while
# there's one), as releases' feed items have.
awk '/^## / { if (entries) exit; inside = 1; next } inside { print; if (NF) entries++ }' RELEASE-NOTES.md > "$notes"
grep -q '[^[:space:]]' "$notes" || print -r -- "- A test update." > "$notes"
minimum_system=$(plutil -extract LSMinimumSystemVersion raw -o - "$apps/99/$display_name.app/Contents/Info.plist")
# write_feed <file> <builds, oldest first…>
write_feed() {
  local file=$1 build_number
  shift
  node website/scripts/appcast.mjs empty "$file"
  for build_number in "$@"; do
    local -a options=(--version "$versions[$build_number]" --build "$build_number" --minimum-system "$minimum_system"
      --notes-file "$notes" --url "http://localhost:$port/$build_number/Vela.dmg")
    [[ -n ${beta_numbers[$build_number]:-} ]] && options+=(--channel beta --number "$beta_numbers[$build_number]")
    # 103 is never built: its download is missing, so offering it fails.
    options+=(--length "${lengths[$build_number]:-1}" --signature "${signatures[$build_number]:-$signatures[102]}")
    node website/scripts/appcast.mjs add "$file" "${options[@]}" >/dev/null || return 1
  done
  node website/scripts/appcast.mjs check "$file" --local >/dev/null 2>&1 \
    && { ! command -v xmllint >/dev/null || xmllint --noout "$file"; }
}
# offer <feed> <installed build> [beta]: what Sparkle would offer, or "nothing".
offer() {
  local -a channel=()
  [[ ${3:-} == beta ]] && channel=(--channel beta)
  node website/scripts/appcast.mjs offer "$1" --build "$2" "${channel[@]}" 2>/dev/null || print nothing
}
# check_offer <scenario> <feed> <installed> <stable|beta> <expected build, or none>
check_offer() {
  local name=$1 file=$2 from=$3 on=$4 want=$5 got wanted
  got=$(offer "$file" "$from" "$on")
  wanted="nothing"
  [[ $want != none ]] && wanted="$(shown $want) ($want)"
  if [[ "$got" == "$wanted" ]]; then
    check_pass "$name, on ${(C)on}" "$(shown $from) ($from) is offered $got"
  else
    check_fail "$name, on ${(C)on}" "$(shown $from) ($from) would be offered $got, expected $wanted" \
      "Check the feed ($file) and appcast.mjs's channel rules (offeredItem)."
  fi
}
for name in $scenarios; do
  file="$feeds/$name.xml"
  if ! write_feed "$file" ${=feed_builds[$name]}; then
    check_fail "Feed $name" "appcast.mjs couldn't write it" "Run node website/scripts/appcast.mjs add on $file to see why."
    finish
  fi
done
check_pass "Feeds" "${(j:, :)scenarios}: valid, betas in the beta channel"
check_offer stable "$feeds/stable.xml" 1 stable 99
check_offer stable "$feeds/stable.xml" 1 beta 100
check_offer stable-to-beta "$feeds/stable-to-beta.xml" 1 stable none
check_offer stable-to-beta "$feeds/stable-to-beta.xml" 1 beta 100
check_offer beta "$feeds/beta.xml" 100 beta 101
check_offer beta "$feeds/beta.xml" 100 stable none
check_offer beta-to-stable "$feeds/beta-to-stable.xml" 101 stable 102
check_offer beta-to-stable "$feeds/beta-to-stable.xml" 101 beta 103
# Before a stable release passes the beta, Stable offers it nothing.
write_feed "$feeds/beta-to-stable-before.xml" 99 100 101
check_offer "beta-to-stable, before 100.0.0" "$feeds/beta-to-stable-before.xml" 101 stable none
if (( release_checks_failed )); then
  finish
fi

# ---------------------------------------------------------------- serving
check_section "Local server ($scenario)"
cp "$feeds/$scenario.xml" "$feed"
if curl -s -o /dev/null "http://localhost:$port/" 2>/dev/null; then
  check_fail "Server" "something already answers on port $port" "Stop it, or pass --port <another port>."
  finish
fi
python3 -I -m http.server "$port" --bind 127.0.0.1 --directory "$site" > "$work/server.log" 2>&1 &
server_pid=$!
for attempt in {1..50}; do
  curl -s -o /dev/null "$feed_url" 2>/dev/null && break
  sleep 0.1
done
want=$expected[$scenario]
served_feed=$(curl -fsS "$feed_url" 2>/dev/null || true)
served_sha=$(curl -fsS "http://localhost:$port/$want/Vela.dmg" 2>/dev/null | shasum -a 256 | cut -d ' ' -f 1)
if [[ $served_feed == *"<sparkle:version>$want</sparkle:version>"* && $served_sha == $(shasum -a 256 "$site/$want/Vela.dmg" | cut -d ' ' -f 1) ]]; then
  check_pass "Server" "$feed_url ($scenario) and $want/Vela.dmg download, intact"
else
  check_fail "Server" "the feed or the DMG didn't download intact" "See $work/server.log."
  finish
fi

if [[ $mode == prepare ]]; then
  finish "Ready: run scripts/test-update.sh --scenario <name> (without --prepare) to update the installed app for real."
fi

# ---------------------------------------------------------------- the real thing
check_section "Updating ($scenario)"
from=$installed[$scenario]
pkill -f "$PWD/$old_app/Contents/MacOS/" 2>/dev/null || true
# A fresh container, so the app starts on its default channel with no
# skipped versions: only this test makes that bundle id.
[[ -d "$container" ]] && rm -rf "$container"
rm -rf "$old_app"
ditto "$apps/$from/$display_name.app" "$old_app"
print
print -P "    %BOpening $display_name $(shown $from).%b"
case $scenario in
  stable)
    print -r -- "    Leave Get Updates on Stable. When Sparkle offers $(shown $want), choose Install Update."
    print -r -- "    (It must never offer $(shown 100): that's a beta.)" ;;
  stable-to-beta)
    print -r -- "    On Stable it's offered nothing. Open Settings → Updates, set Get Updates to Beta,"
    print -r -- "    then choose Check for Updates. When Sparkle offers $(shown $want), choose Install Update." ;;
  beta)
    print -r -- "    Open Settings → Updates and make sure Get Updates is Beta, then choose Check for Updates."
    print -r -- "    When Sparkle offers $(shown $want), choose Install Update." ;;
  beta-to-stable)
    print -r -- "    Open Settings → Updates, set Get Updates to Stable, then choose Check for Updates."
    print -r -- "    When Sparkle offers $(shown $want), choose Install Update. (If it offers $(shown 103) first,"
    print -r -- "    while it's still on Beta, choose Remind Me Later: that one can't download.)" ;;
esac
print -r -- "    It quits, installs $(shown $want) and opens again. Waiting up to 10 minutes; Ctrl-C stops the test."
print
feed_requests() { grep -c 'GET /appcast.xml' "$work/server.log" 2>/dev/null || print 0; }
requests_before=$(feed_requests)
open "$old_app"
# Sparkle may leave an app's very first launch alone; if the stable app
# hasn't asked for the feed after 30 seconds, ask for the check by hand.
asked=0
updated=0
for attempt in {1..300}; do
  if [[ $scenario == stable ]] && (( ! asked && attempt == 15 )) && (( $(feed_requests) == requests_before )); then
    asked=1
    print -P "    %F{yellow}It hasn't checked by itself.%f Choose $display_name → Check for Updates… now."
  fi
  now_build=$(plutil -extract CFBundleVersion raw -o - "$old_app/Contents/Info.plist" 2>/dev/null || true)
  if [[ $now_build != "$from" ]] && pgrep -f "$PWD/$old_app/Contents/MacOS/" >/dev/null; then
    updated=1
    break
  fi
  sleep 2
done
now_build=$(plutil -extract CFBundleVersion raw -o - "$old_app/Contents/Info.plist" 2>/dev/null || true)
if (( ! updated )); then
  check_fail "Update installed" "$old_app is still $(shown $from) ($from) after 10 minutes" \
    "See Console.app (filter: Sparkle, or the process Vela) and $work/server.log for what the app asked for."
  finish
elif [[ $now_build != "$want" ]]; then
  check_fail "Update installed" "it updated to ${versions[$now_build]:-?} ($now_build), not $(shown $want) ($want)" \
    "The channel didn't filter the feed as it should: check allowedChannels(for:) and updates.channel (docs/RELEASING.md, \"Beta Releases\")."
  finish
fi
check_pass "Update installed" "$old_app is $(shown $want) ($want) and running again"
if output=$(codesign --verify --deep --strict "$old_app" 2>&1); then
  check_pass "Installed signature" "codesign --verify --deep --strict passes"
else
  check_fail "Installed signature" "${output//$'\n'/ }" "Sparkle installed a damaged app; see Console.app."
fi
downloads=(${(f)"$(grep -oE 'GET /[0-9]+/Vela\.dmg' "$work/server.log" | sort -u | sed -E 's|GET /([0-9]+)/.*|\1|' || true)"})
if [[ "${downloads[*]}" == "$want" ]]; then
  check_pass "Download" "the app downloaded $want/Vela.dmg from the local feed, and nothing else"
else
  check_fail "Download" "the app downloaded ${downloads[*]:-nothing}, expected only $want" "See $work/server.log."
fi
print
print -r -- "    Quit $display_name, then delete the test apps and their data: scripts/test-update.sh --clean"
finish "The update test passed ($scenario): $display_name went from $(shown $from) to $(shown $want)."
