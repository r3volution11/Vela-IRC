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
#   --inputs <file>          the inputs the flow sent as it recorded (clicks,
#                            keys, typing): seconds into the recording, one
#                            a line, as "<seconds> <kind>" (below)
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
#   answered with --inputs, a freeze that ends within 60 ms after one of
#            the file's inputs (or a 60 Hz tick before it, as the log and
#            the frames line up; at most one freeze each): the screen held
#            still at the flow's pace, with nothing to draw, until a click
#            or a key, and the app answered it at once. The App Store
#            previews' Mac takes log theirs (mac-takes.zsh): with the Moon
#            held, the pointer's rest before a click and the pause between
#            typed characters are stills of 100 ms or more. Printed, not
#            counted; a freeze that ends later than that after an input (an
#            answer people would see lag) or with no input near it still
#            counts
#   stalled  a moving gap of 55-200 ms, and "fresh", the share of 60 Hz
#            ticks that got a new picture: printed, not judged
#
# With under 3 s of motion in all (one short scroll or animation), the
# hitch share is printed and not judged: it's a share of so few steady
# refreshes that a handful of missed ticks swings it, and the freezes,
# which are judged, still catch a picture that stops.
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

max_hitched=15 max_late=60 max_freezes=0 from=0 to=1e9 report=0 held="" inputs=""
# How soon after an input a freeze may end to count as the app answering
# it: 60 ms, under four 60 Hz ticks. An app draws its answer to a click or
# a key within a tick or two (the previews' Mac takes answer in 14-39 ms).
# Kept tight, so a slower answer, which people see as lag, is still a
# freeze. And how far before one: a tick, as the input log's times and
# the frames line up within about that.
input_answer=0.06 input_early=0.017
# Under this much motion, in seconds, the hitch share isn't judged (above).
brief_motion=3
while (( $# )); do
  case $1 in
    --max-hitched) max_hitched=$2; shift 2 ;;
    --max-late) max_late=$2; shift 2 ;;
    --max-freezes) max_freezes=$2; shift 2 ;;
    --from) from=$2; shift 2 ;;
    --to) to=$2; shift 2 ;;
    --report) report=1; shift ;;
    --held) held=$2; shift 2 ;;
    --inputs) inputs=$2; shift 2 ;;
    -*) echo "cadence: no option $1" >&2; exit 2 ;;
    *) break ;;
  esac
done
(( $# == 1 )) || { echo "usage: cadence.zsh [options] <recording>" >&2; exit 2 }
video=$1
[[ -s $video ]] || { echo "cadence: no video at $video" >&2; exit 2 }
[[ -z $held || -r $held ]] || { echo "cadence: no file at $held" >&2; exit 2 }
[[ -z $inputs || -r $inputs ]] || { echo "cadence: no file at $inputs" >&2; exit 2 }

# Each frame's time and how much it differs from the one before: the mean
# of their difference, 0-255, small and gray.
stats=$(mktemp -t vela-cadence)
trap 'rm -f "$stats"' EXIT
# -fflags +igndts: on the frames' own times, as video-encode.zsh reads them.
ffmpeg -nostdin -loglevel fatal -fflags +igndts -i "$video" -an -fps_mode passthrough \
  -vf "scale=320:-2,format=gray,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=$stats" \
  -f null - || { echo "cadence: couldn't read $video" >&2; exit 2 }

awk -v name="${video:t}" -v from="$from" -v to="$to" -v report="$report" -v held_file="$held" \
    -v inputs_file="$inputs" -v answer="$input_answer" -v early="$input_early" -v brief="$brief_motion" \
    -v max_hitched="$max_hitched" -v max_late="$max_late" -v max_freezes="$max_freezes" '
  BEGIN {
    if (held_file != "") while ((getline line < held_file) > 0) if (line ~ /[0-9]/) asked[++steps] = line + 0
    if (inputs_file != "") while ((getline line < inputs_file) > 0) if (line ~ /^[0-9.-]+/) sent[++sends] = line + 0
  }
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
        else {
          # Ended as the app answered an input the flow sent.
          for (k = 1; k <= sends; k++)
            if (!answered[k] && ref[i] >= sent[k] - early && ref[i] <= sent[k] + answer) break
          if (k <= sends) { answered[k] = 1; quick[++answers] = sprintf("%.2f s (%d ms)", ref[i - 1], gap[i]) }
          else frozen[++freezes] = sprintf("%.2f s (%d ms)", ref[i - 1], gap[i])
        }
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
    hp = 0; hs = "none"; hm = sprintf("max %s", max_hitched)
    if (steady >= 20) { hp = 100 * hitched / steady; hs = sprintf("%.1f%%", hp) }
    if (seconds < brief) { hm = sprintf("not judged under %s s of motion", brief); hp = 0 }
    fail = !report && (hp > max_hitched || lp > max_late || freezes > max_freezes)
    printf "cadence %s: %.1f s moving, a new picture on %.0f%% of 60 Hz ticks; %s hitched in steady motion (%s), %.1f%% late (max %s), %d freezes (max %s)%s%s, %.1f%% stalled%s\n",
      name, seconds, fp, hs, hm, lp, max_late, freezes + 0, max_freezes,
      (holds ? sprintf(" and %d stills held on purpose", holds) : ""),
      (answers ? sprintf(" and %d stills ended by an input", answers) : ""), sp, (fail ? ": too choppy" : "")
    for (k = 1; k <= freezes; k++) printf "  froze at %s\n", frozen[k]
    for (k = 1; k <= holds; k++) printf "  held on purpose at %s\n", kept[k]
    for (k = 1; k <= answers; k++) printf "  ended by an input at %s\n", quick[k]
    exit fail
  }
' "$stats"
