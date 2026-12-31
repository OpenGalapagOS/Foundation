// SPDX-License-Identifier: Apache-2.0
// Sets that keep an order: an array of the objects, and a set of them to find one by.
#import "coder.h"

@implementation NSOrderedSet
- (NSUInteger)count {
    ABSTRACT;
}
- (id)objectAtIndex:(NSUInteger)index {
    ABSTRACT;
}
- (NSUInteger)indexOfObject:(id)object {
    ABSTRACT;
}
- (instancetype)init {
    return [super init];
}
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    ABSTRACT;
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    return [[self array] countByEnumeratingWithState:state objects:buffer count:length];
}
- (id)copyWithZone:(NSZone *)zone {
    return [[NSOrderedSet alloc] initWithOrderedSet:self];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[NSMutableOrderedSet alloc] initWithOrderedSet:self];
}
- (NSUInteger)hash {
    return [self count];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSOrderedSet class]] && [self isEqualToOrderedSet:object]);
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    NSUInteger number = 0;
    for (id one in self) [coder encodeObject:one forKey:[NSString stringWithFormat:@"NS.object.%lu", number++]];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithArray:[coder _decodeArrayOfObjectsForKey:@"NS.objects"]];
}
@end

@implementation NSOrderedSet (NSExtendedOrderedSet)
- (void)getObjects:(id *)objects range:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    for (NSUInteger index = 0; index < range.length; index++)
        objects[index] = [self objectAtIndex:range.location + index];
}
- (NSArray *)array {
    NSUInteger count = [self count];
    id *objects = _NSRoom(count);
    [self getObjects:objects range:NSMakeRange(0, count)];
    NSArray *array = [NSArray arrayWithObjects:objects count:count];
    free(objects);
    return array;
}
- (NSSet *)set {
    return [NSSet setWithArray:[self array]];
}
- (NSArray *)objectsAtIndexes:(NSIndexSet *)indexes {
    return [[self array] objectsAtIndexes:indexes];
}
- (id)firstObject {
    return [self count] ? [self objectAtIndex:0] : nil;
}
- (id)lastObject {
    return [self count] ? [self objectAtIndex:[self count] - 1] : nil;
}
- (id)objectAtIndexedSubscript:(NSUInteger)index {
    return [self objectAtIndex:index];
}
- (BOOL)containsObject:(id)object {
    return [self indexOfObject:object] != NSNotFound;
}
- (BOOL)isEqualToOrderedSet:(NSOrderedSet *)other {
    return other && [[self array] isEqualToArray:[other array]];
}
- (BOOL)intersectsOrderedSet:(NSOrderedSet *)other {
    for (id object in self)
        if ([other containsObject:object]) return YES;
    return NO;
}
- (BOOL)intersectsSet:(NSSet *)set {
    return [self intersectsOrderedSet:(NSOrderedSet *)set];
}
- (BOOL)isSubsetOfOrderedSet:(NSOrderedSet *)other {
    for (id object in self)
        if (![other containsObject:object]) return NO;
    return YES;
}
- (BOOL)isSubsetOfSet:(NSSet *)set {
    return [self isSubsetOfOrderedSet:(NSOrderedSet *)set];
}
- (NSEnumerator *)objectEnumerator {
    return [[self array] objectEnumerator];
}
- (NSEnumerator *)reverseObjectEnumerator {
    return [[self array] reverseObjectEnumerator];
}
- (NSOrderedSet *)reversedOrderedSet {
    return [NSOrderedSet orderedSetWithArray:[[self reverseObjectEnumerator] allObjects]];
}
- (void)enumerateObjectsUsingBlock:(void (^)(id, NSUInteger, BOOL *))block {
    [[self array] enumerateObjectsUsingBlock:block];
}
- (void)enumerateObjectsWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(id, NSUInteger, BOOL *))block {
    [[self array] enumerateObjectsWithOptions:options usingBlock:block];
}
- (NSUInteger)indexOfObjectPassingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    return [[self array] indexOfObjectPassingTest:test];
}
- (NSIndexSet *)indexesOfObjectsPassingTest:(BOOL (^)(id, NSUInteger, BOOL *))test {
    return [[self array] indexesOfObjectsPassingTest:test];
}
- (NSArray *)sortedArrayUsingComparator:(NSComparator)comparator {
    return [[self array] sortedArrayUsingComparator:comparator];
}
- (NSArray *)sortedArrayWithOptions:(NSSortOptions)options usingComparator:(NSComparator)comparator {
    return [[self array] sortedArrayWithOptions:options usingComparator:comparator];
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
    [text appendString:@"{(\n"];
    for (id object in self) {
        if (index++) [text appendString:@",\n"];
        _NSIndent(text, level + 1);
        _NSWrite(text, object, locale, level + 1);
    }
    if (index) [text appendString:@"\n"];
    _NSIndent(text, level);
    [text appendString:@")}"];
    return text;
}
@end

@implementation NSOrderedSet (NSOrderedSetCreation)
+ (instancetype)orderedSet {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)orderedSetWithObject:(id)object {
    return [[[self alloc] initWithObject:object] autorelease];
}
+ (instancetype)orderedSetWithObjects:(const id[])objects count:(NSUInteger)count {
    return [[[self alloc] initWithObjects:objects count:count] autorelease];
}
+ (instancetype)orderedSetWithObjects:(id)first, ... {
    GATHER(first, objects, count);
    id made = [[[self alloc] initWithObjects:objects count:count] autorelease];
    free(objects);
    return made;
}
+ (instancetype)orderedSetWithOrderedSet:(NSOrderedSet *)set {
    return [[[self alloc] initWithOrderedSet:set] autorelease];
}
+ (instancetype)orderedSetWithArray:(NSArray *)array {
    return [[[self alloc] initWithArray:array] autorelease];
}
+ (instancetype)orderedSetWithSet:(NSSet *)set {
    return [[[self alloc] initWithSet:set] autorelease];
}
- (instancetype)initWithObject:(id)object {
    return [self initWithObjects:&object count:1];
}
- (instancetype)initWithObjects:(id)first, ... {
    GATHER(first, objects, count);
    self = [self initWithObjects:objects count:count];
    free(objects);
    return self;
}
- (instancetype)initWithOrderedSet:(NSOrderedSet *)set {
    return [self initWithArray:[set array]];
}
- (instancetype)initWithArray:(NSArray *)array {
    NSUInteger count = [array count];
    id *objects = _NSRoom(count);
    [array getObjects:objects range:NSMakeRange(0, count)];
    self = [self initWithObjects:objects count:count];
    free(objects);
    return self;
}
- (instancetype)initWithSet:(NSSet *)set {
    return [self initWithArray:[set allObjects]];
}
@end

#pragma mark Changing

@implementation NSMutableOrderedSet
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    ABSTRACT;
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    ABSTRACT;
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    ABSTRACT;
}
- (instancetype)init {
    return [super init];
}
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    if ((self = [self initWithCapacity:count])) [self addObjects:objects count:count];
    return self;
}
@end

@implementation NSMutableOrderedSet (NSExtendedMutableOrderedSet)
- (void)addObject:(id)object {
    if (![self containsObject:object]) [self insertObject:object atIndex:[self count]];
}
- (void)addObjects:(const id[])objects count:(NSUInteger)count {
    for (NSUInteger index = 0; index < count; index++) [self addObject:objects[index]];
}
- (void)addObjectsFromArray:(NSArray *)array {
    for (id object in array) [self addObject:object];
}
- (void)exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)other {
    CHECK_INDEX(index, [self count]);
    CHECK_INDEX(other, [self count]);
    if (index == other) return;
    NSUInteger low = MIN(index, other), high = MAX(index, other);
    id one = [[self objectAtIndex:low] retain], two = [[self objectAtIndex:high] retain];
    [self removeObjectAtIndex:high];
    [self removeObjectAtIndex:low];
    [self insertObject:two atIndex:low];
    [self insertObject:one atIndex:high];
    [one release];
    [two release];
}
- (void)moveObjectsAtIndexes:(NSIndexSet *)indexes toIndex:(NSUInteger)index {
    NSArray *moved = [self objectsAtIndexes:indexes];
    [self removeObjectsAtIndexes:indexes];
    for (id object in moved) [self insertObject:object atIndex:index++];
}
- (void)setObject:(id)object atIndex:(NSUInteger)index {
    if (index == [self count])
        [self addObject:object];
    else
        [self replaceObjectAtIndex:index withObject:object];
}
- (void)setObject:(id)object atIndexedSubscript:(NSUInteger)index {
    [self setObject:object atIndex:index];
}
- (void)removeObjectsInRange:(NSRange)range {
    CHECK_RANGE(range, [self count]);
    while (range.length--) [self removeObjectAtIndex:range.location + range.length];
}
- (void)removeObjectsAtIndexes:(NSIndexSet *)indexes {
    [indexes enumerateRangesWithOptions:NSEnumerationReverse
                             usingBlock:^(NSRange range, BOOL *stop) { [self removeObjectsInRange:range]; }];
}
- (void)removeAllObjects {
    [self removeObjectsInRange:NSMakeRange(0, [self count])];
}
- (void)removeObject:(id)object {
    NSUInteger index = [self indexOfObject:object];
    if (index != NSNotFound) [self removeObjectAtIndex:index];
}
- (void)removeObjectsInArray:(NSArray *)array {
    for (id object in array) [self removeObject:object];
}
// What stays or goes, by another set of either kind.
static void keep(NSMutableOrderedSet *set, id other, BOOL common) {
    for (NSUInteger index = [set count]; index; index--)
        if ([other containsObject:[set objectAtIndex:index - 1]] != common) [set removeObjectAtIndex:index - 1];
}
- (void)intersectOrderedSet:(NSOrderedSet *)other {
    keep(self, other, YES);
}
- (void)intersectSet:(NSSet *)other {
    keep(self, other, YES);
}
- (void)minusOrderedSet:(NSOrderedSet *)other {
    keep(self, other == self ? [[other copy] autorelease] : other, NO);
}
- (void)minusSet:(NSSet *)other {
    keep(self, other, NO);
}
- (void)unionOrderedSet:(NSOrderedSet *)other {
    [self addObjectsFromArray:[other array]];
}
- (void)unionSet:(NSSet *)other {
    [self addObjectsFromArray:[other allObjects]];
}
- (void)sortUsingComparator:(NSComparator)comparator {
    [self sortWithOptions:0 usingComparator:comparator];
}
- (void)sortWithOptions:(NSSortOptions)options usingComparator:(NSComparator)comparator {
    NSArray *sorted = [self sortedArrayWithOptions:options usingComparator:comparator];
    [self removeAllObjects];
    [self addObjectsFromArray:sorted];
}
@end

@implementation NSMutableOrderedSet (NSMutableOrderedSetCreation)
+ (instancetype)orderedSetWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
@end

#pragma mark The classes that are made

@interface __NSOrderedSetM : NSMutableOrderedSet {
    NSMutableArray *list;
    NSMutableSet *known;
}
@end
@implementation __NSOrderedSetM
- (instancetype)init {
    if ((self = [super init])) {
        list = [[NSMutableArray alloc] init];
        known = [[NSMutableSet alloc] init];
    }
    return self;
}
- (void)dealloc {
    [list release];
    [known release];
    [super dealloc];
}
- (NSUInteger)count {
    return [list count];
}
- (id)objectAtIndex:(NSUInteger)index {
    return [list objectAtIndex:index];
}
- (NSUInteger)indexOfObject:(id)object {
    return [known containsObject:object] ? [list indexOfObject:object] : NSNotFound;
}
- (BOOL)containsObject:(id)object {
    return [known containsObject:object];
}
- (NSArray *)array {
    return [[list copy] autorelease];
}
- (NSSet *)set {
    return [[known copy] autorelease];
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    return [list countByEnumeratingWithState:state objects:buffer count:length];
}
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    CHECK(object, "the object is nil");
    if ([known containsObject:object]) return;
    [list insertObject:object atIndex:index];
    [known addObject:object];
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    [known removeObject:[list objectAtIndex:index]];
    [list removeObjectAtIndex:index];
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    CHECK(object, "the object is nil");
    id before = [list objectAtIndex:index];
    if (![before isEqual:object] && [known containsObject:object]) return;
    [known removeObject:before];
    [known addObject:object];
    [list replaceObjectAtIndex:index withObject:object];
}
@end

@interface __NSOrderedSetI : NSOrderedSet {
    NSMutableOrderedSet *kept;
}
@end
@implementation __NSOrderedSetI
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    if ((self = [super init])) kept = [[NSMutableOrderedSet alloc] initWithObjects:objects count:count];
    return self;
}
- (instancetype)init {
    return [self initWithObjects:NULL count:0];
}
- (void)dealloc {
    [kept release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSUInteger)count {
    return [kept count];
}
- (id)objectAtIndex:(NSUInteger)index {
    return [kept objectAtIndex:index];
}
- (NSUInteger)indexOfObject:(id)object {
    return [kept indexOfObject:object];
}
- (BOOL)containsObject:(id)object {
    return [kept containsObject:object];
}
- (NSArray *)array {
    return [kept array];
}
- (NSSet *)set {
    return [kept set];
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    return [kept countByEnumeratingWithState:state objects:buffer count:length];
}
@end

@implementation NSOrderedSet (NSCluster)
CLUSTER(NSOrderedSet, __NSOrderedSetI, NSMutableOrderedSet, __NSOrderedSetM)
@end
