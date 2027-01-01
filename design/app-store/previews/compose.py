# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

"""Makes the App Store's app previews from the shots previews-ios.sh
recorded: each shot cut, the shots joined by the transition the shot list
gives each cut, the captions laid over them in a layer of their own, the
end faded, a silent stereo AAC track added, and a poster frame saved
beside each video.

    python3 -I compose.py --shots build/app-store/previews/shots \\
        --out build/app-store/previews [iphone] [ipad] [--only 1,3] \\
        [--sheets <folder>] [--cache <folder>]

--sheets also saves a contact sheet of each preview (a frame every
half second) in that folder, for review. --cache keeps each shot's screen,
turned and scaled, in that folder, so trying other cuts doesn't redo it
(a shot recorded again is redone). Needs ffmpeg and ffprobe, and Swift
for the captions (captions.swift).

Apple's format (App Store Connect → App Previews): H.264 High at level
4.0, 30 fps, 15–30 seconds, 10–12 Mbps, stereo AAC at 256 kbps; iPhone 886 × 1920
(6.9", 6.5" and 6.3" displays), iPad 1600 × 1200 (13" display, landscape).
Only Vela's own screen is shown, with captions. Wipes and dissolves are
fine, so long as a transition doesn't suggest something the app does: the
wipes are diagonal or a clock's, never a sideways one that would read as
a swipe.
"""

import argparse
import hashlib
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
FADE_OUT = 0.6     # seconds of the fade to the band's color at the end

# The transitions, chosen for each cut by what happens across it (Doug,
# Dec 12: never a dip to black, and a wipe for character where the
# subject changes). previews-mac.sh has the same ones; keep them in step.
CUT = "cut"        # no transition: the same moment carries on, only the caption changes
FADE = "fade"      # a straight dissolve, never through black: the same scene, another state
WIPE = "wipe"      # a diagonal wipe from the top left: on to another feature
CLOCK = "clock"    # a clock's hand sweeping from 12, clockwise: where time is the subject (rare)
SECONDS = {CUT: 0.0, FADE: 0.5, WIPE: 0.7, CLOCK: 0.8}
CAPTION_FADE = 0.25   # a caption's crossfade into the next, centered on its cut


def wipe_expression(kind, length):
    """xfade's custom expression for a wipe of `length` seconds. xfade's P
    runs from 1 (all A) to 0; here it's turned into q, 0 to 1, reaching 1
    on the transition's last frame so nothing is left to pop in after it.
    The edge is soft over a hundredth of the frame's width plus height
    (25 to 30 pixels), crisp like a film's wipe rather than xfade's diagbr
    or radial, which blend over a quarter of the frame. No st() or ld():
    xfade works on slices of the frame at once, and they'd share those
    registers."""
    frames = round(length * FPS)
    q = f"(1-P)*{frames / (frames - 1):.6f}"
    if kind == WIPE:
        # The edge at 45°, from the top left corner to the bottom right.
        soft = 0.01 * math.sqrt(2)
        return f"A+(B-A)*clip(({q}*{1 + soft:.6f}-(X+Y)/(W+H))/{soft:.6f},0,1)"
    # The clock: the angle from 12 o'clock, clockwise, 0 to 1, against
    # where the hand is; the edge as wide in pixels at every distance from
    # the middle (wider only close to it).
    return ("A+(B-A)*clip(("
            f"{q}*1.045-mod(atan2(X-W/2,H/2-Y)/(2*PI)+1,1))*2*PI*"
            "max(hypot(X-W/2,H/2-Y),0.04*(W+H))/(0.01*(W+H)),0,1)")


def transition_filter(kind, length, offset):
    if kind == FADE:
        return f"xfade=transition=fade:duration={length}:offset={offset:.3f}"
    return f"xfade=transition=custom:expr='{wipe_expression(kind, length)}':duration={length}:offset={offset:.3f}"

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
# into its recording, on a settled screen) and its shots, each (shot,
# caption, transition, options). The transition is how the shot comes in
# from the one before (None for the first), chosen by what happens across
# the cut (Doug, Dec 12):
#
#   CUT    the same moment carries on (the next recording starts on the
#          screen the last one ended on), and only the caption changes:
#          no transition, nothing overlaps, so time never runs back
#   FADE   a straight dissolve, never through black: the same scene in
#          another state (a style, the same conversation)
#   WIPE   a diagonal wipe from the top left: on to another feature
#   CLOCK  a clock's hand sweeping clockwise from 12: where time is the
#          subject (one or two in all nine previews)
#
# Any transition but a cut overlaps the two shots by its length. The pace
# (Doug, Dec 12: "enough time for people to see what needs to be done"):
# each shot starts with its transition in and then about 0.9 s of still
# screen before its first action (after a cut, as long after the caption
# changes); each result holds 1.2–1.6 s (a summary or translations up to
# about 2) before the next action or the transition out; and a shot is
# rarely under 3.5 s. The tests record that stillness (AppPreviewTests'
# `Pace`), so the cuts below are placed on it, measured from each take's
# frames: the first action's time less the transition and 0.9 s, and the
# last result's time plus its hold and the transition out. A preview that
# would run past Apple's 30 s merges moments into one take first, then
# drops the least central one (each list says which).
#
# Options, in seconds into the shot's recording: "start" and "end" ("end"
# negative counts from its end; by default 0.35 and the end);
# "around_change": (before, after), that many either side of where the
# screen's brightness changes most (the day turning to night); "lead" and
# "hold" hold the first or last frame still for that long, a last resort
# where a take starts or ends too close to its action (it freezes
# whatever moves, such as the earth GIF, so record the stillness
# instead). The captions are a layer of their own over the screens: a
# caption crossfades into the next over a quarter second, at the middle
# of the transition between them (or at a cut).
# Make It Yours opens on tiles, 2.5's headline. To fit it in 30 s, 2.0's
# opening still ("Make Vela yours.", 1-1-night) and its high-contrast
# partners (1-7-contrast) were dropped: the third preview shows high
# contrast too ("High contrast, at 7:1."). Both tests still record.
MAKE_IT_YOURS_IPHONE = [
    # The sidebar's panel, #swift touched and held, Open in New Tile: the
    # two tiles one above the other.
    ("1-0-tiles", "Tiles: two conversations at once.", None, {"start": 1.15, "end": 7.55}),
    # Clock: on to another time of day, and the switch at sunset that
    # follows is Vela's own fade, not the edit's.
    ("1-2-sunset", "Day and night themes, switched at sunset.", CLOCK, {"around_change": (1.9, 2.25)}),
    # Wipe: from the conversation to Settings → Appearance. One tap, one
    # switch (dark to light): tapping back to a dark theme flickered.
    ("1-3-themes", "29 themes, one tap each.", WIPE, {"start": 0.98, "end": 5.17}),
    # Wipe: from Settings to the sidebar, swiped in. It ends on the
    # sidebar, its channels held (the take goes on to #swift).
    ("1-4a-swipe", "Your channels, a swipe away.", WIPE, {"start": 0.75, "end": 4.9}),
    # Fade: the same caption, the sidebar as a rail: a network's
    # channels, and one of them.
    ("1-4b-rail", "Your channels, a swipe away.", FADE, {"start": 0.9, "end": 6.2}),
    # Wipe: on to tabs and the overview.
    ("1-5-overview", "Every conversation at a glance.", WIPE, {"start": 0.9, "end": 7.05}),
    # (2.0 went on to high contrast here: 1-7-contrast.)
]
MAKE_IT_YOURS_IPAD = [
    # #swift, touched and held in the sidebar, Open in New Tile: beside
    # #vela. (The site's clip drags marisol onto a tile too: that ran
    # past 30 s.)
    ("1-0-tiles", "Tiles: up to four conversations in one window.", None, {"start": 1.1, "end": 7.2}),
    # Wipe: on to another time of day (the switch at sunset is Vela's own
    # fade). The clock wipe is the iPhone's here, to keep it rare.
    ("1-2-sunset", "Day and night themes, switched at sunset.", WIPE, {"around_change": (1.85, 2.25)}),
    # Wipe: from the theme to Settings → Layout → iPad. One take (merged
    # to fit 30 s): Floating, then Rail and Channels, Settings put away
    # and another network's channels from the rail; the caption changes
    # (a cut) between the two settings.
    ("1-4-layout", "Edge to edge, or floating.", WIPE, {"start": 1.02, "end": 4.7}),
    ("1-4-layout", "The Mac's sidebar, or a rail with channels.", CUT, {"start": 4.7, "end": 11.23}),
    # Wipe: from the layout to the message styles. Then fades: the same
    # conversation in each style. "Or your own": 2.7's fourth style,
    # Custom, a format you pick or write, which the shots don't show.
    ("1-6a-modern", "Modern, Classic IRC, Columns or your own.", WIPE, {"start": 0.1, "end": 2.8}),
    ("1-6b-classic", "Modern, Classic IRC, Columns or your own.", FADE, {"start": 0.1, "end": 2.6}),
    ("1-6c-columns", "Modern, Classic IRC, Columns or your own.", FADE, {"start": 0.1, "end": 2.8}),
    # (2.0 went on to high contrast here, dark and light: 1-7-contrast.)
]
# Fast and Smart leaves out Go to Conversation (iPhone) or ⌘P (iPad) and
# Find Channels: at a pace people can follow, all seven ran past 30 s,
# and those two are the least central. Merging ⌘P into the iPad's palette
# take was tried: ⇧⌘P after a tap brings up the on-screen keyboard in the
# Simulator.
FAST_AND_SMART_IPHONE = [
    # The command palette, open as it starts: "tabs on", typed.
    ("2-2-commands", "Every command, one search away.", None, {"start": 2.4, "end": 8.45}),
    # Wipe: on to Catch Me Up, from the sidebar. Its topic, held, and
    # out once the topic's highlight has faded.
    ("2-3-catchup", "Catch Me Up on what you missed.", WIPE, {"start": 1.32, "end": 10.12}),
    # Wipe: on to Recap, which asks how far back as it opens.
    ("2-4-recap", "Recap any channel.", WIPE, {"start": 1.08, "end": 6.4}),
    # Wipe: on to translation, from the sidebar.
    ("2-5-translate", "Translated under the original.", WIPE, {"start": 0.3, "end": 5.3}),
    # Wipe: on to Activity, from the bell.
    ("2-6-activity", "Every mention, one place.", WIPE, {"start": 1.27, "end": 6.75}),
]
FAST_AND_SMART_IPAD = [
    # Commands…, from #vela's name touched and held, and down its list by
    # a finger (by touch: ⇧⌘P brings up the on-screen keyboard in the
    # Simulator since 2.7; see AppPreviewTests.padCommands).
    ("2-2-commands", "Every command, a touch away.", None, {"start": 1.7, "end": 8.35}),
    # Wipe: on to Catch Me Up, in #swift. Its topic, held, and out once
    # the topic's highlight has faded.
    ("2-3-catchup", "Catch Me Up on what you missed.", WIPE, {"start": 0.85, "end": 10.15}),
    # Wipe: on to Recap, which asks how far back as it opens.
    ("2-4-recap", "Recap any channel, over any span.", WIPE, {"start": 0.96, "end": 6.63}),
    # Wipe: on to translation, in #vela-offtopic.
    ("2-5-translate", "Translated under the original.", WIPE, {"start": 0.78, "end": 5.18}),
    # Wipe: on to Activity (⇧⌘A).
    ("2-6-activity", "⇧⌘A: every mention, one place.", WIPE, {"start": 0.75, "end": 7.03}),
]
YOURS_EVERYWHERE_IPHONE = [
    ("3-1-icloud", "iCloud Sync, when you turn it on.", None, {"start": 0.8, "end": 3.9}),
    # Cut: the next recording starts on the same screen, up to date.
    ("3-2-choose", "You choose what syncs.", CUT, {"start": 0.55, "end": 7.2}),
    # Wipe: on to the text size, a step at a time.
    ("3-3-text", "Text as big as you like.", WIPE, {"start": 0.85, "end": 7.28}),
    # Wipe: on to Settings → Accessibility.
    ("3-4-contrast", "High contrast, at 7:1.", WIPE, {"start": 1.03, "end": 4.92}),
    # Cut: the next recording starts on the same screen.
    ("3-5-nicks", "Nick colors for color blindness.", CUT, {"start": 0.57, "end": 5.42}),
    # Wipe: on to AI Privacy.
    ("3-6-privacy", "What's sent where, in plain words.", WIPE, {"start": 0.96, "end": 6.08}),
]
YOURS_EVERYWHERE_IPAD = [
    ("3-1-icloud", "iCloud Sync, when you turn it on.", None, {"start": 0.7, "end": 3.7}),
    # Cut: the next recording starts on the same screen, up to date.
    ("3-2-choose", "You choose what syncs.", CUT, {"start": 0.49, "end": 7.57}),
    # Wipe: on to the text size, a step at a time.
    ("3-3-text", "Text as big as you like.", WIPE, {"start": 0.94, "end": 7.6}),
    # Wipe: on to Settings → Accessibility.
    ("3-4-contrast", "High contrast, at 7:1.", WIPE, {"start": 1.12, "end": 5.55}),
    # Cut: the next recording starts on the same screen.
    ("3-5-nicks", "Nick colors for color blindness.", CUT, {"start": 0.75, "end": 5.25}),
    # Wipe: on to AI Privacy.
    ("3-6-privacy", "What's sent where, in plain words.", WIPE, {"start": 1.2, "end": 6.5}),
]
PREVIEWS = {
    "iphone": {
        1: {"title": "Make It Yours", "poster": ("1-0-tiles", 6.5), "shots": MAKE_IT_YOURS_IPHONE},
        2: {"title": "Fast and Smart", "poster": ("2-3-catchup", 6.6), "shots": FAST_AND_SMART_IPHONE},
        3: {"title": "Yours, Everywhere", "poster": ("3-2-choose", 6.0), "shots": YOURS_EVERYWHERE_IPHONE},
    },
    "ipad": {
        1: {"title": "Make It Yours", "poster": ("1-0-tiles", 6.5), "shots": MAKE_IT_YOURS_IPAD},
        2: {"title": "Fast and Smart", "poster": ("2-3-catchup", 6.6), "shots": FAST_AND_SMART_IPAD},
        3: {"title": "Yours, Everywhere", "poster": ("3-2-choose", 6.5), "shots": YOURS_EVERYWHERE_IPAD},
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


def screen_clip(device, shots_dir, shot, folder):
    """The shot's whole recording as the preview shows its screen: upright,
    cropped and scaled, at a steady 30 fps, kept in `folder` (a clip
    already there, newer than the recording, is used again)."""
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
    # The Simulator's recordings give some frames the same presentation
    # time, which has ffmpeg time every frame by its decoding time instead:
    # that shifts each still stretch to another place in the shot (a
    # result seems to come before its tap, and a pause goes missing).
    # Ignoring the decoding times keeps each frame where it was shown.
    reading = ["-fflags", "+igndts"]
    # Named for how it's made, so other filters make it again.
    made = hashlib.sha1(",".join(reading + filters).encode()).hexdigest()[:10]
    full = os.path.join(folder, f"{device}-{shot}-{made}.mp4")
    if os.path.exists(full) and os.path.getmtime(full) > max(os.path.getmtime(recording), os.path.getmtime(times_file)):
        return full
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", *reading, "-i", recording, "-filter_complex", ",".join(filters),
         "-c:v", "libx264", "-preset", "veryfast", "-crf", "6", "-pix_fmt", "yuv420p", "-an", full + ".part.mp4"])
    os.replace(full + ".part.mp4", full)
    return full


def cut_points(full, options):
    """The shot's first frame and the frame after its last, in its screen
    clip: "start" and "end" are seconds into the recording ("end" negative
    counts from its end); "around_change": (before, after) is that many
    seconds either side of where the screen's brightness changes most."""
    duration = float(probe(full, "format=duration"))
    if "around_change" in options:
        before, after = options["around_change"]
        at = change_point(full)
        start, end = max(0.0, at - before), min(duration, at + after)
    else:
        start = options.get("start", 0.35)
        end = options.get("end", -0.05)
        end = duration + end if end <= 0 else min(end, duration)
    first, last = round(start * FPS), round(end * FPS)
    if last - first < FPS // 2:
        raise SystemExit(f"{full}: the shot is too short ({(last - first) / FPS:.2f} s)")
    return first, last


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
    """A frame every half second, each with its time, in a grid: enough to
    judge the pace (an action, then its result held)."""
    columns = 10 if device == "iphone" else 8
    count = math.floor(total * 2) + 1
    rows = math.ceil(count / columns)
    tile_width = 200 if device == "iphone" else 320
    # Each frame's time on it, where ffmpeg has drawtext (Homebrew's
    # hasn't): otherwise they're half a second apart, in reading order.
    label = ""
    if " drawtext " in subprocess.run(["ffmpeg", "-hide_banner", "-filters"], capture_output=True, text=True).stdout:
        label = ("drawtext=fontfile=/System/Library/Fonts/SFNSMono.ttf:text='%{pts\\:hms}':x=8:y=h-th-8:"
                 "fontsize=18:fontcolor=white:box=1:boxcolor=black@0.7:boxborderw=4,")
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", video,
         "-vf", f"select='not(mod(n\\,{FPS // 2}))',scale={tile_width}:-2,{label}"
         f"tile={columns}x{rows}:padding=6:margin=6:color=0x0B0D12",
         "-fps_mode", "vfr", "-frames:v", "1", "-update", "1", path])


def compose(device, number, preview, shots_dir, out_dir, work, sheets, cache):
    layout = DEVICES[device]
    width, height = layout["size"]
    screen = layout["screen"]
    shots = [(entry[0], entry[1], entry[2], entry[3] if len(entry) > 3 else {}) for entry in preview["shots"]]
    if shots[0][2] is not None:
        raise SystemExit(f"{device} {number}: the first shot has nothing to come from")
    frame, captions = draw_layers(device, list(dict.fromkeys(caption for _, caption, _, _ in shots)), work)
    clips = []    # (screen clip, first frame, frame after the last)
    for shot, _, _, options in shots:
        full = screen_clip(device, shots_dir, shot, cache or work)
        clips.append((full, *cut_points(full, options)))

    # The screens, each going into the next by its transition. A cut
    # starts the next shot where this one ends; any other transition
    # overlaps the two by its length. The caption changes at the
    # transition's middle.
    inputs, chains = [], []
    leads = [round(options.get("lead", 0) * FPS) for _, _, _, options in shots]
    holds = [round(options.get("hold", 0) * FPS) for _, _, _, options in shots]
    for index, (clip, first, last) in enumerate(clips):
        inputs += ["-i", clip]
        pad = ""
        if leads[index] or holds[index]:
            pad = (f"tpad=start_mode=clone:start_duration={leads[index] / FPS:.6f}:"
                   f"stop_mode=clone:stop_duration={holds[index] / FPS:.6f},")
        chains.append(f"[{index}:v]trim=start_frame={first}:end_frame={last},setpts=PTS-STARTPTS,{pad}"
                      f"setsar=1,format=yuv420p,settb=AVTB[s{index}]")
    durations = [(last - first + lead + hold) / FPS for (_, first, last), lead, hold in zip(clips, leads, holds)]
    total, previous, starts, changes = durations[0], "s0", [0.0], [0.0]
    for index in range(1, len(clips)):
        kind = shots[index][2]
        length = SECONDS[kind]
        if length > min(durations[index - 1], durations[index]) / 2:
            raise SystemExit(f"{device} {number}: {shots[index][0]} is too short for its {kind}")
        offset = total - length
        starts.append(offset)
        changes.append(offset + length / 2)
        if kind == CUT:
            chains.append(f"[{previous}][s{index}]concat=n=2:v=1:a=0[x{index}]")
        else:
            chains.append(f"[{previous}][s{index}]{transition_filter(kind, length, offset)}[x{index}]")
        previous = f"x{index}"
        total = offset + durations[index]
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

    # The captions, in a layer of their own over the screens and the band:
    # one for each run of shots that share it, crossfading into the next
    # at the middle of the transition between them, so the band never
    # wipes or dissolves and two captions never show at full strength.
    segments = []   # (caption, start, end)
    for index, (_, caption, _, _) in enumerate(shots):
        if segments and segments[-1][0] == caption:
            continue
        if segments:
            segments[-1] = (segments[-1][0], segments[-1][1], changes[index])
        segments.append((caption, changes[index], total))
    half = CAPTION_FADE / 2
    base = "base0"
    for index, (caption, start, end) in enumerate(segments):
        caption_input = frame_input + 1 + index
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{total:.3f}", "-i", captions[caption]]
        fades, shown_from, shown_to = [], 0.0, total
        if index > 0:
            shown_from = start - half
            fades.append(f"fade=t=in:st={shown_from:.3f}:d={CAPTION_FADE}:alpha=1")
        if index < len(segments) - 1:
            shown_to = end + half
            fades.append(f"fade=t=out:st={end - half:.3f}:d={CAPTION_FADE}:alpha=1")
        chains.append(
            f"[{caption_input}:v]format=rgba{',' + ','.join(fades) if fades else ''}[c{index}];"
            f"[{base}][c{index}]overlay=0:0:shortest=1:enable='between(t,{shown_from:.3f},{shown_to:.3f})'[base{index + 1}]"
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
    poster_index = [shot for shot, _, _, _ in shots].index(poster_shot)
    at = starts[poster_index] + leads[poster_index] / FPS + poster_seconds - clips[poster_index][1] / FPS
    run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-ss", f"{at:.3f}", "-i", video, "-frames:v", "1",
         "-pix_fmt", "rgb24", os.path.join(folder, f"{number}.png")])

    if sheets:
        contact_sheet(video, os.path.join(sheets, f"{device}-{number}.png"), device, total)

    lines = [f"{device}/{number}.mp4  {preview['title']}  {total:.2f} s  (poster at {at:.2f} s)"]
    for (shot, caption, kind, _), (_, first, last), start, duration, lead, hold in zip(
            shots, clips, starts, durations, leads, holds):
        still = "".join(f" {name} {frames / FPS:.2f}" for name, frames in (("lead", lead), ("hold", hold)) if frames)
        lines.append(f"  {start:6.2f}  {kind or '':<5}  {shot:<14} {first / FPS:5.2f}–{last / FPS:5.2f}"
                     f"  {duration:5.2f} s  {caption}{'  (' + still.strip() + ')' if still else ''}")
    print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shots", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--sheets")
    parser.add_argument("--only", help="previews by number, e.g. 1,3")
    parser.add_argument("--cache", help="a folder that keeps the shots' screens between runs")
    parser.add_argument("devices", nargs="*", default=["iphone", "ipad"])
    args = parser.parse_args()
    for tool in ("ffmpeg", "ffprobe", "swift"):
        if not shutil.which(tool):
            raise SystemExit(f"{tool} not found")
    ratio = contrast(TEXT, BAND)
    if ratio < 4.5:
        raise SystemExit(f"The caption's contrast is {ratio:.1f}:1, under 4.5:1")
    print(f"Captions: {TEXT} on {BAND}, {ratio:.1f}:1")
    for folder in (args.sheets, args.cache):
        if folder:
            os.makedirs(folder, exist_ok=True)
    only = {int(n) for n in args.only.split(",")} if args.only else None
    with tempfile.TemporaryDirectory(prefix="vela-previews-") as work:
        for device in args.devices:
            for number, preview in PREVIEWS[device].items():
                if only and number not in only:
                    continue
                compose(device, number, preview, args.shots, args.out, work, args.sheets, args.cache)


if __name__ == "__main__":
    main()
