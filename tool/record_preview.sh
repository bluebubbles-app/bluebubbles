#!/usr/bin/env bash

set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
adb_bin="$sdk_root/platform-tools/adb"
emulator_bin="$sdk_root/emulator/emulator"
output_dir="$HOME/bluebubbles-previews"
device_video="/sdcard/bluebubbles-preview.mp4"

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
if [[ -z "$serial" ]]; then
  serial="$("$adb_bin" devices | awk '$1 ~ /^emulator-[0-9]+$/ && $2 == "device" { print $1; exit }')"
fi
if [[ -z "$serial" ]]; then
  if [[ ! -x "$emulator_bin" ]]; then
    echo "No running emulator or Android emulator binary was found." >&2
    exit 1
  fi
  avd="$("$emulator_bin" -list-avds | sed '/^[[:space:]]*$/d' | head -n 1)"
  if [[ -z "$avd" ]]; then
    echo "No existing Android virtual device was found." >&2
    exit 1
  fi
  echo "Starting the existing emulator: $avd"
  "$emulator_bin" -avd "$avd" >/dev/null 2>&1 &
  for _ in {1..90}; do
    serial="$("$adb_bin" devices | awk '$1 ~ /^emulator-[0-9]+$/ && $2 == "device" { print $1; exit }')"
    [[ -n "$serial" ]] && break
    sleep 2
  done
fi
if [[ -z "$serial" ]]; then
  echo "The emulator did not become available in time." >&2
  exit 1
fi

echo "Preparing the recording-only app for $serial..."
bash tool/setup_android.sh
mkdir -p "$output_dir"
for style in ios3 ios17 ios26; do
  for color in green blue; do
    name="bluebubbles-$style-$color.mp4"
    echo "Building and recording $style with $color bubbles..."
    flutter build apk --debug --target lib/preview_capture.dart \
      --dart-define="PREVIEW_STYLE=$style" \
      --dart-define="PREVIEW_COLOR=$color"
    "$adb_bin" -s "$serial" install -r \
      build/app/outputs/flutter-apk/app-debug.apk
    "$adb_bin" -s "$serial" shell am force-stop \
      io.github.bluebubblesapp.bluebubbles
    "$adb_bin" -s "$serial" shell rm -f "$device_video"
    "$adb_bin" -s "$serial" shell am start -n \
      io.github.bluebubblesapp.bluebubbles/io.github.bluebubblesapp.bluebubbles.MainActivity
    "$adb_bin" -s "$serial" shell screenrecord \
      --bit-rate 4000000 --time-limit 36 "$device_video"
    "$adb_bin" -s "$serial" pull "$device_video" "$output_dir/$name"
    "$adb_bin" -s "$serial" shell rm -f "$device_video"
  done
done

echo "Done: six separate videos in $output_dir"
