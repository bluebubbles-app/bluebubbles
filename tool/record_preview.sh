#!/usr/bin/env bash

set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
adb_bin="$sdk_root/platform-tools/adb"
output_dir="$HOME/bluebubbles-previews"
probe_video="$output_dir/.capture-check.webm"
preview_package="io.github.bluebubblesapp.bluebubbles.preview"

if [[ ! -x "$adb_bin" ]]; then
  echo "ADB was not found at $adb_bin" >&2
  exit 1
fi
if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter is not available in PATH." >&2
  exit 1
fi

cd "$project_root"
free_kb="$(df -Pk "$project_root" | awk 'NR == 2 { print $4 }')"
if [[ -n "$free_kb" && "$free_kb" -lt 4194304 ]]; then
  echo "Less than 4 GB is free on the project volume; build cancelled." >&2
  exit 1
fi

serial="${1:-}"
if [[ -n "$serial" && "$serial" != emulator-* ]]; then
  echo "This script records an Android emulator, not a physical phone. Run it without the phone serial." >&2
  exit 1
fi
installed_preview=0
stay_on_changed=0
launched_emulator=0
emulator_pid=""
recording=0
display_changed=0
original_size_override=""
original_density_override=""
cleanup() {
  if [[ -n "$serial" ]]; then
    if [[ "$recording" == 1 ]]; then
      "$adb_bin" -s "$serial" emu screenrecord stop >/dev/null 2>&1 || true
    fi
    if [[ "$display_changed" == 1 ]]; then
      "$adb_bin" -s "$serial" shell wm size \
        "${original_size_override:-reset}" >/dev/null 2>&1 || true
      "$adb_bin" -s "$serial" shell wm density \
        "${original_density_override:-reset}" >/dev/null 2>&1 || true
    fi
    if [[ "$installed_preview" == 1 ]]; then
      "$adb_bin" -s "$serial" uninstall "$preview_package" >/dev/null 2>&1 || true
    fi
    if [[ "$stay_on_changed" == 1 ]]; then
      if [[ "$original_stay_on" =~ ^[0-9]+$ ]]; then
        "$adb_bin" -s "$serial" shell settings put global \
          stay_on_while_plugged_in "$original_stay_on" >/dev/null 2>&1 || true
      else
        "$adb_bin" -s "$serial" shell settings delete global \
          stay_on_while_plugged_in >/dev/null 2>&1 || true
      fi
    fi
  fi
  if [[ "$launched_emulator" == 1 ]]; then
    if [[ -n "$serial" ]]; then
      "$adb_bin" -s "$serial" emu kill >/dev/null 2>&1 || true
    fi
    if [[ -n "$emulator_pid" ]]; then
      kill "$emulator_pid" >/dev/null 2>&1 || true
    fi
  fi
  rm -f -- "$probe_video"
}
trap cleanup EXIT

if [[ -z "$serial" ]]; then
  serial="$("$adb_bin" devices | awk '$1 ~ /^emulator-[0-9]+$/ { print $1; exit }')"
fi
if [[ -z "$serial" ]]; then
  emulator_bin="$sdk_root/emulator/emulator"
  if [[ ! -x "$emulator_bin" ]]; then
    echo "Android Emulator was not found at $emulator_bin" >&2
    exit 1
  fi
  avd_name="$("$emulator_bin" -list-avds | awk 'NF { print; exit }')"
  if [[ -z "$avd_name" ]]; then
    echo "No existing Android emulator is configured on this Mac." >&2
    exit 1
  fi
  mkdir -p "$output_dir"
  echo "Starting the existing Android emulator $avd_name..."
  "$emulator_bin" -avd "$avd_name" -no-snapshot-save -no-audio \
    >"$output_dir/emulator-start.log" 2>&1 </dev/null &
  emulator_pid=$!
  launched_emulator=1
fi

for attempt in {1..180}; do
  if [[ -z "$serial" ]]; then
    serial="$("$adb_bin" devices | awk '$1 ~ /^emulator-[0-9]+$/ { print $1; exit }')"
  fi
  if [[ -n "$serial" ]] && \
    [[ "$("$adb_bin" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; then
    break
  fi
  sleep 2
done
if [[ -z "$serial" ]] || \
  [[ "$("$adb_bin" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != 1 ]]; then
  echo "The Android emulator did not finish booting." >&2
  exit 1
fi

size_info="$("$adb_bin" -s "$serial" shell wm size | tr -d '\r')"
density_info="$("$adb_bin" -s "$serial" shell wm density | tr -d '\r')"
original_size_override="$(printf '%s\n' "$size_info" | sed -nE 's/^Override size: ([0-9]+x[0-9]+).*$/\1/p' | tail -n 1)"
original_density_override="$(printf '%s\n' "$density_info" | sed -nE 's/^Override density: ([0-9]+).*$/\1/p' | tail -n 1)"
active_size="${original_size_override:-$(printf '%s\n' "$size_info" | sed -nE 's/^Physical size: ([0-9]+x[0-9]+).*$/\1/p' | tail -n 1)}"
active_density="${original_density_override:-$(printf '%s\n' "$density_info" | sed -nE 's/^Physical density: ([0-9]+).*$/\1/p' | tail -n 1)}"
if [[ ! "$active_size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
  echo "Could not read the emulator's display size." >&2
  exit 1
fi
display_width="${BASH_REMATCH[1]}"
display_height="${BASH_REMATCH[2]}"
if [[ ! "$active_density" =~ ^[0-9]+$ ]]; then
  echo "Could not read the emulator's display density." >&2
  exit 1
fi
record_width="$display_width"
record_height="$display_height"
if (( display_width > 540 )); then
  record_width=540
  record_height=$((display_height * record_width / display_width / 2 * 2))
  record_density=$(( (active_density * record_width + display_width / 2) / display_width ))
  display_changed=1
  "$adb_bin" -s "$serial" shell wm size "${record_width}x${record_height}"
  "$adb_bin" -s "$serial" shell wm density "$record_density"
fi
record_size="${record_width}x${record_height}"
echo "Recording at $record_size to keep the emulator responsive."

original_stay_on="$("$adb_bin" -s "$serial" shell settings get global stay_on_while_plugged_in | tr -d '\r')"
stay_on_changed=1
"$adb_bin" -s "$serial" shell svc power stayon true
"$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
"$adb_bin" -s "$serial" shell cmd window dismiss-keyguard
sleep 2
mkdir -p "$output_dir"
echo "Checking screen recording before building..."
rm -f -- "$probe_video"
if ! "$adb_bin" -s "$serial" emu screenrecord start \
  --size "$record_size" --time-limit 10 "$probe_video"; then
  echo "The emulator's host-side screen recorder is unavailable." >&2
  exit 1
fi
recording=1
sleep 2
"$adb_bin" -s "$serial" emu screenrecord stop
recording=0
if [[ ! -s "$probe_video" ]]; then
  echo "The emulator did not create a test video at $probe_video." >&2
  exit 1
fi
rm -f -- "$probe_video"

echo "Preparing the isolated release-mode preview for $serial..."
bash tool/setup_android.sh
mkdir -p "$output_dir"
for style in ios3 ios17 ios26; do
  for color in green blue; do
    name="bluebubbles-$style-$color.webm"
    video_path="$output_dir/$name"
    echo "Building and recording $style with $color bubbles..."
    ORG_GRADLE_PROJECT_bluebubblesPreview=true \
      flutter build apk --release --target lib/preview_capture.dart \
      --dart-define="PREVIEW_STYLE=$style" \
      --dart-define="PREVIEW_COLOR=$color"
    "$adb_bin" -s "$serial" install -r \
      build/app/outputs/flutter-apk/app-release.apk
    installed_preview=1
    "$adb_bin" -s "$serial" shell am force-stop \
      "$preview_package"
    "$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
    "$adb_bin" -s "$serial" shell cmd window dismiss-keyguard
    "$adb_bin" -s "$serial" logcat -c
    "$adb_bin" -s "$serial" shell am start -W -n \
      "$preview_package/io.github.bluebubblesapp.bluebubbles.MainActivity"
    ready_marker="BLUEBUBBLES_PREVIEW_READY $style $color"
    ready=0
    for attempt in {1..20}; do
      if [[ "$("$adb_bin" -s "$serial" logcat -d -s 'flutter:I' '*:S')" == *"$ready_marker"* ]]; then
        ready=1
        break
      fi
      sleep 1
    done
    if [[ "$ready" != 1 ]]; then
      echo "The $style/$color preview did not signal that its first frame was ready." >&2
      exit 1
    fi
    rm -f -- "$video_path"
    "$adb_bin" -s "$serial" emu screenrecord start \
      --size "$record_size" --time-limit 40 "$video_path"
    recording=1
    sleep 32
    "$adb_bin" -s "$serial" emu screenrecord stop
    recording=0
    if [[ ! -s "$video_path" ]]; then
      echo "The emulator did not create $video_path." >&2
      exit 1
    fi
  done
done

echo "Done: six release-mode videos in $output_dir"
