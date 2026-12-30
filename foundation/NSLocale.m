// SPDX-License-Identifier: Apache-2.0
// The messages of locales that CoreFoundation does not send. CoreFoundation has the class.
#import "common.h"

NSLocaleKey const NSLocaleIdentifier = @"kCFLocaleIdentifierKey";
NSLocaleKey const NSLocaleLanguageCode = @"kCFLocaleLanguageCodeKey";
NSLocaleKey const NSLocaleCountryCode = @"kCFLocaleCountryCodeKey";
NSLocaleKey const NSLocaleScriptCode = @"kCFLocaleScriptCodeKey";
NSLocaleKey const NSLocaleVariantCode = @"kCFLocaleVariantCodeKey";
NSLocaleKey const NSLocaleExemplarCharacterSet = @"kCFLocaleExemplarCharacterSetKey";
NSLocaleKey const NSLocaleCalendar = @"kCFLocaleCalendarKey";
NSLocaleKey const NSLocaleCollationIdentifier = @"collation";
NSLocaleKey const NSLocaleUsesMetricSystem = @"kCFLocaleUsesMetricSystemKey";
NSLocaleKey const NSLocaleMeasurementSystem = @"kCFLocaleMeasurementSystemKey";
NSLocaleKey const NSLocaleDecimalSeparator = @"kCFLocaleDecimalSeparatorKey";
NSLocaleKey const NSLocaleGroupingSeparator = @"kCFLocaleGroupingSeparatorKey";
NSLocaleKey const NSLocaleCurrencySymbol = @"kCFLocaleCurrencySymbolKey";
NSLocaleKey const NSLocaleCurrencyCode = @"currency";
NSLocaleKey const NSLocaleCollatorIdentifier = @"kCFLocaleCollatorIdentifierKey";
NSLocaleKey const NSLocaleQuotationBeginDelimiterKey = @"kCFLocaleQuotationBeginDelimiterKey";
NSLocaleKey const NSLocaleQuotationEndDelimiterKey = @"kCFLocaleQuotationEndDelimiterKey";
NSLocaleKey const NSLocaleAlternateQuotationBeginDelimiterKey = @"kCFLocaleAlternateQuotationBeginDelimiterKey";
NSLocaleKey const NSLocaleAlternateQuotationEndDelimiterKey = @"kCFLocaleAlternateQuotationEndDelimiterKey";

NSNotificationName const NSCurrentLocaleDidChangeNotification = @"kCFLocaleCurrentLocaleDidChangeNotification";

@implementation NSLocale (NSExtendedLocale)
- (NSString *)displayNameForKey:(NSLocaleKey)key value:(id)value {
    if (!key || !value) return nil;
    return [(id)CFLocaleCopyDisplayNameForPropertyValue((CFLocaleRef)self, (CFStringRef)key, (CFStringRef)value)
        autorelease];
}
#define VALUE(message, key) \
    -(NSString *)message { \
        return [self objectForKey:key]; \
    }
#define WORDS(what, key) \
    -(NSString *)localizedStringFor##what : (NSString *)value { \
        return [self displayNameForKey:key value:value]; \
    }
VALUE(languageCode, NSLocaleLanguageCode)
VALUE(countryCode, NSLocaleCountryCode)
VALUE(regionCode, NSLocaleCountryCode)
VALUE(scriptCode, NSLocaleScriptCode)
VALUE(variantCode, NSLocaleVariantCode)
VALUE(decimalSeparator, NSLocaleDecimalSeparator)
VALUE(groupingSeparator, NSLocaleGroupingSeparator)
VALUE(currencySymbol, NSLocaleCurrencySymbol)
VALUE(currencyCode, NSLocaleCurrencyCode)
VALUE(collationIdentifier, NSLocaleCollationIdentifier)
VALUE(collatorIdentifier, NSLocaleCollatorIdentifier)
VALUE(quotationBeginDelimiter, NSLocaleQuotationBeginDelimiterKey)
VALUE(quotationEndDelimiter, NSLocaleQuotationEndDelimiterKey)
VALUE(alternateQuotationBeginDelimiter, NSLocaleAlternateQuotationBeginDelimiterKey)
VALUE(alternateQuotationEndDelimiter, NSLocaleAlternateQuotationEndDelimiterKey)
WORDS(LocaleIdentifier, NSLocaleIdentifier)
WORDS(LanguageCode, NSLocaleLanguageCode)
WORDS(CountryCode, NSLocaleCountryCode)
WORDS(ScriptCode, NSLocaleScriptCode)
WORDS(VariantCode, NSLocaleVariantCode)
WORDS(CalendarIdentifier, (id)kCFLocaleCalendarIdentifier)
WORDS(CollationIdentifier, NSLocaleCollationIdentifier)
WORDS(CurrencyCode, NSLocaleCurrencyCode)
WORDS(CollatorIdentifier, NSLocaleCollatorIdentifier)
- (NSString *)calendarIdentifier {
    return [self objectForKey:(id)kCFLocaleCalendarIdentifier];
}
- (NSCharacterSet *)exemplarCharacterSet {
    return [self objectForKey:NSLocaleExemplarCharacterSet];
}
- (BOOL)usesMetricSystem {
    return [[self objectForKey:NSLocaleUsesMetricSystem] boolValue];
}
@end

@implementation NSLocale (NSLocaleCreation)
+ (NSLocale *)currentLocale {
    return [(id)CFLocaleCopyCurrent() autorelease];
}
+ (NSLocale *)autoupdatingCurrentLocale {
    return [self currentLocale];
}
+ (NSLocale *)systemLocale {
    return (id)CFLocaleGetSystem();
}
+ (instancetype)localeWithLocaleIdentifier:(NSString *)identifier {
    return [[[self alloc] initWithLocaleIdentifier:identifier] autorelease];
}
- (instancetype)initWithLocaleIdentifier:(NSString *)identifier {
    return [super init];
}
@end

@implementation NSLocale (NSLocaleGeneralInfo)
#define LIST(message, function) \
    +(NSArray *)message { \
        return [(id)function() autorelease]; \
    }
LIST(availableLocaleIdentifiers, CFLocaleCopyAvailableLocaleIdentifiers)
LIST(ISOLanguageCodes, CFLocaleCopyISOLanguageCodes)
LIST(ISOCountryCodes, CFLocaleCopyISOCountryCodes)
LIST(ISOCurrencyCodes, CFLocaleCopyISOCurrencyCodes)
LIST(commonISOCurrencyCodes, CFLocaleCopyCommonISOCurrencyCodes)
LIST(preferredLanguages, CFLocaleCopyPreferredLanguages)

+ (NSDictionary *)componentsFromLocaleIdentifier:(NSString *)identifier {
    return [(id)CFLocaleCreateComponentsFromLocaleIdentifier(NULL, (CFStringRef)identifier) autorelease];
}
+ (NSString *)localeIdentifierFromComponents:(NSDictionary *)parts {
    return [(id)CFLocaleCreateLocaleIdentifierFromComponents(NULL, (CFDictionaryRef)parts) autorelease];
}
+ (NSString *)canonicalLocaleIdentifierFromString:(NSString *)identifier {
    return [(id)CFLocaleCreateCanonicalLocaleIdentifierFromString(NULL, (CFStringRef)identifier) autorelease];
}
+ (NSString *)canonicalLanguageIdentifierFromString:(NSString *)identifier {
    return [(id)CFLocaleCreateCanonicalLanguageIdentifierFromString(NULL, (CFStringRef)identifier) autorelease];
}
+ (NSString *)localeIdentifierFromWindowsLocaleCode:(uint32_t)code {
    return [(id)CFLocaleCreateLocaleIdentifierFromWindowsLocaleCode(NULL, code) autorelease];
}
+ (uint32_t)windowsLocaleCodeFromLocaleIdentifier:(NSString *)identifier {
    return CFLocaleGetWindowsLocaleCodeFromLocaleIdentifier((CFStringRef)identifier);
}
+ (NSLocaleLanguageDirection)characterDirectionForLanguage:(NSString *)code {
    return (NSLocaleLanguageDirection)CFLocaleGetLanguageCharacterDirection((CFStringRef)code);
}
+ (NSLocaleLanguageDirection)lineDirectionForLanguage:(NSString *)code {
    return (NSLocaleLanguageDirection)CFLocaleGetLanguageLineDirection((CFStringRef)code);
}
@end

@interface __NSPlaceholderLocale : NSLocale {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderLocale
PLACEHOLDER
- (instancetype)initWithLocaleIdentifier:(NSString *)identifier {
    CHECK(identifier, "a locale has an identifier");
    return (id)CFLocaleCreate(NULL, (CFStringRef)identifier);
}
@end
@implementation NSLocale (NSPlaceholder)
PLACEHOLDERS(NSLocale, NSLocale, __NSPlaceholderLocale)
@end
