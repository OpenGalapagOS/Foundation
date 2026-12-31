// SPDX-License-Identifier: Apache-2.0
// A dictionary that says for keys and values whose they are.
#import "pointers.h"

static Table *table_of(NSMapTable *map);

@implementation NSMapTable
- (instancetype)init {
    return [self initWithKeyOptions:0 valueOptions:0 capacity:0];
}
- (instancetype)initWithKeyOptions:(NSPointerFunctionsOptions)keys
                      valueOptions:(NSPointerFunctionsOptions)values
                          capacity:(NSUInteger)capacity {
    if ((self = [super init])) {
        struct pointers its = _NSPointersOf(values);
        _table = _NSTableMake(_NSPointersOf(keys), &its, capacity);
    }
    return self;
}
- (instancetype)initWithKeyPointerFunctions:(NSPointerFunctions *)keys
                      valuePointerFunctions:(NSPointerFunctions *)values
                                   capacity:(NSUInteger)capacity {
    CHECK(keys && values, "there are no functions");
    if ((self = [super init])) {
        struct pointers its = [values _pointers];
        _table = _NSTableMake([keys _pointers], &its, capacity);
    }
    return self;
}
- (void)dealloc {
    _NSTableFree(_table, self);
    [super dealloc];
}
static Table *table_of(NSMapTable *map) { return map->_table; }
+ (NSMapTable *)mapTableWithKeyOptions:(NSPointerFunctionsOptions)keys valueOptions:(NSPointerFunctionsOptions)values {
    return [[[self alloc] initWithKeyOptions:keys valueOptions:values capacity:0] autorelease];
}
+ (NSMapTable *)strongToStrongObjectsMapTable {
    return [self mapTableWithKeyOptions:0 valueOptions:0];
}
+ (NSMapTable *)weakToStrongObjectsMapTable {
    return [self mapTableWithKeyOptions:NSPointerFunctionsWeakMemory valueOptions:0];
}
+ (NSMapTable *)strongToWeakObjectsMapTable {
    return [self mapTableWithKeyOptions:0 valueOptions:NSPointerFunctionsWeakMemory];
}
+ (NSMapTable *)weakToWeakObjectsMapTable {
    return [self mapTableWithKeyOptions:NSPointerFunctionsWeakMemory valueOptions:NSPointerFunctionsWeakMemory];
}
- (id)copyWithZone:(NSZone *)zone {
    NSMapTable *copy = [[[self class] alloc] init];
    _NSTableFree(copy->_table, copy);
    copy->_table = _NSTableMake(_table->keys, &_table->values, _table->count);
    struct place place = {0};
    void *key, *value;
    while (_NSTableNext(_table, &place, &key, &value)) _NSTableSet(copy->_table, copy, key, value);
    return copy;
}

- (NSPointerFunctions *)keyPointerFunctions {
    return _NSFunctionsOf(&_table->keys);
}
- (NSPointerFunctions *)valuePointerFunctions {
    return _NSFunctionsOf(&_table->values);
}
- (NSUInteger)count {
    return _table->count;
}
- (id)objectForKey:(id)key {
    void *value = NULL;
    _NSTableFind(_table, self, key, NULL, &value);
    return value;
}
- (void)setObject:(id)object forKey:(id)key {
    CHECK(key || !_NSHoldsObjects(&_table->keys), "there is no key");
    _NSTableSet(_table, self, key, object);
}
- (void)removeObjectForKey:(id)key {
    _NSTableRemove(_table, self, key);
}
- (void)removeAllObjects {
    _NSTableClear(_table, self);
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    return _NSTableEnumerate(_table, state, buffer, length);
}
- (NSEnumerator *)keyEnumerator {
    return [_NSTableAll(_table, NO) objectEnumerator];
}
- (NSEnumerator *)objectEnumerator {
    return [_NSTableAll(_table, YES) objectEnumerator];
}
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    struct place place = {0};
    void *key, *value;
    while (_NSTableNext(_table, &place, &key, &value)) [all setObject:(id)value forKey:(id)key];
    return all;
}
- (NSUInteger)hash {
    return _table->count;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSMapTable class]] && NSCompareMapTables(self, object));
}
- (NSString *)description {
    NSMutableString *text = [NSMutableString stringWithString:@"NSMapTable {\n"];
    struct place place = {0};
    void *key, *value;
    for (int number = 0; _NSTableNext(_table, &place, &key, &value); number++)
        [text appendFormat:@"[%d] %@ -> %@\n", number, _NSDescribe(&_table->keys, self, key),
                           _NSDescribe(&_table->values, self, value)];
    [text appendString:@"}\n"];
    return text;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(_NSHoldsObjects(&_table->keys) && _NSHoldsObjects(&_table->values), "only objects can be written down");
    NSArray *keys = _NSTableAll(_table, NO);
    NSMutableArray *values = [NSMutableArray array];
    NSMutableArray *found = [NSMutableArray array];
    for (id key in keys) {
        id value = [self objectForKey:key];
        if (!value) continue;
        [found addObject:key];
        [values addObject:value];
    }
    [coder encodeInteger:(NSInteger)_table->keys.options forKey:@"$0"];
    [coder encodeInteger:(NSInteger)_table->values.options forKey:@"$1"];
    [coder _encodeArrayOfObjects:found forKey:@"NS.keys"];
    [coder _encodeArrayOfObjects:values forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSPointerFunctionsOptions options[2] = {(NSPointerFunctionsOptions)[coder decodeIntegerForKey:@"$0"],
                                            (NSPointerFunctionsOptions)[coder decodeIntegerForKey:@"$1"]};
    // The data may ask for objects that no one keeps, or for what is no object.
    for (int one = 0; one < 2; one++) {
        BOOL is_weak = (options[one] & 0xff) == NSPointerFunctionsWeakMemory || (options[one] & 0xff) == 1;
        options[one] = (is_weak ? NSPointerFunctionsWeakMemory : 0) |
                       (options[one] & (NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsCopyIn));
    }
    self = [self initWithKeyOptions:options[0] valueOptions:options[1] capacity:0];
    NSArray *keys = [coder _decodeArrayOfObjectsForKey:@"NS.keys"];
    NSArray *values = [coder _decodeArrayOfObjectsForKey:@"NS.objects"];
    if (!keys || [keys count] != [values count]) {
        [self release];
        return nil;
    }
    for (NSUInteger one = 0; one < [keys count]; one++)
        [self setObject:[values objectAtIndex:one] forKey:[keys objectAtIndex:one]];
    return self;
}
@end

#pragma mark For pointers of any kind

NSMapTable *NSCreateMapTableWithZone(NSMapTableKeyCallBacks keys, NSMapTableValueCallBacks values, NSUInteger capacity,
                                     NSZone *zone) {
    struct pointers key = _NSPointersOf(NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality);
    struct pointers value = key;
    static const char is_old;
    key.old = value.old = &is_old;
    key.old_hash = (void *)keys.hash;
    key.old_equal = (void *)keys.isEqual;
    key.old_retain = (void *)keys.retain;
    key.old_release = (void *)keys.release;
    key.old_describe = (void *)keys.describe;
    value.old_retain = (void *)values.retain;
    value.old_release = (void *)values.release;
    value.old_describe = (void *)values.describe;
    NSMapTable *map = [[NSMapTable alloc] initWithKeyOptions:0 valueOptions:0 capacity:capacity];
    table_of(map)->keys = key;
    table_of(map)->values = value;
    return map;
}
NSMapTable *NSCreateMapTable(NSMapTableKeyCallBacks keys, NSMapTableValueCallBacks values, NSUInteger capacity) {
    return NSCreateMapTableWithZone(keys, values, capacity, NULL);
}
void NSFreeMapTable(NSMapTable *map) { [map release]; }
void NSResetMapTable(NSMapTable *map) { _NSTableClear(table_of(map), map); }
NSMapTable *NSCopyMapTableWithZone(NSMapTable *map, NSZone *zone) { return [map copyWithZone:zone]; }
BOOL NSCompareMapTables(NSMapTable *one, NSMapTable *other) {
    if (table_of(one)->count != table_of(other)->count) return NO;
    struct place place = {0};
    void *key, *value, *its;
    while (_NSTableNext(table_of(one), &place, &key, &value)) {
        if (!_NSTableFind(table_of(other), other, key, NULL, &its)) return NO;
        if (its == value) continue;
        const struct pointers *values = &table_of(one)->values;
        if (values->old || !values->equal || !values->equal(value, its, values->size)) return NO;
    }
    return YES;
}
BOOL NSMapMember(NSMapTable *map, const void *key, void **original, void **value) {
    return _NSTableFind(table_of(map), map, key, original, value) != NULL;
}
void *NSMapGet(NSMapTable *map, const void *key) {
    void *value = NULL;
    if (map) _NSTableFind(table_of(map), map, key, NULL, &value);
    return value;
}
void NSMapInsert(NSMapTable *map, const void *key, const void *value) { _NSTableSet(table_of(map), map, key, value); }
void NSMapInsertKnownAbsent(NSMapTable *map, const void *key, const void *value) {
    if (NSMapMember(map, key, NULL, NULL))
        [NSException raise:NSInvalidArgumentException format:@"*** NSMapInsertKnownAbsent(): key %p is there already", key];
    NSMapInsert(map, key, value);
}
void *NSMapInsertIfAbsent(NSMapTable *map, const void *key, const void *value) {
    void *old;
    if (NSMapMember(map, key, NULL, &old)) return old;
    NSMapInsert(map, key, value);
    return NULL;
}
void NSMapRemove(NSMapTable *map, const void *key) { _NSTableRemove(table_of(map), map, key); }
NSMapEnumerator NSEnumerateMapTable(NSMapTable *map) { return (NSMapEnumerator){0, 0, table_of(map)}; }
BOOL NSNextMapEnumeratorPair(NSMapEnumerator *enumerator, void **key, void **value) {
    if (!enumerator->_bs) return NO;
    struct place place = {enumerator->_pi, (struct slot *)enumerator->_si};
    void *its_key, *its_value;
    if (!_NSTableNext(enumerator->_bs, &place, &its_key, &its_value)) return NO;
    enumerator->_pi = place.bucket;
    enumerator->_si = (NSUInteger)place.slot;
    if (key) *key = its_key;
    if (value) *value = its_value;
    return YES;
}
void NSEndMapTableEnumeration(NSMapEnumerator *enumerator) { enumerator->_bs = NULL; }
NSUInteger NSCountMapTable(NSMapTable *map) { return map ? table_of(map)->count : 0; }
NSString *NSStringFromMapTable(NSMapTable *map) { return [map description]; }
NSArray *NSAllMapTableKeys(NSMapTable *map) { return _NSTableAll(table_of(map), NO); }
NSArray *NSAllMapTableValues(NSMapTable *map) { return _NSTableAll(table_of(map), YES); }

static NSUInteger integer_hash(NSMapTable *map, const void *key) { return (NSUInteger)key; }
static NSUInteger pointer_hash(NSMapTable *map, const void *key) { return (NSUInteger)key >> 4; }
static NSUInteger object_hash(NSMapTable *map, const void *key) { return [(id)key hash]; }
static BOOL same_object(NSMapTable *map, const void *one, const void *other) { return [(id)one isEqual:(id)other]; }
static void keep(NSMapTable *map, const void *object) { [(id)object retain]; }
static void let(NSMapTable *map, void *object) { [(id)object release]; }
static void let_memory(NSMapTable *map, void *memory) { free(memory); }
static NSString *integer_text(NSMapTable *map, const void *key) { return [NSString stringWithFormat:@"%ld", (long)key]; }
static NSString *object_text(NSMapTable *map, const void *object) { return [(id)object description]; }

const NSMapTableKeyCallBacks NSIntegerMapKeyCallBacks = {integer_hash, NULL,         NULL,
                                                         NULL,         integer_text, NSNotAnIntegerMapKey};
const NSMapTableKeyCallBacks NSIntMapKeyCallBacks = {integer_hash, NULL, NULL, NULL, integer_text, NSNotAnIntMapKey};
const NSMapTableKeyCallBacks NSNonOwnedPointerMapKeyCallBacks = {pointer_hash, NULL, NULL, NULL, NULL, NULL};
const NSMapTableKeyCallBacks NSNonOwnedPointerOrNullMapKeyCallBacks = {pointer_hash, NULL, NULL,
                                                                       NULL,         NULL, NSNotAPointerMapKey};
const NSMapTableKeyCallBacks NSNonRetainedObjectMapKeyCallBacks = {object_hash, same_object, NULL,
                                                                   NULL,        object_text, NULL};
const NSMapTableKeyCallBacks NSObjectMapKeyCallBacks = {object_hash, same_object, keep, let, object_text, NULL};
const NSMapTableKeyCallBacks NSOwnedPointerMapKeyCallBacks = {pointer_hash, NULL, NULL, let_memory, NULL, NULL};
const NSMapTableValueCallBacks NSIntegerMapValueCallBacks = {NULL, NULL, integer_text};
const NSMapTableValueCallBacks NSIntMapValueCallBacks = {NULL, NULL, integer_text};
const NSMapTableValueCallBacks NSNonOwnedPointerMapValueCallBacks = {NULL, NULL, NULL};
const NSMapTableValueCallBacks NSObjectMapValueCallBacks = {keep, let, object_text};
const NSMapTableValueCallBacks NSNonRetainedObjectMapValueCallBacks = {NULL, NULL, object_text};
const NSMapTableValueCallBacks NSOwnedPointerMapValueCallBacks = {NULL, let_memory, NULL};
