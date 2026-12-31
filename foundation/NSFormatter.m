// SPDX-License-Identifier: Apache-2.0
// What makes text of a value, and a value of text.
#import "coder.h"
#import "formatter.h"

@implementation NSFormatter
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] init];
}
- (NSString *)stringForObjectValue:(id)object {
    ABSTRACT;
}
- (NSAttributedString *)attributedStringForObjectValue:(id)object withDefaultAttributes:(NSDictionary *)attributes {
    return nil;
}
- (NSString *)editingStringForObjectValue:(id)object {
    return [self stringForObjectValue:object];
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    ABSTRACT;
}
- (BOOL)isPartialStringValid:(NSString *)string
            newEditingString:(NSString **)other
            errorDescription:(NSString **)error {
    if (other) *other = nil;
    if (error) *error = nil;
    return YES;
}
- (BOOL)isPartialStringValid:(NSString **)string
       proposedSelectedRange:(NSRange *)selected
              originalString:(NSString *)original
       originalSelectedRange:(NSRange)before
            errorDescription:(NSString **)error {
    NSString *other = nil;
    if ([self isPartialStringValid:*string newEditingString:&other errorDescription:error]) return YES;
    if (!other) return NO;
    *string = other;
    if (selected) *selected = NSMakeRange([other length], 0);
    return NO;
}

- (void)encodeWithCoder:(NSCoder *)coder {
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self init];
}
@end

#pragma mark What the formatters of CoreFoundation were told

void _NSStateEncode(struct __NSFormatterState *state, NSCoder *coder) {
    os_unfair_lock_lock(&state->lock);
    NSDictionary *set = [[state->set copy] autorelease];
    os_unfair_lock_unlock(&state->lock);
    [coder encodeObject:set forKey:@"NS.attributes"];
}
// The name that CoreFoundation has for a property, which it knows by its address alone, and of what class the value is.
static NSString *named(NSString *key, Class *class) {
    struct {
        Class class;
        const CFStringRef *names[23];
    } known[] = {
        // clang-format off
        {[NSString class],
         {&kCFNumberFormatterDecimalSeparator, &kCFNumberFormatterCurrencyDecimalSeparator,
          &kCFNumberFormatterGroupingSeparator, &kCFNumberFormatterCurrencyGroupingSeparator,
          &kCFNumberFormatterZeroSymbol, &kCFNumberFormatterNaNSymbol, &kCFNumberFormatterInfinitySymbol,
          &kCFNumberFormatterPercentSymbol, &kCFNumberFormatterPerMillSymbol, &kCFNumberFormatterMinusSign,
          &kCFNumberFormatterPlusSign, &kCFNumberFormatterCurrencyCode, &kCFNumberFormatterCurrencySymbol,
          &kCFNumberFormatterInternationalCurrencySymbol, &kCFNumberFormatterExponentSymbol,
          &kCFNumberFormatterPositivePrefix, &kCFNumberFormatterPositiveSuffix, &kCFNumberFormatterNegativePrefix,
          &kCFNumberFormatterNegativeSuffix, &kCFNumberFormatterPaddingCharacter, &kCFDateFormatterAMSymbol,
          &kCFDateFormatterPMSymbol, NULL}},
        {[NSNumber class],
         {&kCFNumberFormatterMultiplier, &kCFNumberFormatterRoundingIncrement, &kCFNumberFormatterGroupingSize,
          &kCFNumberFormatterSecondaryGroupingSize, &kCFNumberFormatterFormatWidth,
          &kCFNumberFormatterMinIntegerDigits, &kCFNumberFormatterMaxIntegerDigits,
          &kCFNumberFormatterMinFractionDigits, &kCFNumberFormatterMaxFractionDigits,
          &kCFNumberFormatterMinSignificantDigits, &kCFNumberFormatterMaxSignificantDigits,
          &kCFNumberFormatterRoundingMode, &kCFNumberFormatterPaddingPosition,
          &kCFNumberFormatterUseGroupingSeparator, &kCFNumberFormatterAlwaysShowDecimalSeparator,
          &kCFNumberFormatterIsLenient, &kCFNumberFormatterUseSignificantDigits, &kCFDateFormatterIsLenient,
          &kCFDateFormatterDoesRelativeDateFormattingKey, NULL}},
        {[NSTimeZone class],
         {&kCFDateFormatterTimeZone, NULL}},
        {[NSCalendar class],
         {&kCFDateFormatterCalendar, NULL}},
        {[NSDate class],
         {&kCFDateFormatterTwoDigitStartDate, &kCFDateFormatterDefaultDate, &kCFDateFormatterGregorianStartDate,
          NULL}},
        {[NSArray class],
         {&kCFDateFormatterEraSymbols, &kCFDateFormatterLongEraSymbols, &kCFDateFormatterMonthSymbols,
          &kCFDateFormatterShortMonthSymbols, &kCFDateFormatterVeryShortMonthSymbols,
          &kCFDateFormatterStandaloneMonthSymbols, &kCFDateFormatterShortStandaloneMonthSymbols,
          &kCFDateFormatterVeryShortStandaloneMonthSymbols, &kCFDateFormatterWeekdaySymbols,
          &kCFDateFormatterShortWeekdaySymbols, &kCFDateFormatterVeryShortWeekdaySymbols,
          &kCFDateFormatterStandaloneWeekdaySymbols, &kCFDateFormatterShortStandaloneWeekdaySymbols,
          &kCFDateFormatterVeryShortStandaloneWeekdaySymbols, &kCFDateFormatterQuarterSymbols,
          &kCFDateFormatterShortQuarterSymbols, &kCFDateFormatterStandaloneQuarterSymbols,
          &kCFDateFormatterShortStandaloneQuarterSymbols, NULL}},
        // clang-format on
    };
    for (size_t one = 0; one < sizeof(known) / sizeof(*known); one++)
        for (const CFStringRef *const *name = known[one].names; *name; name++)
            if ([key isEqual:(NSString *)**name]) {
                *class = known[one].class;
                return (NSString *)**name;
            }
    return nil;
}
void _NSStateDecode(struct __NSFormatterState *state, NSCoder *coder) {
    NSDictionary *set = [coder _decodePartForKey:@"NS.attributes"
                                         classes:[NSLocale class], [NSTimeZone class], [NSCalendar class], nil];
    if (![set isKindOfClass:[NSDictionary class]]) return;
    NSSet *texts = [NSSet setWithObjects:@"dateFormat", @"positiveFormat", @"negativeFormat", @"nilSymbol",
                                         @"negativeInfinitySymbol", nil];
    for (NSString *key in set) {
        id value = [set objectForKey:key];
        if (![key isKindOfClass:[NSString class]]) continue;
        Class class = [NSNumber class];
        if ([key hasPrefix:@"kCF"]) {
            key = named(key, &class);
        } else if ([key isEqual:@"locale"]) {
            class = [NSLocale class];
        } else if ([texts containsObject:key]) {
            class = [NSString class];
        }
        BOOL fits = key && [value isKindOfClass:class];
        if (fits && class == [NSArray class])
            for (id one in value) fits = fits && [one isKindOfClass:[NSString class]];
        if (fits) _NSStateSet(state, key, value);
    }
}
