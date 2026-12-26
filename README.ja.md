# CopyTube

[繁體中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

**YouTube動画で語学学習：二か国語字幕、単語タップ検索、繰り返し聞き取り。**

> 学習用に共有しています。[YouTube Premium](https://www.youtube.com/premium) の購入で応援してください。YouTube / Google とは無関係です。YouTubeの利用規約を守り、利用する権利のあるコンテンツだけを保存してください。

## こんなときに

- 通勤中に電波がない：動画を端末に保存して、何度でも見直せます。
- 聞き取れない動画：訳文を読み上げて吹き替え代わりに（中・英・日・韓）。複数の音声がある動画は切り替え可能（初期値は原音）。（iPhone / Mac）
- リスニング練習：A-Bリピートと0.5〜5倍速で、一文ずつ。
- 知らない単語：字幕の単語をタップすると活用と例文が出ます（Geminiキーは各自で用意）。
- 学習に集中：広告に邪魔されません。
- 子どもとアニメ：アニメのカテゴリで、話数順に並びます。
- AI翻訳（自分のキー：Gemini または OpenAI互換サービス）：再生中のリアルタイム翻訳も、保存した動画の一括翻訳も。（iPhone / Mac）
- 字幕ファイル：保存時に `.srt` も作成。読み込み・書き出し・時間の調整ができます。カテゴリはドラッグで並べ替え、更新確認は手動でも可能で自動はオフにできます。

## 機能

| 機能 | iPhone / Mac | Windows | Android |
|---|:-:|:-:|:-:|
| 二か国語字幕 | ✅ | ✅ | — |
| 単語検索（Geminiキーが必要） | ✅ | — | — |
| 端末に保存して繰り返し視聴 | ✅ | ✅ | — |
| プレーヤー（倍速・A-B・ピクチャ・イン・ピクチャ） | ✅ | ✅ | — |
| 広告に邪魔されない視聴 | ✅ | ✅ | ✅ |
| カテゴリとお気に入り | ✅ | ✅ | カテゴリのみ |

iPhoneとMacは実際に使用。Windows版は自動ビルドの通過のみ、Android版は実機未確認です。

## iPhoneへのインストール（Mac推奨）

必要なもの：Mac、Xcode（App Storeで無料、iOS 26以降対応）、[Homebrew](https://brew.sh)、iOS 26以降のiPhone、ケーブル、Apple ID（無料で可）。

1. Xcodeを一度開き、**Settings → Accounts** の「+」でApple IDにサインインします。
2. ターミナルで実行します：

       brew install xcodegen
       git clone https://github.com/IaMuSC/CopyTube.git
       cd CopyTube

3. `project.yml` の `bundleIdPrefix: local.mytube` を自分の名前（例 `com.yourname`）に変えて保存し、実行します：

       xcodegen generate && open MyTube.xcodeproj

4. iPhoneをケーブルで接続し、「このコンピュータを信頼」をタップします。
5. iPhoneで **設定 → プライバシーとセキュリティ → デベロッパモード** をオンにし、再起動します。
6. Xcodeでプロジェクトを選び、**Signing & Capabilities** のTeamで自分のApple IDを選びます。
7. Xcode上部で自分のiPhoneを選び、▶を押します。
8. 初回に開けない場合：**設定 → 一般 → VPNとデバイス管理** → 自分のApple ID → 信頼。

無料のApple IDの署名は **7日間** です。切れたら接続してもう一度▶を押します。自動化するには `scripts/device.env.example` を `scripts/device.env` にコピーしてIDを入力し、`scripts/update.sh` を定期実行してください。

## Mac版

    xcodegen generate
    xcodebuild -project MyTube.xcodeproj -scheme MyTube -configuration Release -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
    ditto build/mac/Build/Products/Release-maccatalyst/MyTube.app /Applications/CopyTube.app

## Windows / Android

[Releases](https://github.com/IaMuSC/CopyTube/releases/latest) からダウンロード：Windowsは `.exe`、Androidは `CopyTube.apk`。ストア署名がないため警告が出ます。Androidは更新前に旧版を削除してください。MacなしでiPhoneに入れるには、Forkして `ios-ipa` を実行し、[AltStore](https://altstore.io) を使います。

## 新バージョンの通知

起動時にGitHubで最新版を確認し、あればページを開けます。自動インストールはしません。

## 寄付

役に立ったら、[創世社会福利基金会](https://www.genesis.org.tw/)（台湾）への寄付をご検討ください。寄付は基金会へ直接届きます。作者は受け取らず、同会との提携もありません。

## 使用しているオープンソース

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org), [Electron](https://www.electronjs.org)
