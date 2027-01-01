#!/bin/zsh
# How smoothly a screen recording moves: the gate videos.sh and
# videos-mac.sh put every take through, so a choppy recording can't
# quietly become a clip.
#
#   website/scripts/video-tools/cadence.zsh [options] <recording>
#
#   --max-hitched <percent>  fail when more steady motion than this hitched (15)
#   --max-late <percent>     fail when more moving gaps than this were late (60)
#   --max-freezes <n>        fail when more freezes than this (0)
#   --from <s> --to <s>      measure only that part, in seconds
#   --held <file>            changes made on purpose after a still held on
#                            purpose: seconds into the recording, one a line
#                            (below)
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
#   freeze   a gap of 100-650 ms (six 60 Hz ticks or more) that ends in a
#            change bigger than a blinking cursor or the typing dots, more
#            than a second from either end: the app stopped drawing, and
#            then the picture jumps, so an animation is cut short or
#            something just appears. Demo mode's screens keep changing
#            while they're still (the moon phases GIF every 67 ms, unless
#            --demo-moon-today holds it, and the typing dots), so a gap
#            that long is a hang. Each is printed with its time. With the
#            Moon held, a shot that's still but for it is mostly late:
#            judge it by its freezes. A gap of 650 ms or more is a flow
#            pausing on a screen with nothing moving, and isn't judged.
#   held     with --held, a freeze that ends within 0.65 s after one of
#            the file's times (at most one freeze each): a still the
#            recording holds on purpose, ended by a change it made, like
#            the App Store previews' text-size steps. Printed, not counted;
#            any other freeze still counts
#   stalled  a moving gap of 55-200 ms, and "fresh", the share of 60 Hz
#            ticks that got a new picture: printed, not judged
#
# Calibrated on this Mac's takes: the Mac's recordings in the VM (smooth to
# the eye) hitch 7.6%, are 10-16% late and have no freezes; an idle iPad
# Simulator has none either. An iPad Tiles take Doug C. Hardester found
# choppy hitched only 2.2%, but froze 23 times for 115-533 ms, as the
# context menu opened, as the new tile came in and at each drop zone the
# drag crossed. A 30 fps clip is 100% late.
#
# Frames that differ from the one before by almost nothing (a repeat) don't
# count, so a constant-rate clip measures as its changes. Prints one line,
# "cadence <file>: …", and exits 1 when the recording is too choppy.
set -euo pipefail

max_hitched=15 max_late=60 max_freezes=0 from=0 to=1e9 report=0 held=""
while (( $# )); do
  case $1 in
    --max-hitched) max_hitched=$2; shift 2 ;;
    --max-late) max_late=$2; shift 2 ;;
    --max-freezes) max_freezes=$2; shift 2 ;;
    --from) from=$2; shift 2 ;;
    --to) to=$2; shift 2 ;;
    --report) report=1; shift ;;
    --held) held=$2; shift 2 ;;
    -*) echo "cadence: no option $1" >&2; exit 2 ;;
    *) break ;;
  esac
done
(( $# == 1 )) || { echo "usage: cadence.zsh [options] <recording>" >&2; exit 2 }
video=$1
[[ -s $video ]] || { echo "cadence: no video at $video" >&2; exit 2 }
[[ -z $held || -r $held ]] || { echo "cadence: no file at $held" >&2; exit 2 }

# Each frame's time and how much it differs from the one before: the mean
# of their difference, 0-255, small and gray.
stats=$(mktemp -t vela-cadence)
trap 'rm -f "$stats"' EXIT
# -fflags +igndts: on the frames' own times, as video-encode.zsh reads them.
ffmpeg -nostdin -loglevel fatal -fflags +igndts -i "$video" -an -fps_mode passthrough \
  -vf "scale=320:-2,format=gray,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=$stats" \
  -f null - || { echo "cadence: couldn't read $video" >&2; exit 2 }

awk -v name="${video:t}" -v from="$from" -v to="$to" -v report="$report" -v held_file="$held" \
    -v max_hitched="$max_hitched" -v max_late="$max_late" -v max_freezes="$max_freezes" '
  BEGIN { if (held_file != "") while ((getline line < held_file) > 0) if (line ~ /[0-9]/) asked[++steps] = line + 0 }
  /pts_time:/ { for (i = 1; i <= NF; i++) if ($i ~ /^pts_time:/) { split($i, kv, ":"); t = kv[2] + 0 } }
  /YAVG=/ {
    split($0, kv, "="); d = kv[2] + 0
    if (d < 0.0002 || t < from || t > to) next      # a repeat, or outside the part asked for
    if (n && (t - ref[n]) * 1000 < 6) { ref[n] = t; change[n] += d }   # the same refresh
    else { ref[++n] = t; change[n] = d }
  }
  END {
    for (i = 2; i <= n; i++) gap[i] = (ref[i] - ref[i - 1]) * 1000
    for (i = 2; i <= n; i++) {
      if (gap[i] >= 100 && gap[i] < 650 && change[i] >= 0.1 && ref[i - 1] >= ref[1] + 1 && ref[i] <= ref[n] - 1) {
        # Ended by a change the recording asked for (from a tenth of a
        # second before it, as its times and the frames line up): held.
        for (k = 1; k <= steps; k++)
          if (!used[k] && ref[i] >= asked[k] - 0.1 && ref[i] <= asked[k] + 0.65) break
        if (k <= steps) { used[k] = 1; kept[++holds] = sprintf("%.2f s (%d ms)", ref[i - 1], gap[i]) }
        else frozen[++freezes] = sprintf("%.2f s (%d ms)", ref[i - 1], gap[i])
      }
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
    fail = !report && (hp > max_hitched || lp > max_late || freezes > max_freezes)
    printf "cadence %s: %.1f s moving, a new picture on %.0f%% of 60 Hz ticks; %s hitched in steady motion (max %s), %.1f%% late (max %s), %d freezes (max %s)%s, %.1f%% stalled%s\n",
      name, seconds, fp, hs, max_hitched, lp, max_late, freezes + 0, max_freezes,
      (holds ? sprintf(" and %d stills held on purpose", holds) : ""), sp, (fail ? ": too choppy" : "")
    for (k = 1; k <= freezes; k++) printf "  froze at %s\n", frozen[k]
    for (k = 1; k <= holds; k++) printf "  held on purpose at %s\n", kept[k]
    exit fail
  }
' "$stats"
