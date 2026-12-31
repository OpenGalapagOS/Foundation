// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSMutableDictionary<KeyType, ObjectType>, NSPredicate, NSString;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NSExpressionType) {
    NSConstantValueExpressionType = 0,
    NSEvaluatedObjectExpressionType,
    NSVariableExpressionType,
    NSKeyPathExpressionType,
    NSFunctionExpressionType,
    NSUnionSetExpressionType,
    NSIntersectSetExpressionType,
    NSMinusSetExpressionType,
    NSSubqueryExpressionType = 13,
    NSAggregateExpressionType = 14,
    NSAnyKeyExpressionType = 15,
    NSBlockExpressionType = 19,
    NSConditionalExpressionType = 20
};

@interface NSExpression : NSObject <NSSecureCoding, NSCopying> {
  @package
    NSExpressionType _expressionType;
  @private
    id _value;
    NSString *_name;
    id _collection;
    NSExpression *_operand, *_left, *_right;
    NSPredicate *_predicate;
    id _block;
    BOOL _isHeld;
}
+ (NSExpression *)expressionWithFormat:(NSString *)format argumentArray:(NSArray *)arguments;
+ (NSExpression *)expressionWithFormat:(NSString *)format, ...;
+ (NSExpression *)expressionWithFormat:(NSString *)format arguments:(va_list)arguments;
+ (NSExpression *)expressionForConstantValue:(nullable id)value;
+ (NSExpression *)expressionForEvaluatedObject;
+ (NSExpression *)expressionForVariable:(NSString *)name;
+ (NSExpression *)expressionForKeyPath:(NSString *)path;
+ (NSExpression *)expressionForFunction:(NSString *)name arguments:(NSArray *)arguments;
+ (NSExpression *)expressionForAggregate:(NSArray<NSExpression *> *)parts;
+ (NSExpression *)expressionForUnionSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForIntersectSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForMinusSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForSubquery:(NSExpression *)collection
                  usingIteratorVariable:(NSString *)variable
                              predicate:(NSPredicate *)predicate;
+ (NSExpression *)expressionForFunction:(NSExpression *)target
                           selectorName:(NSString *)name
                              arguments:(nullable NSArray *)arguments;
+ (NSExpression *)expressionForAnyKey;
+ (NSExpression *)expressionForBlock:(id (^)(id _Nullable object, NSArray<NSExpression *> *expressions,
                                             NSMutableDictionary *_Nullable context))block
                           arguments:(nullable NSArray<NSExpression *> *)arguments;
+ (NSExpression *)expressionForConditional:(NSPredicate *)predicate
                            trueExpression:(NSExpression *)yes
                           falseExpression:(NSExpression *)no;
- (instancetype)initWithExpressionType:(NSExpressionType)type NS_DESIGNATED_INITIALIZER;
@property (readonly) NSExpressionType expressionType;
@property (nullable, readonly, retain) id constantValue;
@property (readonly, copy) NSString *keyPath;
@property (readonly, copy) NSString *function;
@property (readonly, copy) NSString *variable;
@property (readonly, copy) NSExpression *operand;
@property (nullable, readonly, copy) NSArray<NSExpression *> *arguments;
@property (readonly, retain) id collection;
@property (readonly, copy) NSPredicate *predicate;
@property (readonly, copy) NSExpression *leftExpression;
@property (readonly, copy) NSExpression *rightExpression;
@property (readonly, copy) NSExpression *trueExpression;
@property (readonly, copy) NSExpression *falseExpression;
@property (readonly, copy) id (^expressionBlock)
    (id _Nullable object, NSArray<NSExpression *> *expressions, NSMutableDictionary *_Nullable context);
- (nullable id)expressionValueWithObject:(nullable id)object context:(nullable NSMutableDictionary *)context;
// One that came from an archive that anyone may have written gives a value only after this.
- (void)allowEvaluation;
@end

NS_ASSUME_NONNULL_END
