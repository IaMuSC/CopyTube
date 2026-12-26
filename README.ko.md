# CopyTube

[繁體中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

**YouTube 영상으로 언어 학습: 이중 자막, 단어 탭 검색, 반복 듣기.**

> 학습용으로 공유합니다. [YouTube Premium](https://www.youtube.com/premium) 구매로 응원해 주세요. YouTube / Google과 무관합니다. YouTube 서비스 약관을 지키고, 이용 권한이 있는 콘텐츠만 저장하세요.

## 이럴 때 좋아요

- 출퇴근길에 인터넷이 없을 때: 영상을 기기에 저장해 두고 반복해서 봅니다.
- 알아듣기 어려운 영상: 번역문을 소리 내어 읽어 더빙처럼 듣습니다(중·영·일·한). 음성이 여러 개인 영상은 바꿀 수 있습니다(기본은 원음). (iPhone / Mac)
- 듣기 연습: A-B 구간 반복과 0.5–5배속으로 한 문장씩.
- 모르는 단어: 자막의 단어를 탭하면 활용과 예문이 나옵니다(Gemini 키는 직접 준비).
- 수업에 집중: 광고의 방해가 없습니다.
- 아이와 만화로 외국어: 만화 분류에서 회차 순으로 정렬됩니다.
- AI 번역(본인 키: Gemini 또는 OpenAI 호환 서비스): 재생 중 실시간 번역, 저장한 영상은 미리 전체 번역. (iPhone / Mac)
- 자막 파일: 저장할 때 `.srt`도 함께 저장하며 가져오기, 내보내기, 시간 조정이 가능합니다. 분류는 끌어서 순서를 바꾸고, 업데이트는 직접 확인하거나 자동 확인을 끌 수 있습니다.

## 기능

| 기능 | iPhone / Mac | Windows | Android |
|---|:-:|:-:|:-:|
| 이중 자막 | ✅ | ✅ | — |
| 단어 검색(Gemini 키 필요) | ✅ | — | — |
| 기기에 저장해 다시 보기 | ✅ | ✅ | — |
| 플레이어(배속, A-B, PiP) | ✅ | ✅ | — |
| 광고 방해 없는 시청 | ✅ | ✅ | ✅ |
| 분류와 즐겨찾기 | ✅ | ✅ | 분류만 |

iPhone과 Mac은 실제로 사용 중입니다. Windows 버전은 자동 빌드만 통과했고, Android는 실기기에서 확인하지 않았습니다.

## iPhone 설치(Mac 권장)

준비물: Mac, Xcode(App Store 무료, iOS 26 이상 지원), [Homebrew](https://brew.sh), iOS 26 이상 iPhone, 케이블, Apple ID(무료 가능).

1. Xcode를 한 번 열고 **Settings → Accounts**에서 “+”로 Apple ID에 로그인합니다.
2. 터미널에서 실행합니다:

       brew install xcodegen
       git clone https://github.com/IaMuSC/CopyTube.git
       cd CopyTube

3. `project.yml`의 `bundleIdPrefix: local.mytube`를 본인 이름(예: `com.yourname`)으로 바꿔 저장한 뒤 실행합니다:

       xcodegen generate && open MyTube.xcodeproj

4. iPhone을 케이블로 연결하고 “이 컴퓨터를 신뢰”를 누릅니다.
5. iPhone에서 **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켜고 재시동합니다.
6. Xcode에서 프로젝트 선택 → **Signing & Capabilities** → Team에서 본인 Apple ID를 고릅니다.
7. Xcode 상단에서 본인 iPhone을 고르고 ▶를 누릅니다.
8. 처음에 열리지 않으면: **설정 → 일반 → VPN 및 기기 관리** → 본인 Apple ID → 신뢰.

무료 Apple ID 서명은 **7일** 동안 유효합니다. 만료되면 연결하고 ▶를 다시 누르세요. 자동화하려면 `scripts/device.env.example`을 `scripts/device.env`로 복사해 ID를 넣고 `scripts/update.sh`를 주기적으로 실행합니다.

## Mac 버전

    xcodegen generate
    xcodebuild -project MyTube.xcodeproj -scheme MyTube -configuration Release -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
    ditto build/mac/Build/Products/Release-maccatalyst/MyTube.app /Applications/CopyTube.app

## Windows / Android

[Releases](https://github.com/IaMuSC/CopyTube/releases/latest)에서 내려받으세요: Windows는 `.exe`, Android는 `CopyTube.apk`. 스토어 서명이 없어 경고가 뜹니다. Android는 업데이트 전에 이전 버전을 삭제하세요. Mac 없이 iPhone에 설치하려면 Fork한 뒤 `ios-ipa`를 실행하고 [AltStore](https://altstore.io)를 사용합니다.

## 새 버전 알림

앱을 열 때 GitHub에서 최신 버전을 확인하고, 있으면 해당 페이지를 열어 줍니다. 자동 설치는 하지 않습니다.

## 기부

도움이 되었다면 [창세 사회복지기금회](https://www.genesis.org.tw/)(대만)에 기부해 주세요. 기부금은 재단에 직접 전달되며 작성자는 받지 않고, 재단과 제휴 관계도 없습니다.

## 사용한 오픈소스

[YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org), [Electron](https://www.electronjs.org)
