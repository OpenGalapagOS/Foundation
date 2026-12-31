// SPDX-License-Identifier: Apache-2.0
// Values of an object by their names: through its messages, and else where it keeps them.
#import "keys.h"
#include <objc/message.h>

NSExceptionName const NSUndefinedKeyException = @"NSUnknownKeyException";
NSKeyValueOperator const NSAverageKeyValueOperator = @"avg";
NSKeyValueOperator const NSCountKeyValueOperator = @"count";
NSKeyValueOperator const NSDistinctUnionOfArraysKeyValueOperator = @"distinctUnionOfArrays";
NSKeyValueOperator const NSDistinctUnionOfObjectsKeyValueOperator = @"distinctUnionOfObjects";
NSKeyValueOperator const NSDistinctUnionOfSetsKeyValueOperator = @"distinctUnionOfSets";
NSKeyValueOperator const NSMaximumKeyValueOperator = @"max";
NSKeyValueOperator const NSMinimumKeyValueOperator = @"min";
NSKeyValueOperator const NSSumKeyValueOperator = @"sum";
NSKeyValueOperator const NSUnionOfArraysKeyValueOperator = @"unionOfArrays";
NSKeyValueOperator const NSUnionOfObjectsKeyValueOperator = @"unionOfObjects";
NSKeyValueOperator const NSUnionOfSetsKeyValueOperator = @"unionOfSets";

#pragma mark Names and kinds

SEL _NSKeyMessage(const char *format, NSString *key) {
    const char *name = [key UTF8String];
    char room[256], *text = room;
    size_t size = strlen(format) + 2 * strlen(name) + 1;
    if (size > sizeof(room)) text = malloc(size);
    char *to = text;
    for (const char *from = format; *from; from++) {
        if (*from != '%') {
            *to++ = *from;
            continue;
        }
        char *start = to;
        to = stpcpy(to, name);
        if (*++from == 'K' && *start >= 'a' && *start <= 'z') *start -= 'a' - 'A';
    }
    *to = 0;
    SEL message = sel_registerName(text);
    if (text != room) free(text);
    return message;
}

#define NUMBERS(KIND) \
    KIND('c', char, Char, charValue) \
    KIND('C', unsigned char, UnsignedChar, unsignedCharValue) \
    KIND('s', short, Short, shortValue) \
    KIND('S', unsigned short, UnsignedShort, unsignedShortValue) \
    KIND('i', int, Int, intValue) \
    KIND('I', unsigned, UnsignedInt, unsignedIntValue) \
    KIND('q', long long, LongLong, longLongValue) \
    KIND('Q', unsigned long long, UnsignedLongLong, unsignedLongLongValue) \
    KIND('f', float, Float, floatValue) \
    KIND('d', double, Double, doubleValue) \
    KIND('B', bool, Bool, boolValue)

id _NSBoxed(const char *type, const void *value) {
    switch (_NSKind(type)) {
#define KIND(letter, kind, Name, message) \
    case letter: return [NSNumber numberWith##Name:*(const kind *)value];
        NUMBERS(KIND)
#undef KIND
    case '@':
    case '#': return *(const id *)value;
    }
    return [NSValue valueWithBytes:value objCType:type];
}
BOOL _NSUnboxed(const char *type, id object, void *value) {
    switch (_NSKind(type)) {
#define KIND(letter, kind, Name, message) \
    case letter: *(kind *)value = [object message]; return YES;
        NUMBERS(KIND)
#undef KIND
    case '@':
    case '#': *(id *)value = object; return YES;
    }
    if (![object isKindOfClass:[NSValue class]]) return NO;
    NSUInteger size, its;
    NSGetSizeAndAlignment(type, &size, NULL);
    NSGetSizeAndAlignment([(NSValue *)object objCType], &its, NULL);
    if (size != its) return NO;
    [(NSValue *)object getValue:value];
    return YES;
}

// The result of a message without arguments, as an object.
static id asked(id object, SEL message, Method method) {
    char type[2] = {0};
    char *types = method_copyReturnType(method);
    id answer = nil;
    type[0] = _NSKind(types);
    switch (type[0]) {
#define KIND(letter, kind, Name, message_) \
    case letter: answer = [NSNumber numberWith##Name:((kind(*)(id, SEL))objc_msgSend)(object, message)]; break;
        NUMBERS(KIND)
#undef KIND
    case '@':
    case '#': answer = ((id(*)(id, SEL))objc_msgSend)(object, message); break;
    default: {
        NSInvocation *invocation =
            [NSInvocation invocationWithMethodSignature:[object methodSignatureForSelector:message]];
        [invocation setSelector:message];
        [invocation invokeWithTarget:object];
        void *value = calloc(1, [[invocation methodSignature] methodReturnLength] + 1);
        [invocation getReturnValue:value];
        answer = _NSBoxed(types, value);
        free(value);
    }
    }
    free(types);
    return answer;
}

// A method of the object with that many arguments of its own.
static Method found(id object, SEL message, unsigned arguments) {
    Method method = class_getInstanceMethod(object_getClass(object), message);
    return method && method_getNumberOfArguments(method) == 2 + arguments ? method : NULL;
}
static Ivar kept(id object, NSString *key) {
    if (![[object class] accessInstanceVariablesDirectly]) return NULL;
    static const char *const names[] = {"_%@", "_is%K", "%@", "is%K"};
    for (int one = 0; one < 4; one++) {
        Ivar place = class_getInstanceVariable(object_getClass(object), sel_getName(_NSKeyMessage(names[one], key)));
        if (place) return place;
    }
    return NULL;
}

#pragma mark Collections that an object only answers for

@interface __NSKeyValueArray : NSArray {
    id _object;
    SEL _count, _one, _several;
}
@end
@implementation __NSKeyValueArray
- (instancetype)initWithObject:(id)object key:(NSString *)key {
    if ((self = [super init])) {
        _object = [object retain];
        _count = _NSKeyMessage("countOf%K", key);
        _one = _NSKeyMessage("objectIn%KAtIndex:", key);
        _several = _NSKeyMessage("%@AtIndexes:", key);
    }
    return self;
}
- (void)dealloc {
    [_object release];
    [super dealloc];
}
- (NSUInteger)count {
    return ((NSUInteger(*)(id, SEL))objc_msgSend)(_object, _count);
}
- (id)objectAtIndex:(NSUInteger)index {
    if (found(_object, _one, 1)) return ((id(*)(id, SEL, NSUInteger))objc_msgSend)(_object, _one, index);
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndex:index];
    return [((id(*)(id, SEL, id))objc_msgSend)(_object, _several, indexes) objectAtIndex:0];
}
@end

@interface __NSKeyValueSet : NSSet {
    id _object;
    SEL _count, _member, _enumerator;
}
@end
@implementation __NSKeyValueSet
- (instancetype)initWithObject:(id)object key:(NSString *)key {
    if ((self = [super init])) {
        _object = [object retain];
        _count = _NSKeyMessage("countOf%K", key);
        _member = _NSKeyMessage("memberOf%K:", key);
        _enumerator = _NSKeyMessage("enumeratorOf%K", key);
    }
    return self;
}
- (void)dealloc {
    [_object release];
    [super dealloc];
}
- (NSUInteger)count {
    return ((NSUInteger(*)(id, SEL))objc_msgSend)(_object, _count);
}
- (id)member:(id)object {
    return ((id(*)(id, SEL, id))objc_msgSend)(_object, _member, object);
}
- (NSEnumerator *)objectEnumerator {
    return ((id(*)(id, SEL))objc_msgSend)(_object, _enumerator);
}
@end

#pragma mark Reading and setting

@implementation NSObject (NSKeyValueCoding)
+ (BOOL)accessInstanceVariablesDirectly {
    return YES;
}
- (id)valueForKey:(NSString *)key {
    CHECK(key, "there is no key");
    static const char *const names[] = {"get%K", "%@", "is%K", "_get%K", "_%@"};
    for (int one = 0; one < 5; one++) {
        SEL message = _NSKeyMessage(names[one], key);
        Method method = found(self, message, 0);
        if (method) return asked(self, message, method);
    }
    if (found(self, _NSKeyMessage("countOf%K", key), 0)) {
        if (found(self, _NSKeyMessage("objectIn%KAtIndex:", key), 1) ||
            found(self, _NSKeyMessage("%@AtIndexes:", key), 1))
            return [[[__NSKeyValueArray alloc] initWithObject:self key:key] autorelease];
        if (found(self, _NSKeyMessage("enumeratorOf%K", key), 0) && found(self, _NSKeyMessage("memberOf%K:", key), 1))
            return [[[__NSKeyValueSet alloc] initWithObject:self key:key] autorelease];
    }
    Ivar place = kept(self, key);
    if (!place) return [self valueForUndefinedKey:key];
    return _NSBoxed(ivar_getTypeEncoding(place), (const char *)self + ivar_getOffset(place));
}
- (void)setValue:(id)value forKey:(NSString *)key {
    CHECK(key, "there is no key");
    static const char *const names[] = {"set%K:", "_set%K:", "setIs%K:"};
    for (int one = 0; one < 3; one++) {
        SEL message = _NSKeyMessage(names[one], key);
        Method method = found(self, message, 1);
        if (!method) continue;
        char *type = method_copyArgumentType(method, 2);
        if (strchr("@#", _NSKind(type))) {
            free(type);
            ((void (*)(id, SEL, id))objc_msgSend)(self, message, value);
            return;
        }
        [self _set:value
            ofType:type
            forKey:key
              with:^(void *raw) {
                  NSInvocation *invocation =
                      [NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:message]];
                  [invocation setSelector:message];
                  [invocation setArgument:raw atIndex:2];
                  [invocation invokeWithTarget:self];
              }];
        free(type);
        return;
    }
    Ivar place = kept(self, key);
    if (!place) return [self setValue:value forUndefinedKey:key];
    const char *type = ivar_getTypeEncoding(place);
    void *at = (char *)self + ivar_getOffset(place);
    if (strchr("@#", _NSKind(type))) {
        _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{ object_setIvarWithStrongDefault(self, place, value); });
        return;
    }
    [self _set:value
        ofType:type
        forKey:key
          with:^(void *raw) {
              NSUInteger size;
              NSGetSizeAndAlignment(type, &size, NULL);
              _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{ memcpy(at, raw, size); });
          }];
}
// Takes a value that is no object out of the one it came in.
- (void)_set:(id)value ofType:(const char *)type forKey:(NSString *)key with:(void (^)(void *))block {
    if (!value) return [self setNilValueForKey:key];
    NSUInteger size;
    NSGetSizeAndAlignment(type, &size, NULL);
    void *raw = calloc(1, size + 1);
    BOOL fits = _NSUnboxed(type, value, raw);
    if (fits) block(raw);
    free(raw);
    CHECK(fits, "the value is not of the kind that the key has");
}

- (BOOL)validateValue:(id *)value forKey:(NSString *)key error:(NSError **)error {
    SEL message = _NSKeyMessage("validate%K:error:", key);
    if (!found(self, message, 2)) return YES;
    return ((BOOL(*)(id, SEL, id *, NSError **))objc_msgSend)(self, message, value, error);
}

static NSException *unknown(id object, SEL message, NSString *key) {
    NSString *reason =
        [NSString stringWithFormat:@"[%@ %s]: this class is not key value coding-compliant for the key %@.", object,
                                   sel_getName(message), key];
    NSDictionary *info = @{@"NSTargetObjectUserInfoKey" : object, @"NSUnknownUserInfoKey" : key};
    return [NSException exceptionWithName:NSUndefinedKeyException reason:reason userInfo:info];
}
- (id)valueForUndefinedKey:(NSString *)key {
    @throw unknown(self, _cmd, key);
}
- (void)setValue:(id)value forUndefinedKey:(NSString *)key {
    @throw unknown(self, _cmd, key);
}
- (void)setNilValueForKey:(NSString *)key {
    [NSException raise:NSInvalidArgumentException
                format:@"[%@ %s]: could not set nil as the value for the key %@.", self, sel_getName(_cmd), key];
}
- (NSDictionary *)dictionaryWithValuesForKeys:(NSArray *)keys {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        id value = [self valueForKey:key];
        [values setObject:value ? value : [NSNull null] forKey:key];
    }
    return values;
}
- (void)setValuesForKeysWithDictionary:(NSDictionary *)values {
    for (NSString *key in values) {
        id value = [values objectForKey:key];
        [self setValue:value == [NSNull null] ? nil : value forKey:key];
    }
}

#pragma mark Paths

// The first key of a path, and what is after its dot.
static NSString *split(NSString *path, NSString **rest) {
    NSUInteger dot = [path rangeOfString:@"." options:NSLiteralSearch].location;
    *rest = dot == NSNotFound ? nil : [path substringFromIndex:dot + 1];
    return dot == NSNotFound ? path : [path substringToIndex:dot];
}
- (id)valueForKeyPath:(NSString *)path {
    CHECK(path, "there is no key path");
    NSString *rest, *key = split(path, &rest);
    id value = [self valueForKey:key];
    return rest ? [value valueForKeyPath:rest] : value;
}
// The object that has the last key of a path.
static id last(id object, NSString *path, NSString **key) {
    NSString *rest;
    for (*key = split(path, &rest); rest; *key = split(rest, &rest)) object = [object valueForKey:*key];
    return object;
}
- (void)setValue:(id)value forKeyPath:(NSString *)path {
    NSString *key;
    [last(self, path, &key) setValue:value forKey:key];
}
- (BOOL)validateValue:(id *)value forKeyPath:(NSString *)path error:(NSError **)error {
    NSString *key;
    id object = last(self, path, &key);
    return !object || [object validateValue:value forKey:key error:error];
}
- (NSMutableArray *)mutableArrayValueForKeyPath:(NSString *)path {
    NSString *key;
    return [last(self, path, &key) mutableArrayValueForKey:key];
}
- (NSMutableOrderedSet *)mutableOrderedSetValueForKeyPath:(NSString *)path {
    NSString *key;
    return [last(self, path, &key) mutableOrderedSetValueForKey:key];
}
- (NSMutableSet *)mutableSetValueForKeyPath:(NSString *)path {
    NSString *key;
    return [last(self, path, &key) mutableSetValueForKey:key];
}
@end

#pragma mark Collections of an object that change where it keeps them

// Each change goes through a message of the object for it, or gives the object a whole new collection.
static void changed(id object, NSString *key, id collection) { [object setValue:collection forKey:key]; }
static BOOL sent(id object, const char *name, NSString *key, id value) {
    SEL message = _NSKeyMessage(name, key);
    if (!found(object, message, 1)) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(object, message, value);
    return YES;
}
static BOOL sentAt(id object, const char *name, NSString *key, NSUInteger index) {
    SEL message = _NSKeyMessage(name, key);
    if (!found(object, message, 1)) return NO;
    ((void (*)(id, SEL, NSUInteger))objc_msgSend)(object, message, index);
    return YES;
}

// The changes at an index that arrays and ordered sets have in common.
static void insert(id object, NSString *key, id one, NSUInteger index) {
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndex:index];
    SEL single = _NSKeyMessage("insertObject:in%KAtIndex:", key), several = _NSKeyMessage("insert%K:atIndexes:", key);
    _NSSay(object, key, NSKeyValueChangeInsertion, indexes, ^{
        if (found(object, single, 2)) {
            ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)(object, single, one, index);
        } else if (found(object, several, 2)) {
            ((void (*)(id, SEL, id, id))objc_msgSend)(object, several, @[ one ], indexes);
        } else {
            id copy = [[[object valueForKey:key] mutableCopy] autorelease];
            [copy insertObject:one atIndex:index];
            changed(object, key, copy);
        }
    });
}
static void discard(id object, NSString *key, NSUInteger index) {
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndex:index];
    _NSSay(object, key, NSKeyValueChangeRemoval, indexes, ^{
        if (sentAt(object, "removeObjectFrom%KAtIndex:", key, index) ||
            sent(object, "remove%KAtIndexes:", key, indexes))
            return;
        id copy = [[[object valueForKey:key] mutableCopy] autorelease];
        [copy removeObjectAtIndex:index];
        changed(object, key, copy);
    });
}
static void replace(id object, NSString *key, NSUInteger index, id one) {
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndex:index];
    SEL single = _NSKeyMessage("replaceObjectIn%KAtIndex:withObject:", key),
        several = _NSKeyMessage("replace%KAtIndexes:with%K:", key);
    BOOL by_one = found(object, single, 2) != NULL, by_several = found(object, several, 2) != NULL;
    if (!by_one && !by_several &&
        (found(object, _NSKeyMessage("insertObject:in%KAtIndex:", key), 2) ||
         found(object, _NSKeyMessage("insert%K:atIndexes:", key), 2))) {
        discard(object, key, index);
        insert(object, key, one, index);
        return;
    }
    _NSSay(object, key, NSKeyValueChangeReplacement, indexes, ^{
        if (by_one) {
            ((void (*)(id, SEL, NSUInteger, id))objc_msgSend)(object, single, index, one);
        } else if (by_several) {
            ((void (*)(id, SEL, id, id))objc_msgSend)(object, several, indexes, @[ one ]);
        } else {
            id copy = [[[object valueForKey:key] mutableCopy] autorelease];
            [copy replaceObjectAtIndex:index withObject:one];
            changed(object, key, copy);
        }
    });
}

#define OF_AN_OBJECT \
    -(instancetype)initWithObject : (id)object key : (NSString *)key { \
        if ((self = [super init])) { \
            _object = [object retain]; \
            _key = [key copy]; \
        } \
        return self; \
    } \
    -(void)dealloc { \
        [_object release]; \
        [_key release]; \
        [super dealloc]; \
    } \
    -(NSUInteger)count { \
        return [[_object valueForKey:_key] count]; \
    }

@interface __NSKeyValueMutableArray : NSMutableArray {
    id _object;
    NSString *_key;
}
@end
@implementation __NSKeyValueMutableArray
OF_AN_OBJECT
- (id)objectAtIndex:(NSUInteger)index {
    return [[_object valueForKey:_key] objectAtIndex:index];
}
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    CHECK(object, "there is no object");
    insert(_object, _key, object, index);
}
- (void)addObject:(id)object {
    [self insertObject:object atIndex:[self count]];
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, [self count]);
    discard(_object, _key, index);
}
- (void)removeLastObject {
    if ([self count]) discard(_object, _key, [self count] - 1);
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    CHECK(object, "there is no object");
    CHECK_INDEX(index, [self count]);
    replace(_object, _key, index, object);
}
@end

@interface __NSKeyValueMutableOrderedSet : NSMutableOrderedSet {
    id _object;
    NSString *_key;
}
@end
@implementation __NSKeyValueMutableOrderedSet
OF_AN_OBJECT
- (id)objectAtIndex:(NSUInteger)index {
    return [[_object valueForKey:_key] objectAtIndex:index];
}
- (NSUInteger)indexOfObject:(id)object {
    return [[_object valueForKey:_key] indexOfObject:object];
}
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    CHECK(object, "there is no object");
    if ([self indexOfObject:object] == NSNotFound) insert(_object, _key, object, index);
}
- (void)removeObjectAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, [self count]);
    discard(_object, _key, index);
}
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    CHECK(object, "there is no object");
    CHECK_INDEX(index, [self count]);
    replace(_object, _key, index, object);
}
@end

@interface __NSKeyValueMutableSet : NSMutableSet {
    id _object;
    NSString *_key;
}
@end
@implementation __NSKeyValueMutableSet
OF_AN_OBJECT
- (id)member:(id)object {
    return [[_object valueForKey:_key] member:object];
}
- (NSEnumerator *)objectEnumerator {
    return [[_object valueForKey:_key] objectEnumerator];
}
- (void)_change:(NSKeyValueSetMutationKind)kind
             by:(NSSet *)objects
            one:(const char *)one
        several:(const char *)several
             or:(void (^)(NSMutableSet *))change {
    _NSSaySet(_object, _key, kind, objects, ^{
        if (one && [objects count] == 1 && sent(_object, one, _key, [objects anyObject])) return;
        if (sent(_object, several, _key, objects)) return;
        if (one && found(_object, _NSKeyMessage(one, _key), 1)) {
            for (id object in objects) sent(_object, one, _key, object);
            return;
        }
        NSMutableSet *copy = [[[_object valueForKey:_key] mutableCopy] autorelease];
        if (!copy) copy = [NSMutableSet set];
        change(copy);
        changed(_object, _key, copy);
    });
}
- (void)unionSet:(NSSet *)set {
    [self _change:NSKeyValueUnionSetMutation
               by:set
              one:"add%KObject:"
          several:"add%K:"
               or:^(NSMutableSet *copy) { [copy unionSet:set]; }];
}
- (void)minusSet:(NSSet *)set {
    [self _change:NSKeyValueMinusSetMutation
               by:set
              one:"remove%KObject:"
          several:"remove%K:"
               or:^(NSMutableSet *copy) { [copy minusSet:set]; }];
}
- (void)intersectSet:(NSSet *)set {
    [self _change:NSKeyValueIntersectSetMutation
               by:set
              one:NULL
          several:"intersect%K:"
               or:^(NSMutableSet *copy) { [copy intersectSet:set]; }];
}
- (void)setSet:(NSSet *)set {
    [self _change:NSKeyValueSetSetMutation
               by:set
              one:NULL
          several:"set%K:"
               or:^(NSMutableSet *copy) { [copy setSet:set]; }];
}
- (void)addObject:(id)object {
    CHECK(object, "there is no object");
    [self unionSet:[NSSet setWithObject:object]];
}
- (void)removeObject:(id)object {
    CHECK(object, "there is no object");
    [self minusSet:[NSSet setWithObject:object]];
}
- (void)removeAllObjects {
    [self minusSet:[[[_object valueForKey:_key] copy] autorelease]];
}
@end

@implementation NSObject (NSKeyValueMutableCollections)
- (NSMutableArray *)mutableArrayValueForKey:(NSString *)key {
    return [[[__NSKeyValueMutableArray alloc] initWithObject:self key:key] autorelease];
}
- (NSMutableOrderedSet *)mutableOrderedSetValueForKey:(NSString *)key {
    return [[[__NSKeyValueMutableOrderedSet alloc] initWithObject:self key:key] autorelease];
}
- (NSMutableSet *)mutableSetValueForKey:(NSString *)key {
    return [[[__NSKeyValueMutableSet alloc] initWithObject:self key:key] autorelease];
}
@end

#pragma mark Collections, whose values are those of their objects

// What `@sum.price` and the like say of a collection.
static id reckoned(id collection, NSString *path) {
    NSString *rest, *name = split([path substringFromIndex:1], &rest);
    if ([name isEqualToString:NSCountKeyValueOperator]) return @([collection count]);
    if (!rest) return [collection valueForUndefinedKey:path];
    id values = [NSMutableArray array];
    for (id one in collection) {
        id value = [one valueForKeyPath:rest];
        if (value && value != [NSNull null]) [values addObject:value];
    }
    BOOL average = [name isEqualToString:NSAverageKeyValueOperator];
    if (average || [name isEqualToString:NSSumKeyValueOperator]) {
        double sum = 0;
        long long whole = 0;
        BOOL is_whole = YES;
        for (id value in values) {
            sum += [value doubleValue];
            is_whole = is_whole && [value isKindOfClass:[NSNumber class]] && !strchr("fdQ", *[value objCType]) &&
                       !__builtin_add_overflow(whole, [value longLongValue], &whole);
        }
        if (average) return @([values count] ? sum / [values count] : 0);
        return is_whole ? @(whole) : @(sum);
    }
    BOOL least = [name isEqualToString:NSMinimumKeyValueOperator];
    if (least || [name isEqualToString:NSMaximumKeyValueOperator]) {
        id best = nil;
        for (id value in values)
            if (!best || [value compare:best] == (least ? NSOrderedAscending : NSOrderedDescending)) best = value;
        return best;
    }
    BOOL distinct = [name hasPrefix:@"distinct"];
    if ([name hasSuffix:@"Arrays"] || [name hasSuffix:@"Sets"]) {
        // The values are collections of their own.
        NSMutableArray *all = [NSMutableArray array];
        for (id one in collection)
            for (id value in [one valueForKeyPath:rest]) [all addObject:value];
        values = all;
        if ([name hasSuffix:@"Sets"]) return [NSSet setWithArray:values];
    } else if (![name hasSuffix:@"nionOfObjects"]) {
        return [collection valueForUndefinedKey:path];
    }
    if (distinct) values = [[NSSet setWithArray:values] allObjects];
    return [collection isKindOfClass:[NSSet class]] ? (id)[NSSet setWithArray:values] : values;
}
#define EACH_SET \
    -(void)setValue : (id)value forKey : (NSString *)key { \
        for (id one in self) [one setValue:value forKey:key]; \
    } \
    -(id)valueForKeyPath : (NSString *)path { \
        return [path hasPrefix:@"@"] ? reckoned(self, path) : [super valueForKeyPath:path]; \
    }

@implementation NSArray (NSKeyValueCoding)
- (id)valueForKey:(NSString *)key {
    if ([key hasPrefix:@"@"]) return [super valueForKey:[key substringFromIndex:1]];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:[self count]];
    for (id one in self) {
        id value = [one valueForKey:key];
        [values addObject:value ? value : [NSNull null]];
    }
    return values;
}
EACH_SET
@end
@implementation NSSet (NSKeyValueCoding)
- (id)valueForKey:(NSString *)key {
    if ([key hasPrefix:@"@"]) return [super valueForKey:[key substringFromIndex:1]];
    NSMutableSet *values = [NSMutableSet set];
    for (id one in self) {
        id value = [one valueForKey:key];
        if (value) [values addObject:value];
    }
    return values;
}
EACH_SET
@end
@implementation NSOrderedSet (NSKeyValueCoding)
- (id)valueForKey:(NSString *)key {
    if ([key hasPrefix:@"@"]) return [super valueForKey:[key substringFromIndex:1]];
    NSMutableOrderedSet *values = [NSMutableOrderedSet orderedSet];
    for (id one in self) {
        id value = [one valueForKey:key];
        [values addObject:value ? value : [NSNull null]];
    }
    return values;
}
EACH_SET
@end
@implementation NSDictionary (NSKeyValueCoding)
- (id)valueForKey:(NSString *)key {
    return [key hasPrefix:@"@"] ? [super valueForKey:[key substringFromIndex:1]] : [self objectForKey:key];
}
@end
@implementation NSMutableDictionary (NSKeyValueCoding)
- (void)setValue:(id)value forKey:(NSString *)key {
    _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{
        if (value)
            [self setObject:value forKey:key];
        else
            [self removeObjectForKey:key];
    });
}
@end
@implementation NSNull (NSKeyValueCoding)
- (id)valueForKey:(NSString *)key {
    return nil;
}
@end
