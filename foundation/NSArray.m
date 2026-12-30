// SPDX-License-Identifier: Apache-2.0
// The messages of arrays that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"
#include <objc/message.h>

#define ARRAY(object) ((CFArrayRef)(object))

// Calls the block for one index after another, from the end where that is asked for. Several at a time, which a
// caller may allow, is never done.
static void visit(NSUInteger count, NSEnumerationOptions options, NSIndexSet *indexes,
                  void(NS_NOESCAPE ^ block)(NSUInteger index, BOOL *stop)) {
    BOOL stop = NO;
    if (indexes) {
        [indexes enumerateIndexesWithOptions:options usingBlock:block];
        return;
    }
    for (NSUInteger index = 0; index < count && !stop; index++)
        block(options & NSEnumerationReverse ? count - 1 - index : index, &stop);
}

@interface __NSReverseEnumerator : NSEnumerator {
    NSArray *list;
    NSUInteger left;
}
@end
@implementation __NSReverseEnumerator
- (instancetype)initWithArray:(NSArray *)array {
    if ((self = [super init])) {
        list = [array retain];
        left = [array count];
    }
    return self;
}
- (void)dealloc {
    [list release];
    [super dealloc];
}
- (id)nextObject {
    return left ? [list objectAtIndex:--left] : nil;
}
@end

@implementation NSEnumerator (NSExtendedEnumerator)
- (NSArray *)allObjects {
    NSMutableArray *objects = [NSMutableArray array];
    for (id object; (object = [self nextObject]);) [objects addObject:object];
    return objects;
}
@end

@implementation NSArray (NSExtendedArray)
- (NSArray *)arrayByAddingObject:(id)object {
    CHECK(object, "the object is nil");
    NSMutableArray *array = [NSMutableArray arrayWithArray:self];
    [array addObject:object];
    return [NSArray arrayWithArray:array];
}
- (NSArray *)arrayByAddingObjectsFromArray:(NSArray *)other {
    NSMutableArray *array = [NSMutableArray arrayWithArray:self];
    [array addObjectsFromArray:other];
    return [NSArray arrayWithArray:array];
}
- (NSString *)componentsJoinedByString:(NSString *)separator {
    NSMutableString *text = [NSMutableString string];
    NSUInteger index = 0;
    for (id object in self) {
        if (index++ && separator) [text appendString:separator];
        [text appendString:[object description]];
    }
    return text;
}
- (CFStringRef)_copyDescription {
    return (CFStringRef)[[self description] retain];
}
- (NSString *)description {
    return [self descriptionWithLocale:nil indent:0];
}
- (NSString *)descriptionWithLocale:(id)locale {
    return [self descriptionWithLocale:locale indent:0];
}
- (NSString *)descriptionWithLocale:(id)locale indent:(NSUInteger)level {
    NSMutableString *text = [NSMutableString string];
    NSUInteger index = 0;
    _NSIndent(text, level);
    [text appendString:@"(\n"];
    for (id object in self) {
        if (index++) [text appendString:@",\n"];
        // A collection inside puts its own space before its first line, after this.
        _NSIndent(text, level + 1);
        _NSWrite(text, object, locale, level + 1);
    }
    if (index) [text appendString:@"\n"];
    _NSIndent(text, level);
    [text appendString:@")"];
    return text;
}
- (id)firstObjectCommonWithArray:(NSArray *)array {
    for (id object in self)
        if ([array containsObject:object]) return object;
    return nil;
}
- (NSUInteger)indexOfObject:(id)object inRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    for (NSUInteger index = range.location; object && index < NSMaxRange(range); index++)
        if ([object isEqual:[self objectAtIndex:index]]) return index;
    return NSNotFound;
}
- (NSUInteger)indexOfObjectIdenticalTo:(id)object {
    return [self indexOfObjectIdenticalTo:object inRange:NSMakeRange(0, [self count])];
}
- (NSUInteger)indexOfObjectIdenticalTo:(id)object inRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    for (NSUInteger index = range.location; index < NSMaxRange(range); index++)
        if ([self objectAtIndex:index] == object) return index;
    return NSNotFound;
}
- (NSEnumerator *)reverseObjectEnumerator {
    return [[[__NSReverseEnumerator alloc] initWithArray:self] autorelease];
}
- (NSArray *)subarrayWithRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    id *objects = _NSRoom(range.length);
    [self getObjects:objects range:range];
    NSArray *part = [NSArray arrayWithObjects:objects count:range.length];
    free(objects);
    return part;
}
- (void)makeObjectsPerformSelector:(SEL)selector {
    for (id object in self) [object performSelector:selector];
}
- (void)makeObjectsPerformSelector:(SEL)selector withObject:(id)argument {
    for (id object in self) [object performSelector:selector withObject:argument];
}
- (NSArray *)objectsAtIndexes:(NSIndexSet *)indexes {
    CHECK(indexes, "there are no indexes");
    NSMutableArray *objects = [NSMutableArray array];
    visit(0, 0, indexes, ^(NSUInteger index, BOOL *stop) { [objects addObject:[self objectAtIndex:index]]; });
    return objects;
}

#pragma mark Sorting

- (NSArray *)sortedArrayWithOptions:(NSSortOptions)options usingComparator:(NSComparator)comparator {
    CHECK(comparator, "there is no comparator");
    NSUInteger count = [self count];
    NSMutableData *room = [NSMutableData dataWithLength:count * sizeof(id)];
    id *objects = [room mutableBytes];
    [self getObjects:objects range:NSMakeRange(0, count)];
    _NSSort(objects, count, comparator);
    return [NSArray arrayWithObjects:objects count:count];
}
- (NSArray *)sortedArrayUsingComparator:(NSComparator)comparator {
    return [self sortedArrayWithOptions:0 usingComparator:comparator];
}
- (NSArray *)sortedArrayUsingFunction:(NSInteger (*)(id, id, void *))compare context:(void *)context {
    return [self
        sortedArrayUsingComparator:^(id one, id other) { return (NSComparisonResult)compare(one, other, context); }];
}
- (NSArray *)sortedArrayUsingSelector:(SEL)compare {
    CHECK(compare, "there is no message to compare with");
    return [self sortedArrayUsingComparator:^(id one, id other) {
        return ((NSComparisonResult(*)(id, SEL, id))objc_msgSend)(one, compare, other);
    }];
}
- (NSUInteger)indexOfObject:(id)object
              inSortedRange:(NSRange)range
                    options:(NSBinarySearchingOptions)options
            usingComparator:(NSComparator)comparator {
    CHECK(object && comparator, "the object or the comparator is nil");
    CHECK_RANGE(range, [self count]);
    CHECK((options & 0x300) != 0x300, "the first and the last equal object are both asked for");
    NSUInteger start = range.location, end = NSMaxRange(range);
    // Up to where the objects before it are, or with NSBinarySearchingLastEqual those that are not after it.
    BOOL last = (options & NSBinarySearchingLastEqual) != 0;
    while (start < end) {
        NSUInteger half = start + (end - start) / 2;
        NSComparisonResult result = comparator([self objectAtIndex:half], object);
        if (result == NSOrderedAscending || (last && result == NSOrderedSame))
            start = half + 1;
        else
            end = half;
    }
    if (options & NSBinarySearchingInsertionIndex) return start;
    if (last)
        return start > range.location && !comparator([self objectAtIndex:start - 1], object) ? start - 1 : NSNotFound;
    return start < NSMaxRange(range) && !comparator([self objectAtIndex:start], object) ? start : NSNotFound;
}

#pragma mark Blocks

- (void)enumerateObjectsUsingBlock:(void (^)(id, NSUInteger, BOOL *))block {
    [self enumerateObjectsWithOptions:0 usingBlock:block];
}
- (void)enumerateObjectsWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(id, NSUInteger, BOOL *))block {
    CHECK(block, "there is no block");
    if (!options) {
        NSUInteger index = 0;
        BOOL stop = NO;
        for (id object in self) {
            block(object, index++, &stop);
            if (stop) break;
        }
        return;
    }
    visit([self count], options, nil,
          ^(NSUInteger index, BOOL *stop) { block([self objectAtIndex:index], index, stop); });
}
- (void)enumerateObjectsAtIndexes:(NSIndexSet *)indexes
                          options:(NSEnumerationOptions)options
                       usingBlock:(void (^)(id, NSUInteger, BOOL *))block {
    CHECK(block && indexes, "the block or the indexes are nil");
    visit(0, options, indexes, ^(NSUInteger index, BOOL *stop) { block([self objectAtIndex:index], index, stop); });
}
static NSUInteger first(NSArray *array, NSIndexSet *indexes, NSEnumerationOptions options,
                        BOOL(NS_NOESCAPE ^ test)(id, NSUInteger, BOOL *)) {
    __block NSUInteger found = NSNotFound;
    visit([array count], options, indexes, ^(NSUInteger index, BOOL *stop) {
        if (!test([array objectAtIndex:index], index, stop)) return;
        found = index;
        *stop = YES;
    });
    return found;
}
static NSIndexSet *all(NSArray *array, NSIndexSet *indexes, NSEnumerationOptions options,
                       BOOL(NS_NOESCAPE ^ test)(id, NSUInteger, BOOL *)) {
    NSMutableIndexSet *found = [NSMutableIndexSet indexSet];
    visit([array count], options, indexes, ^(NSUInteger index, BOOL *stop) {
        if (test([array objectAtIndex:index], index, stop)) [found addIndex:index];
    });
    return found;
}
- (NSUInteger)indexOfObjectPassingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    return first(self, nil, 0, test);
}
- (NSUInteger)indexOfObjectWithOptions:(NSEnumerationOptions)options
                           passingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    return first(self, nil, options, test);
}
- (NSUInteger)indexOfObjectAtIndexes:(NSIndexSet *)indexes
                             options:(NSEnumerationOptions)options
                         passingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test && indexes, "the test or the indexes are nil");
    return first(self, indexes, options, test);
}
- (NSIndexSet *)indexesOfObjectsPassingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    return all(self, nil, 0, test);
}
- (NSIndexSet *)indexesOfObjectsWithOptions:(NSEnumerationOptions)options
                                passingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    return all(self, nil, options, test);
}
- (NSIndexSet *)indexesOfObjectsAtIndexes:(NSIndexSet *)indexes
                                  options:(NSEnumerationOptions)options
                              passingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    CHECK(test && indexes, "the test or the indexes are nil");
    return all(self, indexes, options, test);
}
@end

@implementation NSArray (NSDeprecated)
- (void)getObjects:(id *)objects {
    [self getObjects:objects range:NSMakeRange(0, [self count])];
}
@end

#pragma mark Making

@implementation NSArray (NSArrayCreation)
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    ABSTRACT;
}

- (instancetype)initWithObjects:(id)first, ... {
    GATHER(first, objects, count);
    self = [self initWithObjects:objects count:count];
    free(objects);
    return self;
}
- (instancetype)initWithArray:(NSArray *)array {
    return [self initWithArray:array copyItems:NO];
}
- (instancetype)initWithArray:(NSArray *)array copyItems:(BOOL)copy {
    NSUInteger count = [array count];
    id *objects = _NSRoom(count);
    [array getObjects:objects range:NSMakeRange(0, count)];
    for (NSUInteger index = 0; copy && index < count; index++) objects[index] = [[objects[index] copy] autorelease];
    self = [self initWithObjects:objects count:count];
    free(objects);
    return self;
}
+ (instancetype)array {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)arrayWithObject:(id)object {
    return [[[self alloc] initWithObjects:&object count:1] autorelease];
}
+ (instancetype)arrayWithObjects:(const id[])objects count:(NSUInteger)count {
    return [[[self alloc] initWithObjects:objects count:count] autorelease];
}
+ (instancetype)arrayWithObjects:(id)first, ... {
    GATHER(first, objects, count);
    id made = [[[self alloc] initWithObjects:objects count:count] autorelease];
    free(objects);
    return made;
}
+ (instancetype)arrayWithArray:(NSArray *)array {
    return [[[self alloc] initWithArray:array] autorelease];
}
@end

// Those that are made here are of classes of their own, so that one can be told from the other: an array of
// CoreFoundation's is of one class whether it can change or not.
#define KEPT_ARRAY \
    -(void)dealloc { \
        if (kept) CFRelease(kept); \
        [super dealloc]; \
    } \
    -(NSUInteger)count { \
        return (NSUInteger)CFArrayGetCount(kept); \
    } \
    -(id)objectAtIndex : (NSUInteger)index { \
        CHECK_INDEX(index, (NSUInteger)CFArrayGetCount(kept)); \
        return (id)CFArrayGetValueAtIndex(kept, (CFIndex)index); \
    } \
    -(void)getObjects : (id *)objects range : (NSRange)range { \
        CHECK_RANGE(range, (NSUInteger)CFArrayGetCount(kept)); \
        CFArrayGetValues(kept, CF_RANGE(range), (const void **)objects); \
    } \
    -(NSUInteger)countByEnumeratingWithState : (NSFastEnumerationState *)state objects : (id *)buffer count \
        : (NSUInteger)length { \
        return [(id)kept countByEnumeratingWithState:state objects:buffer count:length]; \
    }

@interface __NSArrayI : NSArray {
    CFArrayRef kept;
}
@end
@implementation __NSArrayI
KEPT_ARRAY
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    for (NSUInteger index = 0; index < count; index++) CHECK(objects[index], "an object is nil");
    kept = CFArrayCreate(NULL, (const void **)objects, (CFIndex)count, &kCFTypeArrayCallBacks);
    return self;
}
- (instancetype)init {
    return [self initWithObjects:NULL count:0];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
@end

@interface __NSArrayM : NSMutableArray {
    CFMutableArrayRef kept;
}
@end
@implementation __NSArrayM
KEPT_ARRAY
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    kept = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    return self;
}
- (instancetype)init {
    return [self initWithCapacity:0];
}
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    CHECK(object, "the object is nil");
    CHECK_INDEX(index, (NSUInteger)CFArrayGetCount(kept) + 1);
    CFArrayInsertValueAtIndex(kept, (CFIndex)index, object);
}
- (void)addObject:(id)object {
    CHECK(object, "the object is nil");
    CFArrayAppendValue(kept, object);
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, (NSUInteger)CFArrayGetCount(kept));
    CFArrayRemoveValueAtIndex(kept, (CFIndex)index);
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    CHECK(object, "the object is nil");
    CHECK_INDEX(index, (NSUInteger)CFArrayGetCount(kept));
    CFArraySetValueAtIndex(kept, (CFIndex)index, object);
}
- (void)removeAllObjects {
    CFArrayRemoveAllValues(kept);
}
@end

@implementation NSArray (NSCluster)
CLUSTER(NSArray, __NSArrayI, NSMutableArray, __NSArrayM)
- (id)copyWithZone:(NSZone *)zone {
    return [[NSArray alloc] initWithArray:self];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[NSMutableArray alloc] initWithArray:self];
}
@end

#pragma mark Arrays that change

@implementation NSMutableArray (NSExtendedMutableArray)
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    if ((self = [self initWithCapacity:count]))
        for (NSUInteger index = 0; index < count; index++) [self addObject:objects[index]];
    return self;
}
- (void)addObjectsFromArray:(NSArray *)array {
    [self replaceObjectsInRange:NSMakeRange([self count], 0) withObjectsFromArray:array];
}
- (void)removeObject:(id)object inRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    object = [[object retain] autorelease];
    for (NSUInteger index = NSMaxRange(range); index > range.location; index--)
        if ([object isEqual:[self objectAtIndex:index - 1]]) [self removeObjectAtIndex:index - 1];
}
- (void)removeObject:(id)object {
    [self removeObject:object inRange:NSMakeRange(0, [self count])];
}
- (void)removeObjectIdenticalTo:(id)object inRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    for (NSUInteger index = NSMaxRange(range); index > range.location; index--)
        if ([self objectAtIndex:index - 1] == object) [self removeObjectAtIndex:index - 1];
}
- (void)removeObjectIdenticalTo:(id)object {
    [self removeObjectIdenticalTo:object inRange:NSMakeRange(0, [self count])];
}
- (void)removeObjectsInArray:(NSArray *)array {
    NSSet *gone = [NSSet setWithArray:array];
    for (NSUInteger index = [self count]; index; index--)
        if ([gone containsObject:[self objectAtIndex:index - 1]]) [self removeObjectAtIndex:index - 1];
}
- (void)removeObjectsInRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    [self replaceObjectsInRange:range withObjectsFromArray:@[]];
}
- (void)replaceObjectsInRange:(NSRange)range withObjectsFromArray:(NSArray *)array range:(NSRange)other {
    CHECK_RANGE(range, [self count]);
    CHECK_RANGE(other, [array count]);
    // What the array may only be keeping through itself has to outlive the change.
    NSArray *objects = [array subarrayWithRange:other];
    NSUInteger both = MIN(range.length, other.length);
    for (NSUInteger index = 0; index < both; index++)
        [self replaceObjectAtIndex:range.location + index withObject:[objects objectAtIndex:index]];
    for (NSUInteger index = range.length; index > both; index--) [self removeObjectAtIndex:range.location + index - 1];
    for (NSUInteger index = both; index < other.length; index++)
        [self insertObject:[objects objectAtIndex:index] atIndex:range.location + index];
}
- (void)replaceObjectsInRange:(NSRange)range withObjectsFromArray:(NSArray *)array {
    [self replaceObjectsInRange:range withObjectsFromArray:array range:NSMakeRange(0, [array count])];
}
- (void)setArray:(NSArray *)array {
    [self replaceObjectsInRange:NSMakeRange(0, [self count]) withObjectsFromArray:array];
}
- (void)insertObjects:(NSArray *)objects atIndexes:(NSIndexSet *)indexes {
    CHECK([objects count] == [indexes count], "there are not as many objects as indexes");
    __block NSUInteger next = 0;
    [indexes enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        [self insertObject:[objects objectAtIndex:next++] atIndex:index];
    }];
}
- (void)removeObjectsAtIndexes:(NSIndexSet *)indexes {
    CHECK(indexes, "there are no indexes");
    CHECK_RANGE(NSMakeRange(0, [indexes count] ? [indexes lastIndex] + 1 : 0), [self count]);
    [indexes enumerateRangesWithOptions:NSEnumerationReverse
                             usingBlock:^(NSRange range, BOOL *stop) { [self removeObjectsInRange:range]; }];
}
- (void)replaceObjectsAtIndexes:(NSIndexSet *)indexes withObjects:(NSArray *)objects {
    CHECK([objects count] == [indexes count], "there are not as many objects as indexes");
    __block NSUInteger next = 0;
    [indexes enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        [self replaceObjectAtIndex:index withObject:[objects objectAtIndex:next++]];
    }];
}
- (void)sortUsingFunction:(NSInteger (*)(id, id, void *))compare context:(void *)context {
    [self setArray:[self sortedArrayUsingFunction:compare context:context]];
}
- (void)sortUsingSelector:(SEL)compare {
    [self setArray:[self sortedArrayUsingSelector:compare]];
}
- (void)sortUsingComparator:(NSComparator)comparator {
    [self setArray:[self sortedArrayUsingComparator:comparator]];
}
- (void)sortWithOptions:(NSSortOptions)options usingComparator:(NSComparator)comparator {
    [self setArray:[self sortedArrayWithOptions:options usingComparator:comparator]];
}
+ (instancetype)arrayWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
@end
