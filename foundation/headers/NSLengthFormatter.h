// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
@class NSNumberFormatter;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSLengthFormatterUnit) {
    NSLengthFormatterUnitMillimeter = 8,
    NSLengthFormatterUnitCentimeter = 9,
    NSLengthFormatterUnitMeter = 11,
    NSLengthFormatterUnitKilometer = 14,
    NSLengthFormatterUnitInch = (5 << 8) + 1,
    NSLengthFormatterUnitFoot = (5 << 8) + 2,
    NSLengthFormatterUnitYard = (5 << 8) + 3,
    NSLengthFormatterUnitMile = (5 << 8) + 4
};

@interface NSLengthFormatter : NSFormatter {
  @private
    NSNumberFormatter *_numberFormatter;
    NSFormattingUnitStyle _unitStyle;
    BOOL _isForPerson;
}
@property (null_resettable, copy) NSNumberFormatter *numberFormatter;
@property NSFormattingUnitStyle unitStyle;
@property (getter=isForPersonHeightUse) BOOL forPersonHeightUse;
- (NSString *)stringFromValue:(double)value unit:(NSLengthFormatterUnit)unit;
- (NSString *)stringFromMeters:(double)number;
- (NSString *)unitStringFromValue:(double)value unit:(NSLengthFormatterUnit)unit;
- (NSString *)unitStringFromMeters:(double)number usedUnit:(nullable NSLengthFormatterUnit *)unit;
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
      errorDescription:(out NSString *_Nullable *_Nullable)error;
@end

NS_ASSUME_NONNULL_END
