#!/usr/bin/env bash
# Builds the signed release APKs for a GitHub release and checks them.
#
#   bash tool/build_release.sh
#
# Needs the release keystore (BLUEBUBBLES_KEYSTORE, default
# ~/.bluebubbles-signing/release.jks) and its password in the macOS Keychain
# under the service "bluebubbles-release-keystore". The password is passed to
# Gradle through the environment only and is never printed or written.
# Output: dist/v<version>/ with one APK per ABI, a universal APK and SHA256SUMS.

set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

keystore="${BLUEBUBBLES_KEYSTORE:-$HOME/.bluebubbles-signing/release.jks}"
keychain_service="bluebubbles-release-keystore"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
build_tools="$(ls -d "$sdk"/build-tools/* | sort -V | tail -1)"
apksigner="$build_tools/apksigner"
aapt2="$build_tools/aapt2"

for tool in flutter keytool unzip shasum security "$apksigner" "$aapt2"; do
  command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done
[[ -f "$keystore" ]] || { echo "Release keystore not found: $keystore" >&2; exit 1; }

version="$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)"
out="dist/v$version"

free_mb="$(df -Pm "$project_root" | awk 'NR==2 {print $4}')"
need_mb=600
[[ -d build/app/intermediates ]] || need_mb=$((need_mb + 2500))
echo "Free disk: ${free_mb} MB. Estimated extra space: about ${need_mb} MB."
if (( free_mb < need_mb + 1024 )); then
  echo "Not enough free disk space for the release build." >&2
  exit 1
fi

if ! BLUEBUBBLES_KEYSTORE_PASSWORD="$(security find-generic-password \
    -s "$keychain_service" -w 2>/dev/null)"; then
  echo "No Keychain password under the service $keychain_service." >&2
  exit 1
fi
export BLUEBUBBLES_KEYSTORE="$keystore" BLUEBUBBLES_KEYSTORE_PASSWORD

bash tool/setup_android.sh

rm -rf "$out"
mkdir -p "$out"

# Never pass --debug or --profile here: both are slow, unoptimized builds.
flutter build apk --release --split-per-abi
for abi in arm64-v8a armeabi-v7a x86_64; do
  cp "build/app/outputs/flutter-apk/app-$abi-release.apk" \
    "$out/bluebubbles-$version-$abi.apk"
done
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk \
  "$out/bluebubbles-$version-universal.apk"

unset BLUEBUBBLES_KEYSTORE_PASSWORD

expected_cert="$(keytool -printcert -jarfile "$out/bluebubbles-$version-universal.apk" \
  2>/dev/null | sed -n 's/^Owner: //p' | sed -n 1p)"
# Capture each tool's output before matching it: with pipefail, `grep -q`
# closing a pipe early would make the producer fail and invert the check.
for apk in "$out"/*.apk; do
  name="$(basename "$apk")"
  certs="$("$apksigner" verify --print-certs "$apk")"
  badging="$("$aapt2" dump badging "$apk")"
  listing="$(unzip -l "$apk")"
  if grep -q 'CN=Android Debug' <<<"$certs"; then
    echo "$name is signed with the debug key." >&2; exit 1
  fi
  if grep -q 'application-debuggable' <<<"$badging"; then
    echo "$name is debuggable." >&2; exit 1
  fi
  # A release build ships the AOT-compiled Dart code as libapp.so; a debug
  # build ships a JIT kernel blob instead.
  if ! grep -q 'lib/.*/libapp.so' <<<"$listing"; then
    echo "$name has no AOT-compiled Dart code." >&2; exit 1
  fi
  if grep -q 'kernel_blob.bin' <<<"$listing"; then
    echo "$name contains a debug kernel." >&2; exit 1
  fi
  echo "$name: release, AOT, signed by ${expected_cert:-unknown}"
done

(cd "$out" && shasum -a 256 ./*.apk | sed 's# \./# #' > SHA256SUMS)
summary="$("$aapt2" dump badging "$out/bluebubbles-$version-universal.apk")"
echo "${summary%%$'\n'*}"
ls -lh "$out"
