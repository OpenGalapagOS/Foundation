// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
@class NSArray<ObjectType>, NSCalendar, NSDate, NSError, NSLocale, NSTimeZone;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NSDateFormatterStyle) {
    NSDateFormatterNoStyle = 0,
    NSDateFormatterShortStyle = 1,
    NSDateFormatterMediumStyle = 2,
    NSDateFormatterLongStyle = 3,
    NSDateFormatterFullStyle = 4
};
typedef NS_ENUM(NSUInteger, NSDateFormatterBehavior) {
    NSDateFormatterBehaviorDefault = 0,
    NSDateFormatterBehavior10_0 = 1000,
    NSDateFormatterBehavior10_4 = 1040
};

@interface NSDateFormatter : NSFormatter {
  @private
    struct __NSFormatterState *_state;
}
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
                 range:(inout nullable NSRange *)range
                 error:(out NSError **)error;
- (NSString *)stringFromDate:(NSDate *)date;
- (nullable NSDate *)dateFromString:(NSString *)string;
+ (NSString *)localizedStringFromDate:(NSDate *)date
                            dateStyle:(NSDateFormatterStyle)dateStyle
                            timeStyle:(NSDateFormatterStyle)timeStyle;
+ (nullable NSString *)dateFormatFromTemplate:(NSString *)template
                                      options:(NSUInteger)options
                                       locale:(nullable NSLocale *)locale;
- (void)setLocalizedDateFormatFromTemplate:(NSString *)template;
@property (class) NSDateFormatterBehavior defaultFormatterBehavior;

@property NSFormattingContext formattingContext;
@property (null_resettable, copy) NSString *dateFormat;
@property NSDateFormatterStyle dateStyle;
@property NSDateFormatterStyle timeStyle;
@property (null_resettable, copy) NSLocale *locale;
@property NSDateFormatterBehavior formatterBehavior;
@property (null_resettable, copy) NSTimeZone *timeZone;
@property (null_resettable, copy) NSCalendar *calendar;
@property (getter=isLenient) BOOL lenient;
@property (nullable, copy) NSDate *twoDigitStartDate;
@property (nullable, copy) NSDate *defaultDate;
@property (nullable, copy) NSDate *gregorianStartDate;
@property BOOL doesRelativeDateFormatting;
@property (null_resettable, copy) NSString *AMSymbol;
@property (null_resettable, copy) NSString *PMSymbol;
@property (null_resettable, copy) NSArray<NSString *> *eraSymbols;
@property (null_resettable, copy) NSArray<NSString *> *longEraSymbols;
@property (null_resettable, copy) NSArray<NSString *> *monthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortMonthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *veryShortMonthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *standaloneMonthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortStandaloneMonthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *veryShortStandaloneMonthSymbols;
@property (null_resettable, copy) NSArray<NSString *> *weekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortWeekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *veryShortWeekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *standaloneWeekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortStandaloneWeekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *veryShortStandaloneWeekdaySymbols;
@property (null_resettable, copy) NSArray<NSString *> *quarterSymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortQuarterSymbols;
@property (null_resettable, copy) NSArray<NSString *> *standaloneQuarterSymbols;
@property (null_resettable, copy) NSArray<NSString *> *shortStandaloneQuarterSymbols;
@end

NS_ASSUME_NONNULL_END
