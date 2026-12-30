// SPDX-License-Identifier: Apache-2.0
// The messages of dates that CoreFoundation does not send. CoreFoundation has the class.
#import "common.h"

@implementation NSDate (NSExtendedDate)
+ (NSTimeInterval)timeIntervalSinceReferenceDate {
    return CFAbsoluteTimeGetCurrent();
}
- (NSTimeInterval)timeIntervalSinceNow {
    return [self timeIntervalSinceReferenceDate] - CFAbsoluteTimeGetCurrent();
}
- (NSTimeInterval)timeIntervalSince1970 {
    return [self timeIntervalSinceReferenceDate] + NSTimeIntervalSince1970;
}
- (instancetype)dateByAddingTimeInterval:(NSTimeInterval)seconds {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:[self timeIntervalSinceReferenceDate] + seconds];
}
- (id)addTimeInterval:(NSTimeInterval)seconds {
    return [self dateByAddingTimeInterval:seconds];
}
- (NSDate *)earlierDate:(NSDate *)date {
    return !date || [self compare:date] != NSOrderedDescending ? self : date;
}
- (NSDate *)laterDate:(NSDate *)date {
    return !date || [self compare:date] != NSOrderedAscending ? self : date;
}
- (BOOL)isEqualToDate:(NSDate *)date {
    return date && [self timeIntervalSinceReferenceDate] == [date timeIntervalSinceReferenceDate];
}
- (NSString *)description {
    // The day by the rules of today's calendar, from the first of March of the year 0: a leap day ends a year then.
    NSTimeInterval time = floor([self timeIntervalSinceReferenceDate]);
    if (!(fabs(time) < 1e14)) return [NSString stringWithFormat:@"<time %g from 2001-01-01 00:00:00 +0000>", time];
    long long seconds = (long long)time, days = seconds / 86400;
    seconds -= days * 86400;
    if (seconds < 0) {
        seconds += 86400;
        days--;
    }
    days += 730791 + 146097LL * 1000000;
    long long era = days / 146097, day = days % 146097;
    long long year = (day - day / 1460 + day / 36524 - day / 146096) / 365;
    day -= 365 * year + year / 4 - year / 100;
    long long month = (5 * day + 2) / 153;
    day -= (153 * month + 2) / 5;
    year += (era - 1000000) * 400 + (month >= 10);
    return [NSString stringWithFormat:@"%04lld-%02lld-%02lld %02lld:%02lld:%02lld +0000", year,
                                      month < 10 ? month + 3 : month - 9, day + 1, seconds / 3600, seconds / 60 % 60,
                                      seconds % 60];
}
- (NSString *)descriptionWithLocale:(id)locale {
    if (!locale) return [self description];
    CFDateFormatterRef formatter =
        CFDateFormatterCreate(NULL, (CFLocaleRef)locale, kCFDateFormatterFullStyle, kCFDateFormatterFullStyle);
    CFStringRef text =
        CFDateFormatterCreateStringWithAbsoluteTime(NULL, formatter, [self timeIntervalSinceReferenceDate]);
    CFRelease(formatter);
    return [(id)text autorelease];
}
@end

@implementation NSDate (NSDateCreation)
- (instancetype)initWithTimeIntervalSinceReferenceDate:(NSTimeInterval)seconds {
    ABSTRACT;
}
- (instancetype)initWithTimeIntervalSinceNow:(NSTimeInterval)seconds {
    return [self initWithTimeIntervalSinceReferenceDate:CFAbsoluteTimeGetCurrent() + seconds];
}
- (instancetype)initWithTimeIntervalSince1970:(NSTimeInterval)seconds {
    return [self initWithTimeIntervalSinceReferenceDate:seconds - NSTimeIntervalSince1970];
}
- (instancetype)initWithTimeInterval:(NSTimeInterval)seconds sinceDate:(NSDate *)date {
    return [self initWithTimeIntervalSinceReferenceDate:[date timeIntervalSinceReferenceDate] + seconds];
}
+ (instancetype)date {
    return [[[self alloc] init] autorelease];
}
+ (NSDate *)now {
    return [self date];
}
+ (instancetype)dateWithTimeIntervalSinceNow:(NSTimeInterval)seconds {
    return [[[self alloc] initWithTimeIntervalSinceNow:seconds] autorelease];
}
+ (instancetype)dateWithTimeIntervalSinceReferenceDate:(NSTimeInterval)seconds {
    return [[[self alloc] initWithTimeIntervalSinceReferenceDate:seconds] autorelease];
}
+ (instancetype)dateWithTimeIntervalSince1970:(NSTimeInterval)seconds {
    return [[[self alloc] initWithTimeIntervalSince1970:seconds] autorelease];
}
+ (instancetype)dateWithTimeInterval:(NSTimeInterval)seconds sinceDate:(NSDate *)date {
    return [[[self alloc] initWithTimeInterval:seconds sinceDate:date] autorelease];
}
// The first days of the years 4001 and 1.
+ (NSDate *)distantFuture {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:63113904000.0];
}
+ (NSDate *)distantPast {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:-63114076800.0];
}
@end

@interface __NSPlaceholderDate : NSDate {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderDate
PLACEHOLDER
- (instancetype)initWithTimeIntervalSinceReferenceDate:(NSTimeInterval)seconds {
    return (id)CFDateCreate(NULL, seconds);
}
- (instancetype)init {
    return (id)CFDateCreate(NULL, CFAbsoluteTimeGetCurrent());
}
@end
@implementation NSDate (NSPlaceholder)
PLACEHOLDERS(NSDate, NSDate, __NSPlaceholderDate)
@end
