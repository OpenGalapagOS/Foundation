// SPDX-License-Identifier: Apache-2.0
// The messages of sets that CoreFoundation does not send, and the set that counts. CoreFoundation has the classes.
#import "coder.h"

extern Boolean CFDictionaryGetKeyIfPresent(CFDictionaryRef dictionary, const void *key, const void **its);

@implementation NSSet (NSExtendedSet)
- (id)anyObject {
    return [[self objectEnumerator] nextObject];
}
- (CFStringRef)_copyDescription {
    return (CFStringRef)[[self description] retain];
}
- (NSString *)description {
    return [self descriptionWithLocale:nil];
}
- (NSString *)descriptionWithLocale:(id)locale {
    return [NSString stringWithFormat:@"{%@}", [[self allObjects] descriptionWithLocale:locale]];
}
- (BOOL)intersectsSet:(NSSet *)set {
    for (id object in self)
        if ([set containsObject:object]) return YES;
    return NO;
}
- (BOOL)isSubsetOfSet:(NSSet *)set {
    for (id object in self)
        if (![set containsObject:object]) return NO;
    return YES;
}
- (void)makeObjectsPerformSelector:(SEL)selector {
    [[self allObjects] makeObjectsPerformSelector:selector];
}
- (void)makeObjectsPerformSelector:(SEL)selector withObject:(id)argument {
    [[self allObjects] makeObjectsPerformSelector:selector withObject:argument];
}
- (NSSet *)setByAddingObject:(id)object {
    NSMutableSet *set = [NSMutableSet setWithSet:self];
    [set addObject:object];
    return [NSSet setWithSet:set];
}
- (NSSet *)setByAddingObjectsFromSet:(NSSet *)other {
    NSMutableSet *set = [NSMutableSet setWithSet:self];
    [set unionSet:other];
    return [NSSet setWithSet:set];
}
- (NSSet *)setByAddingObjectsFromArray:(NSArray *)array {
    NSMutableSet *set = [NSMutableSet setWithSet:self];
    [set addObjectsFromArray:array];
    return [NSSet setWithSet:set];
}
- (void)enumerateObjectsUsingBlock:(void (^)(id, BOOL *))block {
    [self enumerateObjectsWithOptions:0 usingBlock:block];
}
- (void)enumerateObjectsWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(id, BOOL *))block {
    CHECK(block, "there is no block");
    BOOL stop = NO;
    for (id object in self) {
        block(object, &stop);
        if (stop) break;
    }
}
- (NSSet *)objectsPassingTest:(BOOL (^)(id, BOOL *))test {
    return [self objectsWithOptions:0 passingTest:test];
}
- (NSSet *)objectsWithOptions:(NSEnumerationOptions)options passingTest:(BOOL (^)(id, BOOL *))test {
    CHECK(test, "there is no test");
    NSMutableSet *found = [NSMutableSet set];
    [self enumerateObjectsWithOptions:options
                           usingBlock:^(id object, BOOL *stop) {
                               if (test(object, stop)) [found addObject:object];
                           }];
    return found;
}
@end

#pragma mark Making

@implementation NSSet (NSSetCreation)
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
- (instancetype)initWithSet:(NSSet *)set copyItems:(BOOL)copy {
    if (!copy) return [self initWithSet:set];
    return [self initWithArray:[[[NSArray alloc] initWithArray:[set allObjects] copyItems:YES] autorelease]];
}
+ (instancetype)set {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)setWithObject:(id)object {
    return [[[self alloc] initWithObjects:&object count:1] autorelease];
}
+ (instancetype)setWithObjects:(const id[])objects count:(NSUInteger)count {
    return [[[self alloc] initWithObjects:objects count:count] autorelease];
}
+ (instancetype)setWithObjects:(id)first, ... {
    GATHER(first, objects, count);
    id made = [[[self alloc] initWithObjects:objects count:count] autorelease];
    free(objects);
    return made;
}
+ (instancetype)setWithSet:(NSSet *)set {
    return [[[self alloc] initWithSet:set] autorelease];
}
+ (instancetype)setWithArray:(NSArray *)array {
    return [[[self alloc] initWithArray:array] autorelease];
}
@end

// Those that are made here are of classes of their own, so that one can be told from the other: a set of
// CoreFoundation's is of one class whether it can change or not.
#define KEPT_SET \
    -(void)dealloc { \
        if (kept) CFRelease(kept); \
        [super dealloc]; \
    } \
    -(NSUInteger)count { \
        return (NSUInteger)CFSetGetCount(kept); \
    } \
    -(id)member : (id)object { \
        return object ? (id)CFSetGetValue(kept, object) : nil; \
    } \
    -(NSEnumerator *)objectEnumerator { \
        return [(id)kept objectEnumerator]; \
    } \
    -(NSUInteger)countByEnumeratingWithState : (NSFastEnumerationState *)state objects : (id *)buffer count \
        : (NSUInteger)length { \
        return [(id)kept countByEnumeratingWithState:state objects:buffer count:length]; \
    }

@interface __NSSetI : NSSet {
    CFSetRef kept;
}
@end
@implementation __NSSetI
KEPT_SET
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    for (NSUInteger index = 0; index < count; index++) CHECK(objects[index], "an object is nil");
    kept = CFSetCreate(NULL, (const void **)objects, (CFIndex)count, &kCFTypeSetCallBacks);
    return self;
}
- (instancetype)init {
    return [self initWithObjects:NULL count:0];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
@end

@interface __NSSetM : NSMutableSet {
    CFMutableSetRef kept;
}
@end
@implementation __NSSetM
KEPT_SET
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    kept = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
    return self;
}
- (instancetype)init {
    return [self initWithCapacity:0];
}
- (void)addObject:(id)object {
    CHECK(object, "the object is nil");
    CFSetAddValue(kept, object);
}
- (void)removeObject:(id)object {
    if (object) CFSetRemoveValue(kept, object);
}
- (void)removeAllObjects {
    CFSetRemoveAllValues(kept);
}
@end

@implementation NSSet (NSCluster)
CLUSTER(NSSet, __NSSetI, NSMutableSet, __NSSetM)
- (id)copyWithZone:(NSZone *)zone {
    return [[NSSet alloc] initWithSet:self];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[NSMutableSet alloc] initWithSet:self];
}
@end

#pragma mark Sets that change

@implementation NSMutableSet (NSExtendedMutableSet)
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
- (instancetype)initWithObjects:(const id[])objects count:(NSUInteger)count {
    if ((self = [self initWithCapacity:count]))
        for (NSUInteger index = 0; index < count; index++) [self addObject:objects[index]];
    return self;
}
- (void)addObjectsFromArray:(NSArray *)array {
    for (id object in array) [self addObject:object];
}
- (void)intersectSet:(NSSet *)set {
    for (id object in [self allObjects])
        if (![set containsObject:object]) [self removeObject:object];
}
- (void)minusSet:(NSSet *)set {
    for (id object in [set allObjects]) [self removeObject:object];
}
- (void)unionSet:(NSSet *)set {
    for (id object in [set allObjects]) [self addObject:object];
}
- (void)setSet:(NSSet *)set {
    if (set == self) return;
    [self removeAllObjects];
    [self unionSet:set];
}
+ (instancetype)setWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
@end

// Each object once, with how many times it was put in.
#define TABLE ((CFMutableDictionaryRef)_table)
@implementation NSCountedSet
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    if ((self = [super init])) _table = (id)CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, NULL);
    return self;
}
- (instancetype)init {
    return [self initWithCapacity:0];
}
- (instancetype)initWithArray:(NSArray *)array {
    if ((self = [self initWithCapacity:0])) [self addObjectsFromArray:array];
    return self;
}
- (instancetype)initWithSet:(NSSet *)set {
    if ((self = [self initWithCapacity:0]))
        for (id object in set)
            for (NSUInteger times =
                     [set isKindOfClass:[NSCountedSet class]] ? [(NSCountedSet *)set countForObject:object] : 1;
                 times; times--)
                [self addObject:object];
    return self;
}
- (void)dealloc {
    [_table release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] initWithSet:self];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[[self class] alloc] initWithSet:self];
}
- (NSUInteger)count {
    return (NSUInteger)CFDictionaryGetCount(TABLE);
}
- (id)member:(id)object {
    const void *mine = NULL;
    return object && CFDictionaryGetKeyIfPresent(TABLE, object, &mine) ? (id)mine : nil;
}
- (NSUInteger)countForObject:(id)object {
    return object ? (NSUInteger)CFDictionaryGetValue(TABLE, object) : 0;
}
- (NSEnumerator *)objectEnumerator {
    return [[_table allKeys] objectEnumerator];
}
- (void)addObject:(id)object {
    CHECK(object, "the object is nil");
    CFDictionarySetValue(TABLE, object, (const void *)([self countForObject:object] + 1));
}
- (void)removeObject:(id)object {
    NSUInteger times = [self countForObject:object];
    if (times > 1)
        CFDictionarySetValue(TABLE, object, (const void *)(times - 1));
    else if (times)
        CFDictionaryRemoveValue(TABLE, object);
}
- (void)removeAllObjects {
    CFDictionaryRemoveAllValues(TABLE);
}
- (NSString *)descriptionWithLocale:(id)locale {
    NSMutableString *text = [NSMutableString stringWithString:@"("];
    NSUInteger index = 0;
    for (id object in self)
        [text appendFormat:@"%@%@ [%lu]", index++ ? @", " : @"", object, [self countForObject:object]];
    [text appendString:@")"];
    return text;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    NSArray *objects = [self allObjects];
    NSUInteger number = 0;
    for (id one in objects) {
        [coder encodeObject:one forKey:[NSString stringWithFormat:@"NS.object%lu", number]];
        [coder encodeInt64:(int64_t)[self countForObject:one]
                    forKey:[NSString stringWithFormat:@"NS.count%lu", number++]];
    }
    [coder encodeInt64:(int64_t)[objects count] forKey:@"NS.count"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [self initWithCapacity:0];
    NSUInteger count = (NSUInteger)[coder decodeInt64ForKey:@"NS.count"];
    for (NSUInteger one = 0; one < count; one++) {
        id object = [coder decodeObjectOfClasses:[coder allowedClasses]
                                          forKey:[NSString stringWithFormat:@"NS.object%lu", one]];
        NSUInteger times = (NSUInteger)[coder decodeInt64ForKey:[NSString stringWithFormat:@"NS.count%lu", one]];
        if (!object) {
            [self release];
            return nil;
        }
        // Any number may be in the data, and one that is too large is not worth counting to.
        if (times) CFDictionarySetValue(TABLE, object, (const void *)times);
    }
    return self;
}
@end
