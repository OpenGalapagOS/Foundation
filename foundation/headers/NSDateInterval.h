// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSDate.h>
#import <Foundation/NSObject.h>
NS_ASSUME_NONNULL_BEGIN

@interface NSDateInterval : NSObject <NSCopying, NSSecureCoding> {
  @private
    NSDate *_start;
    NSTimeInterval _duration;
}
@property (readonly, copy) NSDate *startDate;
@property (readonly, copy) NSDate *endDate;
@property (readonly) NSTimeInterval duration;
- (instancetype)init;
- (instancetype)initWithStartDate:(NSDate *)start duration:(NSTimeInterval)duration NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStartDate:(NSDate *)start endDate:(NSDate *)end;
- (NSComparisonResult)compare:(NSDateInterval *)interval;
- (BOOL)isEqualToDateInterval:(NSDateInterval *)interval;
- (BOOL)intersectsDateInterval:(NSDateInterval *)interval;
- (nullable NSDateInterval *)intersectionWithDateInterval:(NSDateInterval *)interval;
- (BOOL)containsDate:(NSDate *)date;
@end

NS_ASSUME_NONNULL_END
