// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSFormatter.h>
@class NSArray<ObjectType>, NSLocale;
NS_ASSUME_NONNULL_BEGIN

@interface NSListFormatter : NSFormatter {
  @private
    NSLocale *_locale;
    NSFormatter *_itemFormatter;
}
@property (null_resettable, copy) NSLocale *locale;
@property (nullable, copy) NSFormatter *itemFormatter;
+ (NSString *)localizedStringByJoiningStrings:(NSArray<NSString *> *)strings;
- (nullable NSString *)stringFromItems:(NSArray *)items;
- (nullable NSString *)stringForObjectValue:(nullable id)object;
@end

NS_ASSUME_NONNULL_END
