// SPDX-License-Identifier: Apache-2.0
// The messages of dictionaries that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"
#include <objc/message.h>

@implementation NSDictionary (NSExtendedDictionary)
- (NSArray *)allKeysForObject:(id)object {
    NSMutableArray *keys = [NSMutableArray array];
    for (id key in self)
        if ([object isEqual:[self objectForKey:key]]) [keys addObject:key];
    return keys;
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
    NSArray *keys = [self allKeys];
    // In order, where all keys are strings.
    BOOL strings = YES;
    for (id key in keys) strings = strings && [key isKindOfClass:[NSString class]];
    if (strings) keys = [keys sortedArrayUsingSelector:@selector(compare:)];
    _NSIndent(text, level);
    [text appendString:@"{\n"];
    for (id key in keys) {
        id object = [self objectForKey:key];
        _NSIndent(text, level + 1);
        _NSWrite(text, key, locale, level + 1);
        [text appendString:@" = "];
        _NSWrite(text, object, locale, level + 1);
        [text appendString:@";\n"];
    }
    _NSIndent(text, level);
    [text appendString:@"}"];
    return text;
}
- (NSArray *)objectsForKeys:(NSArray *)keys notFoundMarker:(id)marker {
    NSMutableArray *objects = [NSMutableArray array];
    for (id key in keys) {
        id object = [self objectForKey:key];
        [objects addObject:object ? object : marker];
    }
    return objects;
}
- (void)getObjects:(id *)objects andKeys:(id *)keys count:(NSUInteger)count {
    NSUInteger index = 0;
    for (id key in self) {
        if (index == count) break;
        if (keys) keys[index] = key;
        if (objects) objects[index] = [self objectForKey:key];
        index++;
    }
}
- (NSArray *)keysSortedByValueWithOptions:(NSSortOptions)options usingComparator:(NSComparator)comparator {
    CHECK(comparator, "there is no comparator");
    return [[self allKeys] sortedArrayWithOptions:options
                                  usingComparator:^(id one, id other) {
                                      return comparator([self objectForKey:one], [self objectForKey:other]);
                                  }];
}
- (NSArray *)keysSortedByValueUsingComparator:(NSComparator)comparator {
    return [self keysSortedByValueWithOptions:0 usingComparator:comparator];
}
- (NSArray *)keysSortedByValueUsingSelector:(SEL)compare {
    return [self keysSortedByValueUsingComparator:^(id one, id other) {
        return ((NSComparisonResult(*)(id, SEL, id))objc_msgSend)(one, compare, other);
    }];
}
- (void)enumerateKeysAndObjectsUsingBlock:(void (^)(id, id, BOOL *))block {
    CHECK(block, "there is no block");
    [self enumerateKeysAndObjectsWithOptions:0 usingBlock:block];
}
- (NSSet *)keysOfEntriesWithOptions:(NSEnumerationOptions)options passingTest:(BOOL (^)(id, id, BOOL *))test {
    CHECK(test, "there is no test");
    NSMutableSet *keys = [NSMutableSet set];
    [self enumerateKeysAndObjectsWithOptions:options
                                  usingBlock:^(id key, id object, BOOL *stop) {
                                      if (test(key, object, stop)) [keys addObject:key];
                                  }];
    return keys;
}
- (NSSet *)keysOfEntriesPassingTest:(BOOL (^)(id, id, BOOL *))test {
    return [self keysOfEntriesWithOptions:0 passingTest:test];
}
@end

#pragma mark Making

@implementation NSDictionary (NSDictionaryCreation)
- (instancetype)initWithObjects:(const id[])objects forKeys:(const id[])keys count:(NSUInteger)count {
    ABSTRACT;
}

- (instancetype)initWithObjectsAndKeys:(id)first, ... {
    GATHER(first, both, count);
    CHECK(count % 2 == 0, "an object has no key");
    id *keys = _NSRoom(count / 2);
    for (NSUInteger index = 0; index < count / 2; index++) {
        keys[index] = both[2 * index + 1];
        both[index] = both[2 * index];
    }
    self = [self initWithObjects:both forKeys:keys count:count / 2];
    free(both);
    free(keys);
    return self;
}
- (instancetype)initWithDictionary:(NSDictionary *)dictionary {
    return [self initWithDictionary:dictionary copyItems:NO];
}
- (instancetype)initWithDictionary:(NSDictionary *)dictionary copyItems:(BOOL)copy {
    NSUInteger count = [dictionary count];
    id *objects = _NSRoom(count), *keys = _NSRoom(count);
    [dictionary getObjects:objects andKeys:keys];
    for (NSUInteger index = 0; copy && index < count; index++) objects[index] = [[objects[index] copy] autorelease];
    self = [self initWithObjects:objects forKeys:keys count:count];
    free(objects);
    free(keys);
    return self;
}
- (instancetype)initWithObjects:(NSArray *)objects forKeys:(NSArray *)keys {
    NSUInteger count = [objects count];
    CHECK(count == [keys count], "there are not as many objects as keys");
    id *each = _NSRoom(count), *its = _NSRoom(count);
    [objects getObjects:each range:NSMakeRange(0, count)];
    [keys getObjects:its range:NSMakeRange(0, count)];
    self = [self initWithObjects:each forKeys:its count:count];
    free(each);
    free(its);
    return self;
}
+ (instancetype)dictionary {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)dictionaryWithObject:(id)object forKey:(id)key {
    return [[[self alloc] initWithObjects:&object forKeys:&key count:1] autorelease];
}
+ (instancetype)dictionaryWithObjects:(const id[])objects forKeys:(const id[])keys count:(NSUInteger)count {
    return [[[self alloc] initWithObjects:objects forKeys:keys count:count] autorelease];
}
+ (instancetype)dictionaryWithObjectsAndKeys:(id)first, ... {
    GATHER(first, both, count);
    CHECK(count % 2 == 0, "an object has no key");
    id *keys = _NSRoom(count / 2);
    for (NSUInteger index = 0; index < count / 2; index++) {
        keys[index] = both[2 * index + 1];
        both[index] = both[2 * index];
    }
    id made = [[[self alloc] initWithObjects:both forKeys:keys count:count / 2] autorelease];
    free(both);
    free(keys);
    return made;
}
+ (instancetype)dictionaryWithDictionary:(NSDictionary *)dictionary {
    return [[[self alloc] initWithDictionary:dictionary] autorelease];
}
+ (instancetype)dictionaryWithObjects:(NSArray *)objects forKeys:(NSArray *)keys {
    return [[[self alloc] initWithObjects:objects forKeys:keys] autorelease];
}
@end

// Those that are made here are of classes of their own, so that one can be told from the other: a dictionary of
// CoreFoundation's is of one class whether it can change or not.
#define KEPT_DICTIONARY \
    -(void)dealloc { \
        if (kept) CFRelease(kept); \
        [super dealloc]; \
    } \
    -(NSUInteger)count { \
        return (NSUInteger)CFDictionaryGetCount(kept); \
    } \
    -(id)objectForKey : (id)key { \
        return key ? (id)CFDictionaryGetValue(kept, key) : nil; \
    } \
    -(NSEnumerator *)keyEnumerator { \
        return [(id)kept keyEnumerator]; \
    } \
    -(void)getObjects : (id *)objects andKeys : (id *)keys { \
        CFDictionaryGetKeysAndValues(kept, (const void **)keys, (const void **)objects); \
    } \
    -(NSUInteger)countByEnumeratingWithState : (NSFastEnumerationState *)state objects : (id *)buffer count \
        : (NSUInteger)length { \
        return [(id)kept countByEnumeratingWithState:state objects:buffer count:length]; \
    }

@interface __NSDictionaryI : NSDictionary {
    CFDictionaryRef kept;
}
@end
@implementation __NSDictionaryI
KEPT_DICTIONARY
- (instancetype)initWithObjects:(const id[])objects forKeys:(const id[])keys count:(NSUInteger)count {
    CFMutableDictionaryRef made =
        CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    kept = made;
    for (NSUInteger index = 0; index < count; index++) {
        CHECK(objects[index] && keys[index], "an object or a key is nil");
        id key = [keys[index] copyWithZone:NULL];
        // Of two equal keys the first one counts.
        CFDictionaryAddValue(made, key, objects[index]);
        [key release];
    }
    return self;
}
- (instancetype)init {
    return [self initWithObjects:NULL forKeys:NULL count:0];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
@end

@interface __NSDictionaryM : NSMutableDictionary {
    CFMutableDictionaryRef kept;
}
@end
@implementation __NSDictionaryM
KEPT_DICTIONARY
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    kept = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    return self;
}
- (instancetype)init {
    return [self initWithCapacity:0];
}
- (void)setObject:(id)object forKey:(id)key {
    CHECK(object && key, "the object or the key is nil");
    id copy = [key copyWithZone:NULL];
    CFDictionarySetValue(kept, copy, object);
    [copy release];
}
- (void)removeObjectForKey:(id)key {
    CHECK(key, "the key is nil");
    CFDictionaryRemoveValue(kept, key);
}
- (void)removeAllObjects {
    CFDictionaryRemoveAllValues(kept);
}
@end

@implementation NSDictionary (NSCluster)
CLUSTER(NSDictionary, __NSDictionaryI, NSMutableDictionary, __NSDictionaryM)
- (id)copyWithZone:(NSZone *)zone {
    return [[NSDictionary alloc] initWithDictionary:self];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[NSMutableDictionary alloc] initWithDictionary:self];
}
@end

#pragma mark Dictionaries that change

@implementation NSMutableDictionary (NSExtendedMutableDictionary)
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
- (instancetype)initWithObjects:(const id[])objects forKeys:(const id[])keys count:(NSUInteger)count {
    if ((self = [self initWithCapacity:count]))
        for (NSUInteger index = 0; index < count; index++) [self setObject:objects[index] forKey:keys[index]];
    return self;
}
- (void)addEntriesFromDictionary:(NSDictionary *)dictionary {
    for (id key in dictionary) [self setObject:[dictionary objectForKey:key] forKey:key];
}
- (void)removeObjectsForKeys:(NSArray *)keys {
    for (id key in keys) [self removeObjectForKey:key];
}
- (void)setDictionary:(NSDictionary *)dictionary {
    if (dictionary == self) return;
    [self removeAllObjects];
    [self addEntriesFromDictionary:dictionary];
}
+ (instancetype)dictionaryWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
@end
