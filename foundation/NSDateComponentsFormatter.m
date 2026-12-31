// SPDX-License-Identifier: Apache-2.0
// How long something takes, as text.
#import "measures.h"
#include <math.h>

static const struct {
    NSCalendarUnit unit;
    UAMeasureUnit measure;
    // How many of the one after it, at most.
    int next;
} units[] = {
    {NSCalendarUnitYear, UAMEASUNIT_DURATION_YEAR, 12},     {NSCalendarUnitMonth, UAMEASUNIT_DURATION_MONTH, 5},
    {NSCalendarUnitWeekOfMonth, UAMEASUNIT_DURATION_WEEK, 7}, {NSCalendarUnitDay, UAMEASUNIT_DURATION_DAY, 24},
    {NSCalendarUnitHour, UAMEASUNIT_DURATION_HOUR, 60},     {NSCalendarUnitMinute, UAMEASUNIT_DURATION_MINUTE, 60},
    {NSCalendarUnitSecond, UAMEASUNIT_DURATION_SECOND, 1},
};
enum { UNITS = 7 };

@implementation NSDateComponentsFormatter
@synthesize unitsStyle = _unitsStyle, zeroFormattingBehavior = _zeroFormattingBehavior,
            allowsFractionalUnits = _allowsFractionalUnits, maximumUnitCount = _maximumUnitCount,
            collapsesLargestUnit = _collapsesLargestUnit, includesApproximationPhrase = _includesApproximationPhrase,
            includesTimeRemainingPhrase = _includesTimeRemainingPhrase, formattingContext = _formattingContext,
            calendar = _calendar, referenceDate = _referenceDate;
- (instancetype)init {
    if ((self = [super init])) {
        _zeroFormattingBehavior = NSDateComponentsFormatterZeroFormattingBehaviorDefault;
        _calendar = [[NSCalendar currentCalendar] copy];
    }
    return self;
}
- (void)dealloc {
    [_calendar release];
    [_referenceDate release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    NSDateComponentsFormatter *copy = [super copyWithZone:zone];
    [copy setCalendar:_calendar];
    [copy setReferenceDate:_referenceDate];
    copy->_unitsStyle = _unitsStyle;
    copy->_allowedUnits = _allowedUnits;
    copy->_zeroFormattingBehavior = _zeroFormattingBehavior;
    copy->_maximumUnitCount = _maximumUnitCount;
    copy->_formattingContext = _formattingContext;
    copy->_allowsFractionalUnits = _allowsFractionalUnits;
    copy->_collapsesLargestUnit = _collapsesLargestUnit;
    copy->_includesApproximationPhrase = _includesApproximationPhrase;
    copy->_includesTimeRemainingPhrase = _includesTimeRemainingPhrase;
    return copy;
}
- (NSCalendarUnit)allowedUnits {
    return _allowedUnits;
}
- (void)setAllowedUnits:(NSCalendarUnit)allowed {
    NSCalendarUnit all = 0;
    for (int one = 0; one < UNITS; one++) all |= units[one].unit;
    // A week of a year is as long as one of a month.
    if (allowed & NSCalendarUnitWeekOfYear) allowed = (allowed & ~NSCalendarUnitWeekOfYear) | NSCalendarUnitWeekOfMonth;
    CHECK(!(allowed & ~all), "only the units from years to seconds, with weeks of a month, can be allowed");
    _allowedUnits = allowed;
}
+ (NSString *)localizedStringFromDateComponents:(NSDateComponents *)components
                                     unitsStyle:(NSDateComponentsFormatterUnitsStyle)style {
    NSDateComponentsFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setUnitsStyle:style];
    return [formatter stringFromDateComponents:components];
}

- (NSLocale *)_locale {
    NSLocale *locale = [_calendar locale];
    return [[locale localeIdentifier] length] ? locale : [NSLocale currentLocale];
}
// The numbers of the units, as many as there are, as text.
- (NSString *)_write:(const double *)values shown:(const BOOL *)shown {
    NSLocale *locale = [self _locale];
    int count = 0, last = -1, first = -1;
    for (int one = 0; one < UNITS; one++)
        if (shown[one]) {
            if (first < 0) first = one;
            last = one;
            count++;
        }
    if (!count) return nil;
    BOOL is_half = values[last] != trunc(values[last]);
    NSString *text = nil;
    if (_unitsStyle == NSDateComponentsFormatterUnitsStylePositional) {
        // Numbers at their places, which every unit but the first fills with two figures from hours on.
        NSMutableArray *parts = [NSMutableArray array];
        BOOL pads = (_zeroFormattingBehavior & NSDateComponentsFormatterZeroFormattingBehaviorPad) != 0;
        for (int one = first; one <= last; one++) {
            if (!shown[one]) continue;
            NSNumberFormatter *numbers = _NSDecimalFormatter(locale);
            [numbers setUsesGroupingSeparator:one == first];
            BOOL is_time = one >= 4;
            if (is_time && (pads || (one > 4 && [parts count]))) [numbers setMinimumIntegerDigits:2];
            [numbers setMaximumFractionDigits:one == last ? 1 : 0];
            NSString *part = [numbers stringFromNumber:@(fabs(values[one]))];
            if ([parts count]) [parts addObject:one > 4 ? @":" : @" "];
            // Days and more have no place of their own, so they say what they are.
            if (!is_time && count > 1)
                part = _NSMeasured(locale, UAMEASFMT_WIDTH_NARROW, numbers, fabs(values[one]), units[one].measure);
            [parts addObject:part];
        }
        // The sign stands once, before all.
        for (int one = first; one <= last; one++)
            if (shown[one] && values[one] < 0 && ![[parts firstObject] isEqual:@"-"]) [parts insertObject:@"-" atIndex:0];
        text = [parts componentsJoinedByString:@""];
    } else {
        UAMeasureFormatWidth width =
            _unitsStyle == NSDateComponentsFormatterUnitsStyleAbbreviated ? UAMEASFMT_WIDTH_NARROW
            : _unitsStyle == NSDateComponentsFormatterUnitsStyleShort     ? UAMEASFMT_WIDTH_SHORT
            : _unitsStyle == NSDateComponentsFormatterUnitsStyleBrief     ? UAMEASFMT_WIDTH_SHORTER
                                                                          : UAMEASFMT_WIDTH_WIDE;
        UAMeasure measures[UNITS];
        int32_t all = 0;
        for (int one = 0; one < UNITS; one++)
            if (shown[one]) measures[all++] = (UAMeasure){values[one], units[one].measure};
        UErrorCode opened = U_ZERO_ERROR;
        const char *name = [[locale localeIdentifier] UTF8String];
        BOOL is_spelled = _unitsStyle == NSDateComponentsFormatterUnitsStyleSpellOut;
        UNumberFormat *numbers = unum_open(is_spelled ? UNUM_SPELLOUT : UNUM_DECIMAL, NULL, 0, name, NULL, &opened);
        if (!is_spelled) unum_setAttribute(numbers, UNUM_MAX_FRACTION_DIGITS, is_half ? 1 : 0);
        UAMeasureFormat *format = uameasfmt_open(name, width, numbers, &opened);
        if (U_FAILURE(opened)) return nil;
        // Of several, ICU spells only the last.
        NSMutableArray *parts = [NSMutableArray array];
        for (int32_t one = 0; one < all; one += is_spelled ? 1 : all) {
            NSString *part = nil;
            ICU_TEXT(part, uameasfmt_formatMultiple(format, measures + one, is_spelled ? 1 : all, characters, room, &status));
            if (part) [parts addObject:part];
        }
        text = [parts componentsJoinedByString:@", "];
        uameasfmt_close(format);
    }
    if (_includesApproximationPhrase) text = [@"About " stringByAppendingString:text];
    if (_includesTimeRemainingPhrase) text = [text stringByAppendingString:@" remaining"];
    return text;
}
- (NSString *)_stringFrom:(NSDateComponents *)components fraction:(double)fraction {
    NSCalendarUnit allowed = _allowedUnits;
    if (!allowed)
        for (int one = 0; one < UNITS; one++) allowed |= units[one].unit;
    double values[UNITS] = {0};
    BOOL shown[UNITS] = {NO}, is_less = NO;
    int first = -1, last = -1;
    for (int one = 0; one < UNITS; one++) {
        NSInteger value = [components valueForComponent:units[one].unit];
        // What was not asked for is not there.
        if (!(allowed & units[one].unit) || value == NSDateComponentUndefined) continue;
        values[one] = (double)value;
        is_less = is_less || value < 0;
        shown[one] = YES;
        if (first < 0) first = one;
        last = one;
    }
    if (first < 0) return nil;
    values[last] += fraction;

    // One of the largest unit and a part of it is as many of the next as people say.
    if (_collapsesLargestUnit) {
        int top = first;
        while (top < last && !values[top]) top++;
        int next = top + 1;
        while (next <= last && !shown[next]) next++;
        if (next <= last && fabs(values[top]) == 1 && next == top + 1 && (double)units[top].next > 1 && values[next]) {
            values[next] += values[top] * units[top].next;
            values[top] = 0;
        }
    }

    // Which zeros are left out.
    NSDateComponentsFormatterZeroFormattingBehavior zeros = _zeroFormattingBehavior;
    if (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDefault)
        zeros = _unitsStyle == NSDateComponentsFormatterUnitsStylePositional
                    ? NSDateComponentsFormatterZeroFormattingBehaviorDropLeading
                    : NSDateComponentsFormatterZeroFormattingBehaviorDropAll;
    int lead = -1, tail = -1;
    for (int one = 0; one < UNITS; one++)
        if (shown[one] && values[one]) {
            if (lead < 0) lead = one;
            tail = one;
        }
    // Of nothing at all, the smallest says so.
    if (lead < 0) lead = tail = last;
    for (int one = 0; one < UNITS; one++) {
        if (!shown[one] || values[one] || (one == last && lead == last)) continue;
        if (one < lead && (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropLeading)) shown[one] = NO;
        if (one > tail && (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropTrailing)) shown[one] = NO;
        if (one > lead && one < tail && (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropMiddle)) shown[one] = NO;
    }

    // No more than are wanted, the last of them rounded.
    if (_maximumUnitCount > 0) {
        int count = 0, kept = -1;
        for (int one = lead; one < UNITS; one++) {
            if (!shown[one]) continue;
            if (++count <= _maximumUnitCount) {
                kept = one;
                continue;
            }
            if (count == _maximumUnitCount + 1 && kept >= 0) {
                double part = 0, size = 1;
                for (int rest = kept + 1; rest < UNITS; rest++) {
                    size *= units[rest - 1].next;
                    part += values[rest] / size;
                }
                values[kept] += _allowsFractionalUnits ? round(part * 10) / 10 : round(part);
            }
            shown[one] = NO;
        }
    }
    // Of words, the first that is not nothing has it.
    if (is_less) {
        BOOL is_first = YES;
        for (int one = 0; one < UNITS; one++) {
            if (!shown[one]) continue;
            if (!is_first) values[one] = fabs(values[one]);
            if (is_first && !values[one]) continue;
            is_first = NO;
        }
    }
    return [self _write:values shown:shown];
}
- (NSString *)stringFromDateComponents:(NSDateComponents *)components {
    CHECK(components, "there are no components");
    // Counted again in the units that are allowed, from a day.
    NSCalendar *calendar = _calendar ? _calendar : [NSCalendar currentCalendar];
    NSDate *start = _referenceDate ? _referenceDate : [NSDate dateWithTimeIntervalSinceReferenceDate:0];
    NSDate *end = [calendar dateByAddingComponents:components toDate:start options:0];
    if (!_allowedUnits || !end) return [self _stringFrom:components fraction:0];
    return [self stringFromDate:start toDate:end];
}
- (NSString *)stringFromDate:(NSDate *)start toDate:(NSDate *)end {
    CHECK(start && end, "there is no date");
    NSCalendar *calendar = _calendar ? _calendar : [NSCalendar currentCalendar];
    NSCalendarUnit allowed = _allowedUnits;
    if (!allowed)
        for (int one = 0; one < UNITS; one++)
            if (units[one].unit != NSCalendarUnitWeekOfMonth) allowed |= units[one].unit;
    NSDateComponents *components = [calendar components:allowed fromDate:start toDate:end options:0];
    double fraction = 0;
    if (_allowsFractionalUnits) {
        NSDate *whole = [calendar dateByAddingComponents:components toDate:start options:0];
        double size = 1;
        for (int one = UNITS - 1; one >= 0 && !(allowed & units[one].unit); one--) size *= one ? units[one - 1].next : 1;
        fraction = round([end timeIntervalSinceDate:whole] / size * 10) / 10;
    }
    return [self _stringFrom:components fraction:fraction];
}
- (NSString *)stringFromTimeInterval:(NSTimeInterval)interval {
    NSDate *start = _referenceDate ? _referenceDate : [NSDate dateWithTimeIntervalSinceReferenceDate:0];
    // To the whole second, as people read it.
    if (!_allowsFractionalUnits) interval = trunc(interval);
    return [self stringFromDate:start toDate:[start dateByAddingTimeInterval:interval]];
}
- (NSString *)stringForObjectValue:(id)object {
    if ([object isKindOfClass:[NSDateComponents class]]) return [self stringFromDateComponents:object];
    return [object isKindOfClass:[NSNumber class]] ? [self stringFromTimeInterval:[object doubleValue]] : nil;
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    if (error) *error = @"The value can not be read from text.";
    return NO;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:_calendar forKey:@"NS.calendar"];
    [coder encodeObject:_referenceDate forKey:@"NS.referenceDate"];
    [coder encodeInteger:(NSInteger)_unitsStyle forKey:@"NS.unitsStyle"];
    [coder encodeInteger:(NSInteger)_allowedUnits forKey:@"NS.allowedUnits"];
    [coder encodeInteger:(NSInteger)_zeroFormattingBehavior forKey:@"NS.zeroFormattingBehavior"];
    [coder encodeInteger:_maximumUnitCount forKey:@"NS.maximumUnitCount"];
    [coder encodeInteger:(NSInteger)_formattingContext forKey:@"NS.formattingContext"];
    [coder encodeBool:_allowsFractionalUnits forKey:@"NS.allowsFractionalUnits"];
    [coder encodeBool:_collapsesLargestUnit forKey:@"NS.collapsesLargestUnit"];
    [coder encodeBool:_includesApproximationPhrase forKey:@"NS.includesApproximationPhrase"];
    [coder encodeBool:_includesTimeRemainingPhrase forKey:@"NS.includesTimeRemainingPhrase"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    [self setCalendar:[coder decodeObjectOfClass:[NSCalendar class] forKey:@"NS.calendar"]];
    [self setReferenceDate:[coder decodeObjectOfClass:[NSDate class] forKey:@"NS.referenceDate"]];
    _unitsStyle = (NSDateComponentsFormatterUnitsStyle)[coder decodeIntegerForKey:@"NS.unitsStyle"];
    [self setAllowedUnits:(NSCalendarUnit)[coder decodeIntegerForKey:@"NS.allowedUnits"]];
    _zeroFormattingBehavior =
        (NSDateComponentsFormatterZeroFormattingBehavior)[coder decodeIntegerForKey:@"NS.zeroFormattingBehavior"];
    _maximumUnitCount = [coder decodeIntegerForKey:@"NS.maximumUnitCount"];
    _formattingContext = (NSFormattingContext)[coder decodeIntegerForKey:@"NS.formattingContext"];
    _allowsFractionalUnits = [coder decodeBoolForKey:@"NS.allowsFractionalUnits"];
    _collapsesLargestUnit = [coder decodeBoolForKey:@"NS.collapsesLargestUnit"];
    _includesApproximationPhrase = [coder decodeBoolForKey:@"NS.includesApproximationPhrase"];
    _includesTimeRemainingPhrase = [coder decodeBoolForKey:@"NS.includesTimeRemainingPhrase"];
    return self;
}
@end
