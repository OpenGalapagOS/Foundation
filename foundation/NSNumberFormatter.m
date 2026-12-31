// SPDX-License-Identifier: Apache-2.0
// Numbers as text. CoreFoundation does the work, with ICU.
#import "coder.h"
#import "formatter.h"

@implementation NSNumberFormatter
- (instancetype)init {
    if ((self = [super init])) _state = _NSStateMake(nil);
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSNumberFormatter *copy = [super copyWithZone:zone];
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
- (CFNumberFormatterRef)_formatter {
    if (_state->formatter) return (CFNumberFormatterRef)_state->formatter;
    NSDictionary *set = _state->set;
    NSLocale *locale = [set objectForKey:@"locale"];
    CFLocaleRef its = locale ? CFRetain((CFLocaleRef)locale) : CFLocaleCopyCurrent();
    CFNumberFormatterRef formatter =
        CFNumberFormatterCreate(NULL, its, (CFNumberFormatterStyle)[[set objectForKey:@"numberStyle"] integerValue]);
    CFRelease(its);
    NSString *positive = [set objectForKey:@"positiveFormat"], *negative = [set objectForKey:@"negativeFormat"];
    if (positive || negative) {
        if (!positive) positive = (NSString *)CFNumberFormatterGetFormat(formatter);
        positive = [[positive componentsSeparatedByString:@";"] objectAtIndex:0];
        NSString *format = negative ? [NSString stringWithFormat:@"%@;%@", positive, negative] : positive;
        CFNumberFormatterSetFormat(formatter, (CFStringRef)format);
    }
    for (NSString *key in set)
        if ([key hasPrefix:@"kCF"]) CFNumberFormatterSetProperty(formatter, (CFStringRef)key, [set objectForKey:key]);
    _state->formatter = formatter;
    return formatter;
}
- (id)_property:(NSString *)key {
    os_unfair_lock_lock(&_state->lock);
    id value = [[_state->set objectForKey:key] retain];
    if (!value) value = (id)CFNumberFormatterCopyProperty([self _formatter], (CFStringRef)key);
    os_unfair_lock_unlock(&_state->lock);
    return [value autorelease];
}

#pragma mark Text of a number and back

- (NSString *)stringFromNumber:(NSNumber *)number {
    CHECK(number, "there is no number");
    double value = [number doubleValue];
    if (value == -INFINITY) return [self negativeInfinitySymbol];
    os_unfair_lock_lock(&_state->lock);
    CFStringRef string = CFNumberFormatterCreateStringWithNumber(NULL, [self _formatter], (CFNumberRef)number);
    os_unfair_lock_unlock(&_state->lock);
    return [(id)string autorelease];
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string range:(NSRange *)range error:(NSError **)error {
    CFRange its = range ? CF_RANGE(*range) : CFRangeMake(0, (CFIndex)[string length]);
    CFOptionFlags options = [self allowsFloats] ? 0 : kCFNumberFormatterParseIntegersOnly;
    CFNumberRef number = NULL;
    if (string) {
        os_unfair_lock_lock(&_state->lock);
        number = CFNumberFormatterCreateNumberFromString(NULL, [self _formatter], (CFStringRef)string, &its, options);
        os_unfair_lock_unlock(&_state->lock);
    }
    NSNumber *minimum = [self minimum], *maximum = [self maximum], *value = [(id)number autorelease];
    if (value && minimum && [value compare:minimum] == NSOrderedAscending) value = nil;
    if (value && maximum && [value compare:maximum] == NSOrderedDescending) value = nil;
    if (!value) {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSFormattingError
                                     userInfo:string ? @{@"NSInvalidValue" : string} : nil];
        return NO;
    }
    if (range) *range = NSMakeRange((NSUInteger)its.location, (NSUInteger)its.length);
    if (object) *object = value;
    return YES;
}
- (NSNumber *)numberFromString:(NSString *)string {
    NSRange range = NSMakeRange(0, [string length]);
    NSNumber *number = nil;
    if (![self getObjectValue:&number forString:string range:&range error:NULL]) return nil;
    // Only of a text that is a number to its end.
    return NSMaxRange(range) == [string length] ? number : nil;
}
+ (NSString *)localizedStringFromNumber:(NSNumber *)number numberStyle:(NSNumberFormatterStyle)style {
    NSNumberFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setNumberStyle:style];
    return [formatter stringFromNumber:number];
}

- (NSString *)stringForObjectValue:(id)object {
    if (!object) return [self nilSymbol];
    return [object isKindOfClass:[NSNumber class]] ? [self stringFromNumber:object] : nil;
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    NSNumber *number = [self numberFromString:string];
    BOOL none = !number && [string isEqualToString:[self nilSymbol]];
    if (error) *error = number || none ? nil : @"Formatting error.";
    if (object && (number || none)) *object = number;
    return number || none;
}

#pragma mark What is set

static NSNumberFormatterBehavior behavior = NSNumberFormatterBehavior10_4;
+ (NSNumberFormatterBehavior)defaultFormatterBehavior {
    return behavior;
}
+ (void)setDefaultFormatterBehavior:(NSNumberFormatterBehavior)value {
    behavior = value;
}
_NS_OWN(NSLocale *, locale, Locale, [NSLocale currentLocale])
_NS_OWN(NSString *, nilSymbol, NilSymbol, @"")
_NS_OWN(NSNumber *, minimum, Minimum, nil)
_NS_OWN(NSNumber *, maximum, Maximum, nil)
_NS_OWN(NSString *, negativeInfinitySymbol, NegativeInfinitySymbol,
        [[self minusSign] stringByAppendingString:[self positiveInfinitySymbol]])
_NS_OWN_NUMBER(NSFormattingContext, formattingContext, FormattingContext, NSFormattingContextUnknown)
_NS_OWN_NUMBER(NSNumberFormatterBehavior, formatterBehavior, FormatterBehavior, behavior)
_NS_OWN_NUMBER(BOOL, allowsFloats, AllowsFloats, YES)
_NS_OWN_NUMBER(BOOL, isPartialStringValidationEnabled, PartialStringValidationEnabled, NO)
- (NSNumberFormatterStyle)numberStyle {
    return [_NSStateGet(_state, @"numberStyle") unsignedIntegerValue];
}
- (void)setNumberStyle:(NSNumberFormatterStyle)style {
    // A style has a format of its own, and digits.
    os_unfair_lock_lock(&_state->lock);
    for (NSString *key in [_state->set allKeys])
        if ([key hasSuffix:@"tiveFormat"] || [key containsString:@"Digits"]) [_state->set removeObjectForKey:key];
    os_unfair_lock_unlock(&_state->lock);
    _NSStateSet(_state, @"numberStyle", @(style));
}
- (NSString *)_formatAt:(NSUInteger)index {
    os_unfair_lock_lock(&_state->lock);
    NSArray *formats = [(NSString *)CFNumberFormatterGetFormat([self _formatter]) componentsSeparatedByString:@";"];
    os_unfair_lock_unlock(&_state->lock);
    if (index < [formats count]) return [formats objectAtIndex:index];
    return [[self minusSign] stringByAppendingString:[formats objectAtIndex:0]];
}
- (NSString *)positiveFormat {
    return [self _formatAt:0];
}
- (void)setPositiveFormat:(NSString *)format {
    _NSStateSet(_state, @"positiveFormat", format);
}
- (NSString *)negativeFormat {
    return [self _formatAt:1];
}
- (void)setNegativeFormat:(NSString *)format {
    _NSStateSet(_state, @"negativeFormat", format);
}
- (NSString *)format {
    return [NSString stringWithFormat:@"%@;%@;%@", [self positiveFormat], [self zeroSymbol], [self negativeFormat]];
}
- (void)setFormat:(NSString *)format {
    // For more than none, for less, or with what is for none between them.
    NSArray *formats = [format componentsSeparatedByString:@";"];
    [self setPositiveFormat:[formats objectAtIndex:0]];
    if ([formats count] > 1) [self setNegativeFormat:[formats lastObject]];
    if ([formats count] == 3) [self setZeroSymbol:[formats objectAtIndex:1]];
}
_NS_OBJECT(NSString *, decimalSeparator, DecimalSeparator, kCFNumberFormatterDecimalSeparator)
_NS_OBJECT(NSString *, currencyDecimalSeparator, CurrencyDecimalSeparator, kCFNumberFormatterCurrencyDecimalSeparator)
_NS_OBJECT(NSString *, groupingSeparator, GroupingSeparator, kCFNumberFormatterGroupingSeparator)
_NS_OBJECT(NSString *, currencyGroupingSeparator, CurrencyGroupingSeparator,
           kCFNumberFormatterCurrencyGroupingSeparator)
_NS_OBJECT(NSString *, zeroSymbol, ZeroSymbol, kCFNumberFormatterZeroSymbol)
_NS_OBJECT(NSString *, notANumberSymbol, NotANumberSymbol, kCFNumberFormatterNaNSymbol)
_NS_OBJECT(NSString *, positiveInfinitySymbol, PositiveInfinitySymbol, kCFNumberFormatterInfinitySymbol)
_NS_OBJECT(NSString *, percentSymbol, PercentSymbol, kCFNumberFormatterPercentSymbol)
_NS_OBJECT(NSString *, perMillSymbol, PerMillSymbol, kCFNumberFormatterPerMillSymbol)
_NS_OBJECT(NSString *, minusSign, MinusSign, kCFNumberFormatterMinusSign)
_NS_OBJECT(NSString *, plusSign, PlusSign, kCFNumberFormatterPlusSign)
_NS_OBJECT(NSString *, currencyCode, CurrencyCode, kCFNumberFormatterCurrencyCode)
_NS_OBJECT(NSString *, currencySymbol, CurrencySymbol, kCFNumberFormatterCurrencySymbol)
_NS_OBJECT(NSString *, internationalCurrencySymbol, InternationalCurrencySymbol,
           kCFNumberFormatterInternationalCurrencySymbol)
_NS_OBJECT(NSString *, exponentSymbol, ExponentSymbol, kCFNumberFormatterExponentSymbol)
_NS_OBJECT(NSString *, positivePrefix, PositivePrefix, kCFNumberFormatterPositivePrefix)
_NS_OBJECT(NSString *, positiveSuffix, PositiveSuffix, kCFNumberFormatterPositiveSuffix)
_NS_OBJECT(NSString *, negativePrefix, NegativePrefix, kCFNumberFormatterNegativePrefix)
_NS_OBJECT(NSString *, negativeSuffix, NegativeSuffix, kCFNumberFormatterNegativeSuffix)
_NS_OBJECT(NSString *, paddingCharacter, PaddingCharacter, kCFNumberFormatterPaddingCharacter)
_NS_OBJECT(NSNumber *, multiplier, Multiplier, kCFNumberFormatterMultiplier)
_NS_OBJECT(NSNumber *, roundingIncrement, RoundingIncrement, kCFNumberFormatterRoundingIncrement)
_NS_NUMBER(NSUInteger, groupingSize, GroupingSize, kCFNumberFormatterGroupingSize)
_NS_NUMBER(NSUInteger, secondaryGroupingSize, SecondaryGroupingSize, kCFNumberFormatterSecondaryGroupingSize)
_NS_NUMBER(NSUInteger, formatWidth, FormatWidth, kCFNumberFormatterFormatWidth)
_NS_NUMBER(NSUInteger, minimumIntegerDigits, MinimumIntegerDigits, kCFNumberFormatterMinIntegerDigits)
_NS_NUMBER(NSUInteger, maximumIntegerDigits, MaximumIntegerDigits, kCFNumberFormatterMaxIntegerDigits)
_NS_NUMBER(NSUInteger, minimumFractionDigits, MinimumFractionDigits, kCFNumberFormatterMinFractionDigits)
_NS_NUMBER(NSUInteger, maximumFractionDigits, MaximumFractionDigits, kCFNumberFormatterMaxFractionDigits)
_NS_NUMBER(NSUInteger, minimumSignificantDigits, MinimumSignificantDigits, kCFNumberFormatterMinSignificantDigits)
_NS_NUMBER(NSUInteger, maximumSignificantDigits, MaximumSignificantDigits, kCFNumberFormatterMaxSignificantDigits)
_NS_NUMBER(NSNumberFormatterRoundingMode, roundingMode, RoundingMode, kCFNumberFormatterRoundingMode)
_NS_NUMBER(NSNumberFormatterPadPosition, paddingPosition, PaddingPosition, kCFNumberFormatterPaddingPosition)
_NS_TRUTH(usesGroupingSeparator, UsesGroupingSeparator, kCFNumberFormatterUseGroupingSeparator)
_NS_TRUTH(alwaysShowsDecimalSeparator, AlwaysShowsDecimalSeparator, kCFNumberFormatterAlwaysShowDecimalSeparator)
_NS_TRUTH(isLenient, Lenient, kCFNumberFormatterIsLenient)
_NS_TRUTH(usesSignificantDigits, UsesSignificantDigits, kCFNumberFormatterUseSignificantDigits)

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    _NSStateEncode(_state, coder);
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) _NSStateDecode(_state, coder);
    return self;
}
@end
