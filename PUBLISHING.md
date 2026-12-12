# Publishing BlueBubbles

## Website

The static website lives in `docs/`. In the repository's **Settings → Pages**,
choose **Deploy from a branch**, `main`, and `/docs`, then save. GitHub Pages
will serve it at `https://bluebubbles-app.github.io/bluebubbles/`. The site
uses relative asset paths and needs no build or external hosting service.

## Record app previews

On a Mac with Flutter and an existing Android emulator, run:

```bash
cd ~/bluebubbles
git pull
bash tool/record_preview.sh
```

The script uses a running emulator or starts the first existing AVD. It never
targets a physical phone. It builds `lib/preview_capture.dart` as a release
APK and installs it under a separate `.preview` application ID, leaving the
normal SMS app untouched. It removes the preview installation when finished
and closes the emulator only if it started it. The emulator records directly
on the Mac, avoiding video encoding inside the virtual Android device. For the
recording, it temporarily reduces an existing emulator's display to 540 pixels
wide with matching density and restores both settings afterward. It waits for
the new preview's first frame before starting capture. It records six
individual videos:
iOS 3.0, iOS 17, and iOS 26, each with green and blue sent bubbles. Every video
shows the real conversation list, a fictional conversation with automatic SMS
composition and sending, a seven-photo preview gallery that contains only the
supplied images, selection of the rooftop photo with an English caption, and
the Settings screen. The regular app gallery is unchanged. Everything is in
English. It never
requests the default SMS role or reads phone messages or photos. The files are
saved in `~/bluebubbles-previews/` as `bluebubbles-ios3-green.webm` and the
corresponding names for the other five variants. Each recording lasts about
32 seconds; the build reuses one APK output. Keep
the videos outside the public repository until they have been reviewed. The
script stops before building when less than 4 GB is free on the project volume.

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
