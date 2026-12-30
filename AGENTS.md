# AGENTS.md

Guidance for working in this repository.

## Rules

The rules are those of DSX: read
[`AGENTS.md` on the `develop` branch of `thisisthepy/desktop-subsystem-for-everything`](https://github.com/thisisthepy/desktop-subsystem-for-everything/blob/develop/AGENTS.md)
first, all of it. This file has only what is different here.

Every part of GalapagOS keeps these as well:

- **Nothing of Apple's is in it:** no SDK, no file of macOS or iOS, no font, no SF Symbols. What Apple
  publishes as source is fetched at a pinned version and patched, and is not in the repository.
- **A licence is checked file by file before code is taken over.** It has to fit beside Apache-2.0. Code
  that names no licence is not taken, and neither is Darling's code under the GPL-3.0.
- **It runs inside the guest.** What reaches the computer outside is DSX's work.
- **An app built for macOS or iOS runs unchanged**, so names, symbols and class layouts are the same as
  Apple's, and not only the calls.
- **Nothing is made up.** A function that is not written yet says so, and gives no false answer.

The plan, the requirements and the decisions for all parts are in
[GalapagOS](https://github.com/OpenGalapagOS/GalapagOS/tree/develop), on its `develop` branch. When a change needs
a new decision there, say so in the pull request.

## Branches

`main` and `develop`, and no others that stay. Work happens on `develop`, and `main` gets it through a
pull request.

## What to know before a change

- **Done means:** command line programs in Objective-C and in Swift that use Foundation run unchanged, and
  an app loads data over HTTPS and refuses a wrong certificate.
- **Not a fork.** The sources are fetched at a pinned version and patched here. Offer a patch upstream when it
  is of use there.
- **`build.py check` before every pull request.** It builds, compares what is missing with `missing.txt`, and runs
  `tests/programs/`. The bench, the compiler's settings and the checks of the files are Libsystem's, so a change to
  them is made there first and its commit is taken into `revision`.
- **A value of CoreFoundation has the class that `__CFBridgeClasses` in `corefoundation/object.m` gives its type.**
  `CF_IS_OBJC` compares with it: any other class means that the function sends a message instead. So a method of a
  `__NSCF` class may call the function for the same thing, and one of `NSString` or `NSArray` may not, because the
  function would send that message again. `corefoundation/objects.h` has every message CoreFoundation sends.
- **Foundation's headers name only what works.** A message goes into a header together with its method, and
  `tests/headers_test.py` looks for each. Its classes are CoreFoundation's: the files in `foundation/` add categories,
  and give `alloc` a class of their own where a program can tell the difference. Apple's headers are not to be looked
  at: write from what the interface is known to be. `clang-format` with `.clang-format` lays out the `.m` files.
- **An app is bound to the names and the class layouts**, not only to the interface. A test compares them.
- **Foundation passes on CoreAutoLayout's names**, and CoreAutoLayout uses Foundation. So the two
  repositories cannot be built one whole after the other: the order is by library.
- **Darling's CFNetwork must not be used**: its licences are mixed. What to start from is not
  decided.
- **Versions are pinned in one place for all parts**, `systems/versions.toml` of GalapagOS. To take another
  version of a source, change it there first.
- **Fetched sources and build outputs stay out of git**, in `.scratch/` and `build/`.
- **What belongs here and what does not** is in the README, under "Where it ends". Ask
  before a change that moves that line, because another repository changes with it.
