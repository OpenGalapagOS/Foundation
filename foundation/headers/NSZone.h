// SPDX-License-Identifier: Apache-2.0
// Zones of memory, which nothing uses any more: what is asked of one is done with the usual memory.
#import <Foundation/NSObjCRuntime.h>

typedef struct _NSZone NSZone;

#if defined(__OBJC__)
@class NSString;
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSZone *NSDefaultMallocZone(void) NS_AUTOMATED_REFCOUNT_UNAVAILABLE;
FOUNDATION_EXPORT void *NSZoneMalloc(NSZone *_Nullable zone, NSUInteger size) NS_AUTOMATED_REFCOUNT_UNAVAILABLE;
FOUNDATION_EXPORT void *NSZoneCalloc(NSZone *_Nullable zone, NSUInteger count, NSUInteger size)
    NS_AUTOMATED_REFCOUNT_UNAVAILABLE;
FOUNDATION_EXPORT void *NSZoneRealloc(NSZone *_Nullable zone, void *_Nullable room, NSUInteger size)
    NS_AUTOMATED_REFCOUNT_UNAVAILABLE;
FOUNDATION_EXPORT void NSZoneFree(NSZone *_Nullable zone, void *room) NS_AUTOMATED_REFCOUNT_UNAVAILABLE;

FOUNDATION_EXPORT NSUInteger NSPageSize(void);
FOUNDATION_EXPORT NSUInteger NSRoundUpToMultipleOfPageSize(NSUInteger bytes);

// What goes from counting by the compiler to counting by hand, and back.
NS_INLINE CF_RETURNS_RETAINED CFTypeRef _Nullable CFBridgingRetain(id _Nullable object) {
#if __has_feature(objc_arc)
    return (__bridge_retained CFTypeRef)object;
#else
    return object ? CFRetain((CFTypeRef)object) : NULL;
#endif
}
NS_INLINE id _Nullable CFBridgingRelease(CFTypeRef CF_CONSUMED _Nullable value) {
#if __has_feature(objc_arc)
    return (__bridge_transfer id)value;
#else
    return value ? [(id)CFMakeCollectable(value) autorelease] : nil;
#endif
}

NS_ASSUME_NONNULL_END
#endif
