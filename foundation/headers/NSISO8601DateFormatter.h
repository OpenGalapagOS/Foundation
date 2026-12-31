// SPDX-License-Identifier: Apache-2.0
#include <CoreFoundation/CFDateFormatter.h>
#import <Foundation/NSFormatter.h>
@class NSDate, NSTimeZone;
NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, NSISO8601DateFormatOptions) {
    NSISO8601DateFormatWithYear = kCFISO8601DateFormatWithYear,
    NSISO8601DateFormatWithMonth = kCFISO8601DateFormatWithMonth,
    NSISO8601DateFormatWithWeekOfYear = kCFISO8601DateFormatWithWeekOfYear,
    NSISO8601DateFormatWithDay = kCFISO8601DateFormatWithDay,
    NSISO8601DateFormatWithTime = kCFISO8601DateFormatWithTime,
    NSISO8601DateFormatWithTimeZone = kCFISO8601DateFormatWithTimeZone,
    NSISO8601DateFormatWithSpaceBetweenDateAndTime = kCFISO8601DateFormatWithSpaceBetweenDateAndTime,
    NSISO8601DateFormatWithDashSeparatorInDate = kCFISO8601DateFormatWithDashSeparatorInDate,
    NSISO8601DateFormatWithColonSeparatorInTime = kCFISO8601DateFormatWithColonSeparatorInTime,
    NSISO8601DateFormatWithColonSeparatorInTimeZone = kCFISO8601DateFormatWithColonSeparatorInTimeZone,
    NSISO8601DateFormatWithFractionalSeconds = kCFISO8601DateFormatWithFractionalSeconds,
    NSISO8601DateFormatWithFullDate = kCFISO8601DateFormatWithFullDate,
    NSISO8601DateFormatWithFullTime = kCFISO8601DateFormatWithFullTime,
    NSISO8601DateFormatWithInternetDateTime = kCFISO8601DateFormatWithInternetDateTime
};

@interface NSISO8601DateFormatter : NSFormatter <NSSecureCoding> {
  @private
    struct __CFDateFormatter *_formatter;
    NSTimeZone *_timeZone;
    NSISO8601DateFormatOptions _formatOptions;
}
@property (null_resettable, copy) NSTimeZone *timeZone;
@property NSISO8601DateFormatOptions formatOptions;
- (instancetype)init NS_DESIGNATED_INITIALIZER;
- (NSString *)stringFromDate:(NSDate *)date;
- (nullable NSDate *)dateFromString:(NSString *)string;
+ (NSString *)stringFromDate:(NSDate *)date
                    timeZone:(NSTimeZone *)zone
               formatOptions:(NSISO8601DateFormatOptions)options;
@end

NS_ASSUME_NONNULL_END
