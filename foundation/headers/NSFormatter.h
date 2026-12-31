// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSAttributedString.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSRange.h>
@class NSString;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSFormattingContext) {
    NSFormattingContextUnknown = 0,
    NSFormattingContextDynamic = 1,
    NSFormattingContextStandalone = 2,
    NSFormattingContextListItem = 3,
    NSFormattingContextBeginningOfSentence = 4,
    NSFormattingContextMiddleOfSentence = 5
};
typedef NS_ENUM(NSInteger, NSFormattingUnitStyle) {
    NSFormattingUnitStyleShort = 1,
    NSFormattingUnitStyleMedium,
    NSFormattingUnitStyleLong
};

@interface NSFormatter : NSObject <NSCopying, NSCoding>
- (nullable NSString *)stringForObjectValue:(nullable id)object;
- (nullable NSAttributedString *)
    attributedStringForObjectValue:(id)object
             withDefaultAttributes:(nullable NSDictionary<NSAttributedStringKey, id> *)attributes;
- (nullable NSString *)editingStringForObjectValue:(id)object;
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)object
             forString:(NSString *)string
      errorDescription:(out NSString *_Nullable *_Nullable)error;
- (BOOL)isPartialStringValid:(NSString *)string
            newEditingString:(NSString *_Nullable *_Nullable)other
            errorDescription:(NSString *_Nullable *_Nullable)error;
- (BOOL)isPartialStringValid:(NSString *_Nonnull *_Nonnull)string
       proposedSelectedRange:(nullable NSRangePointer)selected
              originalString:(NSString *)original
       originalSelectedRange:(NSRange)before
            errorDescription:(NSString *_Nullable *_Nullable)error;
@end

NS_ASSUME_NONNULL_END
