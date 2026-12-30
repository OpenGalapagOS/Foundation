// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
@class NSError, NSLocale, NSNumber;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NSNumberFormatterBehavior) {
    NSNumberFormatterBehaviorDefault = 0,
    NSNumberFormatterBehavior10_0 = 1000,
    NSNumberFormatterBehavior10_4 = 1040
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterStyle) {
    NSNumberFormatterNoStyle = 0,
    NSNumberFormatterDecimalStyle = 1,
    NSNumberFormatterCurrencyStyle = 2,
    NSNumberFormatterPercentStyle = 3,
    NSNumberFormatterScientificStyle = 4,
    NSNumberFormatterSpellOutStyle = 5,
    NSNumberFormatterOrdinalStyle = 6,
    NSNumberFormatterCurrencyISOCodeStyle = 8,
    NSNumberFormatterCurrencyPluralStyle = 9,
    NSNumberFormatterCurrencyAccountingStyle = 10
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterPadPosition) {
    NSNumberFormatterPadBeforePrefix = 0,
    NSNumberFormatterPadAfterPrefix = 1,
    NSNumberFormatterPadBeforeSuffix = 2,
    NSNumberFormatterPadAfterSuffix = 3
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterRoundingMode) {
    NSNumberFormatterRoundCeiling = 0,
    NSNumberFormatterRoundFloor = 1,
    NSNumberFormatterRoundDown = 2,
    NSNumberFormatterRoundUp = 3,
    NSNumberFormatterRoundHalfEven = 4,
    NSNumberFormatterRoundHalfDown = 5,
    NSNumberFormatterRoundHalfUp = 6
};

@interface NSNumberFormatter : NSFormatter {
  @private
    struct __NSFormatterState *_state;
}
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
                 range:(inout nullable NSRange *)range
                 error:(out NSError **)error;
- (nullable NSString *)stringFromNumber:(NSNumber *)number;
- (nullable NSNumber *)numberFromString:(NSString *)string;
+ (NSString *)localizedStringFromNumber:(NSNumber *)number numberStyle:(NSNumberFormatterStyle)style;
@property (class) NSNumberFormatterBehavior defaultFormatterBehavior;

@property NSFormattingContext formattingContext;
@property NSNumberFormatterStyle numberStyle;
@property (null_resettable, copy) NSLocale *locale;
@property NSNumberFormatterBehavior formatterBehavior;
@property (null_resettable, copy) NSString *positiveFormat;
@property (null_resettable, copy) NSString *negativeFormat;
@property (copy) NSString *format;
@property (copy) NSString *nilSymbol;
@property (copy) NSString *negativeInfinitySymbol;
@property BOOL allowsFloats;
@property (nullable, copy) NSNumber *minimum;
@property (nullable, copy) NSNumber *maximum;
@property (getter=isPartialStringValidationEnabled) BOOL partialStringValidationEnabled;
@property (null_resettable, copy) NSString *decimalSeparator;
@property (null_resettable, copy) NSString *currencyDecimalSeparator;
@property (null_resettable, copy) NSString *groupingSeparator;
@property (null_resettable, copy) NSString *currencyGroupingSeparator;
@property (nullable, copy) NSString *zeroSymbol;
@property (null_resettable, copy) NSString *notANumberSymbol;
@property (null_resettable, copy) NSString *positiveInfinitySymbol;
@property (null_resettable, copy) NSString *percentSymbol;
@property (null_resettable, copy) NSString *perMillSymbol;
@property (null_resettable, copy) NSString *minusSign;
@property (null_resettable, copy) NSString *plusSign;
@property (null_resettable, copy) NSString *currencyCode;
@property (null_resettable, copy) NSString *currencySymbol;
@property (null_resettable, copy) NSString *internationalCurrencySymbol;
@property (null_resettable, copy) NSString *exponentSymbol;
@property (null_resettable, copy) NSString *positivePrefix;
@property (null_resettable, copy) NSString *positiveSuffix;
@property (null_resettable, copy) NSString *negativePrefix;
@property (null_resettable, copy) NSString *negativeSuffix;
@property (null_resettable, copy) NSString *paddingCharacter;
@property (nullable, copy) NSNumber *multiplier;
@property (nullable, copy) NSNumber *roundingIncrement;
@property NSUInteger groupingSize;
@property NSUInteger secondaryGroupingSize;
@property NSUInteger formatWidth;
@property NSUInteger minimumIntegerDigits;
@property NSUInteger maximumIntegerDigits;
@property NSUInteger minimumFractionDigits;
@property NSUInteger maximumFractionDigits;
@property NSUInteger minimumSignificantDigits;
@property NSUInteger maximumSignificantDigits;
@property NSNumberFormatterRoundingMode roundingMode;
@property NSNumberFormatterPadPosition paddingPosition;
@property BOOL usesGroupingSeparator;
@property BOOL alwaysShowsDecimalSeparator;
@property (getter=isLenient) BOOL lenient;
@property BOOL usesSignificantDigits;
@end

NS_ASSUME_NONNULL_END
