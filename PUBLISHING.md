# Publishing BlueBubbles

## Website

The website lives in its own repository,
[`bluebubbles-app/bluebubbles-app.github.io`](https://github.com/bluebubbles-app/bluebubbles-app.github.io),
and GitHub Pages serves its `main` branch at `https://bluebubbles-app.github.io/`.
It is a static page with relative asset paths: no build step and no external
hosting service. The old address, `https://bluebubbles-app.github.io/bluebubbles/`,
redirects to it. Changing the app does not require changing the site.

The home page presents the six preview videos (iOS 3.0, iOS 17 and iOS 26,
each with green and blue sent bubbles). Until a recording has been reviewed,
its variant shows a "preview in preparation" state. To publish a reviewed
video, copy it to the site repository's `media/` folder with its existing name
(for example `bluebubbles-ios17-blue.webm`), then change that variant's
`"status"` from `"pending"` to `"ready"` in the `variantes` JSON block at the
end of its `index.html`. Optionally add a still image as `"poster"` and an
H.264 copy as `"mp4"` for older Safari versions. Never mark a provisional
recording as ready.

## Record app previews

On a Mac with Flutter and an existing Android emulator, run:

```bash
cd ~/bluebubbles
git pull
bash tool/record_preview.sh
```

The script starts the first existing AVD that is already initialized and not
running, in read-only mode (`BLUEBUBBLES_AVD` chooses another one). It never
targets a physical phone and never creates an emulator; because the session is
read-only, the display size, preview installation and settings it changes are
discarded when it closes the emulator. While it runs, the emulator keeps a
temporary disk of about 2.5 GB on the Mac. The script prints the free space and
its estimate first, and stops if there is not enough room.

It builds `lib/preview_capture.dart` as a release APK, under a separate
`.preview` application ID that leaves the normal SMS app untouched, and
launches it with Flutter's Skia renderer. Measured on an Apple M4, the default
Impeller renderer needs 31 to 61 ms per frame inside the emulator (every Vulkan
call is translated), which gave 7 to 21 distinct images per second; Skia draws
the same screens in 2 to 18 ms and holds 60 images per second. The emulator
records the display on the Mac at 720 x 1600 and 60 images per second. The app
signals when its first frame is drawn, and its scenario starts only once the
recording runs, so no video opens on the home screen or on the previous
variant.

It records six videos: iOS 3.0, iOS 17 and iOS 26, each with green and blue
sent bubbles (pass variant names such as `ios26-blue` to record only those).
Every video shows the real conversation list, a fictional conversation with
automatic SMS composition and sending, a seven-photo preview gallery that
contains only the supplied images, selection of the rooftop photo with an
English caption, and the Settings screen. The regular app gallery is
unchanged. Everything is in English. It never requests the default SMS role or
reads phone messages or photos.

Results go to `~/bluebubbles-previews/`: `bluebubbles-<variant>.webm` (VP9) and
`.mp4` (H.264) for the website, a `.jpg` still, and the untouched recording in
`raw/`. Web versions keep every recorded image with its timestamp; nothing is
interpolated. Each video is then measured with `tool/measure_preview.py`, which
decodes every frame and rejects a video that moves at fewer than 24 distinct
images per second or opens on another screen. Review the videos before copying
them to the site repository’s `media/` folder.

## Android release

The current repository does not track a generated `android/` directory, a
release signing configuration, or a store-ready package. A release must have a
stable Android application ID, an incremented version in `pubspec.yaml`, and a
private signing key before it can be distributed as an updateable APK or AAB.
Never commit the signing key or its passwords.

To run an optimized build on a connected phone while developing:

```bash
cd ~/bluebubbles
git pull
bash tool/setup_android.sh
flutter run --release -d 28261FDH300DPE
```

For a fresh clone, first run the `flutter create` command in `README.md` to
generate the Android wrapper. A signed store build requires the Flutter
[Android release setup](https://docs.flutter.dev/deployment/android) and
`flutter build appbundle --release` for Google Play. Google Play also requires
the SMS permission declaration and review for a default SMS app.

## F-Droid

An official F-Droid submission is not ready. The current build bundles SF Pro
and Apple Color Emoji. The generator license for Apple Color Emoji does not
license Apple's artwork, and [Apple's published SF font terms](https://developer.apple.com/fonts/)
do not authorize embedding the font in an Android app.
[F-Droid requires redistributable assets](https://fdroid.gitlab.io/jekyll-fdroid/en/docs/Inclusion_Policy/).
Removing a sentence from `NOTICE` does not change those rights. Keep the
attribution accurate while this edition uses those assets. A future F-Droid
build would require assets with compatible licenses and a reproducible build
setup, followed by F-Droid's review.
