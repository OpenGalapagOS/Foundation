// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSCalendar.h>
#import <Foundation/NSFormatter.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSDateComponentsFormatterUnitsStyle) {
    NSDateComponentsFormatterUnitsStylePositional = 0,
    NSDateComponentsFormatterUnitsStyleAbbreviated,
    NSDateComponentsFormatterUnitsStyleShort,
    NSDateComponentsFormatterUnitsStyleFull,
    NSDateComponentsFormatterUnitsStyleSpellOut,
    NSDateComponentsFormatterUnitsStyleBrief
};
typedef NS_OPTIONS(NSUInteger, NSDateComponentsFormatterZeroFormattingBehavior) {
    NSDateComponentsFormatterZeroFormattingBehaviorNone = 0,
    NSDateComponentsFormatterZeroFormattingBehaviorDefault = 1 << 0,
    NSDateComponentsFormatterZeroFormattingBehaviorDropLeading = 1 << 1,
    NSDateComponentsFormatterZeroFormattingBehaviorDropMiddle = 1 << 2,
    NSDateComponentsFormatterZeroFormattingBehaviorDropTrailing = 1 << 3,
    NSDateComponentsFormatterZeroFormattingBehaviorDropAll = NSDateComponentsFormatterZeroFormattingBehaviorDropLeading |
                                                             NSDateComponentsFormatterZeroFormattingBehaviorDropMiddle |
                                                             NSDateComponentsFormatterZeroFormattingBehaviorDropTrailing,
    NSDateComponentsFormatterZeroFormattingBehaviorPad = 1 << 16
};

@interface NSDateComponentsFormatter : NSFormatter {
  @private
    NSCalendar *_calendar;
    NSDate *_referenceDate;
    NSDateComponentsFormatterUnitsStyle _unitsStyle;
    NSCalendarUnit _allowedUnits;
    NSDateComponentsFormatterZeroFormattingBehavior _zeroFormattingBehavior;
    NSInteger _maximumUnitCount;
    NSFormattingContext _formattingContext;
    BOOL _allowsFractionalUnits, _collapsesLargestUnit, _includesApproximationPhrase, _includesTimeRemainingPhrase;
}
- (nullable NSString *)stringForObjectValue:(nullable id)object;
- (nullable NSString *)stringFromDateComponents:(NSDateComponents *)components;
- (nullable NSString *)stringFromDate:(NSDate *)start toDate:(NSDate *)end;
- (nullable NSString *)stringFromTimeInterval:(NSTimeInterval)interval;
+ (nullable NSString *)localizedStringFromDateComponents:(NSDateComponents *)components
                                              unitsStyle:(NSDateComponentsFormatterUnitsStyle)style;
@property NSDateComponentsFormatterUnitsStyle unitsStyle;
@property NSCalendarUnit allowedUnits;
@property NSDateComponentsFormatterZeroFormattingBehavior zeroFormattingBehavior;
@property (nullable, copy) NSCalendar *calendar;
@property (nullable, copy) NSDate *referenceDate;
@property BOOL allowsFractionalUnits;
@property NSInteger maximumUnitCount;
@property BOOL collapsesLargestUnit;
@property BOOL includesApproximationPhrase;
@property BOOL includesTimeRemainingPhrase;
@property NSFormattingContext formattingContext;
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
      errorDescription:(out NSString *_Nullable *_Nullable)error;
@end

NS_ASSUME_NONNULL_END
