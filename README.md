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

- **CoreFoundation** is built for x86_64 and arm64, with ICU 76 as `libicucore`. Its functions for strings,
  collections, numbers, dates, languages and property lists give the right answers on both, called in
  Libsystem's bench on Linux (`tests/`). Run loops, timers and streams run there too, on a part of the kernel
  that the bench plays. `missing.txt` has the 56 names its headers have and nothing defines yet.
- Its **strings, collections, numbers, data, dates, character sets, errors, locales, time zones, calendars,
  URLs, attributed strings, timers, streams and null are objects of Objective-C too**, and an object of a
  program's own class can be given to CoreFoundation's functions. A `CFString` takes `NSString`'s messages, and so do `@"text"`,
  `@[ ]`, `@{ }` and `@1`. The classes have the messages that CoreFoundation sends and the most common ones.
  Bundles and the rest are still values without a class of their own.
- **Foundation** has strings, arrays, dictionaries, sets, ordered sets, sets of indexes, numbers, values,
  data, dates, calendars, time zones, locales, character sets, errors, URLs, paths, attributed strings, the
  formatters of numbers, dates and lists, exceptions, assertions and `NSLog`, with their headers. Messages can
  be kept as objects and passed on (`NSInvocation`, `NSProxy`), values read, set and observed by their names,
  and notifications sent within a program and to others. Files and folders are read, written, copied and moved, bundles found
  with their resources in the languages of the user, and settings kept. Objects are written into archives, property
  lists and JSON and made again from them, texts searched with regular expressions, and objects chosen by
  conditions (`NSPredicate`). There are decimal numbers, tables that say whose their objects are, and measures,
  sizes, lengths of time and names of people as text. XML is read by libxml2 and told to a delegate
  (`NSXMLParser`). There are threads, locks, run loops, timers, ports, queues of operations, streams and undo.
  Other programs can be started (`NSTask`), which has not been tried: the bench starts none. A test asks the classes
  for every message the headers name. Work says how far it is (`NSProgress`), and links, phone numbers and
  dates are found in texts (`NSDataDetector`, in English and Korean, without postal addresses). What needs a
  class that is not written yet is not in the headers, as what loads from the network and connections to other
  programs.
- **libxml2 and libz** are the versions Apple published, for Foundation and for the programs that call them
  themselves.
- **CFNetwork and Combine** are not written yet. CFNetwork comes last, with the first apps that have
  windows.

## Building

```sh
uv run --no-project python build.py check    # FOUNDATION_PROCESSORS=arm64 builds for that one alone
```

It needs what [Libsystem](https://github.com/OpenGalapagOS/Libsystem#building) needs, fetches Libsystem at the
commit in `revision` and builds that first. The first lines of `build.py` say what each stage does, where the
files go, and how to use a Libsystem that is there already.

| Path | What it is |
|---|---|
| `build.py` | fetches, builds and checks |
| `revision` | the commits of GalapagOS, whose pins are used, and of Libsystem |
| `tools/frameworks.py` | the files and the settings of each library. The tools that compile, link and check are Libsystem's |
| `patches/` | the changes to the sources, one folder for each |
| `corefoundation/` | our own files of CoreFoundation, with the classes its values are of |
| `foundation/` | Foundation's Objective-C side: the headers in `headers/`, and a file for each kind of class |
| `missing.txt` | what the headers name and nothing defines yet |
| `tests/programs/` | programs for macOS that call the built files |
| `licences/` | the text of ICU's licence, which its source does not have |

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
| CoreFoundation, Foundation | [swift-corelibs-foundation](https://github.com/swiftlang/swift-corelibs-foundation) and [swift-foundation](https://github.com/swiftlang/swift-foundation) (Apache-2.0), at pinned versions with small patches. The Objective-C classes they do not have are written here. `CFMachPort` is from the last CoreFoundation Apple published, CF-1153.18 (APSL-2.0) |
| ICU | [swift-foundation-icu](https://github.com/swiftlang/swift-foundation-icu), which is Apple's ICU with its data |
| libxml2, libz | [libxml2](https://github.com/apple-oss-distributions/libxml2) (MIT) and [zlib](https://github.com/apple-oss-distributions/zlib) (its own licence), as published with macOS 26.5 |
| CFNetwork | not decided. The `FoundationNetworking` of the same source, which has a `URLSession`, is one candidate. Darling's CFNetwork has mixed licences and is not used |
| Combine | [OpenCombine](https://github.com/OpenCombine/OpenCombine) (MIT) |

## Where it ends

- **CFNetwork is here** because the classes of `URLSession` are part of it, and Foundation hands them on. Foundation's source has them too.
- **The Swift and Objective-C runtimes are in Libsystem.** They use private functions of `dyld` and of each other.
- **CoreData and CoreAutoLayout are in AppKit's repository**, because the project it is a fork of has them. Foundation only passes on the names of CoreAutoLayout, as on macOS.
- **The settings service** (`cfprefsd`) and the library that talks to it are in launchd's repository. CoreFoundation calls the library (`corefoundation/preferences.c`). Where the service does not run, it writes the files itself. The same goes for `distnoted` and the distributed center of notifications (`corefoundation/broadcasts.m`), which tells nobody without its service.

## Contributing

Work happens on the `develop` branch, and `main` gets it through a pull request. Open a pull request
against `develop`, with one logical change per commit and a test for every behaviour change.

## License

[Apache-2.0](LICENSE) for what is written here. Each patch has the licence of the file it changes. The fetched
sources keep their own.

## Trademarks

Apple and macOS are trademarks of Apple Inc., registered in the U.S. and other countries.
They are used here only to say what Foundation is compatible with.
