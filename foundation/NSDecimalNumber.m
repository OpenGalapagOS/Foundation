// SPDX-License-Identifier: Apache-2.0
// Decimal numbers as objects, and what is done when one can not be had.
#import "coder.h"
#import "decimal.h"
#include <xlocale.h>

NSExceptionName const NSDecimalNumberExactnessException = @"NSDecimalNumberExactnessException";
NSExceptionName const NSDecimalNumberOverflowException = @"NSDecimalNumberOverflowException";
NSExceptionName const NSDecimalNumberUnderflowException = @"NSDecimalNumberUnderflowException";
NSExceptionName const NSDecimalNumberDivideByZeroException = @"NSDecimalNumberDivideByZeroException";

@implementation NSNumber (NSDecimalNumberExtensions)
- (NSDecimal)decimalValue {
    NSDecimal value;
    double real = [self doubleValue];
    NSString *text = [self description];
    if (CFNumberIsFloatType((CFNumberRef)self) && !(real - real)) {
        // With as many digits as make the same number again.
        char digits[40];
        int count = *[self objCType] == 'f' ? FLT_DIG : DBL_DIG;
        do snprintf_l(digits, sizeof(digits), NULL, "%.*g", count, real);
        while (count++ < DBL_DECIMAL_DIG && strtod_l(digits, NULL, NULL) != real);
        text = [NSString stringWithUTF8String:digits];
    }
    if (!_NSDecimalRead(text, 0, nil, &value)) value = (NSDecimal){._isNegative = 1};
    return value;
}
@end

@implementation NSScanner (NSDecimalNumberScanning)
- (BOOL)scanDecimal:(NSDecimal *)result {
    NSString *string = [self string];
    NSUInteger at = [self scanLocation];
    NSCharacterSet *skipped = [self charactersToBeSkipped];
    while (at < [string length] && [skipped characterIsMember:[string characterAtIndex:at]]) at++;
    NSDecimal value;
    NSUInteger end = _NSDecimalRead(string, at, [self locale], &value);
    if (end == at) return NO;
    [self setScanLocation:end];
    if (result) *result = value;
    return YES;
}
@end

@implementation NSDecimalNumber
- (instancetype)init {
    return [self initWithDecimal:[[NSDecimalNumber notANumber] decimalValue]];
}
- (instancetype)initWithDecimal:(NSDecimal)decimal {
    // NSNumber's own way is that of its placeholder.
    _decimal = decimal;
    return self;
}
- (instancetype)initWithMantissa:(unsigned long long)mantissa exponent:(short)exponent isNegative:(BOOL)negative {
    NSDecimal value = {0};
    for (unsigned long long rest = mantissa; rest; rest >>= 16) value._mantissa[value._length++] = (unsigned short)rest;
    if (value._length) value._isNegative = negative;
    NSDecimalMultiplyByPowerOf10(&value, &value, exponent, NSRoundPlain);
    return [self initWithDecimal:value];
}
- (instancetype)initWithString:(NSString *)string locale:(id)locale {
    NSDecimal value = {._isNegative = 1};
    NSScanner *scanner = [NSScanner scannerWithString:string ? string : @""];
    [scanner setLocale:locale];
    [scanner scanDecimal:&value];
    return [self initWithDecimal:value];
}
- (instancetype)initWithString:(NSString *)string {
    return [self initWithString:string locale:nil];
}
- (instancetype)initWithBytes:(const void *)bytes objCType:(const char *)type {
    if (!strcmp(type, @encode(NSDecimal))) return [self initWithDecimal:*(const NSDecimal *)bytes];
    NSNumber *number = [[NSNumber alloc] initWithBytes:bytes objCType:type];
    self = [self initWithDecimal:[number decimalValue]];
    [number release];
    return self;
}
#define MADE(type, Name) \
    +(NSNumber *)numberWith##Name : (type)value { \
        return [[(NSDecimalNumber *)[self alloc] initWithBytes:&value objCType:@encode(type)] autorelease]; \
    }
// clang-format off
MADE(char, Char) MADE(unsigned char, UnsignedChar) MADE(short, Short) MADE(unsigned short, UnsignedShort)
MADE(int, Int) MADE(unsigned int, UnsignedInt) MADE(long, Long) MADE(unsigned long, UnsignedLong)
MADE(long long, LongLong) MADE(unsigned long long, UnsignedLongLong) MADE(float, Float) MADE(double, Double)
MADE(BOOL, Bool) MADE(NSInteger, Integer) MADE(NSUInteger, UnsignedInteger)
// clang-format on
+ (NSDecimalNumber *)decimalNumberWithMantissa:(unsigned long long)mantissa
                                      exponent:(short)exponent
                                    isNegative:(BOOL)negative {
    return [[[self alloc] initWithMantissa:mantissa exponent:exponent isNegative:negative] autorelease];
}
+ (NSDecimalNumber *)decimalNumberWithDecimal:(NSDecimal)decimal {
    return [[[self alloc] initWithDecimal:decimal] autorelease];
}
+ (NSDecimalNumber *)decimalNumberWithString:(NSString *)string {
    return [[[self alloc] initWithString:string] autorelease];
}
+ (NSDecimalNumber *)decimalNumberWithString:(NSString *)string locale:(id)locale {
    return [[[self alloc] initWithString:string locale:locale] autorelease];
}
#define ALWAYS(name, ...) \
    +(NSDecimalNumber *)name { \
        static NSDecimalNumber *always; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ \
            NSDecimal value = {__VA_ARGS__}; \
            always = [[NSDecimalNumber alloc] initWithDecimal:value]; \
        }); \
        return always; \
    }
#define FULL {0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff}
// clang-format off
ALWAYS(zero, ._isCompact = 1)
ALWAYS(one, ._isCompact = 1, ._length = 1, ._mantissa = {1})
ALWAYS(notANumber, ._isNegative = 1)
ALWAYS(maximumDecimalNumber, ._exponent = 127, ._length = 8, ._isCompact = 1, ._mantissa = FULL)
ALWAYS(minimumDecimalNumber, ._exponent = 127, ._length = 8, ._isCompact = 1, ._isNegative = 1, ._mantissa = FULL)
// clang-format on

#pragma mark As a number

- (NSDecimal)decimalValue {
    return _decimal;
}
- (NSString *)descriptionWithLocale:(id)locale {
    return NSDecimalString(&_decimal, locale);
}
- (NSString *)description {
    return NSDecimalString(&_decimal, nil);
}
- (NSString *)stringValue {
    return NSDecimalString(&_decimal, nil);
}
- (const char *)objCType {
    return @encode(double);
}
- (void)getValue:(void *)value {
    *(double *)value = [self doubleValue];
}
- (double)doubleValue {
    if (NSDecimalIsNotANumber(&_decimal)) return __builtin_nan("");
    NSDecimal whole = _decimal;
    whole._exponent = 0;
    NSString *text = [NSDecimalString(&whole, nil) stringByAppendingFormat:@"e%d", _decimal._exponent];
    return strtod_l([text UTF8String], NULL, NULL);
}
- (float)floatValue {
    return (float)[self doubleValue];
}
- (BOOL)boolValue {
    return _decimal._length != 0;
}
// The whole part, exactly, where a double has not enough digits for it.
- (long long)longLongValue {
    NSDecimal whole;
    NSDecimalRound(&whole, &_decimal, 0, _decimal._isNegative ? NSRoundUp : NSRoundDown);
    return NSDecimalIsNotANumber(&whole) ? 0 : [NSDecimalString(&whole, nil) longLongValue];
}
- (unsigned long long)unsignedLongLongValue {
    if (_decimal._isNegative) return (unsigned long long)[self longLongValue];
    NSDecimal whole;
    unsigned long long value = 0;
    NSDecimalRound(&whole, &_decimal, 0, NSRoundDown);
    [[NSScanner scannerWithString:NSDecimalString(&whole, nil)] scanUnsignedLongLong:&value];
    return value;
}
#define WHOLE(type, name, from) \
    -(type)name##Value { return (type)[self from]; }
// clang-format off
WHOLE(char, char, longLongValue) WHOLE(unsigned char, unsignedChar, longLongValue)
WHOLE(short, short, longLongValue) WHOLE(unsigned short, unsignedShort, longLongValue)
WHOLE(int, int, longLongValue) WHOLE(unsigned int, unsignedInt, longLongValue)
WHOLE(long, long, longLongValue) WHOLE(unsigned long, unsignedLong, unsignedLongLongValue)
WHOLE(NSInteger, integer, longLongValue) WHOLE(NSUInteger, unsignedInteger, unsignedLongLongValue)
// clang-format on
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSComparisonResult)compare:(NSNumber *)number {
    CHECK(number, "there is nothing to compare with");
    NSDecimal other = [number decimalValue];
    return NSDecimalCompare(&_decimal, &other);
}

#pragma mark Calculating

static id<NSDecimalNumberBehaviors> behavior_of_all;
+ (id<NSDecimalNumberBehaviors>)defaultBehavior {
    @synchronized([NSDecimalNumber class]) {
        if (!behavior_of_all) behavior_of_all = [[NSDecimalNumberHandler defaultDecimalNumberHandler] retain];
        return [[(id)behavior_of_all retain] autorelease];
    }
}
+ (void)setDefaultBehavior:(id<NSDecimalNumberBehaviors>)behavior {
    @synchronized([NSDecimalNumber class]) {
        [(id)behavior_of_all autorelease];
        behavior_of_all = [(id)behavior retain];
    }
}
static NSDecimalNumber *made(NSDecimalNumber *self, SEL message, NSDecimalNumber *other, NSDecimal value,
                             NSCalculationError error, id<NSDecimalNumberBehaviors> behavior) {
    // Rounded to as many places as are wanted, which loses some too.
    NSDecimal round;
    NSDecimalRound(&round, &value, [behavior scale], [behavior roundingMode]);
    if (!error && NSDecimalCompare(&round, &value) != NSOrderedSame) error = NSCalculationLossOfPrecision;
    if (error) {
        NSDecimalNumber *instead = [behavior exceptionDuringOperation:message
                                                                error:error
                                                          leftOperand:self
                                                         rightOperand:other];
        if (instead) return instead;
    }
    return [NSDecimalNumber decimalNumberWithDecimal:round];
}
#define CALCULATE(name, type, function, value, other) \
    -(NSDecimalNumber *)name : (type)number withBehavior : (id<NSDecimalNumberBehaviors>)behavior { \
        NSDecimal result; \
        if (!behavior) behavior = [NSDecimalNumber defaultBehavior]; \
        NSCalculationError error = function(&result, &_decimal, value, [behavior roundingMode]); \
        return made(self, _cmd, other, result, error, behavior); \
    } \
    -(NSDecimalNumber *)name : (type)number { \
        return [self name:number withBehavior:[NSDecimalNumber defaultBehavior]]; \
    }
// clang-format off
CALCULATE(decimalNumberByAdding, NSDecimalNumber *, NSDecimalAdd, (NSDecimal[]){[number decimalValue]}, number)
CALCULATE(decimalNumberBySubtracting, NSDecimalNumber *, NSDecimalSubtract, (NSDecimal[]){[number decimalValue]}, number)
CALCULATE(decimalNumberByMultiplyingBy, NSDecimalNumber *, NSDecimalMultiply, (NSDecimal[]){[number decimalValue]}, number)
CALCULATE(decimalNumberByDividingBy, NSDecimalNumber *, NSDecimalDivide, (NSDecimal[]){[number decimalValue]}, number)
CALCULATE(decimalNumberByRaisingToPower, NSUInteger, NSDecimalPower, number, nil)
CALCULATE(decimalNumberByMultiplyingByPowerOf10, short, NSDecimalMultiplyByPowerOf10, number, nil)
// clang-format on
- (NSDecimalNumber *)decimalNumberByRoundingAccordingToBehavior:(id<NSDecimalNumberBehaviors>)behavior {
    if (!behavior) behavior = [NSDecimalNumber defaultBehavior];
    return made(self, _cmd, nil, _decimal, NSCalculationNoError, behavior);
}

#pragma mark Coding

- (Class)classForCoder {
    return [self class];
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInt:_decimal._exponent forKey:@"NS.exponent"];
    [coder encodeInt:_decimal._length forKey:@"NS.length"];
    [coder encodeBool:_decimal._isNegative forKey:@"NS.negative"];
    [coder encodeBool:_decimal._isCompact forKey:@"NS.compact"];
    [coder encodeInt:(int)CFByteOrderGetCurrent() forKey:@"NS.mantissa.bo"];
    [coder encodeBytes:(const uint8_t *)_decimal._mantissa length:sizeof(_decimal._mantissa) forKey:@"NS.mantissa"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSDecimal value = {0};
    int exponent = [coder decodeIntForKey:@"NS.exponent"], length = [coder decodeIntForKey:@"NS.length"];
    NSUInteger size = 0;
    const uint8_t *bytes = [coder decodeBytesForKey:@"NS.mantissa" returnedLength:&size];
    if (size != sizeof(value._mantissa) || exponent < -128 || exponent > 127 || length < 0 || length > 8) {
        [self release];
        return nil;
    }
    BOOL is_other = [coder decodeIntForKey:@"NS.mantissa.bo"] == CFByteOrderBigEndian;
    for (int one = 0; one < length; one++)
        value._mantissa[one] = (unsigned short)(bytes[2 * one + is_other] | bytes[2 * one + !is_other] << 8);
    value._exponent = exponent;
    value._length = (unsigned)length;
    value._isNegative = [coder decodeBoolForKey:@"NS.negative"];
    NSDecimalCompact(&value);
    return [self initWithDecimal:value];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
@end

@implementation NSDecimalNumberHandler
+ (NSDecimalNumberHandler *)defaultDecimalNumberHandler {
    static NSDecimalNumberHandler *always;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ always = [[self alloc] init]; });
    return always;
}
- (instancetype)init {
    return [self initWithRoundingMode:NSRoundPlain
                                scale:NSDecimalNoScale
                     raiseOnExactness:NO
                      raiseOnOverflow:YES
                     raiseOnUnderflow:YES
                  raiseOnDivideByZero:YES];
}
- (instancetype)initWithRoundingMode:(NSRoundingMode)mode
                               scale:(short)scale
                    raiseOnExactness:(BOOL)exact
                     raiseOnOverflow:(BOOL)overflow
                    raiseOnUnderflow:(BOOL)underflow
                 raiseOnDivideByZero:(BOOL)divideByZero {
    if ((self = [super init])) {
        _scale = scale;
        _roundingMode = mode & 7;
        _raiseOnExactness = exact;
        _raiseOnOverflow = overflow;
        _raiseOnUnderflow = underflow;
        _raiseOnDivideByZero = divideByZero;
    }
    return self;
}
+ (instancetype)decimalNumberHandlerWithRoundingMode:(NSRoundingMode)mode
                                               scale:(short)scale
                                    raiseOnExactness:(BOOL)exact
                                     raiseOnOverflow:(BOOL)overflow
                                    raiseOnUnderflow:(BOOL)underflow
                                 raiseOnDivideByZero:(BOOL)divideByZero {
    return [[[self alloc] initWithRoundingMode:mode
                                         scale:scale
                              raiseOnExactness:exact
                               raiseOnOverflow:overflow
                              raiseOnUnderflow:underflow
                           raiseOnDivideByZero:divideByZero] autorelease];
}
- (NSRoundingMode)roundingMode {
    return _roundingMode;
}
- (short)scale {
    return (short)_scale;
}
- (NSDecimalNumber *)exceptionDuringOperation:(SEL)operation
                                        error:(NSCalculationError)error
                                  leftOperand:(NSDecimalNumber *)left
                                 rightOperand:(NSDecimalNumber *)right {
    NSString *name = nil;
    switch (error) {
    case NSCalculationNoError: return nil;
    case NSCalculationLossOfPrecision:
        if (!_raiseOnExactness) return nil;
        name = NSDecimalNumberExactnessException;
        break;
    case NSCalculationOverflow:
        if (_raiseOnOverflow) name = NSDecimalNumberOverflowException;
        break;
    case NSCalculationUnderflow:
        if (_raiseOnUnderflow) name = NSDecimalNumberUnderflowException;
        break;
    case NSCalculationDivideByZero:
        if (_raiseOnDivideByZero) name = NSDecimalNumberDivideByZeroException;
        break;
    }
    if (name) [NSException raise:name format:@"%@ in %@", name, NSStringFromSelector(operation)];
    return [NSDecimalNumber notANumber];
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:(NSInteger)_roundingMode forKey:@"NS.roundingMode"];
    [coder encodeInteger:_scale forKey:@"NS.scale"];
    [coder encodeBool:_raiseOnExactness forKey:@"NS.raise.exactness"];
    [coder encodeBool:_raiseOnOverflow forKey:@"NS.raise.overflow"];
    [coder encodeBool:_raiseOnUnderflow forKey:@"NS.raise.underflow"];
    [coder encodeBool:_raiseOnDivideByZero forKey:@"NS.raise.dividebyzero"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithRoundingMode:(NSRoundingMode)[coder decodeIntegerForKey:@"NS.roundingMode"]
                                scale:(short)[coder decodeIntegerForKey:@"NS.scale"]
                     raiseOnExactness:[coder decodeBoolForKey:@"NS.raise.exactness"]
                      raiseOnOverflow:[coder decodeBoolForKey:@"NS.raise.overflow"]
                     raiseOnUnderflow:[coder decodeBoolForKey:@"NS.raise.underflow"]
                  raiseOnDivideByZero:[coder decodeBoolForKey:@"NS.raise.dividebyzero"]];
}
@end
