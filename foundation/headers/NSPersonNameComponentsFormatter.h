// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSPersonNameComponents.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSPersonNameComponentsFormatterStyle) {
    NSPersonNameComponentsFormatterStyleDefault = 0,
    NSPersonNameComponentsFormatterStyleShort,
    NSPersonNameComponentsFormatterStyleMedium,
    NSPersonNameComponentsFormatterStyleLong,
    NSPersonNameComponentsFormatterStyleAbbreviated
};
typedef NS_OPTIONS(NSUInteger, NSPersonNameComponentsFormatterOptions) {
    NSPersonNameComponentsFormatterPhonetic = (1UL << 1)
};

@interface NSPersonNameComponentsFormatter : NSFormatter {
  @private
    NSPersonNameComponentsFormatterStyle _style;
    BOOL _isPhonetic;
    NSLocale *_locale;
}
@property NSPersonNameComponentsFormatterStyle style;
@property (getter=isPhonetic) BOOL phonetic;
@property (null_resettable, copy) NSLocale *locale;
+ (NSString *)localizedStringFromPersonNameComponents:(NSPersonNameComponents *)components
                                                style:(NSPersonNameComponentsFormatterStyle)style
                                              options:(NSPersonNameComponentsFormatterOptions)options;
- (NSString *)stringFromPersonNameComponents:(NSPersonNameComponents *)components;
- (NSAttributedString *)annotatedStringFromPersonNameComponents:(NSPersonNameComponents *)components;
- (nullable NSPersonNameComponents *)personNameComponentsFromString:(NSString *)string;
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
      errorDescription:(out NSString *_Nullable *_Nullable)error;
@end

FOUNDATION_EXPORT NSString *const NSPersonNameComponentKey;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentGivenName;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentFamilyName;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentMiddleName;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentPrefix;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentSuffix;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentNickname;
FOUNDATION_EXPORT NSString *const NSPersonNameComponentDelimiter;

NS_ASSUME_NONNULL_END
