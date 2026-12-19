#!/bin/zsh
# How smoothly a screen recording, or a clip made from one, moves: the
# gate videos.sh and videos-mac.sh put every take through, so a choppy
# recording can't quietly become a clip.
#
#   website/scripts/video-tools/cadence.zsh [options] <recording or clip>
#
#   --max-late <percent>     fail when more than this share of the motion's
#                            frames came a 60 Hz tick or more late (20)
#   --max-clumped <percent>  fail when more than this share came bunched,
#                            two within one tick (5)
#   --report                 print the numbers and pass, whatever they are
#
# It compares each frame with the one before (small and gray, as ffmpeg's
# difference of the two) and keeps the frames where the picture changed.
# Where changes follow one another less than 70 ms apart, the picture is
# moving: a scroll, a drag, the typing dots, an animation. Longer is the
# picture holding still, which is fine. In the moving stretches, a screen
# drawing at 60 Hz changes every 16.7 ms, so:
#
#   late     a change 25 ms or more after the one before: a tick or more
#            missed, and the motion stepped instead of gliding
#   clumped  a change under 8 ms after the one before: two inside one
#            tick, which a busy recorder bunches together, the time around
#            them uneven, and which a 60 fps clip can only show one of
#
# The Mac's recordings (screencapture in the VM) come at ticks of 16.7 ms,
# a tick missed here and there: 10-15% late and none clumped, which look
# smooth. A Simulator recording made while the Mac was busy had 17% late
# and 35% clumped, which looked choppy. A 60 fps clip of a good recording
# changes on (nearly) every frame while it moves.
#
# Prints one line, "cadence <file>: …", and exits 1 when it fails.
set -euo pipefail

max_late=20 max_clumped=5 report=0
while (( $# )); do
  case $1 in
    --max-late) max_late=$2; shift 2 ;;
    --max-clumped) max_clumped=$2; shift 2 ;;
    --report) report=1; shift ;;
    -*) echo "cadence: no option $1" >&2; exit 2 ;;
    *) break ;;
  esac
done
(( $# == 1 )) || { echo "usage: cadence.zsh [--max-late %] [--max-clumped %] [--report] <video>" >&2; exit 2 }
video=$1
[[ -s $video ]] || { echo "cadence: no video at $video" >&2; exit 2 }

# Each frame's time and how much it differs from the one before: the mean
# of the difference, 0-255, at 320 pixels wide. A frame the recorder or
# the encoder repeated differs by (almost) nothing.
stats=$(mktemp -t vela-cadence)
trap 'rm -f "$stats"' EXIT
ffmpeg -nostdin -loglevel fatal -i "$video" -an -fps_mode passthrough \
  -vf "scale=320:-2,format=gray,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=$stats" \
  -f null - || { echo "cadence: couldn't read $video" >&2; exit 2 }

awk -v name="${video:t}" -v max_late="$max_late" -v max_clumped="$max_clumped" -v report="$report" '
  /pts_time:/ { for (i = 1; i <= NF; i++) if ($i ~ /^pts_time:/) { split($i, kv, ":"); t = kv[2] + 0 } }
  /YAVG=/ {
    split($0, kv, "="); d = kv[2] + 0
    if (d < 0.0002) next                     # a repeat: nothing changed
    if (seen) {
      gap = (t - last) * 1000
      if (gap < 70) {
        n++; moving += gap
        if (gap >= 25) late++
        if (gap < 8) clumped++
      }
    }
    seen = 1; last = t
  }
  END {
    if (n < 30) {
      printf "cadence %s: too little motion to measure (%d changes)\n", name, n
      exit 0
    }
    lp = 100 * late / n; cp = 100 * clumped / n
    fail = !report && (lp > max_late || cp > max_clumped)
    printf "cadence %s: %.1f s moving, %.0f changes a second, %.1f%% late (max %s), %.1f%% clumped (max %s)%s\n",
      name, moving / 1000, n / (moving / 1000), lp, max_late, cp, max_clumped, fail ? ": too choppy" : ""
    exit fail
  }
' "$stats"
