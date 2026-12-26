# CopyTube

個人學習用的 YouTube 外殼 App（iPhone、Mac、Windows、Android）。
A personal, learning-only YouTube wrapper.

> **聲明**：本專案與 YouTube / Google 無任何關係，僅供學習與研究。擋廣告和下載影片可能違反 YouTube 服務條款；
> 請只下載你有權保存的內容，風險由使用者自行承擔。
>
> Not affiliated with YouTube or Google. For study only. Blocking ads and downloading may break
> YouTube's Terms of Service; use it at your own risk and only save content you have the right to keep.

## 功能與平台

| 功能 | iPhone / Mac | Windows | Android |
|---|:-:|:-:|:-:|
| 擋廣告、YouTube Music | ✅ | ✅ | ✅ |
| 分類 | ✅（可增刪） | ✅（固定） | ✅（固定） |
| 下載影片與音樂 | ✅ | ✅ | — |
| 內建播放器、字幕、最愛 | ✅ | ✅ | — |
| 雙語字幕、點字查詢（需自備 Gemini 金鑰） | ✅ | — | — |
| 新版本提醒 | ✅ | ✅ | ✅ |

測試程度：iPhone 與 Mac 有實際使用；Windows 只通過自動建置；Android 未在實機測試。

## 安裝

需要自行建置，沒有上架任何商店。

### iPhone（用 Mac 與 Xcode）

    brew install xcodegen
    git clone https://github.com/IaMuSC/CopyTube.git && cd CopyTube
    xcodegen generate && open MyTube.xcodeproj

在 Signing & Capabilities 選自己的 Team。免費 Apple ID 的簽章 7 天到期。

想自動重裝：把 `scripts/device.env.example` 複製成 `scripts/device.env` 填入自己的裝置與 Team ID，
再定時執行 `scripts/update.sh`（程式有變動或簽章剩 4 天內才會重裝）。

### Mac

    xcodegen generate
    xcodebuild -project MyTube.xcodeproj -scheme MyTube -configuration Release -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
    ditto build/mac/Build/Products/Release-maccatalyst/MyTube.app /Applications/CopyTube.app

### Windows / Android / 用 Windows 側載 iPhone

Fork 本專案，到 Actions 分頁手動執行 `windows`、`android` 或 `ios-ipa`，完成後下載產出檔。
`ios-ipa` 的檔案用 [AltStore](https://altstore.io) 安裝。

## 新版本提醒

App 開啟時向 GitHub 查詢最新的 Release（iPhone / Mac 一天最多一次）。有新版只會提醒並開啟網頁，不會自動安裝。
除了向 GitHub 查版本，不會傳送任何使用資料給本專案作者。

## 開發

    node Tests/inject.test.js      # 網頁腳本
    cd desktop && npm test         # Windows 版

## 使用的開源元件

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit)（MIT）、[yt-dlp](https://github.com/yt-dlp/yt-dlp)、
[FFmpeg](https://ffmpeg.org)（透過 ffmpeg-static）、[Electron](https://www.electronjs.org)。
