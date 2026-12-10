# Publishing BlueBubbles

## Website

The static website lives in `docs/`. In the repository's **Settings → Pages**,
choose **Deploy from a branch**, `main`, and `/docs`, then save. GitHub Pages
will serve it at `https://bluebubbles-app.github.io/bluebubbles/`. The site
uses relative asset paths and needs no build or external hosting service.

## Record app previews

On a Mac with Flutter and an Android emulator already installed, run:

```bash
cd ~/bluebubbles
git pull
bash tool/record_preview.sh
```

The script launches an existing emulator if needed, builds the separate
`lib/preview_capture.dart` entry point, and records the actual conversation
screen as it automatically shows a fictional conversation in iOS 3.0, iOS 17,
and iOS 26 styles. It never requests the default SMS role or reads phone
messages. The result is `~/bluebubbles-previews/bluebubbles-all-themes.mp4`;
keep it outside the public repository until it has been reviewed. The script
stops before building when less than 4 GB is free on the project volume.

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
