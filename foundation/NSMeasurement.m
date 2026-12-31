// SPDX-License-Identifier: Apache-2.0
// How much there is of a unit, and that as text.
#import "measures.h"
#include <math.h>

@implementation NSMeasurement
- (instancetype)initWithDoubleValue:(double)value unit:(NSUnit *)unit {
    CHECK(unit, "a measurement has a unit");
    if ((self = [super init])) {
        _doubleValue = value;
        _unit = [unit copy];
    }
    return self;
}
- (void)dealloc {
    [_unit release];
    [super dealloc];
}
- (NSUnit *)unit {
    return _unit;
}
- (double)doubleValue {
    return _doubleValue;
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
static Class kind(NSUnit *unit) {
    // What is made of a kind is of that kind.
    Class class = [unit class];
    while (class_getSuperclass(class) != [NSDimension class] && class_getSuperclass(class) != [NSUnit class] &&
           class_getSuperclass(class))
        class = class_getSuperclass(class);
    return class;
}
- (BOOL)canBeConvertedToUnit:(NSUnit *)unit {
    if ([_unit isEqual:unit]) return YES;
    return [_unit isKindOfClass:[NSDimension class]] && [unit isKindOfClass:[NSDimension class]] &&
           kind(_unit) == kind(unit);
}
- (NSMeasurement *)measurementByConvertingToUnit:(NSUnit *)unit {
    CHECK([self canBeConvertedToUnit:unit], "a unit does not become one of another kind");
    if ([_unit isEqual:unit]) return self;
    double base = [[(NSDimension *)_unit converter] baseUnitValueFromValue:_doubleValue];
    double value = [[(NSDimension *)unit converter] valueFromBaseUnitValue:base];
    return [[[NSMeasurement alloc] initWithDoubleValue:value unit:unit] autorelease];
}
- (NSMeasurement *)_with:(NSMeasurement *)other sign:(int)sign {
    CHECK(other && [other canBeConvertedToUnit:_unit], "measurements of two kinds can not be added");
    if ([_unit isEqual:[other unit]])
        return [[[NSMeasurement alloc] initWithDoubleValue:_doubleValue + sign * [other doubleValue]
                                                      unit:_unit] autorelease];
    // In the unit that both are made of.
    NSUnit *base = [[_unit class] baseUnit];
    double mine = [[self measurementByConvertingToUnit:base] doubleValue];
    double its = [[other measurementByConvertingToUnit:base] doubleValue];
    return [[[NSMeasurement alloc] initWithDoubleValue:mine + sign * its unit:base] autorelease];
}
- (NSMeasurement *)measurementByAddingMeasurement:(NSMeasurement *)other {
    return [self _with:other sign:1];
}
- (NSMeasurement *)measurementBySubtractingMeasurement:(NSMeasurement *)other {
    return [self _with:other sign:-1];
}
- (double)_inBase {
    return [_unit isKindOfClass:[NSDimension class]]
               ? [[(NSDimension *)_unit converter] baseUnitValueFromValue:_doubleValue] : _doubleValue;
}
- (NSUInteger)hash {
    return [@([self _inBase]) hash];
}
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSMeasurement class]]) return NO;
    if ([_unit isEqual:[object unit]]) return _doubleValue == [object doubleValue];
    return [self canBeConvertedToUnit:[object unit]] && [self _inBase] == [object _inBase];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p> value: %f unit: %@", [self class], self, _doubleValue, [_unit symbol]];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeDouble:_doubleValue forKey:@"NS.value"];
    [coder encodeObject:_unit forKey:@"NS.unit"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSUnit *unit = [coder decodeObjectOfClass:[NSUnit class] forKey:@"NS.unit"];
    if (unit) return [self initWithDoubleValue:[coder decodeDoubleForKey:@"NS.value"] unit:unit];
    [self release];
    return nil;
}
@end

@implementation NSMeasurementFormatter
@synthesize unitOptions = _unitOptions, unitStyle = _unitStyle;
- (instancetype)init {
    if ((self = [super init])) _unitStyle = NSFormattingUnitStyleMedium;
    return self;
}
- (void)dealloc {
    [_locale release];
    [_numberFormatter release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    NSMeasurementFormatter *copy = [super copyWithZone:zone];
    copy->_unitOptions = _unitOptions;
    copy->_unitStyle = _unitStyle;
    copy->_locale = [_locale copy];
    copy->_numberFormatter = [_numberFormatter copy];
    return copy;
}
- (NSLocale *)locale {
    return _locale ? _locale : [NSLocale currentLocale];
}
- (void)setLocale:(NSLocale *)locale {
    [_locale autorelease];
    _locale = [locale copy];
}
- (NSNumberFormatter *)numberFormatter {
    return _numberFormatter ? _numberFormatter : _NSDecimalFormatter([self locale]);
}
- (void)setNumberFormatter:(NSNumberFormatter *)formatter {
    [_numberFormatter autorelease];
    _numberFormatter = [formatter copy];
}

// The units of a kind from large to small, those of a place that measures otherwise after them.
static NSArray *scale(NSUnit *unit, BOOL is_metric) {
    if ([unit isKindOfClass:[NSUnitLength class]])
        return is_metric ? @[NSUnitLength.kilometers, NSUnitLength.meters, NSUnitLength.centimeters,
                             NSUnitLength.millimeters]
                         : @[NSUnitLength.miles, NSUnitLength.feet, NSUnitLength.inches];
    if ([unit isKindOfClass:[NSUnitMass class]])
        return is_metric ? @[NSUnitMass.kilograms, NSUnitMass.grams, NSUnitMass.milligrams, NSUnitMass.micrograms]
                         : @[NSUnitMass.pounds, NSUnitMass.ounces];
    if ([unit isKindOfClass:[NSUnitVolume class]])
        return is_metric ? @[NSUnitVolume.liters, NSUnitVolume.milliliters]
                         : @[NSUnitVolume.gallons, NSUnitVolume.fluidOunces];
    if ([unit isKindOfClass:[NSUnitArea class]])
        return is_metric ? @[NSUnitArea.squareKilometers, NSUnitArea.squareMeters, NSUnitArea.squareCentimeters]
                         : @[NSUnitArea.squareMiles, NSUnitArea.squareFeet, NSUnitArea.squareInches];
    if ([unit isKindOfClass:[NSUnitPower class]])
        return @[NSUnitPower.gigawatts, NSUnitPower.megawatts, NSUnitPower.kilowatts, NSUnitPower.watts,
                 NSUnitPower.milliwatts];
    if ([unit isKindOfClass:[NSUnitFrequency class]])
        return @[NSUnitFrequency.gigahertz, NSUnitFrequency.megahertz, NSUnitFrequency.kilohertz, NSUnitFrequency.hertz];
    if ([unit isKindOfClass:[NSUnitDuration class]])
        return @[NSUnitDuration.hours, NSUnitDuration.minutes, NSUnitDuration.seconds, NSUnitDuration.milliseconds,
                 NSUnitDuration.microseconds, NSUnitDuration.nanoseconds];
    if ([unit isKindOfClass:[NSUnitInformationStorage class]])
        return @[NSUnitInformationStorage.petabytes, NSUnitInformationStorage.terabytes,
                 NSUnitInformationStorage.gigabytes, NSUnitInformationStorage.megabytes,
                 NSUnitInformationStorage.kilobytes, NSUnitInformationStorage.bytes];
    if ([unit isKindOfClass:[NSUnitEnergy class]]) {
        BOOL is_calorie = [unit isEqual:NSUnitEnergy.calories] || [unit isEqual:NSUnitEnergy.kilocalories];
        return is_calorie ? @[NSUnitEnergy.kilocalories, NSUnitEnergy.calories]
                          : @[NSUnitEnergy.kilojoules, NSUnitEnergy.joules];
    }
    return nil;
}
- (NSUnit *)_unitFor:(NSMeasurement *)measurement {
    NSUnit *unit = [measurement unit];
    if ((_unitOptions & NSMeasurementFormatterUnitOptionsProvidedUnit) || ![unit isKindOfClass:[NSDimension class]])
        return unit;
    BOOL is_scaled = (_unitOptions & NSMeasurementFormatterUnitOptionsNaturalScale) != 0;
    BOOL is_metric = [[[self locale] objectForKey:NSLocaleUsesMetricSystem] boolValue];
    NSArray *units = is_scaled ? scale(unit, is_metric) : nil;
    for (NSUnit *one in units)
        if (fabs([[measurement measurementByConvertingToUnit:one] doubleValue]) >= 1) return one;
    if (units) return [measurement doubleValue] ? [units lastObject] : unit;
    static const struct {
        const char *category, *usage;
    } usages[] = {{"length", "road"}, {"mass", "default"}, {"temperature", "weather"},
                  {"speed", "default"}, {"volume", "default"}, {"area", "default"}};
    UAMeasureUnit wanted[8];
    NSArray *classes = @[[NSUnitLength class], [NSUnitMass class], [NSUnitTemperature class], [NSUnitSpeed class],
                         [NSUnitVolume class], [NSUnitArea class]];
    for (NSUInteger one = 0; one < [classes count]; one++) {
        if (![unit isKindOfClass:[classes objectAtIndex:one]]) continue;
        if (!_NSUnitsForUsage([self locale], usages[one].category, usages[one].usage, wanted, 8)) return unit;
        NSUnit *its = _NSUnitOfMeasure(wanted[0]);
        return its ? its : unit;
    }
    return unit;
}
- (NSString *)stringFromMeasurement:(NSMeasurement *)measurement {
    CHECK(measurement, "there is no measurement");
    NSUnit *unit = [self _unitFor:measurement];
    double value = [[measurement measurementByConvertingToUnit:unit] doubleValue];
    UAMeasureUnit measure = _NSMeasureUnitOf(unit);
    if ((_unitOptions & NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit) &&
        [unit isKindOfClass:[NSUnitTemperature class]])
        measure = UAMEASUNIT_TEMPERATURE_GENERIC;
    if (measure != NONE)
        return _NSMeasured([self locale], _NSWidthOf(_unitStyle), [self numberFormatter], value, measure);
    return [NSString stringWithFormat:_unitStyle == NSFormattingUnitStyleShort ? @"%@%@" : @"%@ %@",
                                      [[self numberFormatter] stringFromNumber:@(value)], [unit symbol]];
}
- (NSString *)stringFromUnit:(NSUnit *)unit {
    CHECK(unit, "there is no unit");
    UAMeasureUnit measure = _NSMeasureUnitOf(unit);
    NSString *name = nil;
    if (measure != NONE)
        name = _unitStyle == NSFormattingUnitStyleLong
                   ? _NSUnitName([self locale], UAMEASFMT_WIDTH_WIDE, measure)
                   : _NSUnitWith([self locale], _NSWidthOf(_unitStyle), 1, measure);
    return name ? name : [unit symbol];
}
- (NSString *)stringForObjectValue:(id)object {
    if ([object isKindOfClass:[NSMeasurement class]]) return [self stringFromMeasurement:object];
    return [object isKindOfClass:[NSUnit class]] ? [self stringFromUnit:object] : nil;
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeInteger:(NSInteger)_unitOptions forKey:@"NS.unitOptions"];
    [coder encodeInteger:(NSInteger)_unitStyle forKey:@"NS.unitStyle"];
    [coder encodeObject:_locale forKey:@"NS.locale"];
    // A formatter of numbers can not be read back by those who are careful.
    if (![coder requiresSecureCoding]) [coder encodeObject:_numberFormatter forKey:@"NS.numberFormatter"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    _unitOptions = (NSMeasurementFormatterUnitOptions)[coder decodeIntegerForKey:@"NS.unitOptions"];
    _unitStyle = (NSFormattingUnitStyle)[coder decodeIntegerForKey:@"NS.unitStyle"];
    _locale = [[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"] copy];
    if (![coder requiresSecureCoding])
        _numberFormatter = [[coder decodeObjectOfClass:[NSNumberFormatter class] forKey:@"NS.numberFormatter"] copy];
    return self;
}
@end
