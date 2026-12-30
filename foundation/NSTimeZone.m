// SPDX-License-Identifier: Apache-2.0
// The messages of time zones that CoreFoundation does not send. CoreFoundation has the class.
#import "common.h"

extern CFStringRef __CFTimeZoneCopyDataVersionString(void);

NSNotificationName const NSSystemTimeZoneDidChangeNotification = @"kCFTimeZoneSystemTimeZoneDidChangeNotification";

#define ZONE ((CFTimeZoneRef)self)

@implementation NSTimeZone (NSExtendedTimeZone)
- (NSInteger)secondsFromGMTForDate:(NSDate *)date {
    return (NSInteger)CFTimeZoneGetSecondsFromGMT(ZONE, [date timeIntervalSinceReferenceDate]);
}
- (NSString *)abbreviationForDate:(NSDate *)date {
    return [(id)CFTimeZoneCopyAbbreviation(ZONE, [date timeIntervalSinceReferenceDate]) autorelease];
}
- (BOOL)isDaylightSavingTimeForDate:(NSDate *)date {
    return CFTimeZoneIsDaylightSavingTime(ZONE, [date timeIntervalSinceReferenceDate]);
}
- (NSTimeInterval)daylightSavingTimeOffsetForDate:(NSDate *)date {
    return CFTimeZoneGetDaylightSavingTimeOffset(ZONE, [date timeIntervalSinceReferenceDate]);
}
- (NSDate *)nextDaylightSavingTimeTransitionAfterDate:(NSDate *)date {
    CFAbsoluteTime time = CFTimeZoneGetNextDaylightSavingTimeTransition(ZONE, [date timeIntervalSinceReferenceDate]);
    return time ? [NSDate dateWithTimeIntervalSinceReferenceDate:time] : nil;
}

- (NSInteger)secondsFromGMT {
    return [self secondsFromGMTForDate:[NSDate date]];
}
- (NSString *)abbreviation {
    return [self abbreviationForDate:[NSDate date]];
}
- (BOOL)isDaylightSavingTime {
    return [self isDaylightSavingTimeForDate:[NSDate date]];
}
- (NSTimeInterval)daylightSavingTimeOffset {
    return [self daylightSavingTimeOffsetForDate:[NSDate date]];
}
- (NSDate *)nextDaylightSavingTimeTransition {
    return [self nextDaylightSavingTimeTransitionAfterDate:[NSDate date]];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ (%@) offset %ld%s", [self name], [self abbreviation], [self secondsFromGMT],
                                      [self isDaylightSavingTime] ? " (Daylight)" : ""];
}
- (BOOL)isEqualToTimeZone:(NSTimeZone *)zone {
    return [self isEqual:zone];
}

+ (NSTimeZone *)systemTimeZone {
    return [(id)CFTimeZoneCopySystem() autorelease];
}
+ (void)resetSystemTimeZone {
    CFTimeZoneResetSystem();
}
+ (NSTimeZone *)defaultTimeZone {
    return [(id)CFTimeZoneCopyDefault() autorelease];
}
+ (void)setDefaultTimeZone:(NSTimeZone *)zone {
    CFTimeZoneSetDefault((CFTimeZoneRef)zone);
}
+ (NSArray *)knownTimeZoneNames {
    return [(id)CFTimeZoneCopyKnownNames() autorelease];
}
+ (NSDictionary *)abbreviationDictionary {
    return [(id)CFTimeZoneCopyAbbreviationDictionary() autorelease];
}
+ (void)setAbbreviationDictionary:(NSDictionary *)dictionary {
    CFTimeZoneSetAbbreviationDictionary((CFDictionaryRef)dictionary);
}
+ (NSString *)timeZoneDataVersion {
    return [(id)__CFTimeZoneCopyDataVersionString() autorelease];
}
@end

#pragma mark The local time zone

// It is what the default one is at the time it is asked, and not at the time it was given.
@interface __NSLocalTimeZone : NSTimeZone
@end
@implementation __NSLocalTimeZone
- (NSString *)name {
    return [[NSTimeZone defaultTimeZone] name];
}
- (NSData *)data {
    return [[NSTimeZone defaultTimeZone] data];
}
- (NSString *)description {
    return [@"Local Time Zone (" stringByAppendingFormat:@"%@)", [[NSTimeZone defaultTimeZone] description]];
}
@end

@implementation NSTimeZone (NSTimeZoneCreation)
+ (NSTimeZone *)localTimeZone {
    static NSTimeZone *local;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ local = [[__NSLocalTimeZone alloc] init]; });
    return local;
}
- (instancetype)initWithName:(NSString *)name data:(NSData *)data {
    return [super init];
}
- (instancetype)initWithName:(NSString *)name {
    return [self initWithName:name data:nil];
}
+ (instancetype)timeZoneWithName:(NSString *)name data:(NSData *)data {
    return [[[self alloc] initWithName:name data:data] autorelease];
}
+ (instancetype)timeZoneWithName:(NSString *)name {
    return [[[self alloc] initWithName:name] autorelease];
}
+ (instancetype)timeZoneForSecondsFromGMT:(NSInteger)seconds {
    return [(id)CFTimeZoneCreateWithTimeIntervalFromGMT(NULL, seconds) autorelease];
}
+ (instancetype)timeZoneWithAbbreviation:(NSString *)abbreviation {
    CHECK(abbreviation, "there is no abbreviation");
    NSString *name = [[self abbreviationDictionary] objectForKey:abbreviation];
    return [(id)CFTimeZoneCreateWithName(NULL, (CFStringRef)(name ? name : abbreviation), true) autorelease];
}
@end

@interface __NSPlaceholderTimeZone : NSTimeZone {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderTimeZone
PLACEHOLDER
- (instancetype)initWithName:(NSString *)name data:(NSData *)data {
    CHECK(name, "a time zone has a name");
    return data ? (id)CFTimeZoneCreate(NULL, (CFStringRef)name, (CFDataRef)data)
                : (id)CFTimeZoneCreateWithName(NULL, (CFStringRef)name, false);
}
@end
@implementation NSTimeZone (NSPlaceholder)
PLACEHOLDERS(NSTimeZone, NSTimeZone, __NSPlaceholderTimeZone)
@end
