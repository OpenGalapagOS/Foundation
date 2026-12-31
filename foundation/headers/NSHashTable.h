// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSEnumerator.h>
#import <Foundation/NSPointerFunctions.h>
@class NSArray<ObjectType>, NSSet<ObjectType>, NSString;
NS_ASSUME_NONNULL_BEGIN

static const NSPointerFunctionsOptions NSHashTableStrongMemory = NSPointerFunctionsStrongMemory;
static const NSPointerFunctionsOptions NSHashTableZeroingWeakMemory = NSPointerFunctionsZeroingWeakMemory;
static const NSPointerFunctionsOptions NSHashTableCopyIn = NSPointerFunctionsCopyIn;
static const NSPointerFunctionsOptions NSHashTableObjectPointerPersonality = NSPointerFunctionsObjectPointerPersonality;
static const NSPointerFunctionsOptions NSHashTableWeakMemory = NSPointerFunctionsWeakMemory;
typedef NSUInteger NSHashTableOptions;

@interface NSHashTable<ObjectType> : NSObject <NSCopying, NSSecureCoding, NSFastEnumeration> {
  @private
    struct __NSPointerTable *_table;
}
- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options
                       capacity:(NSUInteger)capacity NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithPointerFunctions:(NSPointerFunctions *)functions
                                capacity:(NSUInteger)capacity NS_DESIGNATED_INITIALIZER;
+ (NSHashTable<ObjectType> *)hashTableWithOptions:(NSPointerFunctionsOptions)options;
+ (NSHashTable<ObjectType> *)weakObjectsHashTable;
@property (readonly, copy) NSPointerFunctions *pointerFunctions;
@property (readonly) NSUInteger count;
- (nullable ObjectType)member:(nullable ObjectType)object;
- (NSEnumerator<ObjectType> *)objectEnumerator;
- (void)addObject:(nullable ObjectType)object;
- (void)removeObject:(nullable ObjectType)object;
- (void)removeAllObjects;
@property (readonly, copy) NSArray<ObjectType> *allObjects;
@property (nullable, nonatomic, readonly) ObjectType anyObject;
- (BOOL)containsObject:(nullable ObjectType)object;
- (BOOL)intersectsHashTable:(NSHashTable<ObjectType> *)other;
- (BOOL)isEqualToHashTable:(NSHashTable<ObjectType> *)other;
- (BOOL)isSubsetOfHashTable:(NSHashTable<ObjectType> *)other;
- (void)intersectHashTable:(NSHashTable<ObjectType> *)other;
- (void)unionHashTable:(NSHashTable<ObjectType> *)other;
- (void)minusHashTable:(NSHashTable<ObjectType> *)other;
@property (readonly, copy) NSSet<ObjectType> *setRepresentation;
@end

#pragma mark For pointers of any kind

typedef struct {
    NSUInteger _pi;
    NSUInteger _si;
    void *_Nullable _bs;
} NSHashEnumerator;
typedef struct {
    NSUInteger (*_Nullable hash)(NSHashTable *table, const void *item);
    BOOL (*_Nullable isEqual)(NSHashTable *table, const void *item, const void *other);
    void (*_Nullable retain)(NSHashTable *table, const void *item);
    void (*_Nullable release)(NSHashTable *table, void *item);
    NSString *_Nullable (*_Nullable describe)(NSHashTable *table, const void *item);
} NSHashTableCallBacks;

FOUNDATION_EXPORT void NSFreeHashTable(NSHashTable *table);
FOUNDATION_EXPORT void NSResetHashTable(NSHashTable *table);
FOUNDATION_EXPORT BOOL NSCompareHashTables(NSHashTable *one, NSHashTable *other);
FOUNDATION_EXPORT NSHashTable *NSCopyHashTableWithZone(NSHashTable *table, NSZone *_Nullable zone);
FOUNDATION_EXPORT void *NSHashGet(NSHashTable *table, const void *_Nullable item);
FOUNDATION_EXPORT void NSHashInsert(NSHashTable *table, const void *_Nullable item);
FOUNDATION_EXPORT void NSHashInsertKnownAbsent(NSHashTable *table, const void *_Nullable item);
FOUNDATION_EXPORT void *_Nullable NSHashInsertIfAbsent(NSHashTable *table, const void *_Nullable item);
FOUNDATION_EXPORT void NSHashRemove(NSHashTable *table, const void *_Nullable item);
FOUNDATION_EXPORT NSHashEnumerator NSEnumerateHashTable(NSHashTable *table);
FOUNDATION_EXPORT void *_Nullable NSNextHashEnumeratorItem(NSHashEnumerator *enumerator);
FOUNDATION_EXPORT void NSEndHashTableEnumeration(NSHashEnumerator *enumerator);
FOUNDATION_EXPORT NSUInteger NSCountHashTable(NSHashTable *table);
FOUNDATION_EXPORT NSString *NSStringFromHashTable(NSHashTable *table);
FOUNDATION_EXPORT NSArray *NSAllHashTableObjects(NSHashTable *table);
FOUNDATION_EXPORT NSHashTable *NSCreateHashTable(NSHashTableCallBacks items, NSUInteger capacity);
FOUNDATION_EXPORT NSHashTable *NSCreateHashTableWithZone(NSHashTableCallBacks items, NSUInteger capacity,
                                                         NSZone *_Nullable zone);

FOUNDATION_EXPORT const NSHashTableCallBacks NSIntegerHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSIntHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSNonOwnedPointerHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSNonRetainedObjectHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSObjectHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSOwnedObjectIdentityHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSOwnedPointerHashCallBacks;
FOUNDATION_EXPORT const NSHashTableCallBacks NSPointerToStructHashCallBacks;

NS_ASSUME_NONNULL_END
