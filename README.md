# Foundation

**CoreFoundation, Foundation, CFNetwork and Combine for GalapagOS.**

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

**English** · [한국어](docs/locales/README_ko.md)

> Foundation is part of GalapagOS, an independent implementation. It is not affiliated with, endorsed
> by or sponsored by Apple Inc. See [Trademarks](#trademarks).

## What it is

Text, collections, files, dates and the network: what nearly every app for macOS and iOS calls before it
draws anything. This repository is for the frameworks that give an app these, with the same names and the
same classes the app was built against.

[GalapagOS](https://github.com/OpenGalapagOS/GalapagOS) is where the parts are put together and the
version of each is pinned.

## Status

Nothing is written yet. It comes after the base ([Libsystem](https://github.com/OpenGalapagOS/Libsystem)). CFNetwork comes later than the other three, with the first apps that have windows.

## What it holds

| Part | What it does |
|---|---|
| CoreFoundation | the C interface: strings, collections, property lists, run loops |
| Foundation | the Objective-C classes and the Swift types |
| CFNetwork | HTTP, cookies, proxies, and the classes of `URLSession` |
| Combine | values that change over time |

## What it starts from

| Part | Source |
|---|---|
| CoreFoundation, Foundation | [swift-corelibs-foundation](https://github.com/swiftlang/swift-corelibs-foundation) and [swift-foundation](https://github.com/swiftlang/swift-foundation) (Apache-2.0), at pinned versions with small patches. The Objective-C classes they do not have are written here |
| CFNetwork | not decided. The `FoundationNetworking` of the same source, which has a `URLSession`, is one candidate. Darling's CFNetwork has mixed licences and is not used |
| Combine | [OpenCombine](https://github.com/OpenCombine/OpenCombine) (MIT) |

## Where it ends

- **CFNetwork is here** because the classes of `URLSession` are part of it, and Foundation hands them on. Foundation's source has them too.
- **The Swift and Objective-C runtimes are in Libsystem.** They use private functions of `dyld` and of each other.
- **CoreData and CoreAutoLayout are in AppKit's repository**, because the project it is a fork of has them. Foundation only passes on the names of CoreAutoLayout, as on macOS.
- **The settings service** (`cfprefsd`) and the library that talks to it are in launchd's repository. CoreFoundation calls the library.

## Contributing

Work happens on the `develop` branch, and `main` gets it through a pull request. Open a pull request
against `develop`, with one logical change per commit and a test for every behaviour change.

## License

[Apache-2.0](LICENSE) for what is written here. Each patch has the licence of the file it changes. The fetched
sources keep their own.

## Trademarks

Apple and macOS are trademarks of Apple Inc., registered in the U.S. and other countries.
They are used here only to say what Foundation is compatible with.
