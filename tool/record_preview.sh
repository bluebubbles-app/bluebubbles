#!/usr/bin/env bash
#
# Records the website previews of BlueBubbles on an Android emulator that is
# already installed on this Mac. It never uses a physical phone and never
# creates an emulator: it starts an existing AVD in read-only mode, so every
# change made for the capture (display size, installed preview, settings) is
# discarded when the emulator stops.
#
# Why it is built this way (measured on an Apple M4, December 2026):
# - Flutter's default Android renderer, Impeller on Vulkan, rasterizes each
#   frame in 31 ms (median) to 61 ms (slowest 10 %) inside the emulator,
#   because every Vulkan call is translated by the emulator. The app was
#   therefore drawing 15 to 30 images per second, and fewer still with the
#   software GPU at full resolution (6.8 per second in the first videos).
#   The same release build drawn with Skia on OpenGL ES takes 2 to 4 ms per
#   frame and keeps up with the 60 Hz display, so the preview is launched
#   with Impeller turned off. Only the capture launch changes: the APK is the
#   normal release build of lib/preview_capture.dart.
# - The emulator's host-side recorder defaults to 24 images per second; it is
#   asked for 60 at 720x1600.
# - The app reports READY only after its first frame is really rasterized and
#   waits for the start signal (the debug.bluebubbles.preview property) before
#   playing, so a video can no longer open on the previous variant or the home
#   screen, and nothing happens before the recording runs.
#
# Usage: tool/record_preview.sh [VARIANT...]
#   VARIANT is ios3-green, ios3-blue, ios17-green, ios17-blue, ios26-green or
#   ios26-blue; without one, all six are recorded.
#   BLUEBUBBLES_AVD chooses the AVD (default: the first one listed that is
#   not already running).
#   BLUEBUBBLES_PREVIEW_DIR chooses the output folder
#   (default: ~/bluebubbles-previews).

set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
adb_bin="$sdk_root/platform-tools/adb"
emulator_bin="$sdk_root/emulator/emulator"
output_dir="${BLUEBUBBLES_PREVIEW_DIR:-$HOME/bluebubbles-previews}"
raw_dir="$output_dir/raw"
preview_package="io.github.bluebubblesapp.bluebubbles.preview"
preview_activity="$preview_package/io.github.bluebubblesapp.bluebubbles.MainActivity"
start_property="debug.bluebubbles.preview"
record_width=720
record_height=1600
record_fps=60

all_variants=(ios3-green ios3-blue ios17-green ios17-blue ios26-green ios26-blue)
variants=("$@")
if [[ ${#variants[@]} == 0 ]]; then
  variants=("${all_variants[@]}")
fi
for variant in "${variants[@]}"; do
  if [[ " ${all_variants[*]} " != *" $variant "* ]]; then
    echo "Unknown variant $variant. Use one of: ${all_variants[*]}" >&2
    exit 1
  fi
done

for tool in "$adb_bin" "$emulator_bin"; do
  if [[ ! -x "$tool" ]]; then
    echo "$tool was not found. Install the Android SDK tools first." >&2
    exit 1
  fi
done
for tool in flutter ffmpeg ffprobe python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$tool is not available in PATH." >&2
    exit 1
  fi
done
if ! python3 -c 'import numpy' 2>/dev/null; then
  echo "Python's numpy module is needed to measure the videos." >&2
  exit 1
fi

cd "$project_root"

# Disk space: a read-only emulator writes its temporary disk to the Mac
# (about 2.5 GB, freed when it stops); a first release build adds about
# 2.5 GB to build/; each variant keeps a raw recording (about 50 MB) and its
# web versions (a few MB).
free_kb="$(df -Pk "$project_root" | awk 'NR == 2 { print $4 }')"
needed_mb=$((2600 + ${#variants[@]} * 60))
if [[ ! -d build/app/intermediates ]]; then
  needed_mb=$((needed_mb + 2500))
fi
echo "Free disk space: $((free_kb / 1024)) MB. Estimated need: about $needed_mb MB" \
  "(of which 2600 MB are temporary)."
if (( free_kb / 1024 < needed_mb + 1024 )); then
  echo "Not enough free space to record safely; nothing was started." >&2
  exit 1
fi

# An AVD that is already running cannot be opened a second time, so pick
# the first one that is not in use.
running_avds=""
for running_serial in $("$adb_bin" devices | awk '$1 ~ /^emulator-[0-9]+$/ { print $1 }'); do
  running_avds+="$("$adb_bin" -s "$running_serial" emu avd name 2>/dev/null | tr -d '\r' | head -n 1)"$'\n'
done
avd_name=""
for candidate in ${BLUEBUBBLES_AVD:-$("$emulator_bin" -list-avds)}; do
  if ! "$emulator_bin" -list-avds | grep -qx -- "$candidate"; then
    echo "The AVD $candidate does not exist." >&2
    exit 1
  fi
  # An AVD that was never started has no user data yet; the emulator would
  # have to create several gigabytes for it, so it is skipped.
  avd_dir="$(sed -nE 's/^path=(.*)$/\1/p' "${ANDROID_AVD_HOME:-$HOME/.android/avd}/$candidate.ini" 2>/dev/null)"
  if [[ ! -f "$avd_dir/userdata-qemu.img" && ! -f "$avd_dir/userdata-qemu.img.qcow2" ]]; then
    continue
  fi
  if ! grep -qx -- "$candidate" <<<"$running_avds"; then
    avd_name="$candidate"
    break
  fi
done
if [[ -z "$avd_name" ]]; then
  echo "No existing, already initialized Android emulator is free on this Mac." >&2
  exit 1
fi

# Use a console port that no running emulator uses.
port=""
running="$("$adb_bin" devices | awk '$1 ~ /^emulator-/ { print $1 }')"
for candidate in $(seq 5560 2 5584); do
  if ! grep -qx "emulator-$candidate" <<<"$running" && \
    ! nc -z 127.0.0.1 "$candidate" >/dev/null 2>&1; then
    port="$candidate"
    break
  fi
done
if [[ -z "$port" ]]; then
  echo "No free emulator port was found." >&2
  exit 1
fi
serial="emulator-$port"

emulator_pid=""
recording=0
cleanup() {
  if [[ "$recording" == 1 ]]; then
    "$adb_bin" -s "$serial" emu screenrecord stop >/dev/null 2>&1 || true
  fi
  if [[ -n "$emulator_pid" ]]; then
    "$adb_bin" -s "$serial" emu kill >/dev/null 2>&1 || true
    for _ in {1..30}; do
      kill -0 "$emulator_pid" 2>/dev/null || break
      sleep 1
    done
    kill "$emulator_pid" >/dev/null 2>&1 || true
    echo "Emulator $avd_name stopped; its read-only session left no change behind."
  fi
}
trap cleanup EXIT

mkdir -p "$output_dir" "$raw_dir"
echo "Starting a read-only session of the existing emulator $avd_name on $serial..."
"$emulator_bin" -avd "$avd_name" -read-only -no-snapshot -no-audio \
  -no-boot-anim -port "$port" -gpu host \
  >"$raw_dir/emulator.log" 2>&1 </dev/null &
emulator_pid=$!

booted=0
for _ in {1..120}; do
  if [[ "$("$adb_bin" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; then
    booted=1
    break
  fi
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    break
  fi
  sleep 2
done
if [[ "$booted" != 1 ]]; then
  echo "The emulator did not finish booting; see $raw_dir/emulator.log" >&2
  exit 1
fi

physical_size="$("$adb_bin" -s "$serial" shell wm size | tr -d '\r' | sed -nE 's/^Physical size: ([0-9]+)x([0-9]+)$/\1/p')"
physical_density="$("$adb_bin" -s "$serial" shell wm density | tr -d '\r' | sed -nE 's/^Physical density: ([0-9]+)$/\1/p')"
if [[ ! "$physical_size" =~ ^[0-9]+$ || ! "$physical_density" =~ ^[0-9]+$ ]]; then
  echo "Could not read the emulator's display." >&2
  exit 1
fi
record_density=$(( (physical_density * record_width + physical_size / 2) / physical_size ))
"$adb_bin" -s "$serial" shell wm size "${record_width}x${record_height}"
"$adb_bin" -s "$serial" shell wm density "$record_density"
"$adb_bin" -s "$serial" shell svc power stayon true
"$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
"$adb_bin" -s "$serial" shell cmd window dismiss-keyguard
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do
  "$adb_bin" -s "$serial" shell settings put global "$scale" 1
done

wait_for_log() {
  local marker="$1" seconds="$2"
  for _ in $(seq 1 $((seconds * 2))); do
    if "$adb_bin" -s "$serial" logcat -d -s 'flutter:I' '*:S' | grep -qF -- "$marker"; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

echo "Preparing the isolated release-mode preview..."
bash tool/setup_android.sh

for variant in "${variants[@]}"; do
  style="${variant%-*}"
  color="${variant#*-}"
  name="bluebubbles-$variant"
  raw_video="$raw_dir/$name.webm"
  echo
  echo "== $variant: release build"
  ORG_GRADLE_PROJECT_bluebubblesPreview=true \
    flutter build apk --release --target lib/preview_capture.dart \
    --dart-define="PREVIEW_STYLE=$style" \
    --dart-define="PREVIEW_COLOR=$color"
  "$adb_bin" -s "$serial" install -r build/app/outputs/flutter-apk/app-release.apk
  "$adb_bin" -s "$serial" shell am force-stop "$preview_package"
  "$adb_bin" -s "$serial" shell setprop "$start_property" wait
  "$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
  "$adb_bin" -s "$serial" logcat -c
  "$adb_bin" -s "$serial" shell am start -W --ez enable-impeller false \
    -n "$preview_activity" >/dev/null
  if ! wait_for_log "BLUEBUBBLES_PREVIEW_READY $style $color" 40; then
    echo "The $variant preview did not draw its first frame." >&2
    exit 1
  fi
  # Let the first frame reach the display before the recorder samples it.
  sleep 1

  echo "== $variant: recording at ${record_width}x${record_height}, $record_fps fps"
  rm -f -- "$raw_video"
  "$adb_bin" -s "$serial" emu screenrecord start \
    --size "${record_width}x${record_height}" --fps "$record_fps" \
    --bit-rate 12M --time-limit 90 "$raw_video" >/dev/null
  recording=1
  sleep 0.5
  "$adb_bin" -s "$serial" shell setprop "$start_property" start
  if ! wait_for_log "BLUEBUBBLES_PREVIEW_STARTED" 5; then
    echo "The $variant preview did not receive the start signal." >&2
    exit 1
  fi
  if ! wait_for_log "BLUEBUBBLES_PREVIEW_DONE $style $color" 80; then
    echo "The $variant scenario did not finish." >&2
    exit 1
  fi
  sleep 1.5
  "$adb_bin" -s "$serial" emu screenrecord stop >/dev/null
  recording=0
  "$adb_bin" -s "$serial" logcat -d -s 'flutter:I' '*:S' | \
    grep -F BLUEBUBBLES_PREVIEW_TIMINGS | sed 's/.*BLUEBUBBLES_PREVIEW_TIMINGS/app frames:/' \
    >"$raw_dir/$name.timings.txt"
  cat "$raw_dir/$name.timings.txt"
  for _ in {1..20}; do
    [[ -s "$raw_video" ]] && break
    sleep 0.5
  done
  if [[ ! -s "$raw_video" ]]; then
    echo "The emulator did not create $raw_video." >&2
    exit 1
  fi

  # Web versions. Every recorded image is kept with its own timestamp
  # (no frame is added or blended); the first 0.3 s, where the recorder's
  # encoder is still settling on quality, is skipped.
  echo "== $variant: web versions"
  ffmpeg -v error -y -ss 0.3 -i "$raw_video" -an -fps_mode passthrough \
    -c:v libvpx-vp9 -crf 34 -b:v 0 -row-mt 1 -deadline good -cpu-used 2 \
    "$output_dir/$name.webm"
  ffmpeg -v error -y -ss 0.3 -i "$raw_video" -an -fps_mode passthrough \
    -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart \
    "$output_dir/$name.mp4"
  ffmpeg -v error -y -ss 1 -i "$raw_video" -frames:v 1 -q:v 4 \
    "$output_dir/$name.jpg"
  python3 tool/measure_preview.py --check "$output_dir/$name.webm" "$output_dir/$name.mp4"
done

echo
echo "Done. Videos in $output_dir:"
table_files=()
for variant in "${variants[@]}"; do
  table_files+=("$output_dir/bluebubbles-$variant.webm")
done
python3 tool/measure_preview.py --table "${table_files[@]}"
