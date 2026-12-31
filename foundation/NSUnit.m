// SPDX-License-Identifier: Apache-2.0
// Units, and how one of a kind becomes another.
#import "measures.h"

@implementation NSUnitConverter
- (double)baseUnitValueFromValue:(double)value {
    return value;
}
- (double)valueFromBaseUnitValue:(double)value {
    return value;
}
@end

@implementation NSUnitConverterLinear
- (instancetype)init {
    return [self initWithCoefficient:1 constant:0];
}
- (instancetype)initWithCoefficient:(double)coefficient {
    return [self initWithCoefficient:coefficient constant:0];
}
- (instancetype)initWithCoefficient:(double)coefficient constant:(double)constant {
    if ((self = [super init])) {
        _coefficient = coefficient;
        _constant = constant;
    }
    return self;
}
- (double)coefficient {
    return _coefficient;
}
- (double)constant {
    return _constant;
}
- (double)baseUnitValueFromValue:(double)value {
    return value * _coefficient + _constant;
}
- (double)valueFromBaseUnitValue:(double)value {
    return (value - _constant) / _coefficient;
}
- (NSUInteger)hash {
    return [@(_coefficient) hash];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isMemberOfClass:[self class]] && [object coefficient] == _coefficient &&
                              [(NSUnitConverterLinear *)object constant] == _constant);
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeDouble:_coefficient forKey:@"NS.coefficient"];
    [coder encodeDouble:_constant forKey:@"NS.constant"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithCoefficient:[coder decodeDoubleForKey:@"NS.coefficient"]
                            constant:[coder decodeDoubleForKey:@"NS.constant"]];
}
@end

// For what is less the more there is of it, like the fuel of a way and the way of a fuel.
@interface NSUnitConverterReciprocal : NSUnitConverter <NSSecureCoding> {
    double _reciprocal;
}
@end
@implementation NSUnitConverterReciprocal
- (instancetype)initWithReciprocal:(double)reciprocal {
    if ((self = [super init])) _reciprocal = reciprocal;
    return self;
}
- (double)reciprocal {
    return _reciprocal;
}
- (double)baseUnitValueFromValue:(double)value {
    return _reciprocal / value;
}
- (double)valueFromBaseUnitValue:(double)value {
    return _reciprocal / value;
}
- (NSUInteger)hash {
    return [@(_reciprocal) hash];
}
- (BOOL)isEqual:(id)object {
    return [object isMemberOfClass:[self class]] && [(NSUnitConverterReciprocal *)object reciprocal] == _reciprocal;
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeDouble:_reciprocal forKey:@"NS.reciprocal"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithReciprocal:[coder decodeDoubleForKey:@"NS.reciprocal"]];
}
@end

@implementation NSUnit
- (instancetype)initWithSymbol:(NSString *)symbol {
    CHECK(symbol, "a unit has a symbol");
    if ((self = [super init])) _symbol = [symbol copy];
    return self;
}
- (void)dealloc {
    [_symbol release];
    [super dealloc];
}
- (NSString *)symbol {
    return _symbol;
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSUInteger)hash {
    return [_symbol hash];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isMemberOfClass:[self class]] && [[object symbol] isEqual:_symbol]);
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p> %@", [self class], self, _symbol];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_symbol forKey:@"NS.symbol"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *symbol = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.symbol"];
    if (symbol) return [self initWithSymbol:symbol];
    [self release];
    return nil;
}
@end

@implementation NSDimension
+ (instancetype)baseUnit {
    ABSTRACT;
}
- (instancetype)initWithSymbol:(NSString *)symbol {
    CHECK([self class] != [NSDimension class], "it has to be said how the unit is converted");
    return [self initWithSymbol:symbol converter:[[[NSUnitConverterLinear alloc] init] autorelease]];
}
- (instancetype)initWithSymbol:(NSString *)symbol converter:(NSUnitConverter *)converter {
    CHECK(converter, "it has to be said how the unit is converted");
    if ((self = [super initWithSymbol:symbol])) _converter = [converter retain];
    return self;
}
- (void)dealloc {
    [_converter release];
    [super dealloc];
}
- (NSUnitConverter *)converter {
    return _converter;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([super isEqual:object] && [[object converter] isEqual:_converter]);
}
- (NSUInteger)hash {
    return [super hash];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:_converter forKey:@"NS.converter"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *symbol = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.symbol"];
    NSUnitConverter *converter = [coder decodeObjectOfClass:[NSUnitConverter class] forKey:@"NS.converter"];
    if (symbol && converter) return [self initWithSymbol:symbol converter:converter];
    [self release];
    return nil;
}
@end

#pragma mark Those that are known

// Every one is made once.
#define KIND(Class_, base) \
    @implementation Class_ \
    +(instancetype)baseUnit { \
        return (id)[self base]; \
    }
#define UNIT(Class_, name, symbol_, coefficient_, constant_, measure) \
    +(Class_ *)name { \
        static Class_ *unit; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ \
            NSUnitConverter *converter; \
            if ([Class_ class] == [NSUnitFuelEfficiency class] && coefficient_ != 1.0) \
                converter = [[NSUnitConverterReciprocal alloc] initWithReciprocal:coefficient_]; \
            else \
                converter = [[NSUnitConverterLinear alloc] initWithCoefficient:coefficient_ constant:constant_]; \
            unit = [[Class_ alloc] initWithSymbol:symbol_ converter:converter]; \
            [converter release]; \
        }); \
        return unit; \
    }
#define END(Class_) \
    @end
#include "units.h"
#undef KIND
#undef UNIT
#undef END

@interface NSUnitConcentrationMass (NSMole)
@end
@implementation NSUnitConcentrationMass (NSMole)
+ (NSUnitConcentrationMass *)millimolesPerLiterWithGramsPerMole:(double)grams {
    NSUnitConverterLinear *converter = [[[NSUnitConverterLinear alloc] initWithCoefficient:grams / 1000] autorelease];
    return [[[self alloc] initWithSymbol:@"mmol/L" converter:converter] autorelease];
}
@end

static const struct known {
    __unsafe_unretained NSString *class, *symbol;
    const char *name;
    UAMeasureUnit measure;
} known[] = {
#define KIND(Class_, base)
#define UNIT(Class_, name, symbol, coefficient, constant, measure) {@"" #Class_, symbol, #name, measure},
#define END(Class_)
#include "units.h"
};
UAMeasureUnit _NSMeasureUnitOf(NSUnit *unit) {
    NSString *class = NSStringFromClass([unit class]), *symbol = [unit symbol];
    const struct known *found = NULL;
    for (size_t one = 0; one < sizeof(known) / sizeof(*known); one++) {
        if (![known[one].class isEqual:class] || ![known[one].symbol isEqual:symbol]) continue;
        // Two have the same symbol.
        if (!found || [[NSClassFromString(class) performSelector:sel_registerName(known[one].name)] isEqual:unit])
            found = &known[one];
    }
    return found ? found->measure : NONE;
}
NSUnit *_NSUnitOfMeasure(UAMeasureUnit measure) {
    for (size_t one = 0; one < sizeof(known) / sizeof(*known); one++)
        if (known[one].measure == measure)
            return [NSClassFromString(known[one].class) performSelector:sel_registerName(known[one].name)];
    return nil;
}
