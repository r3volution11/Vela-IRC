#!/bin/zsh
# Measures how smoothly, and how cheaply, Vela scrolls a big channel on an
# iPhone or iPad, and compares the numbers with the committed baseline,
# benchmarks/scroll-baseline-ios.json. The Mac's is scripts/benchmark-scroll.sh.
#
#   scripts/benchmark-scroll-ios.sh --device Dradis                    # build, 3 runs, compare
#   scripts/benchmark-scroll-ios.sh --device Dradis --update-baseline  # the same, then record the medians
#   scripts/benchmark-scroll-ios.sh --sim "iPhone 17" --runs 1         # the Simulator: checks that it works
#   scripts/benchmark-scroll-ios.sh --device Dradis -- --bench-scenarios sweep --preset classic
#
# It builds an optimized Release copy of Vela for iPhone and iPad with a
# bundle ID of its own (Vela Dev's, ending .bench instead of .dev, named
# "Vela Bench"), so it never touches Vela or Vela Dev: it has its own
# container, settings and Keychain, runs in demo mode, and gets every link
# preview and picture from local stand-ins, never the network. It's removed
# from the device or Simulator when the script ends.
#
# On a device: it needs to be unlocked, and stays in front for the runs,
# about 100 seconds each (Vela Bench scrolls a 2,000-line channel by itself,
# writes its numbers and quits). Leave it alone meanwhile, on its charger,
# with Low Power Mode off. The first build for a device registers the
# .bench bundle ID with your development team (as Xcode does for any app).
#
# The Simulator runs on this Mac's processor, so its numbers say nothing
# about an iPhone; use it to check that the benchmark works.
#
# Runs are at 60 Hz, the rate an iPhone app's frames come at unless it asks
# for more, and the rate of the slowest iPhones Vela supports (iPhone 11
# and SE, A13). A13 runs single-threaded code roughly 1.7 times slower than
# an iPhone 15 Pro's A17 Pro, so on a 15 Pro, a frame's CPU time in the
# sweep scenario should stay well under 10 ms of the 16.7 ms a frame has.
# See ScrollBenchmark.swift and ScrollBenchmarkTouch.swift for the
# scenarios and what each number means.
#
# Options:
#   --device <name>     A paired iPhone or iPad (`xcrun devicectl list devices`).
#   --sim <name>        A Simulator device (the default: iPhone 17).
#   --runs <n>          Runs (default 3). Medians are reported, with the
#                       spread between runs.
#   --update-baseline   Record the medians in benchmarks/scroll-baseline-ios.json.
#   --check             Exit 1 when a number is over budget (BUDGETS in
#                       scripts/lib/benchmark-scroll.py), 3 when there's no
#                       baseline from this kind of device to compare with.
#   --baseline <file>   Compare with this file instead.
#   --no-build          Use the copy built last time.
#   --keep              Leave Vela Bench installed afterward.
#   --out <dir>         Where the runs go (default: build/benchmark-ios/results/<date-time>).
#   -- <arguments>      Passed to the app, e.g. --bench-scenarios slow,sweep,
#                       --bench-mix text, --preset classic, --set chat.showAvatars=true.
#
# Exits 0 when the runs worked (and, with --check, everything is within
# budget), 1 when a run failed or a number is over budget, 2 for an unknown
# option, and 3 (with --check) when there's nothing to compare with.
set -euo pipefail
script="${0:A}"
cd "${0:A:h}/.."

runs=3
device=""
simulator="iPhone 17"
update_baseline=0
check=0
build=1
keep=0
baseline=benchmarks/scroll-baseline-ios.json
out=""
app_args=()

usage() { sed -n '2,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

while (( $# )); do
  case "$1" in
    --device)
      [[ $# -ge 2 ]] || { print -u2 "--device needs a name"; exit 2; }
      device=$2; shift 2 ;;
    --sim)
      [[ $# -ge 2 ]] || { print -u2 "--sim needs a name"; exit 2; }
      simulator=$2; shift 2 ;;
    --runs)
      [[ $# -ge 2 && "$2" == <1-> ]] || { print -u2 "--runs needs a number"; exit 2; }
      runs=$2; shift 2 ;;
    --update-baseline) update_baseline=1; shift ;;
    --check) check=1; shift ;;
    --baseline)
      [[ $# -ge 2 ]] || { print -u2 "--baseline needs a file"; exit 2; }
      baseline=$2; shift 2 ;;
    --no-build) build=0; shift ;;
    --keep) keep=1; shift ;;
    --out)
      [[ $# -ge 2 ]] || { print -u2 "--out needs a folder"; exit 2; }
      out=${2:A}; shift 2 ;;
    --) shift; app_args=("$@"); break ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 -r -- "Unknown option: $1 (see --help)"; exit 2 ;;
  esac
done
command -v python3 >/dev/null || { print -u2 "python3 is needed (it comes with Xcode's command line tools)."; exit 1; }
if [[ -z "$device" ]] && (( update_baseline )); then
  print -u2 "The baseline is a device's: --update-baseline needs --device (the Simulator's numbers are this Mac's)."
  exit 2
fi

step() { print -P "%F{magenta}==>%f %B$1%b"; }

# Vela Dev's bundle ID (yours, with a Local.xcconfig), ending .bench.
dev_id=$(xcodebuild -project Vela.xcodeproj -target Vela-iOS -configuration Debug -showBuildSettings 2>/dev/null \
  | awk -F' = ' '/ PRODUCT_BUNDLE_IDENTIFIER = / { print $2; exit }')
[[ -n "$dev_id" ]] || { print -u2 "Couldn't read Vela Dev's bundle ID from the project."; exit 1; }
bundle_id="${dev_id%.dev}.bench"

derived="$PWD/build/benchmark-ios/DerivedData"
mkdir -p build/benchmark-ios
out=${out:-$PWD/build/benchmark-ios/results/$(date +%Y%m%d-%H%M%S)}
mkdir -p "$out/runs"

if [[ -n "$device" ]]; then
  products="$derived/Build/Products/Release-iphoneos"
  destination="generic/platform=iOS"
  where="$device"
else
  products="$derived/Build/Products/Release-iphonesimulator"
  destination="generic/platform=iOS Simulator"
  udid=$(xcrun simctl list devices available -j | python3 -I -c '
import json, sys
name = sys.argv[1]
runtimes = json.load(sys.stdin)["devices"]
def version(runtime):
    tail = runtime.rsplit(".", 1)[-1]
    return [int(p) for p in tail.split("-")[1:] if p.isdigit()]
best = None
for runtime, devices in runtimes.items():
    if ".SimRuntime.iOS-" not in runtime:
        continue
    for d in devices:
        if d["name"] == name and (best is None or version(runtime) > version(best[0])):
            best = (runtime, d["udid"])
print(best[1] if best else "")
' "$simulator")
  [[ -n "$udid" ]] || { print -u2 "No Simulator device named \"$simulator\". \`xcrun simctl list devices available\` lists them."; exit 1; }
  where="the $simulator Simulator"
fi
app="$products/Vela.app"

cleanup() {
  (( keep )) && return
  if [[ -n "$device" ]]; then
    xcrun devicectl device uninstall app --device "$device" "$bundle_id" >/dev/null 2>&1 || true
  else
    xcrun simctl uninstall "$udid" "$bundle_id" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

if (( build )); then
  step "Building Vela Bench (Release) for $where"
  signing=()
  [[ -n "$device" ]] && signing=(-allowProvisioningUpdates CODE_SIGN_STYLE=Automatic)
  if ! xcodebuild \
      -project Vela.xcodeproj \
      -scheme Vela-iOS \
      -configuration Release \
      -destination "$destination" \
      -derivedDataPath "$derived" \
      "${signing[@]}" \
      PRODUCT_BUNDLE_IDENTIFIER=$bundle_id \
      INFOPLIST_KEY_CFBundleDisplayName="Vela Bench" \
      -quiet build > build/benchmark-ios/build.log 2>&1; then
    grep -E ': error: ' build/benchmark-ios/build.log | sort -u | head -n 20 >&2 || tail -n 20 build/benchmark-ios/build.log >&2
    print -u2 "The build failed; see build/benchmark-ios/build.log."
    exit 1
  fi
fi
[[ -d "$app" ]] || { print -u2 "No benchmark build in $app; run without --no-build."; exit 1; }
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist") == $bundle_id ]] \
  || { print -u2 "$app isn't the benchmark build ($bundle_id); run without --no-build."; exit 1; }

step "Installing Vela Bench on $where"
if [[ -n "$device" ]]; then
  xcrun devicectl device install app --device "$device" "$app" >/dev/null
else
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl install "$udid" "$app"
fi

step "Running $runs runs, about $(( (runs * 105 + 59) / 60 )) minutes"
[[ -n "$device" ]] && print "    Keep $device unlocked and leave it alone until they're done."
failed=0
for (( i = 1; i <= runs; i++ )); do
  name="normal-$i"
  file="scroll-benchmark-$name.json"
  command=(--demo --scroll-benchmark --bench-output "$file" --bench-label normal "${app_args[@]}")
  print "    $name"
  # --console waits for the run to end and passes on what it prints.
  if [[ -n "$device" ]]; then
    xcrun devicectl device process launch --device "$device" --terminate-existing --console "$bundle_id" "${command[@]}" \
      > "$out/runs/$name.txt" 2> "$out/runs/$name.log" || true
    xcrun devicectl device copy from --device "$device" --domain-type appDataContainer --domain-identifier "$bundle_id" \
      --source "Documents/ScrollBenchmark/$file" --destination "$out/runs/$name.json" >/dev/null 2>>"$out/runs/$name.log" || true
  else
    xcrun simctl launch --console --terminate-running-process "$udid" "$bundle_id" "${command[@]}" \
      > "$out/runs/$name.txt" 2> "$out/runs/$name.log" || true
    container=$(xcrun simctl get_app_container "$udid" "$bundle_id" data 2>/dev/null || true)
    [[ -n "$container" && -f "$container/Documents/ScrollBenchmark/$file" ]] \
      && cp "$container/Documents/ScrollBenchmark/$file" "$out/runs/$name.json"
  fi
  if [[ -f "$out/runs/$name.json" ]]; then
    if grep -q '"error"' "$out/runs/$name.json"; then
      failed=$(( failed + 1 ))
      print -u2 "    $name failed: $(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("error"))' "$out/runs/$name.json")"
    else
      sed -n '/^Vela scroll benchmark/,$p' "$out/runs/$name.txt" | sed -n '2,$p' | grep -v -e '^$' -e "^$bundle_id: " | sed 's/^/      /' || true
    fi
  else
    failed=$(( failed + 1 ))
    print -u2 "    $name wrote no results; see $out/runs/$name.log"
  fi
  sleep 3
done

results=("$out"/runs/*.json(N))
if (( ${#results} == 0 )); then
  print -u2 "No run finished."
  exit 1
fi
step "Summary"
python3 scripts/lib/benchmark-scroll.py summarize "$out/summary.json" "${results[@]}"
print "\nResults: ${out#$PWD/}"

exit_status=0
if [[ -z "$device" ]]; then
  print "\nThe Simulator's numbers are this Mac's, so they aren't compared with the baseline."
elif (( update_baseline )); then
  if (( failed )); then
    print -u2 "$failed run(s) failed, so the baseline wasn't updated."
    exit 1
  fi
  mkdir -p "${baseline:h}"
  commit=$(git rev-parse --short HEAD)
  [[ -n "$(git status --porcelain -- Packages Vela-iOS Vela.xcodeproj)" ]] && commit+=" with uncommitted changes"
  python3 scripts/lib/benchmark-scroll.py baseline "$out/summary.json" "$baseline" "$commit"
elif [[ -f "$baseline" ]]; then
  compare_args=()
  (( check )) && compare_args+=(--check)
  python3 scripts/lib/benchmark-scroll.py compare "$out/summary.json" "$baseline" "${compare_args[@]}" || exit_status=$?
else
  print "\nNo baseline yet ($baseline). Record one with --update-baseline."
  (( check )) && exit_status=3
fi
(( failed )) && exit_status=1
exit $exit_status
