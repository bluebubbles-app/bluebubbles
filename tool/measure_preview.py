#!/usr/bin/env python3
"""Measure what a preview recording really contains.

For each video this reports the declared frame rate, the duration, the
number of encoded frames and the gaps between their timestamps, then decodes
every frame and compares it with the previous one. A frame counts as a real
change only if some pixel differs clearly (encoder noise on a still image is
ignored). Real changes that follow each other by less than 250 ms belong to
the same movement; inside those movements the script reports the effective
rate of distinct images (median and slow-frame interval). This is the number
that tells whether motion looks fluid, independently of the rate written in
the file. It also reports the longest still period and the first frame, to
check that a recording starts on the right screen (see start_scene_diff).

Requires ffprobe, ffmpeg and numpy.
Usage: python3 tool/measure_preview.py [--first-frame DIR] [--check] [--table] FILE...
With --check, exit with an error if a video moves at fewer than 24 distinct
images per second or does not start on a still screen. With --table, print
a Markdown table instead of JSON lines.
"""

import json
import statistics
import subprocess
import sys

import numpy as np

SAMPLE_W, SAMPLE_H = 108, 240   # comparison grid, aspect 9:20
CHANGE_THRESHOLD = 8            # 0-255 grey levels, above encoder noise
SAME_MOVEMENT_S = 0.25


def run(args, text=True):
    return subprocess.run(args, check=True, capture_output=True, text=text).stdout


def start_scene_diff(frames, times, still_s=2.5):
    """Largest average difference between the opening frames and the frame
    shown at still_s. The scenario keeps the conversation list still for its
    first seconds, so a value above a few grey levels means the recording
    opened on another screen (the home screen or the previous variant)."""
    reference = min(range(len(times)), key=lambda i: abs(times[i] - still_s))
    opening = [i for i, t in enumerate(times) if t < still_s]
    if not opening:
        return None
    return round(max(float(np.abs(frames[i] - frames[reference]).mean())
                     for i in opening), 2)


def describe(path, first_frame_dir=None):
    info = json.loads(run([
        "ffprobe", "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=codec_name,width,height,r_frame_rate",
        "-show_entries", "format=duration", "-of", "json", path,
    ]))
    stream = info["streams"][0]
    duration = float(info["format"]["duration"])
    times = [float(t) for t in run([
        "ffprobe", "-v", "error", "-select_streams", "v:0",
        "-show_entries", "frame=pts_time", "-of", "csv=p=0", path,
    ]).split() if t and t != "N/A"]
    raw = run([
        "ffmpeg", "-v", "error", "-i", path, "-an",
        "-vf", f"scale={SAMPLE_W}:{SAMPLE_H}:flags=area,format=gray",
        "-fps_mode", "passthrough", "-f", "rawvideo", "-",
    ], text=False)
    frames = np.frombuffer(raw, np.uint8).reshape(-1, SAMPLE_H, SAMPLE_W).astype(np.int16)
    count = min(len(frames), len(times))
    frames, times = frames[:count], times[:count]

    gaps = [b - a for a, b in zip(times, times[1:])]
    max_diff = np.abs(np.diff(frames, axis=0)).max(axis=(1, 2))
    change_times = [times[i + 1] for i in np.nonzero(max_diff > CHANGE_THRESHOLD)[0]]

    movement_intervals = []
    for a, b in zip(change_times, change_times[1:]):
        if b - a <= SAME_MOVEMENT_S:
            movement_intervals.append(b - a)
    still_periods = [b - a for a, b in zip([0.0] + change_times, change_times + [duration])]

    if first_frame_dir:
        name = path.rsplit("/", 1)[-1].rsplit(".", 1)[0]
        run(["ffmpeg", "-v", "error", "-y", "-i", path, "-frames:v", "1",
             f"{first_frame_dir}/{name}-first.png"])

    median_interval = statistics.median(movement_intervals) if movement_intervals else None
    slow_interval = (float(np.percentile(movement_intervals, 90))
                     if movement_intervals else None)
    return {
        "file": path.rsplit("/", 1)[-1],
        "codec": stream["codec_name"],
        "size": f'{stream["width"]}x{stream["height"]}',
        "declared_fps": stream["r_frame_rate"],
        "duration_s": round(duration, 2),
        "encoded_frames": len(times),
        "encoded_fps": round(len(times) / duration, 1) if duration else 0,
        "timestamp_gap_median_ms": round(statistics.median(gaps) * 1000, 1) if gaps else None,
        "timestamp_gap_max_ms": round(max(gaps) * 1000, 1) if gaps else None,
        "real_changes": len(change_times),
        "motion_fps_median": round(1 / median_interval, 1) if median_interval else None,
        "motion_fps_p10": round(1 / slow_interval, 1) if slow_interval else None,
        "longest_still_s": round(max(still_periods), 2) if still_periods else None,
        "start_scene_diff": start_scene_diff(frames, times),
    }


if __name__ == "__main__":
    args = sys.argv[1:]
    first_dir = None
    check = table = False
    while args[:1] in (["--first-frame"], ["--check"], ["--table"]):
        if args[0] == "--check":
            check, args = True, args[1:]
        elif args[0] == "--table":
            table, args = True, args[1:]
        else:
            first_dir, args = args[1], args[2:]
    if not args:
        sys.exit(__doc__)
    if table:
        print("| File | Duration | Resolution | Images in file / s | Distinct images / s in motion |")
        print("|---|---|---|---|---|")
    failures = []
    for item in args:
        result = describe(item, first_dir)
        if table:
            print(f'| {result["file"]} | {result["duration_s"]} s | {result["size"]} '
                  f'| {result["encoded_fps"]} | {result["motion_fps_median"]} |')
        else:
            print(json.dumps(result, ensure_ascii=False))
        if (result["motion_fps_median"] or 0) < 24:
            failures.append(f'{result["file"]}: {result["motion_fps_median"]} distinct images/s')
        if result["start_scene_diff"] is None or result["start_scene_diff"] > 6:
            failures.append(f'{result["file"]}: opens on another screen '
                            f'(difference {result["start_scene_diff"]})')
    if check and failures:
        sys.exit("Rejected: " + "; ".join(failures))
