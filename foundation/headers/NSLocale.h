// SPDX-License-Identifier: Apache-2.0
#include <CoreFoundation/CFLocale.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSCharacterSet, NSDictionary<KeyType, ObjectType>, NSString;
NS_ASSUME_NONNULL_BEGIN

typedef NSString *NSLocaleKey NS_TYPED_ENUM;

FOUNDATION_EXPORT NSLocaleKey const NSLocaleIdentifier;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleLanguageCode;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCountryCode;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleScriptCode;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleVariantCode;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleExemplarCharacterSet;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCalendar;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCollationIdentifier;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleUsesMetricSystem;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleMeasurementSystem;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleDecimalSeparator;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleGroupingSeparator;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCurrencySymbol;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCurrencyCode;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleCollatorIdentifier;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleQuotationBeginDelimiterKey;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleQuotationEndDelimiterKey;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleAlternateQuotationBeginDelimiterKey;
FOUNDATION_EXPORT NSLocaleKey const NSLocaleAlternateQuotationEndDelimiterKey;

@interface NSLocale : NSObject <NSCopying, NSSecureCoding>
- (nullable id)objectForKey:(NSLocaleKey)key;
- (nullable NSString *)displayNameForKey:(NSLocaleKey)key value:(id)value;
- (instancetype)initWithLocaleIdentifier:(NSString *)string NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

@interface NSLocale (NSExtendedLocale)
@property (readonly, copy) NSString *localeIdentifier;
- (NSString *)localizedStringForLocaleIdentifier:(NSString *)identifier;
@property (readonly, copy) NSString *languageCode;
- (nullable NSString *)localizedStringForLanguageCode:(NSString *)code;
@property (nullable, readonly, copy) NSString *countryCode;
@property (nullable, readonly, copy) NSString *regionCode;
- (nullable NSString *)localizedStringForCountryCode:(NSString *)code;
@property (nullable, readonly, copy) NSString *scriptCode;
- (nullable NSString *)localizedStringForScriptCode:(NSString *)code;
@property (nullable, readonly, copy) NSString *variantCode;
- (nullable NSString *)localizedStringForVariantCode:(NSString *)code;
@property (readonly, copy) NSCharacterSet *exemplarCharacterSet;
@property (readonly, copy) NSString *calendarIdentifier;
- (nullable NSString *)localizedStringForCalendarIdentifier:(NSString *)identifier;
@property (nullable, readonly, copy) NSString *collationIdentifier;
- (nullable NSString *)localizedStringForCollationIdentifier:(NSString *)identifier;
@property (readonly) BOOL usesMetricSystem;
@property (readonly, copy) NSString *decimalSeparator;
@property (readonly, copy) NSString *groupingSeparator;
@property (readonly, copy) NSString *currencySymbol;
@property (nullable, readonly, copy) NSString *currencyCode;
- (nullable NSString *)localizedStringForCurrencyCode:(NSString *)code;
@property (readonly, copy) NSString *collatorIdentifier;
- (nullable NSString *)localizedStringForCollatorIdentifier:(NSString *)identifier;
@property (readonly, copy) NSString *quotationBeginDelimiter;
@property (readonly, copy) NSString *quotationEndDelimiter;
@property (readonly, copy) NSString *alternateQuotationBeginDelimiter;
@property (readonly, copy) NSString *alternateQuotationEndDelimiter;
@end

@interface NSLocale (NSLocaleCreation)
@property (class, readonly, strong) NSLocale *autoupdatingCurrentLocale;
@property (class, readonly, copy) NSLocale *currentLocale;
@property (class, readonly, copy) NSLocale *systemLocale;
+ (instancetype)localeWithLocaleIdentifier:(NSString *)identifier;
@end

typedef NS_ENUM(NSUInteger, NSLocaleLanguageDirection) {
    NSLocaleLanguageDirectionUnknown = kCFLocaleLanguageDirectionUnknown,
    NSLocaleLanguageDirectionLeftToRight = kCFLocaleLanguageDirectionLeftToRight,
    NSLocaleLanguageDirectionRightToLeft = kCFLocaleLanguageDirectionRightToLeft,
    NSLocaleLanguageDirectionTopToBottom = kCFLocaleLanguageDirectionTopToBottom,
    NSLocaleLanguageDirectionBottomToTop = kCFLocaleLanguageDirectionBottomToTop
};

@interface NSLocale (NSLocaleGeneralInfo)
@property (class, readonly, copy) NSArray<NSString *> *availableLocaleIdentifiers;
@property (class, readonly, copy) NSArray<NSString *> *ISOLanguageCodes;
@property (class, readonly, copy) NSArray<NSString *> *ISOCountryCodes;
@property (class, readonly, copy) NSArray<NSString *> *ISOCurrencyCodes;
@property (class, readonly, copy) NSArray<NSString *> *commonISOCurrencyCodes;
@property (class, readonly, copy) NSArray<NSString *> *preferredLanguages;
+ (NSDictionary<NSString *, NSString *> *)componentsFromLocaleIdentifier:(NSString *)identifier;
+ (NSString *)localeIdentifierFromComponents:(NSDictionary<NSString *, NSString *> *)parts;
+ (NSString *)canonicalLocaleIdentifierFromString:(NSString *)identifier;
+ (NSString *)canonicalLanguageIdentifierFromString:(NSString *)identifier;
+ (nullable NSString *)localeIdentifierFromWindowsLocaleCode:(uint32_t)code;
+ (uint32_t)windowsLocaleCodeFromLocaleIdentifier:(NSString *)identifier;
+ (NSLocaleLanguageDirection)characterDirectionForLanguage:(NSString *)code;
+ (NSLocaleLanguageDirection)lineDirectionForLanguage:(NSString *)code;
@end

FOUNDATION_EXPORT NSNotificationName const NSCurrentLocaleDidChangeNotification;

NS_ASSUME_NONNULL_END
