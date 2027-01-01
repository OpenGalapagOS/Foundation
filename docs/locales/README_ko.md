# Foundation

**GalapagOS의 CoreFoundation, Foundation, CFNetwork, Combine입니다.**

[English](../../README.md) · **한국어**

> Foundation은 독립 구현인 GalapagOS의 한 부분입니다. Apple Inc.와 제휴하거나 Apple의 승인이나 후원을
> 받지 않았습니다. [상표](#상표)를 보십시오.

## 무엇인가

문자열, 컬렉션, 파일, 날짜, 네트워크처럼 macOS와 iOS의 앱이 화면을 그리기 전부터 부르는 것입니다. 이
레포는 그것을 주는 프레임워크를, 앱이 빌드될 때 본 것과 같은 이름과 같은 클래스로 만듭니다.

[GalapagOS](https://github.com/OpenGalapagOS/GalapagOS)는 부분들을 합치고 저마다의 판을 고정하는
레포입니다.

## 상태

- **CoreFoundation**을 x86_64와 arm64용으로 짓습니다. ICU 76도 `libicucore` 로 함께 짓습니다. 문자열, 컬렉션,
  숫자, 날짜, 언어, 속성 목록의 함수를 Linux에 있는 Libsystem의 시험대에서 불러 보면 두 프로세서에서 맞는 답을
  냅니다(`tests/`). 실행 루프, 타이머, 스트림도 시험대가 흉내 내는 커널 위에서 돌아갑니다. 헤더에는 있고 아직 만들지 않은 이름 56개는 `missing.txt` 에 있습니다.
- **문자열, 컬렉션, 숫자, 데이터, 날짜, 문자 집합, 오류, 로캘, 시간대, 달력, URL, 서식 있는 문자열, 타이머, 스트림, 널은
  Objective-C의 객체이기도 합니다.** 프로그램이 직접 만든 클래스의 객체를 CoreFoundation의 함수에 넘길 수도
  있습니다. `CFString` 은 `NSString` 의 메시지를 받고, `@"text"`, `@[ ]`, `@{ }`, `@1` 도 됩니다. 클래스에는
  CoreFoundation이 보내는 메시지와 가장 흔한 메시지가 있습니다. 번들 같은 나머지 값은 아직 자기 클래스가
  없습니다.
- **Foundation**에는 문자열, 배열, 딕셔너리, 집합, 순서가 있는 집합, 인덱스의 집합, 숫자, 값, 데이터, 날짜,
  달력, 시간대, 로캘, 문자 집합, 오류, URL, 경로, 서식 있는 문자열, 숫자와 날짜와 목록의 형식 지정, 예외,
  검사(assertion), `NSLog` 가 헤더와 함께 있습니다. 메시지를 객체로 담아 다른 객체에 넘기고(`NSInvocation`,
  `NSProxy`), 값을 이름으로 읽고 쓰고 지켜보고, 프로그램 안에서 알림을 보낼 수도 있습니다. 파일과 폴더를 읽고
  쓰고 복사하고 옮기고, 번들과 그 안의 자원을 사용자의 언어로 찾고, 설정을 보관합니다. 객체를 보관 파일, 속성
  목록, JSON으로 적었다가 다시 만들고, 정규식으로 글을 찾고, 조건식(`NSPredicate`)으로 객체를 고릅니다. 십진수,
  담은 객체의 주인을 정할 수 있는 표, 측정값과 파일 크기와 시간의 길이와 사람 이름을 글로 만드는 클래스도
  있습니다. XML은 libxml2가 읽어 델리게이트에게 알려 줍니다(`NSXMLParser`). 스레드, 잠금, 실행 루프, 타이머, 포트,
  작업 대기열, 스트림, 실행 취소도 있습니다. 다른 프로그램을 띄우는 `NSTask` 는 썼지만 시험대가 프로그램을 띄우지
  못해서 아직 돌려 보지 못했습니다. 헤더에 적힌 메시지가 클래스에 모두 있는지를 시험이 확인합니다. 아직 없는
  클래스가 필요한 것은 헤더에도 없습니다. 네트워크에서 읽는 것과 다른 프로그램과의 연결이 그렇습니다. 일이 얼마나 되었는지는 `NSProgress` 가 말하고, 글에서 링크, 전화번호, 날짜를 찾는 일은 `NSDataDetector` 가 영어와 한국어로 합니다. 우편 주소는 찾지 못합니다.
- **libxml2와 libz**는 Apple이 공개한 판입니다. Foundation이 쓰고, 직접 부르는 프로그램도 씁니다.
- **CFNetwork, Combine**은 아직 쓰지 않았습니다. CFNetwork는 창이 있는 첫 앱과 함께 마지막에 씁니다.

## 짓는 법

```sh
uv run --no-project python build.py check    # FOUNDATION_PROCESSORS=arm64면 그것만 짓습니다
```

[Libsystem](https://github.com/OpenGalapagOS/Libsystem)에 필요한 것이 여기에도 필요합니다. `revision` 에 적힌
Libsystem을 받아 먼저 짓습니다. 단계마다 하는 일과, 이미 지어 둔 Libsystem을 쓰는 법은 `build.py` 의 첫머리에
있습니다. 파일마다 하는 일은 영어 README의 표에 있습니다.

## 담는 것

| 부분 | 하는 일 |
|---|---|
| CoreFoundation | C로 부르는 문자열, 컬렉션, 속성 목록, 실행 루프입니다 |
| Foundation | Objective-C 클래스와 Swift 타입입니다 |
| CFNetwork | HTTP, 쿠키, 프록시와 `URLSession` 의 클래스입니다 |
| Combine | 시간에 따라 바뀌는 값을 다룹니다 |

## 시작하는 곳

| 부분 | 소스 |
|---|---|
| CoreFoundation, Foundation | [swift-corelibs-foundation](https://github.com/swiftlang/swift-corelibs-foundation)과 [swift-foundation](https://github.com/swiftlang/swift-foundation)(Apache-2.0)을 고정한 판으로 받아 작은 패치를 댑니다. 거기에 없는 Objective-C 클래스는 여기서 씁니다. `CFMachPort` 는 Apple이 마지막으로 공개한 CoreFoundation인 CF-1153.18(APSL-2.0)의 것입니다 |
| ICU | Apple의 ICU와 그 자료가 든 [swift-foundation-icu](https://github.com/swiftlang/swift-foundation-icu)입니다 |
| libxml2, libz | macOS 26.5와 함께 공개된 [libxml2](https://github.com/apple-oss-distributions/libxml2)(MIT)와 [zlib](https://github.com/apple-oss-distributions/zlib)(zlib 라이선스) |
| CFNetwork | 정하지 않았습니다. `URLSession` 이 있는 같은 소스의 `FoundationNetworking` 이 후보의 하나입니다. Darling의 CFNetwork는 여러 라이선스가 섞여 있어 쓰지 않습니다 |
| Combine | [OpenCombine](https://github.com/OpenCombine/OpenCombine)(MIT)입니다 |

## 경계

- **CFNetwork는 여기에 있습니다.** `URLSession` 의 클래스가 CFNetwork의 일부이고 Foundation이 그것을 넘겨주기 때문입니다. Foundation의 소스에도 함께 들어 있습니다.
- **Swift와 Objective-C의 런타임은 Libsystem에 있습니다.** `dyld` 의 비공개 함수와 서로의 비공개 함수를 씁니다.
- **CoreData와 CoreAutoLayout은 AppKit 레포에 있습니다.** 그 레포가 fork한 원본에 들어 있기 때문입니다. Foundation은 macOS에서처럼 CoreAutoLayout의 이름을 넘겨주기만 합니다.
- **설정 서비스**(`cfprefsd`)와 거기에 말하는 라이브러리는 launchd 레포에 있습니다. CoreFoundation은 그 라이브러리를 부르고(`corefoundation/preferences.c`), 서비스가 없으면 파일을 직접 씁니다. 다른 프로그램에 내용이 있는 알림을 보내는 `distnoted` 도 launchd 레포에 있고, `corefoundation/broadcasts.m` 이 그것을 부릅니다.

## 기여

일은 `develop` 브랜치에서 하고, `main` 은 PR로 받습니다. PR은 `develop` 에 열어 주십시오. commit 하나에
변경 하나를 담고, 동작이 바뀌면 시험을 함께 넣습니다.

## 라이선스

여기서 쓴 것은 [Apache-2.0](../../LICENSE)입니다. 패치는 고치는 파일의 라이선스를 따릅니다. 받아 오는 소스는
저마다의 라이선스를 지킵니다.

## 상표

Apple과 macOS는 미국과 그 밖의 나라에 등록된 Apple Inc.의 상표입니다.
여기서는 Foundation이 무엇과 호환되는지 말하는 데만 씁니다.
