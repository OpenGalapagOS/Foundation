// SPDX-License-Identifier: Apache-2.0
// Locales and time zones.
#include "classes.h"

#pragma mark Locales

@implementation NSLocale
- (NSString *)localeIdentifier {
    return [self objectForKey:(id)kCFLocaleIdentifier];
}
- (id)objectForKey:(id)key {
    ABSTRACT;
}

// A subclass says at least its name, and CoreFoundation knows the rest.
- (CFLocaleRef)_copied {
    return CFLocaleCreate(NULL, (CFStringRef)[self localeIdentifier]);
}
- (CFStringRef)_copyDisplayNameForKey:(id)key value:(id)value {
    CFLocaleRef copy = [self _copied];
    CFStringRef name = CFLocaleCopyDisplayNameForPropertyValue(copy, (CFStringRef)key, (CFStringRef)value);
    CFRelease(copy);
    return name;
}
- (CFDictionaryRef)_prefs {
    return NULL;
}
- (Boolean)_doesNotRequireSpecialCaseHandling {
    return false;
}
- (void)_setDoesNotRequireSpecialCaseHandling {
}

- (CFTypeID)_cfTypeID {
    return CFLocaleGetTypeID();
}
- (NSUInteger)hash {
    return [[self localeIdentifier] hash];
}
- (BOOL)isEqual:(id)object {
    return object == self ||
           (is(object, CFLocaleGetTypeID()) && [[self localeIdentifier] isEqual:[object localeIdentifier]]);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
@end

@interface __NSCFLocale : NSLocale
@end
#define LOCALE ((CFLocaleRef)self)
@implementation __NSCFLocale
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription(LOCALE) autorelease];
}
- (NSString *)localeIdentifier {
    return (NSString *)CFLocaleGetIdentifier(LOCALE);
}
- (id)objectForKey:(id)key {
    return key ? (id)CFLocaleGetValue(LOCALE, (CFStringRef)key) : nil;
}
- (CFLocaleRef)_copied {
    return CFRetain(LOCALE);
}
@end

#pragma mark Time zones

@implementation NSTimeZone
- (NSString *)name {
    ABSTRACT;
}
- (NSData *)data {
    ABSTRACT;
}
// A subclass writes the name and the data, and CoreFoundation reads the data.
static CFTimeZoneRef copied(NSTimeZone *zone) {
    return CFTimeZoneCreate(NULL, (CFStringRef)[zone name], (CFDataRef)[zone data]);
}
#define BY_COPY(type, call) \
    CFTimeZoneRef copy = copied(self); \
    type answer = call; \
    CFRelease(copy); \
    return answer
- (CFTimeInterval)_secondsFromGMTForAbsoluteTime:(CFAbsoluteTime)time {
    BY_COPY(CFTimeInterval, CFTimeZoneGetSecondsFromGMT(copy, time));
}
- (CFStringRef)_copyAbbreviationForAbsoluteTime:(CFAbsoluteTime)time {
    BY_COPY(CFStringRef, CFTimeZoneCopyAbbreviation(copy, time));
}
- (Boolean)_isDaylightSavingTimeForAbsoluteTime:(CFAbsoluteTime)time {
    BY_COPY(Boolean, CFTimeZoneIsDaylightSavingTime(copy, time));
}
- (CFTimeInterval)_daylightSavingTimeOffsetForAbsoluteTime:(CFAbsoluteTime)time {
    BY_COPY(CFTimeInterval, CFTimeZoneGetDaylightSavingTimeOffset(copy, time));
}
- (CFTimeInterval)_nextDaylightSavingTimeTransitionAfterAbsoluteTime:(CFAbsoluteTime)time {
    BY_COPY(CFTimeInterval, CFTimeZoneGetNextDaylightSavingTimeTransition(copy, time));
}
- (NSString *)localizedName:(NSTimeZoneNameStyle)style locale:(NSLocale *)locale {
    CFTimeZoneRef copy = copied(self);
    CFStringRef name = CFTimeZoneCopyLocalizedName(copy, (CFTimeZoneNameStyle)style, (CFLocaleRef)locale);
    CFRelease(copy);
    return [(id)name autorelease];
}

- (CFTypeID)_cfTypeID {
    return CFTimeZoneGetTypeID();
}
- (NSUInteger)hash {
    return [[self name] hash];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFTimeZoneGetTypeID()) && [[self name] isEqual:[object name]] &&
                              [[self data] isEqual:[object data]]);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
@end

@interface __NSCFTimeZone : NSTimeZone
@end
#define ZONE ((CFTimeZoneRef)self)
@implementation __NSCFTimeZone
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)name {
    return (NSString *)CFTimeZoneGetName(ZONE);
}
- (NSData *)data {
    return (NSData *)CFTimeZoneGetData(ZONE);
}
- (CFTimeInterval)_secondsFromGMTForAbsoluteTime:(CFAbsoluteTime)time {
    return CFTimeZoneGetSecondsFromGMT(ZONE, time);
}
- (CFStringRef)_copyAbbreviationForAbsoluteTime:(CFAbsoluteTime)time {
    return CFTimeZoneCopyAbbreviation(ZONE, time);
}
- (Boolean)_isDaylightSavingTimeForAbsoluteTime:(CFAbsoluteTime)time {
    return CFTimeZoneIsDaylightSavingTime(ZONE, time);
}
- (CFTimeInterval)_daylightSavingTimeOffsetForAbsoluteTime:(CFAbsoluteTime)time {
    return CFTimeZoneGetDaylightSavingTimeOffset(ZONE, time);
}
- (CFTimeInterval)_nextDaylightSavingTimeTransitionAfterAbsoluteTime:(CFAbsoluteTime)time {
    return CFTimeZoneGetNextDaylightSavingTimeTransition(ZONE, time);
}
- (NSString *)localizedName:(NSTimeZoneNameStyle)style locale:(NSLocale *)locale {
    return [(id)CFTimeZoneCopyLocalizedName(ZONE, (CFTimeZoneNameStyle)style, (CFLocaleRef)locale) autorelease];
}
@end
