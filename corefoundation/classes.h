// SPDX-License-Identifier: Apache-2.0
// What the files that write the classes have in common.
#pragma once
#include "objects.h"
#include <CoreFoundation/CFLogUtilities.h>
#include <CoreFoundation/CFNumber_Private.h>
#include <CoreFoundation/CFPriv.h>
#include <CoreFoundation/CFRuntime.h>
#include <CoreFoundation/ForFoundationOnly.h>

// Whether an object is of the kind that a CoreFoundation function takes as this type.
CF_INLINE BOOL is(id object, CFTypeID type) { return object && CFGetTypeID((CFTypeRef)object) == type; }

// Throws an exception that names the message.
__attribute__((noreturn, cold, visibility("hidden")))
void _CFObjectThrow(NSString *name, id object, SEL message, const char *why);
#define ABSTRACT _CFObjectThrow(NSInvalidArgumentException, self, _cmd, "the class leaves it to its subclasses")
#define CHECK(condition, why) \
    do { if (!(condition)) _CFObjectThrow(NSInvalidArgumentException, self, _cmd, why); } while (0)
#define CHECK_RANGE(condition, why) \
    do { if (!(condition)) _CFObjectThrow(NSRangeException, self, _cmd, why); } while (0)

// What every value of CoreFoundation answers, whatever its class: a class can not inherit it from two sides.
#define COUNTED_BY_COREFOUNDATION \
    - (id)retain { return (id)_CFNonObjCRetain((CFTypeRef)self); } \
    - (oneway void)release { _CFNonObjCRelease((CFTypeRef)self); } \
    - (NSUInteger)retainCount { return (NSUInteger)CFGetRetainCount((CFTypeRef)self); } \
    - (BOOL)_tryRetain { return _CFTryRetain((CFTypeRef)self) != NULL; } \
    - (BOOL)_isDeallocating { return _CFIsDeallocating((CFTypeRef)self); }
#define KNOWN_BY_COREFOUNDATION \
    - (NSUInteger)hash { return _CFNonObjCHash((CFTypeRef)self); } \
    - (CFTypeID)_cfTypeID { return _CFGetNonObjCTypeID((CFTypeRef)self); }
#define COMPARED_BY_COREFOUNDATION \
    - (BOOL)isEqual:(id)object { return object && _CFNonObjCEqual((CFTypeRef)self, (CFTypeRef)object); }
#define DESCRIBED_BY_COREFOUNDATION \
    - (CFStringRef)_copyDescription { return CFCopyDescription((CFTypeRef)self); } \
    - (NSString *)description { return [(id)CFCopyDescription((CFTypeRef)self) autorelease]; }
CF_PRIVATE CFTypeID _CFGetNonObjCTypeID(CFTypeRef cf);

// What there is for as long as the program runs is not counted.
#define NOT_COUNTED \
    - (id)retain { return self; } \
    - (oneway void)release {} \
    - (id)autorelease { return self; } \
    - (NSUInteger)retainCount { return NSUIntegerMax; } \
    - (BOOL)_tryRetain { return YES; } \
    - (BOOL)_isDeallocating { return NO; }
