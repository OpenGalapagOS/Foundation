// SPDX-License-Identifier: Apache-2.0
// Dates as text. CoreFoundation does the work, with ICU.
#import "coder.h"
#import "formatter.h"

@implementation NSDateFormatter
- (instancetype)init {
    if ((self = [super init])) _state = _NSStateMake(nil);
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSDateFormatter *copy = [super copyWithZone:zone];
    os_unfair_lock_lock(&_state->lock);
    [copy->_state->set setDictionary:_state->set];
    os_unfair_lock_unlock(&_state->lock);
    return copy;
}
- (void)dealloc {
    _NSStateFree(_state);
    [super dealloc];
}

// Under the lock.
- (CFDateFormatterRef)_formatter {
    if (_state->formatter) return (CFDateFormatterRef)_state->formatter;
    NSDictionary *set = _state->set;
    NSLocale *locale = [set objectForKey:@"locale"];
    CFLocaleRef its = locale ? CFRetain((CFLocaleRef)locale) : CFLocaleCopyCurrent();
    CFDateFormatterRef formatter =
        CFDateFormatterCreate(NULL, its, (CFDateFormatterStyle)[[set objectForKey:@"dateStyle"] integerValue],
                              (CFDateFormatterStyle)[[set objectForKey:@"timeStyle"] integerValue]);
    CFRelease(its);
    // The calendar first, because it brings a time zone and names.
    CFStringRef calendar = kCFDateFormatterCalendar;
    id value = [set objectForKey:(NSString *)calendar];
    if (value) CFDateFormatterSetProperty(formatter, calendar, value);
    CFTimeZoneRef zone = NULL;
    if (![set objectForKey:(NSString *)kCFDateFormatterTimeZone]) {
        zone = value ? CFCalendarCopyTimeZone((CFCalendarRef)value) : CFTimeZoneCopyDefault();
        CFDateFormatterSetProperty(formatter, kCFDateFormatterTimeZone, zone);
        CFRelease(zone);
    }
    NSString *format = [set objectForKey:@"dateFormat"];
    if (format) CFDateFormatterSetFormat(formatter, (CFStringRef)format);
    for (NSString *key in set)
        if ([key hasPrefix:@"kCF"] && ![key isEqual:(NSString *)calendar])
            CFDateFormatterSetProperty(formatter, (CFStringRef)key, [set objectForKey:key]);
    _state->formatter = formatter;
    return formatter;
}
- (id)_property:(NSString *)key {
    os_unfair_lock_lock(&_state->lock);
    id value = [[_state->set objectForKey:key] retain];
    if (!value) value = (id)CFDateFormatterCopyProperty([self _formatter], (CFStringRef)key);
    os_unfair_lock_unlock(&_state->lock);
    return [value autorelease];
}

#pragma mark Text of a date and back

- (NSString *)stringFromDate:(NSDate *)date {
    CHECK(date, "there is no date");
    os_unfair_lock_lock(&_state->lock);
    CFStringRef string = CFDateFormatterCreateStringWithDate(NULL, [self _formatter], (CFDateRef)date);
    os_unfair_lock_unlock(&_state->lock);
    return string ? [(id)string autorelease] : @"";
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string range:(NSRange *)range error:(NSError **)error {
    CFRange its = range ? CF_RANGE(*range) : CFRangeMake(0, (CFIndex)[string length]);
    CFDateRef date = NULL;
    if (string) {
        os_unfair_lock_lock(&_state->lock);
        date = CFDateFormatterCreateDateFromString(NULL, [self _formatter], (CFStringRef)string, &its);
        os_unfair_lock_unlock(&_state->lock);
    }
    if (!date) {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSFormattingError
                                     userInfo:string ? @{@"NSInvalidValue" : string} : nil];
        return NO;
    }
    if (range) *range = NSMakeRange((NSUInteger)its.location, (NSUInteger)its.length);
    [(id)date autorelease];
    if (object) *object = (id)date;
    return YES;
}
- (NSDate *)dateFromString:(NSString *)string {
    NSRange range = NSMakeRange(0, [string length]);
    NSDate *date = nil;
    if (![self getObjectValue:&date forString:string range:&range error:NULL]) return nil;
    return [self isLenient] || NSMaxRange(range) == [string length] ? date : nil;
}
+ (NSString *)localizedStringFromDate:(NSDate *)date
                            dateStyle:(NSDateFormatterStyle)dateStyle
                            timeStyle:(NSDateFormatterStyle)timeStyle {
    NSDateFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setDateStyle:dateStyle];
    [formatter setTimeStyle:timeStyle];
    return [formatter stringFromDate:date];
}
- (NSString *)stringForObjectValue:(id)object {
    return [object isKindOfClass:[NSDate class]] ? [self stringFromDate:object] : nil;
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    NSDate *date = [self dateFromString:string];
    if (error) *error = date ? nil : @"Formatting error.";
    if (object && date) *object = date;
    return date != nil;
}

#pragma mark What is set

static NSDateFormatterBehavior behavior = NSDateFormatterBehavior10_4;
+ (NSDateFormatterBehavior)defaultFormatterBehavior {
    return behavior;
}
+ (void)setDefaultFormatterBehavior:(NSDateFormatterBehavior)value {
    behavior = value;
}
+ (NSString *)dateFormatFromTemplate:(NSString *)pattern options:(NSUInteger)options locale:(NSLocale *)locale {
    if (!locale) locale = [NSLocale currentLocale];
    return [(id)CFDateFormatterCreateDateFormatFromTemplate(NULL, (CFStringRef)pattern, options, (CFLocaleRef)locale)
        autorelease];
}
- (void)setLocalizedDateFormatFromTemplate:(NSString *)pattern {
    [self setDateFormat:[NSDateFormatter dateFormatFromTemplate:pattern options:0 locale:[self locale]]];
}
- (NSString *)dateFormat {
    os_unfair_lock_lock(&_state->lock);
    NSString *format = [(NSString *)CFDateFormatterGetFormat([self _formatter]) copy];
    os_unfair_lock_unlock(&_state->lock);
    return [format autorelease];
}
- (void)setDateFormat:(NSString *)format {
    _NSStateSet(_state, @"dateFormat", format);
}
// A style has a format of its own.
#define STYLE(name, Name) \
    -(NSDateFormatterStyle)name { \
        return [_NSStateGet(_state, @"" #name) unsignedIntegerValue]; \
    } \
    -(void)set##Name : (NSDateFormatterStyle)style { \
        _NSStateSet(_state, @"dateFormat", nil); \
        _NSStateSet(_state, @"" #name, @(style)); \
    }
STYLE(dateStyle, DateStyle)
STYLE(timeStyle, TimeStyle)
_NS_OWN(NSLocale *, locale, Locale, [NSLocale currentLocale])
_NS_OWN_NUMBER(NSFormattingContext, formattingContext, FormattingContext, NSFormattingContextUnknown)
_NS_OWN_NUMBER(NSDateFormatterBehavior, formatterBehavior, FormatterBehavior, behavior)
_NS_OBJECT(NSTimeZone *, timeZone, TimeZone, kCFDateFormatterTimeZone)
_NS_OBJECT(NSCalendar *, calendar, Calendar, kCFDateFormatterCalendar)
_NS_TRUTH(isLenient, Lenient, kCFDateFormatterIsLenient)
_NS_OBJECT(NSDate *, twoDigitStartDate, TwoDigitStartDate, kCFDateFormatterTwoDigitStartDate)
_NS_OBJECT(NSDate *, defaultDate, DefaultDate, kCFDateFormatterDefaultDate)
_NS_OBJECT(NSDate *, gregorianStartDate, GregorianStartDate, kCFDateFormatterGregorianStartDate)
_NS_TRUTH(doesRelativeDateFormatting, DoesRelativeDateFormatting, kCFDateFormatterDoesRelativeDateFormattingKey)
_NS_OBJECT(NSString *, AMSymbol, AMSymbol, kCFDateFormatterAMSymbol)
_NS_OBJECT(NSString *, PMSymbol, PMSymbol, kCFDateFormatterPMSymbol)
_NS_OBJECT(NSArray *, eraSymbols, EraSymbols, kCFDateFormatterEraSymbols)
_NS_OBJECT(NSArray *, longEraSymbols, LongEraSymbols, kCFDateFormatterLongEraSymbols)
_NS_OBJECT(NSArray *, monthSymbols, MonthSymbols, kCFDateFormatterMonthSymbols)
_NS_OBJECT(NSArray *, shortMonthSymbols, ShortMonthSymbols, kCFDateFormatterShortMonthSymbols)
_NS_OBJECT(NSArray *, veryShortMonthSymbols, VeryShortMonthSymbols, kCFDateFormatterVeryShortMonthSymbols)
_NS_OBJECT(NSArray *, standaloneMonthSymbols, StandaloneMonthSymbols, kCFDateFormatterStandaloneMonthSymbols)
_NS_OBJECT(NSArray *, shortStandaloneMonthSymbols, ShortStandaloneMonthSymbols,
           kCFDateFormatterShortStandaloneMonthSymbols)
_NS_OBJECT(NSArray *, veryShortStandaloneMonthSymbols, VeryShortStandaloneMonthSymbols,
           kCFDateFormatterVeryShortStandaloneMonthSymbols)
_NS_OBJECT(NSArray *, weekdaySymbols, WeekdaySymbols, kCFDateFormatterWeekdaySymbols)
_NS_OBJECT(NSArray *, shortWeekdaySymbols, ShortWeekdaySymbols, kCFDateFormatterShortWeekdaySymbols)
_NS_OBJECT(NSArray *, veryShortWeekdaySymbols, VeryShortWeekdaySymbols, kCFDateFormatterVeryShortWeekdaySymbols)
_NS_OBJECT(NSArray *, standaloneWeekdaySymbols, StandaloneWeekdaySymbols, kCFDateFormatterStandaloneWeekdaySymbols)
_NS_OBJECT(NSArray *, shortStandaloneWeekdaySymbols, ShortStandaloneWeekdaySymbols,
           kCFDateFormatterShortStandaloneWeekdaySymbols)
_NS_OBJECT(NSArray *, veryShortStandaloneWeekdaySymbols, VeryShortStandaloneWeekdaySymbols,
           kCFDateFormatterVeryShortStandaloneWeekdaySymbols)
_NS_OBJECT(NSArray *, quarterSymbols, QuarterSymbols, kCFDateFormatterQuarterSymbols)
_NS_OBJECT(NSArray *, shortQuarterSymbols, ShortQuarterSymbols, kCFDateFormatterShortQuarterSymbols)
_NS_OBJECT(NSArray *, standaloneQuarterSymbols, StandaloneQuarterSymbols, kCFDateFormatterStandaloneQuarterSymbols)
_NS_OBJECT(NSArray *, shortStandaloneQuarterSymbols, ShortStandaloneQuarterSymbols,
           kCFDateFormatterShortStandaloneQuarterSymbols)

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    _NSStateEncode(_state, coder);
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) _NSStateDecode(_state, coder);
    return self;
}
@end
