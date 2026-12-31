// SPDX-License-Identifier: Apache-2.0
// How large a file or the memory is, as text.
#import "measures.h"
#include <math.h>

@implementation NSByteCountFormatter
@synthesize allowedUnits = _allowedUnits, countStyle = _countStyle, formattingContext = _formattingContext,
            allowsNonnumericFormatting = _allowsNonnumericFormatting, includesUnit = _includesUnit,
            includesCount = _includesCount, includesActualByteCount = _includesActualByteCount, adaptive = _adaptive,
            zeroPadsFractionDigits = _zeroPads;
- (instancetype)init {
    if ((self = [super init])) _allowsNonnumericFormatting = _includesUnit = _includesCount = _adaptive = YES;
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSByteCountFormatter *copy = [super copyWithZone:zone];
    copy->_allowedUnits = _allowedUnits;
    copy->_countStyle = _countStyle;
    copy->_formattingContext = _formattingContext;
    copy->_allowsNonnumericFormatting = _allowsNonnumericFormatting;
    copy->_includesUnit = _includesUnit;
    copy->_includesCount = _includesCount;
    copy->_includesActualByteCount = _includesActualByteCount;
    copy->_adaptive = _adaptive;
    copy->_zeroPads = _zeroPads;
    return copy;
}
+ (NSString *)stringFromByteCount:(long long)count countStyle:(NSByteCountFormatterCountStyle)style {
    NSByteCountFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setCountStyle:style];
    return [formatter stringFromByteCount:count];
}
+ (NSString *)stringFromMeasurement:(NSMeasurement *)measurement countStyle:(NSByteCountFormatterCountStyle)style {
    NSByteCountFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setCountStyle:style];
    return [formatter stringFromMeasurement:measurement];
}
- (NSString *)stringFromMeasurement:(NSMeasurement *)measurement {
    double bytes = [[measurement measurementByConvertingToUnit:[NSUnitInformationStorage bytes]] doubleValue];
    return [self stringFromByteCount:bytes >= 0x1p63 ? LLONG_MAX : (long long)bytes];
}

static NSNumberFormatter *digits(NSLocale *locale, NSUInteger least, NSUInteger most) {
    NSNumberFormatter *numbers = _NSDecimalFormatter(locale);
    [numbers setMinimumFractionDigits:least];
    [numbers setMaximumFractionDigits:most];
    return numbers;
}
- (NSString *)_text:(NSString *)number
                 of:(double)value
               unit:(UAMeasureUnit)unit
             symbol:(NSString *)symbol
             locale:(NSLocale *)locale {
    if (!_includesUnit) return number;
    NSString *name =
        unit == NONE
            ? symbol
            : _NSUnitWith(locale, unit == UAMEASUNIT_DIGITAL_BYTE ? UAMEASFMT_WIDTH_WIDE : UAMEASFMT_WIDTH_SHORT, value,
                          unit);
    // The system writes it like the others, with a capital letter.
    if ([name isEqual:@"kB"]) name = @"KB";
    return _includesCount ? [NSString stringWithFormat:@"%@ %@", number, name] : name;
}
- (NSString *)stringFromByteCount:(long long)count {
    static const struct {
        UAMeasureUnit unit;
        __unsafe_unretained NSString *symbol;
        // How exact a number is, where the formatter chooses.
        int digits;
    } units[] = {{UAMEASUNIT_DIGITAL_BYTE, @"bytes", 0},
                 {UAMEASUNIT_DIGITAL_KILOBYTE, @"KB", 0},
                 {UAMEASUNIT_DIGITAL_MEGABYTE, @"MB", 1},
                 {UAMEASUNIT_DIGITAL_GIGABYTE, @"GB", 2},
                 {UAMEASUNIT_DIGITAL_TERABYTE, @"TB", 2},
                 {UAMEASUNIT_DIGITAL_PETABYTE, @"PB", 2},
                 {NONE, @"EB", 2},
                 {NONE, @"ZB", 2},
                 {NONE, @"YB", 2}};
    enum { COUNT = 9 };
    NSLocale *locale = [NSLocale currentLocale];
    BOOL is_binary =
        _countStyle == NSByteCountFormatterCountStyleMemory || _countStyle == NSByteCountFormatterCountStyleBinary;
    double step = is_binary ? 1024 : 1000, size = fabs((double)count);
    NSByteCountFormatterUnits allowed = _allowedUnits ? _allowedUnits : NSByteCountFormatterUseAll;

    // The largest unit that there is one of, and otherwise the smallest that is allowed.
    int chosen = -1, first = -1;
    double by = 1, chosen_by = 1;
    for (int one = 0; one < COUNT; one++, by *= step) {
        if (!(allowed & (one == COUNT - 1 ? NSByteCountFormatterUseYBOrHigher : 1UL << one))) continue;
        if (first < 0) first = one, chosen = one, chosen_by = by;
        // What would be rounded to a whole one of it is one of it.
        if (size >= by || (one > first && size / by >= 0.9995)) chosen = one, chosen_by = by;
    }
    if (!count && _allowsNonnumericFormatting && _includesUnit && _includesCount) {
        // Nothing is said in the smallest unit that people speak of.
        int zero = _allowedUnits && !(allowed & NSByteCountFormatterUseKB) ? first : 1;
        return [self _text:@"Zero" of:0 unit:units[zero].unit symbol:units[zero].symbol locale:locale];
    }
    double value = (double)count / chosen_by;
    NSString *number;
    if (_adaptive) {
        NSUInteger most = (NSUInteger)units[chosen].digits;
        number = [digits(locale, _zeroPads ? most : 0, most) stringFromNumber:@(value)];
    } else {
        // Three figures, whatever the unit.
        double large = fabs(value);
        NSUInteger most = !chosen || large >= 100 ? 0 : large >= 10 ? 1 : 2;
        number = [digits(locale, _zeroPads ? most : 0, most) stringFromNumber:@(value)];
    }
    NSString *text = [self _text:number of:value unit:units[chosen].unit symbol:units[chosen].symbol locale:locale];
    if (!_includesActualByteCount || !chosen) return text;
    NSString *exact = [digits(locale, 0, 0) stringFromNumber:@(count)];
    NSString *bytes = _NSUnitWith(locale, UAMEASFMT_WIDTH_WIDE, (double)count, UAMEASUNIT_DIGITAL_BYTE);
    return [NSString stringWithFormat:_includesUnit ? @"%@ (%@ %@)" : @"%@ (%@)", text, exact, bytes];
}
- (NSString *)stringForObjectValue:(id)object {
    if ([object isKindOfClass:[NSNumber class]]) return [self stringFromByteCount:[object longLongValue]];
    if ([object isKindOfClass:[NSMeasurement class]] &&
        [[(NSMeasurement *)object unit] isKindOfClass:[NSUnitInformationStorage class]])
        return [self stringFromMeasurement:object];
    return nil;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeInteger:(NSInteger)_allowedUnits forKey:@"NSUnits"];
    [coder encodeInteger:(NSInteger)_countStyle forKey:@"NSKBSize"];
    [coder encodeInteger:(NSInteger)_formattingContext forKey:@"NSFormattingContext"];
    [coder encodeBool:!_allowsNonnumericFormatting forKey:@"NSNoNonnumeric"];
    [coder encodeBool:!_includesUnit forKey:@"NSNoUnit"];
    [coder encodeBool:!_includesCount forKey:@"NSNoCount"];
    [coder encodeBool:_includesActualByteCount forKey:@"NSActual"];
    [coder encodeBool:!_adaptive forKey:@"NSNoAdaptive"];
    [coder encodeBool:_zeroPads forKey:@"NSZeroPad"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    _allowedUnits = (NSByteCountFormatterUnits)[coder decodeIntegerForKey:@"NSUnits"];
    _countStyle = (NSByteCountFormatterCountStyle)[coder decodeIntegerForKey:@"NSKBSize"];
    _formattingContext = (NSFormattingContext)[coder decodeIntegerForKey:@"NSFormattingContext"];
    _allowsNonnumericFormatting = ![coder decodeBoolForKey:@"NSNoNonnumeric"];
    _includesUnit = ![coder decodeBoolForKey:@"NSNoUnit"];
    _includesCount = ![coder decodeBoolForKey:@"NSNoCount"];
    _includesActualByteCount = [coder decodeBoolForKey:@"NSActual"];
    _adaptive = ![coder decodeBoolForKey:@"NSNoAdaptive"];
    _zeroPads = [coder decodeBoolForKey:@"NSZeroPad"];
    return self;
}
@end
