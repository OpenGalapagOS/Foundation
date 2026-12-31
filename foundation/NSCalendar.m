// SPDX-License-Identifier: Apache-2.0
// Calendars, and the values a date has in one. CoreFoundation has the class of calendars and does the reckoning.
#import "coder.h"
#include <CoreFoundation/CFCalendarPriv.h>

NSCalendarIdentifier const NSCalendarIdentifierGregorian = @"gregorian";
NSCalendarIdentifier const NSCalendarIdentifierBuddhist = @"buddhist";
NSCalendarIdentifier const NSCalendarIdentifierChinese = @"chinese";
NSCalendarIdentifier const NSCalendarIdentifierCoptic = @"coptic";
NSCalendarIdentifier const NSCalendarIdentifierEthiopicAmeteMihret = @"ethiopic";
NSCalendarIdentifier const NSCalendarIdentifierEthiopicAmeteAlem = @"ethiopic-amete-alem";
NSCalendarIdentifier const NSCalendarIdentifierHebrew = @"hebrew";
NSCalendarIdentifier const NSCalendarIdentifierISO8601 = @"iso8601";
NSCalendarIdentifier const NSCalendarIdentifierIndian = @"indian";
NSCalendarIdentifier const NSCalendarIdentifierIslamic = @"islamic";
NSCalendarIdentifier const NSCalendarIdentifierIslamicCivil = @"islamic-civil";
NSCalendarIdentifier const NSCalendarIdentifierJapanese = @"japanese";
NSCalendarIdentifier const NSCalendarIdentifierPersian = @"persian";
NSCalendarIdentifier const NSCalendarIdentifierRepublicOfChina = @"roc";
NSCalendarIdentifier const NSCalendarIdentifierIslamicTabular = @"islamic-tbla";
NSCalendarIdentifier const NSCalendarIdentifierIslamicUmmAlQura = @"islamic-umalqura";

NSNotificationName const NSCalendarDayChangedNotification = @"NSCalendarDayChangedNotification";

#define CALENDAR ((CFCalendarRef)self)
#define TIME(date) [(date) timeIntervalSinceReferenceDate]
#define DATE(time) [NSDate dateWithTimeIntervalSinceReferenceDate:(time)]

#pragma mark The values of a date

@implementation NSDateComponents
- (instancetype)init {
    if ((self = [super init])) _values = CFDateComponentsCreate(NULL);
    return self;
}
- (instancetype)_initWithValues:(CFDateComponentsRef)values {
    if ((self = [super init])) _values = values;
    return self;
}
- (void)dealloc {
    if (_values) CFRelease(_values);
    [super dealloc];
}
- (CFDateComponentsRef)_values {
    return _values;
}
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] _initWithValues:CFDateComponentsCreateCopy(NULL, _values)];
}
- (NSUInteger)hash {
    return CFHash(_values);
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSDateComponents class]] && CFEqual(_values, [object _values]));
}
- (NSString *)description {
    // Its own name for the class goes.
    NSString *text = [(id)CFCopyDescription(_values) autorelease];
    return [NSString stringWithFormat:@"<%@: %p> %@", [self class], self,
                                      [text substringFromIndex:[text rangeOfString:@"{"].location]];
}

- (NSCalendar *)calendar {
    return [(id)CFDateComponentsCopyCalendar(_values) autorelease];
}
- (void)setCalendar:(NSCalendar *)calendar {
    CFDateComponentsSetCalendar(_values, (CFCalendarRef)calendar);
}
- (NSTimeZone *)timeZone {
    return [(id)CFDateComponentsCopyTimeZone(_values) autorelease];
}
- (void)setTimeZone:(NSTimeZone *)zone {
    CFDateComponentsSetTimeZone(_values, (CFTimeZoneRef)zone);
}
- (NSInteger)valueForComponent:(NSCalendarUnit)unit {
    return CFDateComponentsGetValue(_values, unit);
}
- (void)setValue:(NSInteger)value forComponent:(NSCalendarUnit)unit {
    CFDateComponentsSetValue(_values, unit, value);
}
#define VALUE(name, setName, unit) \
    -(NSInteger)name { \
        return CFDateComponentsGetValue(_values, unit); \
    } \
    -(void)setName : (NSInteger)value { \
        CFDateComponentsSetValue(_values, unit, value); \
    }
VALUE(era, setEra, NSCalendarUnitEra)
VALUE(year, setYear, NSCalendarUnitYear)
VALUE(month, setMonth, NSCalendarUnitMonth)
VALUE(day, setDay, NSCalendarUnitDay)
VALUE(hour, setHour, NSCalendarUnitHour)
VALUE(minute, setMinute, NSCalendarUnitMinute)
VALUE(second, setSecond, NSCalendarUnitSecond)
VALUE(nanosecond, setNanosecond, NSCalendarUnitNanosecond)
VALUE(weekday, setWeekday, NSCalendarUnitWeekday)
VALUE(weekdayOrdinal, setWeekdayOrdinal, NSCalendarUnitWeekdayOrdinal)
VALUE(quarter, setQuarter, NSCalendarUnitQuarter)
VALUE(weekOfMonth, setWeekOfMonth, NSCalendarUnitWeekOfMonth)
VALUE(weekOfYear, setWeekOfYear, NSCalendarUnitWeekOfYear)
VALUE(yearForWeekOfYear, setYearForWeekOfYear, NSCalendarUnitYearForWeekOfYear)
- (BOOL)isLeapMonth {
    return CFDateComponentsIsLeapMonth(_values);
}
- (void)setLeapMonth:(BOOL)leap {
    CFDateComponentsSetValue(_values, kCFCalendarUnitLeapMonth, leap);
}

- (NSDate *)date {
    return [[self calendar] dateFromComponents:self];
}
- (BOOL)isValidDate {
    return [self calendar] && CFDateComponentsIsValidDate(_values);
}
- (BOOL)isValidDateInCalendar:(NSCalendar *)calendar {
    return CFDateComponentsIsValidDateInCalendar(_values, (CFCalendarRef)calendar);
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
// The names of the values, by their units.
static const struct {
    NSCalendarUnit unit;
    NSString *key;
} kept[] = {
    {NSCalendarUnitEra, @"NS.era"},
    {NSCalendarUnitYear, @"NS.year"},
    {NSCalendarUnitMonth, @"NS.month"},
    {NSCalendarUnitDay, @"NS.day"},
    {NSCalendarUnitHour, @"NS.hour"},
    {NSCalendarUnitMinute, @"NS.minute"},
    {NSCalendarUnitSecond, @"NS.second"},
    {NSCalendarUnitNanosecond, @"NS.nanosecond"},
    {NSCalendarUnitWeekday, @"NS.weekday"},
    {NSCalendarUnitWeekdayOrdinal, @"NS.weekdayordinal"},
    {NSCalendarUnitQuarter, @"NS.quarter"},
    {NSCalendarUnitWeekOfMonth, @"NS.weekofmonth"},
    {NSCalendarUnitWeekOfYear, @"NS.weekofyear"},
    {NSCalendarUnitYearForWeekOfYear, @"NS.yearforweekofyear"},
};
- (void)encodeWithCoder:(NSCoder *)coder {
    for (size_t one = 0; one < sizeof(kept) / sizeof(*kept); one++) {
        NSInteger value = [self valueForComponent:kept[one].unit];
        if (value != NSDateComponentUndefined) [coder encodeInteger:value forKey:kept[one].key];
    }
    if ([self isLeapMonth]) [coder encodeBool:YES forKey:@"NS.leapmonth"];
    if ([self calendar]) [coder encodeObject:[self calendar] forKey:@"NS.calendar"];
    if ([self timeZone]) [coder encodeObject:[self timeZone] forKey:@"NS.timezone"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [self init])) return nil;
    for (size_t one = 0; one < sizeof(kept) / sizeof(*kept); one++)
        if ([coder containsValueForKey:kept[one].key])
            [self setValue:[coder decodeIntegerForKey:kept[one].key] forComponent:kept[one].unit];
    if ([coder containsValueForKey:@"NS.leapmonth"]) [self setLeapMonth:[coder decodeBoolForKey:@"NS.leapmonth"]];
    [self setCalendar:[coder decodeObjectOfClass:[NSCalendar class] forKey:@"NS.calendar"]];
    [self setTimeZone:[coder decodeObjectOfClass:[NSTimeZone class] forKey:@"NS.timezone"]];
    return self;
}
@end

// The units with a value, from the largest, and what CoreFoundation calls each.
static const struct {
    NSCalendarUnit unit;
    char letter;
} all[] = {{NSCalendarUnitEra, 'G'},
           {NSCalendarUnitYear, 'y'},
           {NSCalendarUnitQuarter, 'Q'},
           {NSCalendarUnitYearForWeekOfYear, 'Y'},
           {NSCalendarUnitMonth, 'M'},
           {NSCalendarUnitWeekOfYear, 'w'},
           {NSCalendarUnitWeekOfMonth, 'W'},
           {NSCalendarUnitWeekday, 'E'},
           {NSCalendarUnitWeekdayOrdinal, 'F'},
           {NSCalendarUnitDay, 'd'},
           {NSCalendarUnitHour, 'H'},
           {NSCalendarUnitMinute, 'm'},
           {NSCalendarUnitSecond, 's'},
           {NSCalendarUnitNanosecond, '#'}};
enum { UNITS = sizeof(all) / sizeof(all[0]) };

@interface NSCalendar (CoreFoundation)
- (BOOL)_getNextWeekend:(_CFCalendarWeekendRange *)weekend;
@end

#pragma mark Making

@implementation NSCalendar (NSExtendedCalendar)
+ (NSCalendar *)currentCalendar {
    return [(id)CFCalendarCopyCurrent() autorelease];
}
+ (NSCalendar *)autoupdatingCurrentCalendar {
    return [self currentCalendar];
}
+ (NSCalendar *)calendarWithIdentifier:(NSCalendarIdentifier)identifier {
    return [[[self alloc] initWithCalendarIdentifier:identifier] autorelease];
}
- (id)initWithCalendarIdentifier:(NSCalendarIdentifier)identifier {
    return [super init];
}

#pragma mark Names

- (id)_names:(CFStringRef)which {
    CFDateFormatterRef formatter = CFDateFormatterCreate(NULL, (CFLocaleRef)[self locale], 0, 0);
    CFDateFormatterSetProperty(formatter, kCFDateFormatterCalendar, self);
    CFTypeRef names = CFDateFormatterCopyProperty(formatter, which);
    CFRelease(formatter);
    return [(id)names autorelease];
}
#define NAMES(message, key) \
    -(id)message { \
        return [self _names:key]; \
    }
NAMES(eraSymbols, kCFDateFormatterEraSymbols)
NAMES(longEraSymbols, kCFDateFormatterLongEraSymbols)
NAMES(monthSymbols, kCFDateFormatterMonthSymbols)
NAMES(shortMonthSymbols, kCFDateFormatterShortMonthSymbols)
NAMES(veryShortMonthSymbols, kCFDateFormatterVeryShortMonthSymbols)
NAMES(standaloneMonthSymbols, kCFDateFormatterStandaloneMonthSymbols)
NAMES(shortStandaloneMonthSymbols, kCFDateFormatterShortStandaloneMonthSymbols)
NAMES(veryShortStandaloneMonthSymbols, kCFDateFormatterVeryShortStandaloneMonthSymbols)
NAMES(weekdaySymbols, kCFDateFormatterWeekdaySymbols)
NAMES(shortWeekdaySymbols, kCFDateFormatterShortWeekdaySymbols)
NAMES(veryShortWeekdaySymbols, kCFDateFormatterVeryShortWeekdaySymbols)
NAMES(standaloneWeekdaySymbols, kCFDateFormatterStandaloneWeekdaySymbols)
NAMES(shortStandaloneWeekdaySymbols, kCFDateFormatterShortStandaloneWeekdaySymbols)
NAMES(veryShortStandaloneWeekdaySymbols, kCFDateFormatterVeryShortStandaloneWeekdaySymbols)
NAMES(quarterSymbols, kCFDateFormatterQuarterSymbols)
NAMES(shortQuarterSymbols, kCFDateFormatterShortQuarterSymbols)
NAMES(standaloneQuarterSymbols, kCFDateFormatterStandaloneQuarterSymbols)
NAMES(shortStandaloneQuarterSymbols, kCFDateFormatterShortStandaloneQuarterSymbols)
NAMES(AMSymbol, kCFDateFormatterAMSymbol)
NAMES(PMSymbol, kCFDateFormatterPMSymbol)

#pragma mark Units

static NSRange range(CFRange its) {
    return its.location == kCFNotFound ? NSMakeRange(NSNotFound, NSNotFound)
                                       : NSMakeRange((NSUInteger)its.location, (NSUInteger)its.length);
}
- (NSRange)minimumRangeOfUnit:(NSCalendarUnit)unit {
    return range(CFCalendarGetMinimumRangeOfUnit(CALENDAR, unit));
}
- (NSRange)maximumRangeOfUnit:(NSCalendarUnit)unit {
    return range(CFCalendarGetMaximumRangeOfUnit(CALENDAR, unit));
}
- (NSRange)rangeOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date {
    return range(CFCalendarGetRangeOfUnit(CALENDAR, smaller, larger, TIME(date)));
}
- (NSUInteger)ordinalityOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date {
    CFIndex place = CFCalendarGetOrdinalityOfUnit(CALENDAR, smaller, larger, TIME(date));
    return place == kCFNotFound ? NSNotFound : (NSUInteger)place;
}
- (BOOL)rangeOfUnit:(NSCalendarUnit)unit
          startDate:(NSDate **)start
           interval:(NSTimeInterval *)interval
            forDate:(NSDate *)date {
    CFAbsoluteTime begins = 0;
    CFTimeInterval lasts = 0;
    if (!CFCalendarGetTimeRangeOfUnit(CALENDAR, unit, TIME(date), &begins, &lasts)) return NO;
    if (start) *start = DATE(begins);
    if (interval) *interval = lasts;
    return YES;
}
- (NSDate *)startOfDayForDate:(NSDate *)date {
    NSDate *start = date;
    [self rangeOfUnit:NSCalendarUnitDay startDate:&start interval:NULL forDate:date];
    return start;
}

#pragma mark From dates to their values and back

- (NSDate *)dateFromComponents:(NSDateComponents *)components {
    CHECK(components, "there are no components");
    NSCalendar *calendar = [components calendar] ? [components calendar] : self;
    return [(id)CFCalendarCreateDateFromComponents(NULL, (CFCalendarRef)calendar, [components _values]) autorelease];
}
- (NSDateComponents *)components:(NSCalendarUnit)units fromDate:(NSDate *)date {
    CHECK(date, "there is no date");
    CFDateComponentsRef values = CFCalendarCreateDateComponentsFromDate(NULL, CALENDAR, units, (CFDateRef)date);
    return [[[NSDateComponents alloc] _initWithValues:values] autorelease];
}
- (NSInteger)component:(NSCalendarUnit)unit fromDate:(NSDate *)date {
    return [[self components:unit fromDate:date] valueForComponent:unit];
}
- (NSDateComponents *)componentsInTimeZone:(NSTimeZone *)zone fromDate:(NSDate *)date {
    NSCalendar *calendar = self;
    if (![zone isEqual:[self timeZone]]) {
        calendar = [[self copy] autorelease];
        [calendar setTimeZone:zone];
    }
    NSCalendarUnit units = NSCalendarUnitCalendar | NSCalendarUnitTimeZone;
    for (int one = 0; one < UNITS; one++) units |= all[one].unit;
    return [calendar components:units fromDate:date];
}

#define GIVE(to, value) \
    if (to) *to = [components value]
- (void)getEra:(NSInteger *)era
          year:(NSInteger *)year
         month:(NSInteger *)month
           day:(NSInteger *)day
      fromDate:(NSDate *)date {
    NSCalendarUnit units = NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay;
    NSDateComponents *components = [self components:units fromDate:date];
    GIVE(era, era);
    GIVE(year, year);
    GIVE(month, month);
    GIVE(day, day);
}
- (void)getEra:(NSInteger *)era
    yearForWeekOfYear:(NSInteger *)year
           weekOfYear:(NSInteger *)week
              weekday:(NSInteger *)weekday
             fromDate:(NSDate *)date {
    NSCalendarUnit units = NSCalendarUnitEra | NSCalendarUnitYearForWeekOfYear | NSCalendarUnitWeekOfYear;
    NSDateComponents *components = [self components:units | NSCalendarUnitWeekday fromDate:date];
    GIVE(era, era);
    GIVE(year, yearForWeekOfYear);
    GIVE(week, weekOfYear);
    GIVE(weekday, weekday);
}
- (void)getHour:(NSInteger *)hour
         minute:(NSInteger *)minute
         second:(NSInteger *)second
     nanosecond:(NSInteger *)nanosecond
       fromDate:(NSDate *)date {
    NSCalendarUnit units = NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond;
    NSDateComponents *components = [self components:units fromDate:date];
    GIVE(hour, hour);
    GIVE(minute, minute);
    GIVE(second, second);
    GIVE(nanosecond, nanosecond);
}
- (NSDate *)dateWithEra:(NSInteger)era
                   year:(NSInteger)year
                  month:(NSInteger)month
                    day:(NSInteger)day
                   hour:(NSInteger)hour
                 minute:(NSInteger)minute
                 second:(NSInteger)second
             nanosecond:(NSInteger)nanosecond {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    components.era = era;
    components.year = year;
    components.month = month;
    components.day = day;
    components.hour = hour;
    components.minute = minute;
    components.second = second;
    components.nanosecond = nanosecond;
    return [self dateFromComponents:components];
}
- (NSDate *)dateWithEra:(NSInteger)era
      yearForWeekOfYear:(NSInteger)year
             weekOfYear:(NSInteger)week
                weekday:(NSInteger)weekday
                   hour:(NSInteger)hour
                 minute:(NSInteger)minute
                 second:(NSInteger)second
             nanosecond:(NSInteger)nanosecond {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    components.era = era;
    components.yearForWeekOfYear = year;
    components.weekOfYear = week;
    components.weekday = weekday;
    components.hour = hour;
    components.minute = minute;
    components.second = second;
    components.nanosecond = nanosecond;
    return [self dateFromComponents:components];
}

#pragma mark Reckoning

- (NSDate *)dateByAddingComponents:(NSDateComponents *)components
                            toDate:(NSDate *)date
                           options:(NSCalendarOptions)options {
    CHECK(components && date, "it needs a date and what to add");
    char letters[UNITS + 1] = "";
    int32_t values[UNITS], count = 0;
    CFAbsoluteTime time = TIME(date), more = 0;
    for (int one = 0; one < UNITS; one++) {
        NSInteger value = [components valueForComponent:all[one].unit];
        if (value == NSDateComponentUndefined) continue;
        if (all[one].unit == NSCalendarUnitSecond && !(options & NSCalendarWrapComponents)) {
            // It may be more than the numbers CoreFoundation takes, and is as long in every calendar.
            more = value;
            continue;
        }
        CHECK(value >= INT32_MIN && value <= INT32_MAX, "a component is out of range");
        letters[count] = all[one].letter;
        values[count++] = (int32_t)value;
    }
    letters[count] = 0;
    if (!_CFCalendarAddComponentsV(CALENDAR, &time, options & NSCalendarWrapComponents, letters, values, count))
        return nil;
    return DATE(time + more);
}
- (NSDate *)dateByAddingUnit:(NSCalendarUnit)unit
                       value:(NSInteger)value
                      toDate:(NSDate *)date
                     options:(NSCalendarOptions)options {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    [components setValue:value forComponent:unit];
    return [self dateByAddingComponents:components toDate:date options:options];
}
- (NSDateComponents *)components:(NSCalendarUnit)units
                        fromDate:(NSDate *)start
                          toDate:(NSDate *)end
                         options:(NSCalendarOptions)options {
    CHECK(start && end, "it needs two dates");
    char letters[UNITS + 1] = "";
    int32_t values[UNITS], *places[UNITS], count = 0;
    NSCalendarUnit its[UNITS];
    for (int one = 0; one < UNITS; one++) {
        if (!(units & all[one].unit)) continue;
        letters[count] = all[one].letter;
        its[count] = all[one].unit;
        places[count] = &values[count];
        count++;
    }
    letters[count] = 0;
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    if (_CFCalendarGetComponentDifferenceV(CALENDAR, TIME(start), TIME(end), options, letters, places, count)) {
        for (int one = 0; one < count; one++) [components setValue:values[one] forComponent:its[one]];
        if (units & NSCalendarUnitCalendar) [components setCalendar:self];
        if (units & NSCalendarUnitTimeZone) [components setTimeZone:[self timeZone]];
    }
    return components;
}
- (NSDateComponents *)components:(NSCalendarUnit)units
              fromDateComponents:(NSDateComponents *)start
                toDateComponents:(NSDateComponents *)end
                         options:(NSCalendarOptions)options {
    return [self components:units
                   fromDate:[self dateFromComponents:start]
                     toDate:[self dateFromComponents:end]
                    options:options];
}

#pragma mark Comparing

- (NSComparisonResult)compareDate:(NSDate *)date toDate:(NSDate *)other toUnitGranularity:(NSCalendarUnit)unit {
    if (unit == NSCalendarUnitCalendar || unit == NSCalendarUnitTimeZone) return NSOrderedSame;
    if (unit == NSCalendarUnitWeekday || unit == NSCalendarUnitWeekdayOrdinal) unit = NSCalendarUnitDay;
    NSDate *start = nil;
    NSTimeInterval interval = 0;
    if (unit != NSCalendarUnitNanosecond && [self rangeOfUnit:unit startDate:&start interval:&interval forDate:date]) {
        NSTimeInterval after = TIME(other) - TIME(start);
        return after < 0 ? NSOrderedDescending : after < interval ? NSOrderedSame : NSOrderedAscending;
    }
    return [date compare:other];
}
- (BOOL)isDate:(NSDate *)date equalToDate:(NSDate *)other toUnitGranularity:(NSCalendarUnit)unit {
    return [self compareDate:date toDate:other toUnitGranularity:unit] == NSOrderedSame;
}
- (BOOL)isDate:(NSDate *)date inSameDayAsDate:(NSDate *)other {
    return [self isDate:date equalToDate:other toUnitGranularity:NSCalendarUnitDay];
}
- (BOOL)_isDate:(NSDate *)date daysFromNow:(NSInteger)days {
    NSDate *day = [self dateByAddingUnit:NSCalendarUnitDay value:days toDate:[NSDate date] options:0];
    return [self isDate:date inSameDayAsDate:day];
}
- (BOOL)isDateInToday:(NSDate *)date {
    return [self _isDate:date daysFromNow:0];
}
- (BOOL)isDateInYesterday:(NSDate *)date {
    return [self _isDate:date daysFromNow:-1];
}
- (BOOL)isDateInTomorrow:(NSDate *)date {
    return [self _isDate:date daysFromNow:1];
}

#pragma mark Weekends

- (BOOL)nextWeekendStartDate:(NSDate **)start
                    interval:(NSTimeInterval *)interval
                     options:(NSCalendarOptions)options
                   afterDate:(NSDate *)date {
    _CFCalendarWeekendRange weekend;
    if (![self _getNextWeekend:&weekend]) return NO;
    NSDate *first = [self nextDateAfterDate:date
                               matchingUnit:NSCalendarUnitWeekday
                                      value:weekend.start
                                    options:(options & NSCalendarSearchBackwards) | NSCalendarMatchNextTime];
    if (!first) return NO;
    first = [[self startOfDayForDate:first] dateByAddingTimeInterval:weekend.onsetTime];
    NSDate *last = first;
    if (weekend.end != weekend.start)
        last = [self nextDateAfterDate:first
                          matchingUnit:NSCalendarUnitWeekday
                                 value:weekend.end
                               options:NSCalendarMatchNextTime];
    // It ends at a time of the last day, or with that day.
    NSTimeInterval day = 0;
    [self rangeOfUnit:NSCalendarUnitDay startDate:&last interval:&day forDate:last];
    last = [last dateByAddingTimeInterval:weekend.ceaseTime > 0 ? weekend.ceaseTime : day];
    if (start) *start = first;
    if (interval) *interval = [last timeIntervalSinceDate:first];
    return YES;
}
- (BOOL)rangeOfWeekendStartDate:(NSDate **)start interval:(NSTimeInterval *)interval containingDate:(NSDate *)date {
    // The last weekend that begins before the next one.
    NSDate *first = nil;
    NSTimeInterval its = 0;
    if (![self nextWeekendStartDate:&first interval:NULL options:0 afterDate:date] ||
        ![self nextWeekendStartDate:&first interval:&its options:NSCalendarSearchBackwards afterDate:first])
        return NO;
    NSTimeInterval after = [date timeIntervalSinceDate:first];
    if (after < 0 || after >= its) return NO;
    if (start) *start = first;
    if (interval) *interval = its;
    return YES;
}

#pragma mark Looking for dates

- (void)enumerateDatesStartingAfterDate:(NSDate *)start
                     matchingComponents:(NSDateComponents *)components
                                options:(NSCalendarOptions)options
                             usingBlock:(void (^)(NSDate *, BOOL, BOOL *))block {
    CHECK(start && components && block, "it needs a date, components and a block");
    NSCalendarOptions missing = options & (NSCalendarMatchPreviousTimePreservingSmallerUnits |
                                           NSCalendarMatchNextTimePreservingSmallerUnits | NSCalendarMatchNextTime);
    CHECK(!(missing & (missing - 1)), "there is more than one option for a time that is not there");
    CHECK(missing || options & NSCalendarMatchStrictly, "there is no option for a time that is not there");
    CHECK(~options & (NSCalendarMatchFirst | NSCalendarMatchLast), "it can not be the first and the last");
    _CFCalendarEnumerateDates(CALENDAR, (CFDateRef)start, [components _values], options,
                              ^(CFDateRef date, Boolean exact, Boolean *stop) {
                                  BOOL ends = NO;
                                  block((NSDate *)date, exact, &ends);
                                  *stop = ends;
                              });
}
- (NSDate *)nextDateAfterDate:(NSDate *)date
           matchingComponents:(NSDateComponents *)components
                      options:(NSCalendarOptions)options {
    __block NSDate *found = nil;
    [self enumerateDatesStartingAfterDate:date
                       matchingComponents:components
                                  options:options
                               usingBlock:^(NSDate *one, BOOL exact, BOOL *stop) {
                                   found = [one retain];
                                   *stop = YES;
                               }];
    return [found autorelease];
}
- (NSDate *)nextDateAfterDate:(NSDate *)date
                 matchingUnit:(NSCalendarUnit)unit
                        value:(NSInteger)value
                      options:(NSCalendarOptions)options {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    [components setValue:value forComponent:unit];
    return [self nextDateAfterDate:date matchingComponents:components options:options];
}
- (NSDate *)nextDateAfterDate:(NSDate *)date
                 matchingHour:(NSInteger)hour
                       minute:(NSInteger)minute
                       second:(NSInteger)second
                      options:(NSCalendarOptions)options {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    components.hour = hour;
    components.minute = minute;
    components.second = second;
    return [self nextDateAfterDate:date matchingComponents:components options:options];
}
- (NSDate *)dateBySettingUnit:(NSCalendarUnit)unit
                        value:(NSInteger)value
                       ofDate:(NSDate *)date
                      options:(NSCalendarOptions)options {
    if ([self component:unit fromDate:date] == value) return date;
    return [self nextDateAfterDate:date matchingUnit:unit value:value options:NSCalendarMatchNextTime];
}
- (NSDate *)dateBySettingHour:(NSInteger)hour
                       minute:(NSInteger)minute
                       second:(NSInteger)second
                       ofDate:(NSDate *)date
                      options:(NSCalendarOptions)options {
    // The first after the moment before the day.
    NSCalendarOptions its = options & (NSCalendarMatchStrictly | NSCalendarMatchLast);
    return [self nextDateAfterDate:[[self startOfDayForDate:date] dateByAddingTimeInterval:-0.5]
                      matchingHour:hour
                            minute:minute
                            second:second
                           options:NSCalendarMatchNextTime | its];
}
- (BOOL)date:(NSDate *)date matchesComponents:(NSDateComponents *)components {
    NSCalendarUnit units = 0;
    for (int one = 0; one < UNITS; one++)
        if ([components valueForComponent:all[one].unit] != NSDateComponentUndefined) units |= all[one].unit;
    NSCalendar *calendar = self;
    NSTimeZone *zone = [components timeZone];
    if (zone && ![zone isEqual:[self timeZone]]) {
        calendar = [[self copy] autorelease];
        [calendar setTimeZone:zone];
    }
    NSDateComponents *its = [calendar components:units | NSCalendarUnitMonth fromDate:date];
    for (int one = 0; one < UNITS; one++) {
        if (!(units & all[one].unit)) continue;
        NSInteger off = [its valueForComponent:all[one].unit] - [components valueForComponent:all[one].unit];
        // A date is not as exact as a nanosecond.
        if (labs(off) > (all[one].unit == NSCalendarUnitNanosecond ? 500 : 0)) return NO;
    }
    return !CFDateComponentsIsLeapMonthSet([components _values]) || [components isLeapMonth] == [its isLeapMonth];
}
@end

@interface __NSPlaceholderCalendar : NSCalendar {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderCalendar
PLACEHOLDER
- (id)initWithCalendarIdentifier:(NSCalendarIdentifier)identifier {
    return identifier ? (id)CFCalendarCreateWithIdentifier(NULL, (CFStringRef)identifier) : nil;
}
@end
@implementation NSCalendar (NSPlaceholder)
PLACEHOLDERS(NSCalendar, NSCalendar, __NSPlaceholderCalendar)
@end
