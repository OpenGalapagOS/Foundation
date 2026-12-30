// SPDX-License-Identifier: Apache-2.0
// Calendars.
#include "classes.h"
#include <CoreFoundation/CFCalendarPriv.h>

CF_PRIVATE CFCalendarRef _CFCalendarCreateCopy(CFAllocatorRef allocator, CFCalendarRef calendar);

#define CALENDAR ((CFCalendarRef)self)

@implementation NSCalendar
- (NSString *)calendarIdentifier {
    ABSTRACT;
}
- (NSLocale *)locale {
    ABSTRACT;
}
- (void)setLocale:(NSLocale *)locale {
    ABSTRACT;
}
- (NSTimeZone *)timeZone {
    ABSTRACT;
}
- (void)setTimeZone:(NSTimeZone *)zone {
    ABSTRACT;
}
- (NSUInteger)firstWeekday {
    ABSTRACT;
}
- (void)setFirstWeekday:(NSUInteger)day {
    ABSTRACT;
}
- (NSUInteger)minimumDaysInFirstWeek {
    ABSTRACT;
}
- (void)setMinimumDaysInFirstWeek:(NSUInteger)days {
    ABSTRACT;
}
- (CFTypeID)_cfTypeID {
    return CFCalendarGetTypeID();
}
- (BOOL)isDateInWeekend:(NSDate *)date {
    return _CFCalendarIsDateInWeekend(CALENDAR, (CFDateRef)date);
}
- (BOOL)_getNextWeekend:(_CFCalendarWeekendRange *)weekend {
    return _CFCalendarGetNextWeekend(CALENDAR, weekend);
}
@end

@interface __NSCFCalendar : NSCalendar
@end
@implementation __NSCFCalendar
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription(CALENDAR) autorelease];
}
- (BOOL)isEqual:(id)object {
    // CoreFoundation looks at the identifier alone.
    return object == self ||
           (is(object, CFCalendarGetTypeID()) && [[self calendarIdentifier] isEqual:[object calendarIdentifier]] &&
            [[self timeZone] isEqual:[object timeZone]] &&
            ([self locale] == [object locale] || [[self locale] isEqual:[object locale]]) &&
            [self firstWeekday] == [object firstWeekday] &&
            [self minimumDaysInFirstWeek] == [object minimumDaysInFirstWeek]);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)_CFCalendarCreateCopy(NULL, CALENDAR);
}
- (NSString *)calendarIdentifier {
    return (NSString *)CFCalendarGetIdentifier(CALENDAR);
}
- (NSLocale *)locale {
    return [(id)CFCalendarCopyLocale(CALENDAR) autorelease];
}
- (void)setLocale:(NSLocale *)locale {
    CFCalendarSetLocale(CALENDAR, (CFLocaleRef)locale);
}
- (NSTimeZone *)timeZone {
    return [(id)CFCalendarCopyTimeZone(CALENDAR) autorelease];
}
- (void)setTimeZone:(NSTimeZone *)zone {
    CFCalendarSetTimeZone(CALENDAR, (CFTimeZoneRef)zone);
}
- (NSUInteger)firstWeekday {
    return (NSUInteger)CFCalendarGetFirstWeekday(CALENDAR);
}
- (void)setFirstWeekday:(NSUInteger)day {
    CFCalendarSetFirstWeekday(CALENDAR, (CFIndex)day);
}
- (NSUInteger)minimumDaysInFirstWeek {
    return (NSUInteger)CFCalendarGetMinimumDaysInFirstWeek(CALENDAR);
}
- (void)setMinimumDaysInFirstWeek:(NSUInteger)days {
    CFCalendarSetMinimumDaysInFirstWeek(CALENDAR, (CFIndex)days);
}
@end
