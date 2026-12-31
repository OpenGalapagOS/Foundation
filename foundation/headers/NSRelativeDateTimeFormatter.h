// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSDate.h>
#import <Foundation/NSFormatter.h>
@class NSCalendar, NSDateComponents, NSLocale;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterStyle) {
    NSRelativeDateTimeFormatterStyleNumeric = 0,
    NSRelativeDateTimeFormatterStyleNamed
};
typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterUnitsStyle) {
    NSRelativeDateTimeFormatterUnitsStyleFull = 0,
    NSRelativeDateTimeFormatterUnitsStyleSpellOut,
    NSRelativeDateTimeFormatterUnitsStyleShort,
    NSRelativeDateTimeFormatterUnitsStyleAbbreviated
};

@interface NSRelativeDateTimeFormatter : NSFormatter {
  @private
    NSRelativeDateTimeFormatterStyle _dateTimeStyle;
    NSRelativeDateTimeFormatterUnitsStyle _unitsStyle;
    NSFormattingContext _formattingContext;
    NSCalendar *_calendar;
    NSLocale *_locale;
}
@property NSRelativeDateTimeFormatterStyle dateTimeStyle;
@property NSRelativeDateTimeFormatterUnitsStyle unitsStyle;
@property NSFormattingContext formattingContext;
@property (null_resettable, copy) NSCalendar *calendar;
@property (null_resettable, copy) NSLocale *locale;
- (NSString *)localizedStringFromDateComponents:(NSDateComponents *)components;
- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)interval;
- (NSString *)localizedStringForDate:(NSDate *)date relativeToDate:(NSDate *)reference;
- (nullable NSString *)stringForObjectValue:(nullable id)object;
@end

NS_ASSUME_NONNULL_END
