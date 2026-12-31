# Encodes a screen recording as one of velairc.app's looping videos
# (website/public/videos/<device>-<flow>.mp4) and its poster (.webp).
# Sourced by videos.sh and videos-mac.sh; needs ffmpeg and cwebp.
#
#   encode_clip <recording> <name> <width> <start> <end> <poster> [filters]
#
# <start> and <end> are seconds into the recording; <poster> is seconds
# into the clip. [filters] are ffmpeg filters applied first (a crop, or a
# transpose). The clip is scaled to <width> pixels wide at 60 fps, and
# its last half second fades back to its first frame, so it loops without
# a jump wherever the flow ends. H.264 (High), no audio, faststart.

: ${VELA_VIDEO_CRF:=26}
# 60 frames a second, as the screen draws: at 30, a scroll or a drag that
# glided at 60 in the recording steps along in jumps twice as big.
: ${VELA_VIDEO_FPS:=60}
# Clips that ship inside the app too (What's New's), smaller: CRF 30,
# which at 60 fps keeps their text as sharp to the eye as 28 did at 30
# and a release's four under 2.5 MB: 2.5's and 2.7's (2.6's two were
# 26), and demo mode's own clip.
typeset -gA clip_crf=(
  mac-tiles 30 ipad-tiles 30 mac-find-in-conversation 30 mac-search-or-commands 30
  mac-window-sizes 30 mac-nick-width 30
  mac-demo-rail-narrow 30
)

encode_clip() {
  local recording=$1 name=$2 width=$3 start=$4 end=$5 poster=$6 filters=${7:-}
  local videos="${VELA_VIDEOS_DIR:?VELA_VIDEOS_DIR is where the videos go}"
  local tmp; tmp=$(mktemp -d -t vela-video) || return 1
  # A screen recording has a frame only where the screen changed, so it's
  # made steady at $VELA_VIDEO_FPS fps before it's cut: cut first, a still start would
  # go (its one frame is before the cut) and the clip would begin late.
  local pre="${filters:+$filters,}fps=${VELA_VIDEO_FPS},trim=start=${start}:end=${end},setpts=PTS-STARTPTS"
  pre+=",scale=${width}:-2:flags=lanczos:out_color_matrix=bt709,format=yuv420p,setsar=1,settb=AVTB"
  # The flow, trimmed, cropped and scaled, nearly lossless. The
  # Simulator's recorder now and then stamps two frames with one time;
  # ffmpeg then stops trusting the times and goes by the decode order,
  # which runs a fraction of a second behind, and fps= drops that much
  # of the flow. -fflags +igndts keeps it on the frames' own times.
  if ! ffmpeg -nostdin -y -loglevel error -fflags +igndts -i "$recording" -vf "$pre" \
      -c:v libx264 -preset veryfast -crf 8 -an "$tmp/body.mp4"; then
    echo "$name: couldn't cut the recording" >&2
    rm -rf "$tmp"; return 1
  fi
  local duration
  duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/body.mp4")
  ffmpeg -nostdin -y -loglevel error -i "$tmp/body.mp4" -frames:v 1 "$tmp/first.png"
  # The flow, then its first frame faded in over its last half second.
  local fade=0.5 offset
  offset=$(( duration - fade ))
  if ! ffmpeg -nostdin -y -loglevel error -i "$tmp/body.mp4" -loop 1 -framerate "$VELA_VIDEO_FPS" -t 0.8 -i "$tmp/first.png" \
      -filter_complex "[0:v]fps=${VELA_VIDEO_FPS},settb=AVTB[body];[1:v]scale=out_color_matrix=bt709,format=yuv420p,setsar=1,fps=${VELA_VIDEO_FPS},settb=AVTB[still];[body][still]xfade=transition=fade:duration=${fade}:offset=${offset},format=yuv420p" \
      -c:v libx264 -profile:v high -pix_fmt yuv420p -crf "${clip_crf[$name]:-$VELA_VIDEO_CRF}" -preset slow \
      -color_primaries bt709 -color_trc bt709 -colorspace bt709 -movflags +faststart -an "$videos/$name.mp4"; then
    echo "$name: couldn't encode the video" >&2
    rm -rf "$tmp"; return 1
  fi
  ffmpeg -nostdin -y -loglevel error -ss "$poster" -i "$videos/$name.mp4" -frames:v 1 "$tmp/poster.png"
  cwebp -quiet -q 82 -m 6 -sharp_yuv "$tmp/poster.png" -o "$videos/$name.webp"
  local size length
  size=$(stat -f %z "$videos/$name.mp4")
  length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$videos/$name.mp4")
  printf '%-28s %5d KB %5.1f s   poster %3d KB\n' "$name.mp4" $(( (size + 512) / 1024 )) "$length" \
    $(( ($(stat -f %z "$videos/$name.webp") + 512) / 1024 ))
  rm -rf "$tmp"
}
