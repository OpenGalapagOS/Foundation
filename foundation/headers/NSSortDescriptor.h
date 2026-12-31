// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSArray.h>
#import <Foundation/NSOrderedSet.h>
#import <Foundation/NSSet.h>
@class NSString;
NS_ASSUME_NONNULL_BEGIN

@interface NSSortDescriptor : NSObject <NSCopying> {
  @private
    NSString *_key;
    SEL _selector;
    NSComparator _comparator;
    BOOL _ascending;
}
+ (instancetype)sortDescriptorWithKey:(nullable NSString *)key ascending:(BOOL)ascending;
+ (instancetype)sortDescriptorWithKey:(nullable NSString *)key
                            ascending:(BOOL)ascending
                             selector:(nullable SEL)selector;
- (instancetype)initWithKey:(nullable NSString *)key ascending:(BOOL)ascending;
- (instancetype)initWithKey:(nullable NSString *)key ascending:(BOOL)ascending selector:(nullable SEL)selector;
@property (nullable, readonly, copy) NSString *key;
@property (readonly) BOOL ascending;
@property (nullable, readonly) SEL selector;
+ (instancetype)sortDescriptorWithKey:(nullable NSString *)key
                            ascending:(BOOL)ascending
                           comparator:(NSComparator)comparator;
- (instancetype)initWithKey:(nullable NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator;
@property (readonly) NSComparator comparator;
- (NSComparisonResult)compareObject:(id)one toObject:(id)other;
@property (readonly, retain) id reversedSortDescriptor;
@end

@interface NSSet <ObjectType>(NSSortDescriptorSorting)
- (NSArray<ObjectType> *)sortedArrayUsingDescriptors:(NSArray<NSSortDescriptor *> *)descriptors;
@end
@interface NSArray <ObjectType>(NSSortDescriptorSorting)
- (NSArray<ObjectType> *)sortedArrayUsingDescriptors:(NSArray<NSSortDescriptor *> *)descriptors;
@end
@interface NSMutableArray <ObjectType>(NSSortDescriptorSorting)
- (void)sortUsingDescriptors:(NSArray<NSSortDescriptor *> *)descriptors;
@end
@interface NSOrderedSet <ObjectType>(NSKeyValueSorting)
- (NSArray<ObjectType> *)sortedArrayUsingDescriptors:(NSArray<NSSortDescriptor *> *)descriptors;
@end
@interface NSMutableOrderedSet <ObjectType>(NSKeyValueSorting)
- (void)sortUsingDescriptors:(NSArray<NSSortDescriptor *> *)descriptors;
@end

NS_ASSUME_NONNULL_END
