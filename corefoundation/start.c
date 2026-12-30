// SPDX-License-Identifier: Apache-2.0
// What Apple's CoreFoundation has and the published one leaves out: its start, its version, and its own names
// for libobjc's autorelease pools.
#include <CoreFoundation/CoreFoundation.h>
#include <objc/objc-internal.h>

// What the compiler takes for `@[]` and `@{}`.
CF_EXPORT CFArrayRef __NSArray0__;
CF_EXPORT CFDictionaryRef __NSDictionary0__;
CFArrayRef __NSArray0__;
CFDictionaryRef __NSDictionary0__;

// Apple's linker is told to run it when the library is loaded.
extern void __CFInitialize(void);
__attribute__((constructor)) static void start(void) {
    __CFInitialize();
    __NSArray0__ = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    __NSDictionary0__ = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                           &kCFTypeDictionaryValueCallBacks);
}

// Programs ask whether it is at least that of a release of macOS. The number of 26.5 is not published where
// this project looks. This one is larger than the published ones, and a guess otherwise.
double kCFCoreFoundationVersionNumber = 4400.0;

CF_EXPORT uintptr_t _CFAutoreleasePoolPush(void);
uintptr_t _CFAutoreleasePoolPush(void) { return (uintptr_t)objc_autoreleasePoolPush(); }
CF_EXPORT void _CFAutoreleasePoolPop(uintptr_t pool);
void _CFAutoreleasePoolPop(uintptr_t pool) { objc_autoreleasePoolPop((void *)pool); }
