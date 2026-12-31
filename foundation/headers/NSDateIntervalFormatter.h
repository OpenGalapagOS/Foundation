// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
@class NSCalendar, NSDate, NSDateInterval, NSLocale, NSTimeZone;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NSDateIntervalFormatterStyle) {
    NSDateIntervalFormatterNoStyle = 0,
    NSDateIntervalFormatterShortStyle = 1,
    NSDateIntervalFormatterMediumStyle = 2,
    NSDateIntervalFormatterLongStyle = 3,
    NSDateIntervalFormatterFullStyle = 4
};

@interface NSDateIntervalFormatter : NSFormatter {
  @private
    struct __CFDateIntervalFormatter *_formatter;
}
@property (null_resettable, copy) NSLocale *locale;
@property (null_resettable, copy) NSCalendar *calendar;
@property (null_resettable, copy) NSTimeZone *timeZone;
@property (null_resettable, copy) NSString *dateTemplate;
@property NSDateIntervalFormatterStyle dateStyle;
@property NSDateIntervalFormatterStyle timeStyle;
- (NSString *)stringFromDate:(NSDate *)start toDate:(NSDate *)end;
- (nullable NSString *)stringFromDateInterval:(NSDateInterval *)interval;
@end

NS_ASSUME_NONNULL_END
