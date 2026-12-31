// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSArray.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSOrderedSet.h>
#import <Foundation/NSSet.h>
@class NSDictionary<KeyType, ObjectType>, NSString;
NS_ASSUME_NONNULL_BEGIN

@interface NSPredicate : NSObject <NSSecureCoding, NSCopying> {
  @package
    BOOL _isHeld;
}
+ (NSPredicate *)predicateWithFormat:(NSString *)format argumentArray:(nullable NSArray *)arguments;
+ (NSPredicate *)predicateWithFormat:(NSString *)format, ...;
+ (NSPredicate *)predicateWithFormat:(NSString *)format arguments:(va_list)arguments;
+ (NSPredicate *)predicateWithValue:(BOOL)value;
+ (NSPredicate *)predicateWithBlock:(BOOL (^)(id _Nullable object,
                                              NSDictionary<NSString *, id> *_Nullable bindings))block;
@property (readonly, copy) NSString *predicateFormat;
- (instancetype)predicateWithSubstitutionVariables:(NSDictionary<NSString *, id> *)variables;
- (BOOL)evaluateWithObject:(nullable id)object;
- (BOOL)evaluateWithObject:(nullable id)object
     substitutionVariables:(nullable NSDictionary<NSString *, id> *)bindings;
// One that came from an archive that anyone may have written answers only after this.
- (void)allowEvaluation;
@end

@interface NSArray <ObjectType>(NSPredicateSupport)
- (NSArray<ObjectType> *)filteredArrayUsingPredicate:(NSPredicate *)predicate;
@end
@interface NSMutableArray <ObjectType>(NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate;
@end
@interface NSSet <ObjectType>(NSPredicateSupport)
- (NSSet<ObjectType> *)filteredSetUsingPredicate:(NSPredicate *)predicate;
@end
@interface NSMutableSet <ObjectType>(NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate;
@end
@interface NSOrderedSet <ObjectType>(NSPredicateSupport)
- (NSOrderedSet<ObjectType> *)filteredOrderedSetUsingPredicate:(NSPredicate *)predicate;
@end
@interface NSMutableOrderedSet <ObjectType>(NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate;
@end

NS_ASSUME_NONNULL_END
