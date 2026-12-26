# CopyTube

[繁體中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

**用 YouTube 影片學語言：雙語字幕、點字查詞、反覆聽讀。**

> 分享學習用，請支持購買 [YouTube Premium](https://www.youtube.com/premium)。本專案與 YouTube / Google 無關；請遵守 YouTube 服務條款，只保存你有權使用的內容。

## 使用情境

- 通勤時沒有網路：先把影片存到裝置，隨時重複觀看。
- 聽不懂的影片：把譯文朗讀出來當配音，可選繁中、英、日、韓；有多音軌的影片可切換音軌（預設原音）。（iPhone / Mac）
- 練聽力：A-B 段落重播、0.5–5 倍速，一句一句跟讀。
- 看不懂的字：直接點字幕裡的單字，看詞性變化和例句（需自備 Gemini 金鑰）。
- 專心上課：不會有廣告的干擾。
- 陪小朋友看卡通學外語：卡通分類，照集數排好。
- AI 翻譯（自備金鑰：Gemini 或 OpenAI 相容服務）：播放時即時翻譯，下載的影片也能整份翻好再看。（iPhone / Mac）
- 字幕檔：下載時一併存成 `.srt`，可匯入、匯出、微調時間。分類可拖曳排序；更新可手動檢查，自動檢查可關閉。

## 功能

| 功能 | iPhone / Mac | Windows | Android |
|---|:-:|:-:|:-:|
| 雙語字幕 | ✅ | ✅ | — |
| 點字查詞（需 Gemini 金鑰） | ✅ | — | — |
| 存到裝置重複觀看 | ✅ | ✅ | — |
| 播放器（倍速、A-B、子母畫面） | ✅ | ✅ | — |
| 觀看不受廣告干擾 | ✅ | ✅ | ✅ |
| 分類與最愛 | ✅ | ✅ | 僅分類 |

iPhone 與 Mac 有實際使用；Windows 只通過自動建置；Android 未在實機測試。

## iPhone 安裝（建議用 Mac）

需要：Mac、Xcode（App Store 免費下載，含 iOS 26 以上支援）、[Homebrew](https://brew.sh)、iOS 26 以上的 iPhone、傳輸線、Apple ID（免費即可）。

1. 打開一次 Xcode，到 **Settings → Accounts** 按「+」登入你的 Apple ID。
2. 打開「終端機」，執行：

       brew install xcodegen
       git clone https://github.com/IaMuSC/CopyTube.git
       cd CopyTube

3. 打開 `project.yml`，把 `bundleIdPrefix: local.mytube` 改成你自己的名稱（例如 `com.yourname`），存檔後執行：

       xcodegen generate && open MyTube.xcodeproj

4. 用傳輸線接上 iPhone，手機上按「信任這部電腦」。
5. iPhone 開啟 **設定 → 隱私權與安全性 → 開發者模式**，依指示重新開機。
6. Xcode 左側點專案 → **Signing & Capabilities** → Team 選你的 Apple ID。
7. Xcode 上方的裝置選你的 iPhone，按 ▶ 執行。
8. 第一次打不開時：iPhone **設定 → 一般 → VPN 與裝置管理** → 點你的 Apple ID → 信任。

免費 Apple ID 的簽章 **7 天**到期，到期後接上手機再按一次 ▶。想自動重裝：複製 `scripts/device.env.example` 成 `scripts/device.env` 填入裝置與 Team ID，定時執行 `scripts/update.sh`。

## Mac 版

    xcodegen generate
    xcodebuild -project MyTube.xcodeproj -scheme MyTube -configuration Release -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
    ditto build/mac/Build/Products/Release-maccatalyst/MyTube.app /Applications/CopyTube.app

## Windows / Android

到 [Releases](https://github.com/IaMuSC/CopyTube/releases/latest) 下載：Windows 用 `.exe`，Android 用 `CopyTube.apk`。兩者都沒有商店簽章，系統會跳出警告；Android 更新前要先移除舊版。沒有 Mac 又要裝 iPhone：Fork 本專案，執行 `ios-ipa`，再用 [AltStore](https://altstore.io) 安裝。

## 新版本提醒

開啟 App 時向 GitHub 查詢最新版本，有新版會提醒並開啟網頁，不會自動安裝。

## 公益捐款

覺得有幫助的話，歡迎捐款給 [財團法人創世社會福利基金會](https://www.genesis.org.tw/)。款項直接給基金會，作者不經手；本專案與該基金會沒有合作關係。

## 使用的開源元件

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org), [Electron](https://www.electronjs.org)
