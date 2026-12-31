// SPDX-License-Identifier: Apache-2.0
// Arrays, dictionaries and sets. The classes that programs know answer by the few messages that a subclass must
// write. The __NSCF classes are those of CoreFoundation's own collections, which can or can not change.
#include "classes.h"
#include <objc/runtime.h>

CF_PRIVATE Boolean __CFArrayCanChange(CFArrayRef value);
CF_EXPORT Boolean _CFDictionaryIsMutable(CFDictionaryRef dictionary);
CF_EXPORT Boolean _CFSetIsMutable(CFSetRef set);
CF_EXPORT unsigned long _CFArrayFastEnumeration(CFArrayRef, void *state, void *objects, unsigned long count);
CF_EXPORT unsigned long _CFDictionaryFastEnumeration(CFDictionaryRef, void *state, void *objects, unsigned long count);
CF_EXPORT unsigned long _CFSetFastEnumeration(CFSetRef, void *state, void *objects, unsigned long count);

#define ARRAY(object) ((CFArrayRef)(object))
#define DICTIONARY(object) ((CFDictionaryRef)(object))
#define SET(object) ((CFSetRef)(object))
#define RANGE(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)

// Room for the objects of a collection, on the way from one to another.
static id *room(NSUInteger count) { return malloc((count ? count : 1) * sizeof(id)); }

// Objects that a collection answers with, and that live as long as the pool.
static NSArray *listed(id *objects, NSUInteger count) {
    CFArrayRef list = CFArrayCreate(NULL, (const void **)objects, (CFIndex)count, &kCFTypeArrayCallBacks);
    free(objects);
    return [(id)list autorelease];
}

#pragma mark Enumerators

@implementation NSEnumerator
- (id)nextObject {
    ABSTRACT;
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    // One at a time: who stops early goes on with the next, and a walk through folders may be told to skip one.
    static unsigned long never;
    if (!count || !(objects[0] = [self nextObject])) return 0;
    state->state = 1;
    state->itemsPtr = objects;
    state->mutationsPtr = &never;
    return 1;
}
@end

@interface __NSListEnumerator : NSEnumerator {
    NSArray *list;
    NSUInteger next;
}
@end
@implementation __NSListEnumerator
+ (NSEnumerator *)over:(NSArray *)list {
    __NSListEnumerator *enumerator = [[self alloc] init];
    enumerator->list = [list retain];
    return [enumerator autorelease];
}
- (void)dealloc {
    [list release];
    [super dealloc];
}
- (id)nextObject {
    return next < [list count] ? [list objectAtIndex:next++] : nil;
}
@end

// A collection that does not know how to hand out its objects many at a time does so one after another.
static NSUInteger enumerate(NSFastEnumerationState *state, NSEnumerator * (^start)(void), id *objects,
                            NSUInteger count) {
    static unsigned long never;
    if (!state->state) {
        state->extra[0] = (unsigned long)start();
        state->state = 1;
        state->mutationsPtr = &never;
    }
    NSUInteger given = 0;
    while (given < count && (objects[given] = [(NSEnumerator *)state->extra[0] nextObject])) given++;
    state->itemsPtr = objects;
    return given;
}

#pragma mark Arrays

@implementation NSArray
+ (instancetype)arrayWithObjects:(const id[])objects count:(NSUInteger)count {
    for (NSUInteger index = 0; index < count; index++) CHECK(objects[index], "an object is nil");
    return [(id)CFArrayCreate(NULL, (const void **)objects, (CFIndex)count, &kCFTypeArrayCallBacks) autorelease];
}

- (NSUInteger)count {
    ABSTRACT;
}
- (id)objectAtIndex:(NSUInteger)index {
    ABSTRACT;
}

- (id)objectAtIndexedSubscript:(NSUInteger)index {
    return [self objectAtIndex:index];
}
- (id)firstObject {
    return [self count] ? [self objectAtIndex:0] : nil;
}
- (id)lastObject {
    return [self count] ? [self objectAtIndex:[self count] - 1] : nil;
}
- (void)getObjects:(id *)objects range:(NSRange)range {
    for (NSUInteger index = 0; index < range.length; index++)
        objects[index] = [self objectAtIndex:range.location + index];
}
- (NSUInteger)indexOfObject:(id)object {
    NSUInteger count = [self count];
    for (NSUInteger index = 0; object && index < count; index++)
        if ([object isEqual:[self objectAtIndex:index]]) return index;
    return NSNotFound;
}
- (BOOL)containsObject:(id)object {
    return [self indexOfObject:object] != NSNotFound;
}
- (NSEnumerator *)objectEnumerator {
    return [__NSListEnumerator over:self];
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return enumerate(state, ^{ return [self objectEnumerator]; }, objects, count);
}

- (CFTypeID)_cfTypeID {
    return CFArrayGetTypeID();
}
- (NSUInteger)hash {
    return [self count];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFArrayGetTypeID()) && [self isEqualToArray:object]);
}
- (BOOL)isEqualToArray:(NSArray *)array {
    NSUInteger count = [self count];
    if (!array || [array count] != count) return NO;
    for (NSUInteger index = 0; index < count; index++)
        if (![[self objectAtIndex:index] isEqual:[array objectAtIndex:index]]) return NO;
    return YES;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFArrayCreateCopy(NULL, ARRAY(self));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFArrayCreateMutableCopy(NULL, 0, ARRAY(self));
}
- (CFStringRef)_copyDescription {
    CFArrayRef copy = CFArrayCreateCopy(NULL, ARRAY(self));
    CFStringRef description = CFCopyDescription(copy);
    CFRelease(copy);
    return description;
}
- (NSString *)description {
    return [(id)[self _copyDescription] autorelease];
}
@end

@implementation NSMutableArray
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    ABSTRACT;
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    ABSTRACT;
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    ABSTRACT;
}

- (void)addObject:(id)object {
    [self insertObject:object atIndex:[self count]];
}
- (void)removeLastObject {
    [self removeObjectAtIndex:[self count] - 1];
}
- (void)removeAllObjects {
    while ([self count]) [self removeLastObject];
}
- (void)exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)other {
    id object = [[self objectAtIndex:index] retain];
    [self replaceObjectAtIndex:index withObject:[self objectAtIndex:other]];
    [self replaceObjectAtIndex:other withObject:object];
    [object release];
}
- (void)replaceObjectsInRange:(NSRange)range withObjects:(const id *)objects count:(NSUInteger)count {
    NSUInteger both = range.length < count ? range.length : count;
    for (NSUInteger index = 0; index < both; index++)
        [self replaceObjectAtIndex:range.location + index withObject:objects[index]];
    for (NSUInteger index = range.length; index > both; index--) [self removeObjectAtIndex:range.location + index - 1];
    for (NSUInteger index = both; index < count; index++)
        [self insertObject:objects[index] atIndex:range.location + index];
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
@end

@interface __NSCFArray : NSMutableArray
@end
#define CHANGING ((CFMutableArrayRef)self)
#define CHANGE CHECK(__CFArrayCanChange(ARRAY(self)), "the array can not change")
#define BELOW(index, limit) CHECK_RANGE((index) < (limit), "the index is beyond the end")
#define WITHIN(range) \
    CHECK_RANGE((range).location <= [self count] && (range).length <= [self count] - (range).location, \
                "the range is beyond the end")

@implementation __NSCFArray
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSUInteger)count {
    return (NSUInteger)CFArrayGetCount(ARRAY(self));
}
- (id)objectAtIndex:(NSUInteger)index {
    BELOW(index, [self count]);
    return (id)CFArrayGetValueAtIndex(ARRAY(self), (CFIndex)index);
}
- (void)getObjects:(id *)objects range:(NSRange)range {
    WITHIN(range);
    CFArrayGetValues(ARRAY(self), RANGE(range), (const void **)objects);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return _CFArrayFastEnumeration(ARRAY(self), state, objects, count);
}

- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    CHANGE;
    CHECK(object, "the object is nil");
    BELOW(index, [self count] + 1);
    CFArrayInsertValueAtIndex(CHANGING, (CFIndex)index, object);
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    CHANGE;
    BELOW(index, [self count]);
    CFArrayRemoveValueAtIndex(CHANGING, (CFIndex)index);
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    CHANGE;
    CHECK(object, "the object is nil");
    BELOW(index, [self count]);
    CFArraySetValueAtIndex(CHANGING, (CFIndex)index, object);
}
- (void)removeAllObjects {
    CHANGE;
    CFArrayRemoveAllValues(CHANGING);
}
- (void)exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)other {
    CHANGE;
    BELOW(index, [self count]);
    BELOW(other, [self count]);
    CFArrayExchangeValuesAtIndices(CHANGING, (CFIndex)index, (CFIndex)other);
}
- (void)replaceObjectsInRange:(NSRange)range withObjects:(const id *)objects count:(NSUInteger)count {
    CHANGE;
    WITHIN(range);
    CFArrayReplaceValues(CHANGING, RANGE(range), (const void **)objects, (CFIndex)count);
}
@end
#undef CHANGING
#undef CHANGE

#pragma mark Dictionaries

@implementation NSDictionary
+ (instancetype)dictionaryWithObjects:(const id[])objects forKeys:(const id[])keys count:(NSUInteger)count {
    CFMutableDictionaryRef made =
        CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    for (NSUInteger index = 0; index < count; index++) {
        CHECK(objects[index] && keys[index], "an object is nil");
        id key = [keys[index] copyWithZone:NULL];
        // Of two equal keys the first one counts.
        CFDictionaryAddValue(made, key, objects[index]);
        [key release];
    }
    NSDictionary *result = [(id)CFDictionaryCreateCopy(NULL, made) autorelease];
    CFRelease(made);
    return result;
}

- (NSUInteger)count {
    ABSTRACT;
}
- (id)objectForKey:(id)key {
    ABSTRACT;
}
- (NSEnumerator *)keyEnumerator {
    ABSTRACT;
}

- (id)objectForKeyedSubscript:(id)key {
    return [self objectForKey:key];
}
- (NSEnumerator *)objectEnumerator {
    return [[self allValues] objectEnumerator];
}
- (void)getObjects:(id *)objects andKeys:(id *)keys {
    NSEnumerator *enumerator = [self keyEnumerator];
    NSUInteger index = 0;
    for (id key; (key = [enumerator nextObject]); index++) {
        if (keys) keys[index] = key;
        if (objects) objects[index] = [self objectForKey:key];
    }
}
- (NSArray *)allKeys {
    id *keys = room([self count]);
    [self getObjects:NULL andKeys:keys];
    return listed(keys, [self count]);
}
- (NSArray *)allValues {
    id *objects = room([self count]);
    [self getObjects:objects andKeys:NULL];
    return listed(objects, [self count]);
}
- (void)enumerateKeysAndObjectsWithOptions:(NSUInteger)options
                                usingBlock:(void (^)(id key, id object, BOOL *stop))block {
    NSUInteger count = [self count];
    id *keys = room(count);
    [self getObjects:NULL andKeys:keys];
    BOOL stop = NO;
    for (NSUInteger index = 0; index < count && !stop; index++)
        block(keys[index], [self objectForKey:keys[index]], &stop);
    free(keys);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return enumerate(state, ^{ return [self keyEnumerator]; }, objects, count);
}

- (BOOL)containsKey:(id)key {
    return [self objectForKey:key] != nil;
}
- (NSUInteger)countForKey:(id)key {
    return [self objectForKey:key] ? 1 : 0;
}
- (BOOL)containsObject:(id)object {
    return [self countForObject:object] != 0;
}
- (NSUInteger)countForObject:(id)object {
    NSUInteger found = 0;
    NSEnumerator *enumerator = [self keyEnumerator];
    for (id key; (key = [enumerator nextObject]);) found += [[self objectForKey:key] isEqual:object] ? 1 : 0;
    return found;
}
- (Boolean)__getValue:(id *)value forKey:(id)key {
    id object = [self objectForKey:key];
    if (object && value) *value = object;
    return object != nil;
}
- (void)__apply:(void (*)(const void *, const void *, void *))function context:(void *)context {
    [self enumerateKeysAndObjectsWithOptions:0
                                  usingBlock:^(id key, id object, BOOL *stop) { function(key, object, context); }];
}

- (CFTypeID)_cfTypeID {
    return CFDictionaryGetTypeID();
}
- (NSUInteger)hash {
    return [self count];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFDictionaryGetTypeID()) && [self isEqualToDictionary:object]);
}
- (BOOL)isEqualToDictionary:(NSDictionary *)dictionary {
    if (!dictionary || [dictionary count] != [self count]) return NO;
    NSEnumerator *enumerator = [self keyEnumerator];
    for (id key; (key = [enumerator nextObject]);)
        if (![[self objectForKey:key] isEqual:[dictionary objectForKey:key]]) return NO;
    return YES;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    CFMutableDictionaryRef changing = (CFMutableDictionaryRef)[self mutableCopyWithZone:zone];
    CFDictionaryRef copy = CFDictionaryCreateCopy(NULL, changing);
    CFRelease(changing);
    return (id)copy;
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    CFMutableDictionaryRef copy =
        CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    NSEnumerator *enumerator = [self keyEnumerator];
    for (id key; (key = [enumerator nextObject]);) CFDictionarySetValue(copy, key, [self objectForKey:key]);
    return (id)copy;
}
- (CFStringRef)_copyDescription {
    id copy = [self copyWithZone:NULL];
    CFStringRef description = CFCopyDescription((CFTypeRef)copy);
    [copy release];
    return description;
}
- (NSString *)description {
    return [(id)[self _copyDescription] autorelease];
}
@end

@implementation NSMutableDictionary
- (void)setObject:(id)object forKey:(id)key {
    ABSTRACT;
}
- (void)removeObjectForKey:(id)key {
    ABSTRACT;
}

- (void)setObject:(id)object forKeyedSubscript:(id)key {
    if (object)
        [self setObject:object forKey:key];
    else
        [self removeObjectForKey:key];
}
- (void)removeAllObjects {
    NSUInteger count = [self count];
    id *keys = room(count);
    [self getObjects:NULL andKeys:keys];
    for (NSUInteger index = 0; index < count; index++) [self removeObjectForKey:keys[index]];
    free(keys);
}
- (void)replaceObject:(id)object forKey:(id)key {
    if ([self containsKey:key]) [self setObject:object forKey:key];
}
- (void)__addObject:(id)object forKey:(id)key {
    if (![self containsKey:key]) [self setObject:object forKey:key];
}
- (void)__setObject:(id)object forKey:(id)key {
    [self setObject:object forKey:key];
}
@end

@interface __NSCFDictionary : NSMutableDictionary
@end
#define CHANGING ((CFMutableDictionaryRef)self)
#define CHANGE CHECK(_CFDictionaryIsMutable(DICTIONARY(self)), "the dictionary can not change")

@implementation __NSCFDictionary
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSUInteger)count {
    return (NSUInteger)CFDictionaryGetCount(DICTIONARY(self));
}
- (id)objectForKey:(id)key {
    return key ? (id)CFDictionaryGetValue(DICTIONARY(self), key) : nil;
}
- (NSEnumerator *)keyEnumerator {
    return [[self allKeys] objectEnumerator];
}
- (void)getObjects:(id *)objects andKeys:(id *)keys {
    CFDictionaryGetKeysAndValues(DICTIONARY(self), (const void **)keys, (const void **)objects);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return _CFDictionaryFastEnumeration(DICTIONARY(self), state, objects, count);
}
- (BOOL)containsKey:(id)key {
    return CFDictionaryContainsKey(DICTIONARY(self), key);
}
- (Boolean)__getValue:(id *)value forKey:(id)key {
    return CFDictionaryGetValueIfPresent(DICTIONARY(self), key, (const void **)value);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFDictionaryCreateCopy(NULL, DICTIONARY(self));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFDictionaryCreateMutableCopy(NULL, 0, DICTIONARY(self));
}

- (void)setObject:(id)object forKey:(id)key {
    CHANGE;
    CHECK(object && key, "the object or the key is nil");
    id copy = [key copyWithZone:NULL];
    CFDictionarySetValue(CHANGING, copy, object);
    [copy release];
}
- (void)removeObjectForKey:(id)key {
    CHANGE;
    CFDictionaryRemoveValue(CHANGING, key);
}
- (void)removeAllObjects {
    CHANGE;
    CFDictionaryRemoveAllValues(CHANGING);
}
- (void)replaceObject:(id)object forKey:(id)key {
    CHANGE;
    CFDictionaryReplaceValue(CHANGING, key, object);
}
- (void)__addObject:(id)object forKey:(id)key {
    CHANGE;
    CFDictionaryAddValue(CHANGING, key, object);
}
- (void)__setObject:(id)object forKey:(id)key {
    CHANGE;
    CFDictionarySetValue(CHANGING, key, object);
}
@end
#undef CHANGING
#undef CHANGE

#pragma mark Sets

@implementation NSSet
- (NSUInteger)count {
    ABSTRACT;
}
- (id)member:(id)object {
    ABSTRACT;
}
- (NSEnumerator *)objectEnumerator {
    ABSTRACT;
}

- (BOOL)containsObject:(id)object {
    return [self member:object] != nil;
}
- (NSUInteger)countForObject:(id)object {
    return [self containsObject:object] ? 1 : 0;
}
- (void)getObjects:(id *)objects {
    NSEnumerator *enumerator = [self objectEnumerator];
    while ((*objects = [enumerator nextObject])) objects++;
}
- (NSArray *)allObjects {
    // One more, for the nil at the end.
    id *objects = room([self count] + 1);
    [self getObjects:objects];
    return listed(objects, [self count]);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return enumerate(state, ^{ return [self objectEnumerator]; }, objects, count);
}
- (Boolean)__getValue:(id *)value forObj:(id)object {
    id member = [self member:object];
    if (member && value) *value = member;
    return member != nil;
}
- (void)__applyValues:(void (*)(const void *, void *))function context:(void *)context {
    NSEnumerator *enumerator = [self objectEnumerator];
    for (id object; (object = [enumerator nextObject]);) function(object, context);
}

- (CFTypeID)_cfTypeID {
    return CFSetGetTypeID();
}
- (NSUInteger)hash {
    return [self count];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFSetGetTypeID()) && [self isEqualToSet:object]);
}
- (BOOL)isEqualToSet:(NSSet *)set {
    if (!set || [set count] != [self count]) return NO;
    NSEnumerator *enumerator = [self objectEnumerator];
    for (id object; (object = [enumerator nextObject]);)
        if (![set containsObject:object]) return NO;
    return YES;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    CFMutableSetRef changing = (CFMutableSetRef)[self mutableCopyWithZone:zone];
    CFSetRef copy = CFSetCreateCopy(NULL, changing);
    CFRelease(changing);
    return (id)copy;
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    CFMutableSetRef copy = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
    NSEnumerator *enumerator = [self objectEnumerator];
    for (id object; (object = [enumerator nextObject]);) CFSetAddValue(copy, object);
    return (id)copy;
}
- (CFStringRef)_copyDescription {
    id copy = [self copyWithZone:NULL];
    CFStringRef description = CFCopyDescription((CFTypeRef)copy);
    [copy release];
    return description;
}
- (NSString *)description {
    return [(id)[self _copyDescription] autorelease];
}
@end

@implementation NSMutableSet
- (void)addObject:(id)object {
    ABSTRACT;
}
- (void)removeObject:(id)object {
    ABSTRACT;
}

- (void)removeAllObjects {
    NSArray *objects = [self allObjects];
    for (NSUInteger index = 0; index < [objects count]; index++) [self removeObject:[objects objectAtIndex:index]];
}
- (void)replaceObject:(id)object {
    if ([self containsObject:object]) [self setObject:object];
}
- (void)setObject:(id)object {
    [self removeObject:object];
    [self addObject:object];
}
@end

@interface __NSCFSet : NSMutableSet
@end
#define CHANGING ((CFMutableSetRef)self)
#define CHANGE CHECK(_CFSetIsMutable(SET(self)), "the set can not change")

@implementation __NSCFSet
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSUInteger)count {
    return (NSUInteger)CFSetGetCount(SET(self));
}
- (id)member:(id)object {
    return object ? (id)CFSetGetValue(SET(self), object) : nil;
}
- (NSEnumerator *)objectEnumerator {
    return [[self allObjects] objectEnumerator];
}
- (void)getObjects:(id *)objects {
    CFSetGetValues(SET(self), (const void **)objects);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)objects
                                    count:(NSUInteger)count {
    return _CFSetFastEnumeration(SET(self), state, objects, count);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFSetCreateCopy(NULL, SET(self));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFSetCreateMutableCopy(NULL, 0, SET(self));
}

- (void)addObject:(id)object {
    CHANGE;
    CHECK(object, "the object is nil");
    CFSetAddValue(CHANGING, object);
}
- (void)removeObject:(id)object {
    CHANGE;
    CFSetRemoveValue(CHANGING, object);
}
- (void)removeAllObjects {
    CHANGE;
    CFSetRemoveAllValues(CHANGING);
}
- (void)replaceObject:(id)object {
    CHANGE;
    CFSetReplaceValue(CHANGING, object);
}
- (void)setObject:(id)object {
    CHANGE;
    CFSetSetValue(CHANGING, object);
}
@end
