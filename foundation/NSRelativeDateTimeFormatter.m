// SPDX-License-Identifier: Apache-2.0
// How far a date is from another, as text.
#import "coder.h"
#include <CoreFoundation/CFRelativeDateTimeFormatter.h>

// The units it speaks of, from the largest.
static const NSCalendarUnit units[] = {NSCalendarUnitYear,       NSCalendarUnitMonth,  NSCalendarUnitWeekOfMonth,
                                       NSCalendarUnitWeekOfYear, NSCalendarUnitDay,    NSCalendarUnitHour,
                                       NSCalendarUnitMinute,     NSCalendarUnitSecond, 0};

@implementation NSRelativeDateTimeFormatter
@synthesize dateTimeStyle = _dateTimeStyle, unitsStyle = _unitsStyle, formattingContext = _formattingContext;
- (id)copyWithZone:(NSZone *)zone {
    NSRelativeDateTimeFormatter *copy = [super copyWithZone:zone];
    [copy setDateTimeStyle:_dateTimeStyle];
    [copy setUnitsStyle:_unitsStyle];
    [copy setFormattingContext:_formattingContext];
    [copy setCalendar:_calendar];
    [copy setLocale:_locale];
    return copy;
}
- (void)dealloc {
    [_calendar release];
    [_locale release];
    [super dealloc];
}
- (NSCalendar *)calendar {
    return _calendar ? _calendar : [NSCalendar currentCalendar];
}
- (void)setCalendar:(NSCalendar *)value {
    [_calendar autorelease];
    _calendar = [value copy];
}
- (NSLocale *)locale {
    return _locale ? _locale : [NSLocale currentLocale];
}
- (void)setLocale:(NSLocale *)value {
    [_locale autorelease];
    _locale = [value copy];
}

- (NSString *)localizedStringFromDateComponents:(NSDateComponents *)components {
    NSCalendarUnit unit = NSCalendarUnitSecond;
    NSInteger value = 0;
    for (int one = 0; units[one]; one++) {
        value = [components valueForComponent:units[one]];
        if (value == NSDateComponentUndefined) value = 0;
        if (!value) continue;
        unit = units[one] == NSCalendarUnitWeekOfYear ? NSCalendarUnitWeekOfMonth : units[one];
        break;
    }
    CFRelativeDateTimeFormatterRef formatter = _CFRelativeDateTimeFormatterCreate(
        kCFAllocatorSystemDefault, (CFLocaleRef)[self locale], (CFRelativeDateTimeFormatterUnitsStyle)_unitsStyle,
        (CFRelativeDateTimeFormatterStyle)_dateTimeStyle, (CFRelativeDateTimeFormattingContext)_formattingContext);
    CFStringRef string =
        _CFRelativeDateTimeFormatterCreateStringWithCalendarUnit(kCFAllocatorSystemDefault, formatter, unit, value);
    CFRelease(formatter);
    return [(id)string autorelease];
}
- (NSString *)localizedStringForDate:(NSDate *)date relativeToDate:(NSDate *)reference {
    CHECK(date && reference, "it needs two dates");
    NSCalendarUnit all = 0;
    for (int one = 0; units[one]; one++)
        if (units[one] != NSCalendarUnitWeekOfYear) all |= units[one];
    return [self localizedStringFromDateComponents:[[self calendar] components:all
                                                                      fromDate:reference
                                                                        toDate:date
                                                                       options:0]];
}
- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)interval {
    NSDate *now = [NSDate date];
    return [self localizedStringForDate:[now dateByAddingTimeInterval:interval] relativeToDate:now];
}
- (NSString *)stringForObjectValue:(id)object {
    if (![object isKindOfClass:[NSDate class]]) return nil;
    return [self localizedStringForDate:object relativeToDate:[NSDate date]];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeInteger:(NSInteger)_dateTimeStyle forKey:@"NS.dateTimeStyle"];
    [coder encodeInteger:(NSInteger)_unitsStyle forKey:@"NS.unitsStyle"];
    [coder encodeInteger:(NSInteger)_formattingContext forKey:@"NS.formattingContext"];
    [coder encodeObject:_calendar forKey:@"NS.calendar"];
    [coder encodeObject:_locale forKey:@"NS.locale"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    _dateTimeStyle = (NSRelativeDateTimeFormatterStyle)[coder decodeIntegerForKey:@"NS.dateTimeStyle"];
    _unitsStyle = (NSRelativeDateTimeFormatterUnitsStyle)[coder decodeIntegerForKey:@"NS.unitsStyle"];
    _formattingContext = (NSFormattingContext)[coder decodeIntegerForKey:@"NS.formattingContext"];
    _calendar = [[coder decodeObjectOfClass:[NSCalendar class] forKey:@"NS.calendar"] copy];
    _locale = [[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"] copy];
    return self;
}
@end
