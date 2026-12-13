# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

"""Makes the App Store's app previews from the shots previews-ios.sh
recorded: each shot cut and put under its caption, the shots joined with
dissolves, the end faded, a silent stereo AAC track added, and a poster
frame saved beside each video.

    python3 -I compose.py --shots build/app-store/previews/shots \\
        --out build/app-store/previews [iphone] [ipad] [--sheets <folder>]

--sheets also saves a contact sheet of each preview (a frame every two
seconds) in that folder, for review. Needs ffmpeg and ffprobe, and Swift
for the captions (captions.swift).

Apple's format (App Store Connect → App Previews): H.264 High at level
4.0, 30 fps, 15–30 seconds, 10–12 Mbps, stereo AAC at 256 kbps; iPhone 886 × 1920
(6.9", 6.5" and 6.3" displays), iPad 1600 × 1200 (13" display, landscape).
Only Vela's own screen is shown, with captions; dissolves and fades only.
"""

import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))

# Vela Night (Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/vela-night.json):
# the band is its darkest color, window.border, darker than every surface
# of the app; the caption is sidebar.activeForeground; the edge around the
# screen is its accent.
BAND = "#1B1F2B"
TEXT = "#EEFFFF"
EDGE = "#1AC3FF"

FPS = 30
# macOS's own AAC encoder (in Homebrew's ffmpeg), for a constant 256 kbps.
AUDIO_TOOLBOX = "aac_at" in subprocess.run(
    ["ffmpeg", "-hide_banner", "-encoders"], capture_output=True, text=True
).stdout if shutil.which("ffmpeg") else False
DISSOLVE = 0.7     # seconds of each dip to dark between shots with different captions
# The cut between captions: an ffmpeg xfade transition, and its length. Set
# VELA_PREVIEW_CUT (e.g. smoothleft, diagbr, radial) to try another.
CUT = os.environ.get("VELA_PREVIEW_CUT", "fadeblack")
DISSOLVE = float(os.environ.get("VELA_PREVIEW_CUT_SECONDS", DISSOLVE))
SAME = 0.4         # seconds of the crossfade between cuts under one caption
FADE_OUT = 0.6     # seconds of the fade to the band's color at the end

# Each device's preview: its size, and where the screen sits. The screen
# runs off the bottom edge, under a caption band at the top, between
# margins of the band's color.
DEVICES = {
    "iphone": {
        "size": (886, 1920),
        # iPhone 17 Pro: 1206 × 2622 pixels; the status bar shows.
        "screen": {"x": 56, "y": 237, "width": 774, "height": 1683, "radius": 104, "flushBottom": True},
        "crop_top": 0,           # recorded pixels cut from the top
        "band": 237,
        "font": 58, "line_spacing": 4, "padding": 56,
    },
    "ipad": {
        "size": (1600, 1200),
        # iPad Pro 13-inch: 2752 × 2064 in landscape. Its status bar (24
        # points) is under the band: the screen shows from the app down.
        "screen": {"x": 68, "y": 128, "width": 1464, "height": 1072, "radius": 20, "flushBottom": True},
        "crop_top": 48,
        "band": 128,
        "font": 50, "line_spacing": 2, "padding": 68,
    },
}

# The previews: each a title (for the log), a poster (a shot and seconds
# into it) and its shots, each (shot, caption) or (shot, caption,
# options). Options: "around_change": (before, after) cuts the shot to
# that many seconds either side of where the screen's brightness changes
# most (the day turning to night); "start" and "end" trim it (seconds into
# the recording; "end" negative counts from its end), here to keep the
# Fast and Smart previews under 30 seconds: the moment before a menu opens,
# a joined channel that's still empty. Shots in a row with the same caption
# dissolve under one caption.
MAKE_IT_YOURS_IPHONE = [
    ("1-1-night", "Make Vela yours."),
    ("1-2-sunset", "Day and night themes, switched at sunset.", {"around_change": (2.2, 2.0)}),
    # One tap, one switch (dark to light): the take taps back to a dark
    # theme after, which flickered.
    ("1-3-themes", "29 themes, one tap each.", {"end": 2.9}),
    ("1-4a-swipe", "Your channels, a swipe away."),
    ("1-4b-rail", "Your channels, a swipe away."),
    ("1-5-overview", "Every conversation at a glance."),
    # Vela Night to Vela Night High Contrast only, not on to the light one.
    ("1-7-contrast", "High-contrast partners, at 7:1.", {"end": 3.2}),
]
MAKE_IT_YOURS_IPAD = [
    ("1-1-night", "Make Vela yours."),
    ("1-2-sunset", "Day and night themes, switched at sunset.", {"around_change": (2.2, 2.0)}),
    ("1-4-rail", "The Mac's sidebar, or a rail with channels."),
    ("1-5-floating", "Edge to edge, or floating."),
    ("1-6a-modern", "Modern, Classic IRC or Columns."),
    ("1-6b-classic", "Modern, Classic IRC or Columns."),
    ("1-6c-columns", "Modern, Classic IRC or Columns."),
    ("1-7-contrast", "High-contrast partners, at 7:1."),
]
FAST_AND_SMART_IPHONE = [
    ("2-1-go", "Go anywhere in a few letters.", {"start": 1.0}),
    ("2-2-commands", "Every command, one search away.", {"start": 0.7}),
    ("2-3-catchup", "Catch Me Up on what you missed.", {"end": -0.5}),
    ("2-4-recap", "Recap any channel."),
    ("2-5-translate", "Translated under the original."),
    ("2-6-activity", "Every mention, one place.", {"end": -0.4}),
    # It ends on what "rust" found, as ##rust is tapped.
    ("2-7-find", "Find channels across IRC.", {"end": -1.3}),
]
FAST_AND_SMART_IPAD = [
    ("2-1-go", "⌘P jumps to any channel."),
    ("2-2-commands", "⇧⌘P runs any command."),
    ("2-3-catchup", "Catch Me Up on what you missed.", {"end": -0.5}),
    ("2-4-recap", "Recap any channel, over any span."),
    ("2-5-translate", "Translated under the original."),
    ("2-6-activity", "⇧⌘A: every mention, one place.", {"start": 0.8}),
    ("2-7-find", "⌘J finds channels across IRC."),
]
YOURS_EVERYWHERE = [
    ("3-1-icloud", "iCloud Sync, when you turn it on."),
    ("3-2-choose", "You choose what syncs."),
    ("3-3-text", "Text as big as you like."),
    ("3-4-contrast", "High contrast, at 7:1."),
    ("3-5-nicks", "Nick colors for color blindness."),
    ("3-6-privacy", "What's sent where, in plain words."),
]
PREVIEWS = {
    "iphone": {
        1: {"title": "Make It Yours", "poster": ("1-1-night", 1.0), "shots": MAKE_IT_YOURS_IPHONE},
        2: {"title": "Fast and Smart", "poster": ("2-3-catchup", 4.0), "shots": FAST_AND_SMART_IPHONE},
        3: {"title": "Yours, Everywhere", "poster": ("3-2-choose", 2.5), "shots": YOURS_EVERYWHERE},
    },
    "ipad": {
        1: {"title": "Make It Yours", "poster": ("1-1-night", 1.0), "shots": MAKE_IT_YOURS_IPAD},
        2: {"title": "Fast and Smart", "poster": ("2-3-catchup", 4.0), "shots": FAST_AND_SMART_IPAD},
        3: {"title": "Yours, Everywhere", "poster": ("3-2-choose", 2.5), "shots": YOURS_EVERYWHERE},
    },
}


def run(command, **kwargs):
    return subprocess.run(command, check=True, **kwargs)


def probe(path, entries, stream=None):
    command = ["ffprobe", "-v", "error"]
    if stream:
        command += ["-select_streams", stream]
    command += ["-show_entries", entries, "-of", "csv=p=0", path]
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()


def luminance(hex_color):
    value = int(hex_color[1:], 16)
    channels = [((value >> shift) & 0xFF) / 255 for shift in (16, 8, 0)]
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def screen_filters(device, recording):
    """Filters that turn a recording into the screen as the preview shows
    it: upright, steady at 30 fps, cropped and scaled."""
    layout = DEVICES[device]
    screen = layout["screen"]
    filters = []
    if device == "ipad":
        # The Simulator records the screen upright and says how to turn a
        # landscape iPad's picture, which ffmpeg does by itself; a
        # recording begun before the iPad turned says nothing.
        if not probe(recording, "stream_side_data=rotation", "v"):
            filters.append("transpose=2")
    else:
        # The Dynamic Island, which the Simulator draws into its
        # recordings and a screen recording on an iPhone leaves out:
        # painted over, each row in the status bar's color just beside it
        # (as website/scripts/videos.sh does).
        inside = "between(X,0.338*W,0.662*W)*between(Y,0.03*W,0.131*W)"
        beside = "0.333*W,Y"
        filters.append(
            "split[screen][top];[top]crop=iw:ceil(iw*0.14):0:0,format=gbrp,geq="
            f"r='if({inside},r({beside}),r(X,Y))':g='if({inside},g({beside}),g(X,Y))':b='if({inside},b({beside}),b(X,Y))'[island];"
            "[screen][island]overlay=0:0"
        )
    filters.append(f"fps={FPS}")
    if layout["crop_top"]:
        filters.append(f"crop=iw:ih-{layout['crop_top']}:0:{layout['crop_top']}")
    filters.append(f"scale={screen['width']}:-2:flags=lanczos")
    return filters


def change_point(clip):
    """Seconds into `clip` where its brightness changes fastest."""
    output = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-i", clip, "-vf", "scale=64:-2,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-",
         "-f", "null", "-"],
        check=True, capture_output=True, text=True,
    ).stdout
    times, values = [], []
    for line in output.splitlines():
        if line.startswith("frame:"):
            times.append(float(line.split("pts_time:")[1]))
        elif "YAVG=" in line:
            values.append(float(line.split("=")[1]))
    best, at = 0.0, 0.0
    for i in range(len(values) - 6):
        step = abs(values[i + 6] - values[i])
        if step > best:
            best, at = step, times[i + 3]
    return at


def cut_shot(device, shots_dir, shot, options, work):
    """The shot's screen, cut and scaled, as a steady 30 fps clip."""
    recording = os.path.join(shots_dir, device, f"{shot}.mp4")
    times_file = os.path.join(shots_dir, device, f"{shot}.times")
    if not (os.path.exists(recording) and os.path.exists(times_file)):
        raise SystemExit(f"{device} {shot}: not recorded (run previews-ios.sh {device})")
    with open(times_file) as f:
        stamps = [float(line) for line in f.read().split()]
    length = stamps[1] - stamps[0]
    recorded = float(probe(recording, "format=duration"))
    filters = screen_filters(device, recording)
    # The recording has frames only where the screen changed: its still
    # end, held for as long as the shot ran on.
    if length > recorded + 0.05:
        filters.insert(-1 if device == "iphone" else 0, f"tpad=stop_mode=clone:stop_duration={length - recorded:.3f}")
    full = os.path.join(work, f"{device}-{shot}-full.mp4")
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", recording, "-filter_complex", ",".join(filters),
         "-c:v", "libx264", "-preset", "veryfast", "-crf", "6", "-pix_fmt", "yuv420p", "-an", full])
    duration = float(probe(full, "format=duration"))
    if "around_change" in options:
        before, after = options["around_change"]
        at = change_point(full)
        start, end = max(0.0, at - before), min(duration, at + after)
    else:
        start = options.get("start", 0.35)
        end = options.get("end", -0.05)
        end = duration + end if end <= 0 else min(end, duration)
    clip = os.path.join(work, f"{device}-{shot}.mp4")
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", full,
         "-vf", f"trim=start={start:.3f}:end={end:.3f},setpts=PTS-STARTPTS,fps={FPS}",
         "-c:v", "libx264", "-preset", "veryfast", "-crf", "6", "-pix_fmt", "yuv420p", "-an", clip])
    return clip, float(probe(clip, "format=duration"))


def draw_layers(device, captions, work):
    """The frame and a PNG for each caption, by captions.swift."""
    layout = DEVICES[device]
    width, height = layout["size"]
    common = {
        "width": width, "height": height, "fontSize": layout["font"], "lineSpacing": layout["line_spacing"],
        "paddingX": layout["padding"], "band": layout["band"], "background": BAND, "text": TEXT, "edge": EDGE,
        "edgeWidth": 3, "screen": layout["screen"],
    }
    frame = os.path.join(work, f"{device}-frame.png")
    layers = [{"out": frame, "layer": "frame", "caption": "", **common}]
    paths = {}
    for index, caption in enumerate(captions):
        paths[caption] = os.path.join(work, f"{device}-caption-{index}.png")
        layers.append({"out": paths[caption], "layer": "caption", "caption": caption, **common})
    spec = os.path.join(work, f"{device}-layers.json")
    with open(spec, "w") as f:
        json.dump(layers, f)
    run(["swift", os.path.join(HERE, "captions.swift"), spec], stdout=subprocess.DEVNULL)
    return frame, paths


def contact_sheet(video, path, device, total):
    """A frame every two seconds, each with its time, in a grid."""
    columns = 5 if device == "iphone" else 4
    count = math.floor(total / 2) + 1
    rows = math.ceil(count / columns)
    tile_width = 300 if device == "iphone" else 480
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", video,
         "-vf", f"select='not(mod(n\\,{2 * FPS}))',scale={tile_width}:-2,"
         "drawtext=fontfile=/System/Library/Fonts/SFNSMono.ttf:text='%{pts\\:hms}':x=8:y=h-th-8:"
         "fontsize=18:fontcolor=white:box=1:boxcolor=black@0.7:boxborderw=4,"
         f"tile={columns}x{rows}:padding=6:margin=6:color=0x0B0D12",
         "-fps_mode", "vfr", "-frames:v", "1", "-update", "1", path])


def compose(device, number, preview, shots_dir, out_dir, work, sheets):
    layout = DEVICES[device]
    width, height = layout["size"]
    screen = layout["screen"]
    shots = [(entry[0], entry[1], entry[2] if len(entry) > 2 else {}) for entry in preview["shots"]]
    frame, captions = draw_layers(device, list(dict.fromkeys(caption for _, caption, _ in shots)), work)
    clips = [cut_shot(device, shots_dir, shot, options, work) for shot, _, options in shots]

    # The screens, each dissolving into the next.
    inputs, chains = [], []
    for index, (clip, _) in enumerate(clips):
        inputs += ["-i", clip]
        chains.append(f"[{index}:v]setsar=1,format=yuv420p,settb=AVTB[s{index}]")
    total, previous, starts = clips[0][1], "s0", [0.0]
    # Between captions, a dip to dark (Doug, Dec 12: xfade's "dissolve",
    # a random-pixel wipe, was too noisy); under one caption, a crossfade.
    for index in range(1, len(clips)):
        same = shots[index][1] == shots[index - 1][1]
        length = SAME if same else DISSOLVE
        offset = total - length
        starts.append(offset)
        chains.append(f"[{previous}][s{index}]xfade=transition={'fade' if same else CUT}:duration={length}:offset={offset:.3f}[x{index}]")
        previous = f"x{index}"
        total = offset + clips[index][1]
    if not 15 <= total <= 30:
        print(f"{device} {number}: {total:.2f} s, outside Apple's 15–30 s", file=sys.stderr)

    # On the band's color, under the frame.
    frame_input = len(clips)
    inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{total:.3f}", "-i", frame]
    chains.append(
        f"color=c={BAND}:s={width}x{height}:r={FPS}:d={total:.3f},format=yuv420p[bg];"
        f"[bg][{previous}]overlay={screen['x']}:{screen['y']}:shortest=1[screens];"
        f"[{frame_input}:v]format=rgba[frame];[screens][frame]overlay=0:0:shortest=1[base0]"
    )

    # The captions: one for each run of shots that share it, fading out in
    # the first half of a dissolve and the next fading in in the second,
    # so two never show at once.
    segments = []   # (caption, start, end)
    for index, (_, caption, _) in enumerate(shots):
        if segments and segments[-1][0] == caption:
            continue
        start = 0.0 if index == 0 else starts[index] + DISSOLVE / 2
        if segments:
            segments[-1] = (segments[-1][0], segments[-1][1], start)
        segments.append((caption, start, total))
    half = DISSOLVE / 2
    base = "base0"
    for index, (caption, start, end) in enumerate(segments):
        caption_input = frame_input + 1 + index
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{total:.3f}", "-i", captions[caption]]
        fades = []
        if start > 0:
            fades.append(f"fade=t=in:st={start:.3f}:d={half}:alpha=1")
        if end < total:
            fades.append(f"fade=t=out:st={end - half:.3f}:d={half}:alpha=1")
        chains.append(
            f"[{caption_input}:v]format=rgba{',' + ','.join(fades) if fades else ''}[c{index}];"
            f"[{base}][c{index}]overlay=0:0:shortest=1:enable='between(t,{start:.3f},{end:.3f})'[base{index + 1}]"
        )
        base = f"base{index + 1}"
    chains.append(
        f"[{base}]fade=t=out:st={total - FADE_OUT:.3f}:d={FADE_OUT}:color={BAND},"
        f"format=yuv420p,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709[video]"
    )
    audio_input = frame_input + 1 + len(segments)

    folder = os.path.join(out_dir, device)
    os.makedirs(folder, exist_ok=True)
    video = os.path.join(folder, f"{number}.mp4")
    # Apple's numbers for H.264 previews: High profile at level 4.0, 10–12
    # Mbps, stereo AAC at 256 kbps. Both are held at a constant rate, so
    # the files say so however still the screen or silent the track is
    # (silence alone would be a few kbps).
    if AUDIO_TOOLBOX:
        audio = ["-c:a", "aac_at", "-aac_at_mode", "cbr", "-b:a", "256k"]
    else:
        audio = ["-c:a", "aac", "-b:a", "256k"]
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", *inputs,
         "-f", "lavfi", "-t", f"{total:.3f}", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
         "-filter_complex", ";".join(chains), "-map", "[video]", "-map", f"{audio_input}:a",
         "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.0", "-preset", "slow", "-pix_fmt", "yuv420p",
         "-b:v", "11M", "-minrate", "11M", "-maxrate", "11M", "-bufsize", "11M", "-x264-params", "nal-hrd=cbr",
         "-r", str(FPS), "-g", str(FPS),
         "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709",
         *audio, "-ar", "48000", "-ac", "2",
         "-shortest", "-movflags", "+faststart", video])

    # The poster frame, at the preview's size, with no alpha.
    poster_shot, poster_seconds = preview["poster"]
    at = starts[[shot for shot, _, _ in shots].index(poster_shot)] + poster_seconds
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-ss", f"{at:.3f}", "-i", video, "-frames:v", "1",
         "-pix_fmt", "rgb24", os.path.join(folder, f"{number}.png")])

    if sheets:
        contact_sheet(video, os.path.join(sheets, f"{device}-{number}.png"), device, total)

    lines = [f"{device}/{number}.mp4  {preview['title']}  {total:.2f} s  (poster at {at:.2f} s)"]
    for (shot, caption, _), (_, duration), start in zip(shots, clips, starts):
        lines.append(f"  {start:6.2f}  {duration:5.2f} s  {shot:<14} {caption}")
    print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shots", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--sheets")
    parser.add_argument("--only", help="previews by number, e.g. 1,3")
    parser.add_argument("devices", nargs="*", default=["iphone", "ipad"])
    args = parser.parse_args()
    for tool in ("ffmpeg", "ffprobe", "swift"):
        if not shutil.which(tool):
            raise SystemExit(f"{tool} not found")
    ratio = contrast(TEXT, BAND)
    if ratio < 4.5:
        raise SystemExit(f"The caption's contrast is {ratio:.1f}:1, under 4.5:1")
    print(f"Captions: {TEXT} on {BAND}, {ratio:.1f}:1")
    if args.sheets:
        os.makedirs(args.sheets, exist_ok=True)
    only = {int(n) for n in args.only.split(",")} if args.only else None
    with tempfile.TemporaryDirectory(prefix="vela-previews-") as work:
        for device in args.devices:
            for number, preview in PREVIEWS[device].items():
                if only and number not in only:
                    continue
                compose(device, number, preview, args.shots, args.out, work, args.sheets)


if __name__ == "__main__":
    main()
