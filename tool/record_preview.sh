#!/usr/bin/env bash

set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
adb_bin="$sdk_root/platform-tools/adb"
output_dir="$HOME/bluebubbles-previews"
device_video="/sdcard/bluebubbles-preview.mp4"
probe_video="/sdcard/bluebubbles-recording-check.mp4"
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
if [[ -z "$serial" ]]; then
  serial="$("$adb_bin" devices | awk '$2 == "device" && $1 !~ /^emulator-/ { print $1; exit }')"
fi
if [[ -z "$serial" ]]; then
  echo "Connect a physical Android phone with USB debugging enabled." >&2
  echo "Flutter profile mode cannot run on an Android emulator." >&2
  exit 1
fi
if [[ "$serial" == emulator-* ]]; then
  echo "An emulator cannot run this profile-mode recording." >&2
  exit 1
fi
"$adb_bin" -s "$serial" get-state >/dev/null

installed_preview=0
stay_on_changed=0
cleanup() {
  "$adb_bin" -s "$serial" shell rm -f "$device_video" >/dev/null 2>&1 || true
  "$adb_bin" -s "$serial" shell rm -f "$probe_video" >/dev/null 2>&1 || true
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
}
trap cleanup EXIT

original_stay_on="$("$adb_bin" -s "$serial" shell settings get global stay_on_while_plugged_in | tr -d '\r')"
stay_on_changed=1
"$adb_bin" -s "$serial" shell svc power stayon true
"$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
"$adb_bin" -s "$serial" shell cmd window dismiss-keyguard
sleep 2
echo "Checking screen recording before building..."
if ! "$adb_bin" -s "$serial" shell screenrecord \
  --time-limit 2 "$probe_video"; then
  echo "Screen recording failed. Keep the phone's display on and unlocked, then run this command again." >&2
  exit 1
fi
"$adb_bin" -s "$serial" shell rm -f "$probe_video"

record_size=""
display_size="$("$adb_bin" -s "$serial" shell wm size | tr -d '\r' | sed -nE 's/.*size: ([0-9]+)x([0-9]+).*/\1 \2/p' | tail -n 1)"
if [[ "$display_size" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
  display_width="${BASH_REMATCH[1]}"
  display_height="${BASH_REMATCH[2]}"
  if (( display_width > 1080 )); then
    record_height=$((display_height * 1080 / display_width / 2 * 2))
    record_size="1080x$record_height"
  fi
fi

echo "Preparing the isolated profile-mode preview for $serial..."
bash tool/setup_android.sh
mkdir -p "$output_dir"
for style in ios3 ios17 ios26; do
  for color in green blue; do
    name="bluebubbles-$style-$color.mp4"
    echo "Building and recording $style with $color bubbles..."
    ORG_GRADLE_PROJECT_bluebubblesPreview=true \
      flutter build apk --profile --target lib/preview_capture.dart \
      --dart-define="PREVIEW_STYLE=$style" \
      --dart-define="PREVIEW_COLOR=$color"
    "$adb_bin" -s "$serial" install -r \
      build/app/outputs/flutter-apk/app-profile.apk
    installed_preview=1
    "$adb_bin" -s "$serial" shell am force-stop \
      "$preview_package"
    "$adb_bin" -s "$serial" shell rm -f "$device_video"
    "$adb_bin" -s "$serial" shell input keyevent KEYCODE_WAKEUP
    "$adb_bin" -s "$serial" shell cmd window dismiss-keyguard
    "$adb_bin" -s "$serial" shell am start -n \
      "$preview_package/io.github.bluebubblesapp.bluebubbles.MainActivity"
    sleep 2
    if [[ -n "$record_size" ]]; then
      "$adb_bin" -s "$serial" shell screenrecord \
        --size "$record_size" --bit-rate 4000000 --time-limit 42 "$device_video"
    else
      "$adb_bin" -s "$serial" shell screenrecord \
        --bit-rate 4000000 --time-limit 42 "$device_video"
    fi
    "$adb_bin" -s "$serial" pull "$device_video" "$output_dir/$name"
    "$adb_bin" -s "$serial" shell rm -f "$device_video"
  done
done

echo "Done: six profile-mode videos in $output_dir"
