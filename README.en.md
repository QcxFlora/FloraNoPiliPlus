<div align="center">

<img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="88" alt="Flora の icon">

# FloraのPiliPlus

**A third-party Bilibili client designed for TV remotes**

Android TV · Windows TV mode · Android phone companion

[Releases](https://github.com/QcxFlora/FloraNoPiliPlus/releases) · [Screenshots](#screenshots) · [Issues](https://github.com/QcxFlora/FloraNoPiliPlus/issues) · [简体中文](README.md)

</div>

## Quick start

Choose an asset for your device from [GitHub Releases](https://github.com/QcxFlora/FloraNoPiliPlus/releases). The app checks for updates there too.

| Device | Asset | How to use it |
| --- | --- | --- |
| Android TV | `FloraNoPiliPlus_TV_armeabi-v7a.apk` or `FloraNoPiliPlus_TV_arm64-v8a.apk` | Install the APK that matches your TV's supported architecture. Move with the D-pad, select with OK, and return with Back. |
| Windows x64 | `FloraNoPiliPlus_Windows_x64.zip` | Extract the entire archive, then run `flora_no_pili_plus.exe`. You can use a keyboard or mouse. |
| Android phone | `FloraNoPiliPlus_Phone_universal.apk` | Connect both devices to the same local network. Open phone pairing in the main app's settings, then scan the QR code. |

Available assets vary by release. If Android reports a signing conflict, back up your settings before uninstalling the old app.

## Screenshots

![FloraのPiliPlus TV interface overview](assets/screenshots/flora-tv-overview.jpg)

Recommendations in dark and light themes, video details, and the site-wide ranking. Rendered with the app's TV interface using public Bilibili titles and covers fetched for the capture.

## Features

- **TV navigation.** Browse recommendations, popular videos, live streams, and favorites with a remote. Search supports a TV Pinyin keyboard.
- **Playback.** TV mode enters fullscreen when playback starts. The bottom controls open episode, quality, and danmaku settings.
- **Phone pairing.** Configure the main app's proxy, run WebDAV backups, or keep the connection active with your phone screen off.

## Credits and license

Forked from [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus), which builds on [PiliPalaX](https://github.com/orz12/PiliPalaX) and [pilipala](https://github.com/guozhigq/pilipala). Remote button feedback takes inspiration from [lilt](https://github.com/chhongzh/lilt). Licensed under [GPL-3.0](LICENSE). This project is unaffiliated with Bilibili.
