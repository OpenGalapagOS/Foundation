// SPDX-License-Identifier: Apache-2.0
// The time from one date to another, as text.
#import "coder.h"
#include <CoreFoundation/CFDateIntervalFormatter.h>

@implementation NSDateIntervalFormatter
- (instancetype)init {
    if ((self = [super init]))
        _formatter = CFDateIntervalFormatterCreate(NULL, NULL, kCFDateIntervalFormatterMediumStyle,
                                                   kCFDateIntervalFormatterShortStyle);
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSDateIntervalFormatter *copy = [super copyWithZone:zone];
    CFRelease(copy->_formatter);
    copy->_formatter = CFDateIntervalFormatterCreateCopy(NULL, _formatter);
    return copy;
}
- (void)dealloc {
    if (_formatter) CFRelease(_formatter);
    [super dealloc];
}
- (NSLocale *)locale {
    @synchronized(self) {
        return [(id)CFDateIntervalFormatterCopyLocale(_formatter) autorelease];
    }
}
- (void)setLocale:(NSLocale *)value {
    @synchronized(self) {
        CFDateIntervalFormatterSetLocale(_formatter, (CFLocaleRef)value);
    }
}
- (NSCalendar *)calendar {
    @synchronized(self) {
        return [(id)CFDateIntervalFormatterCopyCalendar(_formatter) autorelease];
    }
}
- (void)setCalendar:(NSCalendar *)value {
    @synchronized(self) {
        CFDateIntervalFormatterSetCalendar(_formatter, (CFCalendarRef)value);
    }
}
- (NSTimeZone *)timeZone {
    @synchronized(self) {
        return [(id)CFDateIntervalFormatterCopyTimeZone(_formatter) autorelease];
    }
}
- (void)setTimeZone:(NSTimeZone *)value {
    @synchronized(self) {
        CFDateIntervalFormatterSetTimeZone(_formatter, (CFTimeZoneRef)value);
    }
}
- (NSString *)dateTemplate {
    @synchronized(self) {
        return [(id)CFDateIntervalFormatterCopyDateTemplate(_formatter) autorelease];
    }
}
- (void)setDateTemplate:(NSString *)value {
    @synchronized(self) {
        CFDateIntervalFormatterSetDateTemplate(_formatter, (CFStringRef)value);
    }
}
- (NSDateIntervalFormatterStyle)dateStyle {
    return (NSDateIntervalFormatterStyle)CFDateIntervalFormatterGetDateStyle(_formatter);
}
- (void)setDateStyle:(NSDateIntervalFormatterStyle)style {
    @synchronized(self) {
        CFDateIntervalFormatterSetDateStyle(_formatter, (CFDateIntervalFormatterStyle)style);
    }
}
- (NSDateIntervalFormatterStyle)timeStyle {
    return (NSDateIntervalFormatterStyle)CFDateIntervalFormatterGetTimeStyle(_formatter);
}
- (void)setTimeStyle:(NSDateIntervalFormatterStyle)style {
    @synchronized(self) {
        CFDateIntervalFormatterSetTimeStyle(_formatter, (CFDateIntervalFormatterStyle)style);
    }
}
- (NSString *)stringFromDate:(NSDate *)start toDate:(NSDate *)end {
    CHECK(start && end, "it needs two dates");
    @synchronized(self) {
        return [(id)CFDateIntervalFormatterCreateStringFromDateToDate(_formatter, (CFDateRef)start, (CFDateRef)end)
            autorelease];
    }
}
- (NSString *)stringFromDateInterval:(NSDateInterval *)interval {
    return interval ? [self stringFromDate:[interval startDate] toDate:[interval endDate]] : nil;
}
- (NSString *)stringForObjectValue:(id)object {
    return [object isKindOfClass:[NSDateInterval class]] ? [self stringFromDateInterval:object] : nil;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:[self locale] forKey:@"NS.locale"];
    [coder encodeObject:[self calendar] forKey:@"NS.calendar"];
    [coder encodeObject:[self timeZone] forKey:@"NS.timeZone"];
    [coder encodeObject:[self dateTemplate] forKey:@"NS.dateTemplate"];
    [coder encodeInteger:(NSInteger)[self dateStyle] forKey:@"NS.dateStyle"];
    [coder encodeInteger:(NSInteger)[self timeStyle] forKey:@"NS.timeStyle"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    [self setLocale:[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"]];
    [self setCalendar:[coder decodeObjectOfClass:[NSCalendar class] forKey:@"NS.calendar"]];
    [self setTimeZone:[coder decodeObjectOfClass:[NSTimeZone class] forKey:@"NS.timeZone"]];
    [self setDateStyle:(NSDateIntervalFormatterStyle)[coder decodeIntegerForKey:@"NS.dateStyle"]];
    [self setTimeStyle:(NSDateIntervalFormatterStyle)[coder decodeIntegerForKey:@"NS.timeStyle"]];
    NSString *template = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.dateTemplate"];
    if (template && ![template isEqual:[self dateTemplate]]) [self setDateTemplate:template];
    return self;
}
@end
