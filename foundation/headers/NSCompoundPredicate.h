// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSPredicate.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NSCompoundPredicateType) {
    NSNotPredicateType = 0,
    NSAndPredicateType,
    NSOrPredicateType
};

@interface NSCompoundPredicate : NSPredicate {
  @private
    NSCompoundPredicateType _type;
    NSArray *_parts;
}
- (instancetype)initWithType:(NSCompoundPredicateType)type
               subpredicates:(NSArray<NSPredicate *> *)parts NS_DESIGNATED_INITIALIZER;
@property (readonly) NSCompoundPredicateType compoundPredicateType;
@property (readonly, copy) NSArray *subpredicates;
+ (NSCompoundPredicate *)andPredicateWithSubpredicates:(NSArray<NSPredicate *> *)parts;
+ (NSCompoundPredicate *)orPredicateWithSubpredicates:(NSArray<NSPredicate *> *)parts;
+ (NSCompoundPredicate *)notPredicateWithSubpredicate:(NSPredicate *)part;
@end

NS_ASSUME_NONNULL_END
