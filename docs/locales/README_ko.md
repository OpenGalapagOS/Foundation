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

아직 쓴 것이 없습니다. 바탕([Libsystem](https://github.com/OpenGalapagOS/Libsystem)) 다음에 씁니다. CFNetwork는 나머지 셋보다 늦게, 창이 있는 첫 앱과 함께 씁니다.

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
| CoreFoundation, Foundation | [swift-corelibs-foundation](https://github.com/swiftlang/swift-corelibs-foundation)과 [swift-foundation](https://github.com/swiftlang/swift-foundation)(Apache-2.0)을 고정한 판으로 받아 작은 패치를 댑니다. 거기에 없는 Objective-C 클래스는 여기서 씁니다 |
| CFNetwork | `URLSession` 은 같은 소스의 `FoundationNetworking` 에서 시작합니다. C로 부르는 쪽을 무엇에서 시작할지는 정하지 않았습니다. Darling의 CFNetwork는 여러 라이선스가 섞여 있어 쓰지 않습니다 |
| Combine | [OpenCombine](https://github.com/OpenCombine/OpenCombine)(MIT)입니다 |

## 경계

- **CFNetwork는 여기에 있습니다.** macOS에서는 `URLSession` 이 CFNetwork의 일부이고, 여기서는 `URLSession` 이 Foundation과 같은 소스에서 시작하기 때문입니다.
- **Swift와 Objective-C의 런타임은 Libsystem에 있습니다.** `dyld` 의 비공개 함수와 서로의 비공개 함수를 씁니다.
- **CoreData와 CoreAutoLayout은 AppKit 레포에 있습니다.** 그 레포가 fork한 원본에 들어 있기 때문입니다. Foundation은 macOS에서처럼 CoreAutoLayout의 이름을 넘겨주기만 합니다.
- **설정 서비스**(`cfprefsd`)와 거기에 말하는 라이브러리는 launchd 레포에 있습니다. CoreFoundation은 그 라이브러리를 부릅니다.

## 기여

일은 `develop` 브랜치에서 하고, `main` 은 PR로 받습니다. PR은 `develop` 에 열어 주십시오. commit 하나에
변경 하나를 담고, 동작이 바뀌면 시험을 함께 넣습니다.

## 라이선스

여기서 쓴 것은 [Apache-2.0](../../LICENSE)입니다. 패치는 고치는 파일의 라이선스를 따릅니다. 받아 오는 소스는
저마다의 라이선스를 지킵니다.

## 상표

Apple과 macOS는 미국과 그 밖의 나라에 등록된 Apple Inc.의 상표입니다.
여기서는 Foundation이 무엇과 호환되는지 말하는 데만 씁니다.
