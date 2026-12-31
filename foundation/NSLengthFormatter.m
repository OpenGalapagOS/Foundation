// SPDX-License-Identifier: Apache-2.0
// Lengths, masses and energies as text: three formatters of one make.
#import "measures.h"
#include <math.h>

struct one_unit {
    NSInteger unit;
    UAMeasureUnit measure;
    double in_base;
};
static const struct one_unit lengths[] = {
    {NSLengthFormatterUnitKilometer, UAMEASUNIT_LENGTH_KILOMETER, 1000},
    {NSLengthFormatterUnitMeter, UAMEASUNIT_LENGTH_METER, 1},
    {NSLengthFormatterUnitCentimeter, UAMEASUNIT_LENGTH_CENTIMETER, 0.01},
    {NSLengthFormatterUnitMillimeter, UAMEASUNIT_LENGTH_MILLIMETER, 0.001},
    {NSLengthFormatterUnitMile, UAMEASUNIT_LENGTH_MILE, 1609.344},
    {NSLengthFormatterUnitYard, UAMEASUNIT_LENGTH_YARD, 0.9144},
    {NSLengthFormatterUnitFoot, UAMEASUNIT_LENGTH_FOOT, 0.3048},
    {NSLengthFormatterUnitInch, UAMEASUNIT_LENGTH_INCH, 0.0254},
    {0}};
static const struct one_unit masses[] = {
    {NSMassFormatterUnitKilogram, UAMEASUNIT_MASS_KILOGRAM, 1},
    {NSMassFormatterUnitGram, UAMEASUNIT_MASS_GRAM, 0.001},
    {NSMassFormatterUnitStone, UAMEASUNIT_MASS_STONE, 6.35029318},
    {NSMassFormatterUnitPound, UAMEASUNIT_MASS_POUND, 0.45359237},
    {NSMassFormatterUnitOunce, UAMEASUNIT_MASS_OUNCE, 0.028349523125},
    {0}};
static const struct one_unit energies[] = {
    {NSEnergyFormatterUnitKilojoule, UAMEASUNIT_ENERGY_KILOJOULE, 1000},
    {NSEnergyFormatterUnitJoule, UAMEASUNIT_ENERGY_JOULE, 1},
    {NSEnergyFormatterUnitKilocalorie, UAMEASUNIT_ENERGY_KILOCALORIE, 4184},
    {NSEnergyFormatterUnitCalorie, UAMEASUNIT_ENERGY_CALORIE, 4.184},
    {0}};

// The first unit of a list that there is one of at least, or the last.
static const struct one_unit *pick(const struct one_unit *all, const NSInteger *wanted, double value) {
    const struct one_unit *found = NULL;
    for (; *wanted; wanted++)
        for (const struct one_unit *one = all; one->unit; one++)
            if (one->unit == *wanted) {
                found = one;
                if (fabs(value) >= one->in_base) return found;
            }
    return found;
}
static BOOL is_metric(void) { return [[[NSLocale currentLocale] objectForKey:NSLocaleUsesMetricSystem] boolValue]; }
static const struct one_unit *natural(id self, BOOL person, double value) {
    static const NSInteger metric[] = {NSLengthFormatterUnitKilometer, NSLengthFormatterUnitMeter,
                                       NSLengthFormatterUnitCentimeter, NSLengthFormatterUnitMillimeter, 0},
                           other[] = {NSLengthFormatterUnitMile, NSLengthFormatterUnitFoot, NSLengthFormatterUnitInch, 0},
                           tall[] = {NSLengthFormatterUnitCentimeter, 0}, tall_other[] = {NSLengthFormatterUnitFoot, 0},
                           grams[] = {NSMassFormatterUnitKilogram, NSMassFormatterUnitGram, 0},
                           pounds[] = {NSMassFormatterUnitPound, NSMassFormatterUnitOunce, 0},
                           heavy[] = {NSMassFormatterUnitKilogram, 0}, heavy_other[] = {NSMassFormatterUnitPound, 0},
                           joules[] = {NSEnergyFormatterUnitKilojoule, NSEnergyFormatterUnitJoule, 0},
                           food[] = {NSEnergyFormatterUnitKilocalorie, 0};
    if ([self isKindOfClass:[NSLengthFormatter class]])
        return pick(lengths, person ? is_metric() ? tall : tall_other : is_metric() ? metric : other, value);
    if ([self isKindOfClass:[NSMassFormatter class]])
        return pick(masses, person ? is_metric() ? heavy : heavy_other : is_metric() ? grams : pounds, value);
    return pick(energies, person ? food : joules, value);
}
static const struct one_unit *of(const struct one_unit *all, NSInteger unit) {
    for (; all->unit; all++)
        if (all->unit == unit) return all;
    [NSException raise:NSInvalidArgumentException format:@"%ld is not a unit of the formatter", (long)unit];
    return NULL;
}

#define FORMATTER(Name, units, base, Property) \
    @implementation NS##Name##Formatter \
    @synthesize unitStyle = _unitStyle; \
    -(instancetype)init { \
        if ((self = [super init])) _unitStyle = NSFormattingUnitStyleMedium; \
        return self; \
    } \
    -(void)dealloc { \
        [_numberFormatter release]; \
        [super dealloc]; \
    } \
    -(id)copyWithZone : (NSZone *)zone { \
        NS##Name##Formatter *copy = [super copyWithZone:zone]; \
        copy->_unitStyle = _unitStyle; \
        copy->_isForPerson = _isForPerson; \
        copy->_numberFormatter = [_numberFormatter copy]; \
        return copy; \
    } \
    -(BOOL)isFor##Property { \
        return _isForPerson; \
    } \
    -(void)setFor##Property : (BOOL)value { \
        _isForPerson = value; \
    } \
    -(NSNumberFormatter *)numberFormatter { \
        return _numberFormatter ? _numberFormatter : _NSDecimalFormatter(nil); \
    } \
    -(void)setNumberFormatter : (NSNumberFormatter *)formatter { \
        [_numberFormatter autorelease]; \
        _numberFormatter = [formatter copy]; \
    } \
    -(NSString *)stringFromValue : (double)value unit : (NS##Name##FormatterUnit)unit { \
        return _NSMeasured([[self numberFormatter] locale], _NSWidthOf(_unitStyle), [self numberFormatter], value, \
                           of(units, unit)->measure); \
    } \
    -(NSString *)stringFrom##base : (double)value { \
        const struct one_unit *unit = natural(self, _isForPerson, value); \
        return [self stringFromValue:value / unit->in_base unit:(NS##Name##FormatterUnit)unit->unit]; \
    } \
    -(NSString *)unitStringFromValue : (double)value unit : (NS##Name##FormatterUnit)unit { \
        return _NSUnitWith([[self numberFormatter] locale], _NSWidthOf(_unitStyle), value, of(units, unit)->measure); \
    } \
    -(NSString *)unitStringFrom##base : (double)value usedUnit : (NS##Name##FormatterUnit *)used { \
        const struct one_unit *unit = natural(self, _isForPerson, value); \
        if (used) *used = (NS##Name##FormatterUnit)unit->unit; \
        return [self unitStringFromValue:value / unit->in_base unit:(NS##Name##FormatterUnit)unit->unit]; \
    } \
    -(NSString *)stringForObjectValue : (id)object { \
        return [object isKindOfClass:[NSNumber class]] ? [self stringFrom##base:[object doubleValue]] : nil; \
    } \
    -(BOOL)getObjectValue : (id *)object forString : (NSString *)string errorDescription : (NSString **)error { \
        /* As on macOS: text does not come back. */ \
        if (error) *error = @"The value can not be read from text."; \
        return NO; \
    } \
    -(void)encodeWithCoder : (NSCoder *)coder { \
        [super encodeWithCoder:coder]; \
        [coder encodeObject:_numberFormatter forKey:@"NS.numberFormatter"]; \
        [coder encodeInteger:(NSInteger)_unitStyle forKey:@"NS.unitStyle"]; \
        [coder encodeBool:_isForPerson forKey:@"NS.for" #Property]; \
    } \
    -(instancetype)initWithCoder : (NSCoder *)coder { \
        if (!(self = [super initWithCoder:coder])) return nil; \
        Class numbers = [NSNumberFormatter class]; \
        _numberFormatter = [[coder decodeObjectOfClass:numbers forKey:@"NS.numberFormatter"] copy]; \
        _unitStyle = (NSFormattingUnitStyle)[coder decodeIntegerForKey:@"NS.unitStyle"]; \
        _isForPerson = [coder decodeBoolForKey:@"NS.for" #Property]; \
        return self; \
    } \
    @end
// clang-format off
FORMATTER(Length, lengths, Meters, PersonHeightUse)
FORMATTER(Mass, masses, Kilograms, PersonMassUse)
FORMATTER(Energy, energies, Joules, FoodEnergyUse)
// clang-format on
