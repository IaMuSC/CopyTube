# CopyTube

[繁體中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

**Learn languages with YouTube videos: bilingual subtitles, tap-to-look-up words, repeat listening.**

> Shared for learning. Please support YouTube by buying [YouTube Premium](https://www.youtube.com/premium). Not affiliated with YouTube or Google. Follow YouTube's Terms of Service and only keep content you have the right to use.

## When it helps

- No signal on the commute: keep a video on your device and watch it again any time.
- Hard to follow: have the translation read aloud (Chinese, English, Japanese or Korean), or switch audio track where a video has several (original by default). (iPhone / Mac)
- Listening practice: A-B repeat and 0.5–5× speed, sentence by sentence.
- Unknown words: tap a word in the subtitles for its forms and examples (bring your own Gemini key).
- Stay with the lesson: no ad interruptions.
- Cartoons with kids: a cartoon category with episodes in order.
- AI translation (bring your own key: Gemini or an OpenAI-compatible service): live while playing, or a whole downloaded video ahead of time. (iPhone / Mac)
- Subtitle files: saved as `.srt` with each download; import, export and nudge the timing. Drag categories into your order; check for updates by hand, or turn automatic checks off.

## Features

| Feature | iPhone / Mac | Windows | Android |
|---|:-:|:-:|:-:|
| Bilingual subtitles | ✅ | ✅ | — |
| Word lookup (needs a Gemini key) | ✅ | — | — |
| Keep on device to rewatch | ✅ | ✅ | — |
| Player (speed, A-B, picture in picture) | ✅ | ✅ | — |
| Viewing without ad interruptions | ✅ | ✅ | ✅ |
| Categories and favourites | ✅ | ✅ | Categories only |

Used on iPhone and Mac. The Windows version has only passed automated builds. Android is untested on a real device.

## Install on iPhone (a Mac is recommended)

You need: a Mac, Xcode (free on the App Store, with iOS 26 or later), [Homebrew](https://brew.sh), an iPhone on iOS 26 or later, a cable and an Apple ID (free is fine).

1. Open Xcode once and sign in under **Settings → Accounts** with “+”.
2. Open Terminal and run:

       brew install xcodegen
       git clone https://github.com/IaMuSC/CopyTube.git
       cd CopyTube

3. In `project.yml`, change `bundleIdPrefix: local.mytube` to your own name (for example `com.yourname`), save, then run:

       xcodegen generate && open MyTube.xcodeproj

4. Connect the iPhone by cable and tap “Trust This Computer”.
5. On the iPhone turn on **Settings → Privacy & Security → Developer Mode** and restart when asked.
6. In Xcode select the project → **Signing & Capabilities** → choose your Apple ID as Team.
7. Pick your iPhone at the top of Xcode and press ▶.
8. If it will not open the first time: **Settings → General → VPN & Device Management** → your Apple ID → Trust.

A free Apple ID signature lasts **7 days**; connect the phone and press ▶ again. To automate it, copy `scripts/device.env.example` to `scripts/device.env`, fill in your device and team IDs, and run `scripts/update.sh` on a schedule.

## Mac

    xcodegen generate
    xcodebuild -project MyTube.xcodeproj -scheme MyTube -configuration Release -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
    ditto build/mac/Build/Products/Release-maccatalyst/MyTube.app /Applications/CopyTube.app

## Windows / Android

Download from [Releases](https://github.com/IaMuSC/CopyTube/releases/latest): the `.exe` for Windows, `CopyTube.apk` for Android. Neither has a store signature, so the system will warn you; on Android remove the old version before updating. To install on iPhone without a Mac, fork this project, run `ios-ipa` and use [AltStore](https://altstore.io).

## New version notice

On launch the app asks GitHub for the latest release and offers to open its page. It never installs by itself.

## Charity

If this helps you, consider donating to the [Genesis Social Welfare Foundation](https://www.genesis.org.tw/) (Taiwan). Money goes straight to the foundation; the author handles none of it and has no partnership with them.

## Open-source components

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org), [Electron](https://www.electronjs.org)
