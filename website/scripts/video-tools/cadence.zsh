#!/bin/zsh
# How smoothly a screen recording moves: the gate videos.sh and
# videos-mac.sh put every take through, so a choppy recording can't
# quietly become a clip.
#
#   website/scripts/video-tools/cadence.zsh [options] <recording>
#
#   --max-hitched <percent>  fail when more steady motion than this hitched (15)
#   --max-late <percent>     fail when more moving gaps than this were late (60)
#   --from <s> --to <s>      measure only that part, in seconds
#   --report                 print the numbers and pass, whatever they are
#
# A recording (screencapture's, the Simulator's) has a frame only when the
# picture changed. The Simulator often writes two or three within a few
# milliseconds, one per layer it redrew, so frames under 6 ms apart count
# as one refresh. Where refreshes come less than 200 ms apart the picture
# is moving: a scroll, a drag, an animation, a GIF, the typing dots.
#
#   hitched  in steady motion (three refreshes on either side each under
#            25 ms apart), a gap of 25 ms or more: a 60 Hz tick missed in
#            the middle of a scroll or an animation, the judder people see
#   late     any moving gap of 25 ms or more. The picture's own rhythm
#            makes plenty of these (a GIF that plays at 30 fps, the typing
#            dots resting between pulses, a drag held still), so this one
#            is loose: it catches a recording at 30 fps all through
#   stalled  a moving gap of 55-200 ms, and "fresh", the share of 60 Hz
#            ticks that got a new picture: printed, not judged
#
# Calibrated on this Mac's takes: the Mac's recordings in the VM (smooth to
# the eye) hitch 7.6% and are 10-16% late; the iPad Simulator's Tiles takes
# hitch 1.5-7.3% and are 26-34% late, an idle iPad 43-51% (the GIF and the
# dots); a 30 fps clip is 100% late.
#
# Frames that differ from the one before by almost nothing (a repeat) don't
# count, so a constant-rate clip measures as its changes. Prints one line,
# "cadence <file>: …", and exits 1 when the recording is too choppy.
set -euo pipefail

max_hitched=15 max_late=60 from=0 to=1e9 report=0
while (( $# )); do
  case $1 in
    --max-hitched) max_hitched=$2; shift 2 ;;
    --max-late) max_late=$2; shift 2 ;;
    --from) from=$2; shift 2 ;;
    --to) to=$2; shift 2 ;;
    --report) report=1; shift ;;
    -*) echo "cadence: no option $1" >&2; exit 2 ;;
    *) break ;;
  esac
done
(( $# == 1 )) || { echo "usage: cadence.zsh [options] <recording>" >&2; exit 2 }
video=$1
[[ -s $video ]] || { echo "cadence: no video at $video" >&2; exit 2 }

# Each frame's time and how much it differs from the one before: the mean
# of their difference, 0-255, small and gray.
stats=$(mktemp -t vela-cadence)
trap 'rm -f "$stats"' EXIT
ffmpeg -nostdin -loglevel fatal -i "$video" -an -fps_mode passthrough \
  -vf "scale=320:-2,format=gray,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=$stats" \
  -f null - || { echo "cadence: couldn't read $video" >&2; exit 2 }

awk -v name="${video:t}" -v from="$from" -v to="$to" -v report="$report" \
    -v max_hitched="$max_hitched" -v max_late="$max_late" '
  /pts_time:/ { for (i = 1; i <= NF; i++) if ($i ~ /^pts_time:/) { split($i, kv, ":"); t = kv[2] + 0 } }
  /YAVG=/ {
    split($0, kv, "="); d = kv[2] + 0
    if (d < 0.0002 || t < from || t > to) next      # a repeat, or outside the part asked for
    if (n && (t - ref[n]) * 1000 < 6) ref[n] = t    # the same refresh
    else ref[++n] = t
  }
  END {
    for (i = 2; i <= n; i++) gap[i] = (ref[i] - ref[i - 1]) * 1000
    for (i = 2; i <= n; i++) {
      if (gap[i] >= 200) continue                     # holding still
      moving++; seconds += gap[i] / 1000
      ticks += (gap[i] < 25 ? 1 : int(gap[i] / 16.667 + 0.5))
      if (gap[i] >= 25) late++
      if (gap[i] >= 55) stalled++
      if (i < 5 || i > n - 3) continue
      steady_around = 1
      for (k = 1; k <= 3; k++) if (gap[i - k] >= 25 || gap[i + k] >= 25) steady_around = 0
      if (steady_around) { steady++; if (gap[i] >= 25) hitched++ }
    }
    if (moving < 30) {
      printf "cadence %s: too little motion to measure (%d changes)\n", name, moving
      exit 0
    }
    lp = 100 * late / moving; sp = 100 * stalled / moving; fp = 100 * moving / ticks
    hp = 0; hs = "none"
    if (steady >= 20) { hp = 100 * hitched / steady; hs = sprintf("%.1f%%", hp) }
    fail = !report && (hp > max_hitched || lp > max_late)
    printf "cadence %s: %.1f s moving, a new picture on %.0f%% of 60 Hz ticks; %s hitched in steady motion (max %s), %.1f%% late (max %s), %.1f%% stalled%s\n",
      name, seconds, fp, hs, max_hitched, lp, max_late, sp, (fail ? ": too choppy" : "")
    exit fail
  }
' "$stats"
