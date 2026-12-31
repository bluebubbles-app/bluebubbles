<p align="center">
  <img src=".github/readme/banner.webp" alt="The BlueBubbles conversation screen in the iOS 3.0, iOS 17 and iOS 26 styles" width="760">
</p>

<h1 align="center">BlueBubbles</h1>

<p align="center"><strong>The iPhone’s bubbles. On Android.</strong></p>

<p align="center">
  An SMS and MMS app for Android that recreates Messages from iOS in three styles:
  iOS&nbsp;3.0, iOS&nbsp;17 and iOS&nbsp;26. Blue or green bubbles, dark mode,
  local search, JSON export. Open source, no account, no cloud.
</p>

<p align="center">
  <a href="https://bluebubbles-app.github.io/"><strong>Watch the previews</strong></a>
  ·
  <a href="#install">Install</a>
  ·
  <a href="#whats-missing">What’s missing</a>
</p>

<!-- To add an inline video player, drag an .mp4 from the website repository's
     media/ folder into this file in GitHub's web editor: GitHub uploads it
     and inserts the link. -->

## Screenshots

<table>
  <tr>
    <td align="center"><img src=".github/readme/list-ios26.webp" alt="Conversation list, iOS 26 style" width="240"><br><sub>Conversations · iOS&nbsp;26</sub></td>
    <td align="center"><img src=".github/readme/sms-ios26.webp" alt="Conversation with green sent bubbles, iOS 26 style" width="240"><br><sub>SMS sent · iOS&nbsp;26</sub></td>
    <td align="center"><img src=".github/readme/gallery-ios17.webp" alt="Photo picker open over a conversation, iOS 17 style" width="240"><br><sub>Picking a photo · iOS&nbsp;17</sub></td>
  </tr>
  <tr>
    <td align="center"><img src=".github/readme/mms-ios3.webp" alt="Photo sent as an MMS, iOS 3.0 style" width="240"><br><sub>MMS sent · iOS&nbsp;3.0</sub></td>
    <td align="center"><img src=".github/readme/settings-ios17.webp" alt="Settings screen with interface, icon and bubble options, iOS 17 style" width="240"><br><sub>Settings · iOS&nbsp;17</sub></td>
    <td align="center"><img src=".github/readme/list-ios3.webp" alt="Conversation list, iOS 3.0 style" width="240"><br><sub>Conversations · iOS&nbsp;3.0</sub></td>
  </tr>
</table>

## A real SMS app, not a theme

- **Your default SMS app.** Turn it on from Settings and Android hands it your
  SMS. It reads, receives, sends and deletes text messages, and sends photos
  and voice notes as carrier MMS. You can switch back to your previous app at
  any time in Android’s default-app settings.
- **Three eras, one setting.** iOS&nbsp;3.0, iOS&nbsp;17 or iOS&nbsp;26, with
  blue or green bubbles. Four app icons to choose from.
- **Try it without replacing anything.** The app opens in Preview Mode with
  sample conversations. It asks for SMS access only if you accept.
- **The gestures of Messages.** Swipe a conversation to pin it, mute it or
  delete it. Messages group like on iPhone, with delivery status, and the sent
  and received sounds are included.
- **Tuned your way.** English or French, date order, 12- or 24-hour clock,
  text size, Apple or Android emoji, header transparency.
- **Nothing leaves the phone.** Local search, JSON import and export. No
  account, no server.

<details>
<summary>Full feature list</summary>

- conversation list and pinned conversations;
- local search;
- conversation screen with a contact header;
- incoming and outgoing message bubbles with tails;
- visual message grouping;
- delivery status;
- centered message text and stable bubble geometry;
- animated local message insertion and automatic scrolling;
- swipe actions for pinning, muting, and deleting conversations;
- message composer with a visible send button;
- bundled SF Pro typography and sent/received message sounds;
- light and dark modes based on the Android system setting;
- adjustable translucent/blurred conversation header;
- settings for language, date/time formats, text size, and emoji fallback;
- portable JSON message import/export;
- preview mode with local sample data and no backend;
- Android default-SMS role request from Settings;
- native reading, receiving, sending, deleting, and read-state updates for
  text SMS;
- carrier MMS image/audio sending, receiving, storage, and display;
- BlueBubbles launcher icon and application name.

</details>

## What’s missing

- **Group MMS.** Composing to several recipients is not finished, and
  carrier-independent delivery and read receipts are incomplete.
- **RCS.** Android does not expose a general public RCS API to third-party SMS
  apps, so RCS-only history stays private to its provider.
- **iMessage.** BlueBubbles does not connect to iMessage, an Apple account or
  OpenBubbles, and does not sync anything to the cloud.

## Install

There is no store release yet. You need Flutter 3.24 or later and an Android
phone connected to your computer.

```text
git clone https://github.com/bluebubbles-app/bluebubbles.git
cd bluebubbles
flutter create --platforms=android --project-name bluebubbles --org io.github.bluebubblesapp .
bash tool/setup_android.sh
flutter run --release -d <device-id>
```

The `flutter create` command adds the missing Android wrapper while preserving
the files under `lib/`. The setup script then sets the visible app name to
`BlueBubbles`, installs the native SMS-role components, and generates all
required Android launcher icon sizes from `assets/icon/bluebubbles-circle.png`,
including Android adaptive icons. Run the setup script again after each pull
that changes files under `tool/android_sms/`.

The square and circular source variants are also preserved under `assets/icon/`.

## Preview Mode and SMS mode

The app starts in Preview Mode, so installing it does not replace the phone’s
current SMS app. On first launch, an explanation offers to start Android’s
default-SMS, messages, contacts, MMS-receive, and notification permission flow;
choosing **Not Now** preserves Preview Mode. The same flow remains available
from the three-dot menu under Settings. Android shows its own confirmation
dialog and BlueBubbles asks for SMS permissions only after the role is granted.

The conversation call button opens Android’s dialer with the recipient filled
in, which does not require direct-call permission. Photos use Android’s media
picker and voice recordings are sent as carrier MMS audio attachments.

Sample data remains in `lib/data/demo_data.dart` for Preview Mode. Once the SMS
role and permissions are active, the UI reloads lightweight conversation
summaries from Android’s combined SMS/MMS thread provider, with an SMS-only
fallback. Message history is loaded on demand when a conversation is opened,
and contact thumbnails are read from Android Contacts when permission is
granted. See `SMS_MIGRATION.md` for the completed bridge and the remaining work
before the demo data can be removed completely.

## Website and previews

The website, <https://bluebubbles-app.github.io/>, has its own repository:
[`bluebubbles-app.github.io`](https://github.com/bluebubbles-app/bluebubbles-app.github.io). [`PUBLISHING.md`](PUBLISHING.md)
explains how the preview videos are recorded and checked.

## License and attribution

This project preserves the OpenBubbles Apache 2.0 license for adapted
portions. The Android build includes the GPL-3.0 android-smsmms transport,
bundled under `tool/vendor/android-smsmms`. See `LICENSE` and `NOTICE` for the
separate rights associated with bundled assets, including SF Pro and Apple
Color Emoji.

BlueBubbles is not affiliated with or endorsed by Apple Inc. Apple, iPhone,
iMessage, and iOS are trademarks of Apple Inc.
