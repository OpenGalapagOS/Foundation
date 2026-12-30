# Patches

Changes to the sources this repository builds from. Each folder has the name of its source in GalapagOS's
`systems/versions.toml`. The sources themselves are not here: `build.py fetch` gets them at the pinned revision,
and applies the patches.

| Folder | Source | Applies to |
|---|---|---|
| `swift-corelibs-foundation/` | CoreFoundation as the Swift project publishes it | swift-6.3.2-RELEASE, commit `6da8413b9a088eb59badcf0665aa73116db51edf` |
| `CF/` | the last CoreFoundation Apple published | CF-1153.18, commit `dc54c6bb1c1e5e0b9486c1d26dd5bef110b20bf3` |

## swift-corelibs-foundation/0001-build-corefoundation-as-c-for-macos.patch

The published source is made to stand on the Swift runtime. Its headers choose that by themselves, and with it
another layout of every value than macOS has. The patch turns the choice around. Where the source still has
Objective-C for macOS, the C beside it is taken. Patch 0003 brings a part of it back. `CFXMLParser` is not in the
source, so its two classes are left out of the table. `CFLog` writes to the new log in place of the old one, which
nothing here has. This is about GalapagOS and is not to be offered upstream.

## swift-corelibs-foundation/0002-give-room-for-encodings-with-more-than-one-byte.patch

`CFStringGetMaximumSizeForEncoding` said that a character takes one byte in every encoding it does not name.
`CFStringCreateExternalRepresentation` took so much room, and gave nothing for a Korean text in CP949 or EUC-KR.

Text for upstream:

> **Give enough room for encodings with more than one byte for a character**
>
> `CFStringGetMaximumSizeForEncoding` returns the length itself for all encodings without a case of their own.
> For those of East Asia that is half of what is needed, so `CFStringCreateExternalRepresentation` fails for
> `CFSTR("\uAC08")` in `kCFStringEncodingDOSKorean`. ICU knows the size, so ask it.

## swift-corelibs-foundation/0003-send-messages-to-objective-c-objects-on-macos.patch

The published source still says at each place which message goes to an object that is not a value of its own, and the
macros that send it are empty. The patch fills them, and takes back the few places that were left out or commented
out: `CFRetain`, `CFRelease` and the others that take any value, `CFArrayGetValueAtIndex`, and the copies of strings.
A value gets its class when it is made, constant values have theirs from the linker, and weak references end with the
value. Three checks of a changeable string looked into the object without asking whose it is. The messages and the
classes are in `corefoundation/`, and are written here. This is about GalapagOS and is not to be offered upstream.

## swift-corelibs-foundation/0004-make-the-key-of-a-threads-data-before-it-is-used.patch

CoreFoundation keeps data for each thread under a key of pthread. On macOS the published source makes that key only
after the first question for it, which goes to key 0. That one is the thread itself, so the data was written over it.
The patch makes the key when CoreFoundation starts, as for Linux. This is about building it for macOS without the
Swift runtime, and is not to be offered upstream.

## CF/0001-bring-cfmachport-to-the-newer-corefoundation.patch

The Swift project leaves `CFMachPort.c` out, and the run loop on macOS stands on it. The patch replaces what the
newer CoreFoundation no longer has: the old bits of a value, the registration of the class at run time, and the
locks and barriers of 2015. It adds `__CFMachMessageCheckForAndDestroyUnsentMessage`, which the run loop calls. This
is not to be offered upstream.
