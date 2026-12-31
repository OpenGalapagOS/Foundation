// SPDX-License-Identifier: Apache-2.0
// A set that says whose the objects in it are.
#import "pointers.h"

@implementation NSHashTable
- (instancetype)init {
    return [self initWithOptions:0 capacity:0];
}
- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options capacity:(NSUInteger)capacity {
    if ((self = [super init])) _table = _NSTableMake(_NSPointersOf(options), NULL, capacity);
    return self;
}
- (instancetype)initWithPointerFunctions:(NSPointerFunctions *)functions capacity:(NSUInteger)capacity {
    CHECK(functions, "there are no functions");
    if ((self = [super init])) _table = _NSTableMake([functions _pointers], NULL, capacity);
    return self;
}
- (void)dealloc {
    _NSTableFree(_table, self);
    [super dealloc];
}
static Table *table_of(NSHashTable *table) { return table->_table; }
+ (NSHashTable *)hashTableWithOptions:(NSPointerFunctionsOptions)options {
    return [[[self alloc] initWithOptions:options capacity:0] autorelease];
}
+ (NSHashTable *)weakObjectsHashTable {
    return [self hashTableWithOptions:NSPointerFunctionsWeakMemory];
}
- (id)copyWithZone:(NSZone *)zone {
    NSHashTable *copy = [[[self class] alloc] init];
    _NSTableFree(copy->_table, copy);
    copy->_table = _NSTableMake(_table->keys, NULL, _table->count);
    [copy unionHashTable:self];
    return copy;
}

- (NSPointerFunctions *)pointerFunctions {
    return _NSFunctionsOf(&_table->keys);
}
- (NSUInteger)count {
    return _table->count;
}
- (id)member:(id)object {
    void *mine = NULL;
    _NSTableFind(_table, self, object, &mine, NULL);
    return mine;
}
- (BOOL)containsObject:(id)object {
    return _NSTableFind(_table, self, object, NULL, NULL) != NULL;
}
- (void)addObject:(id)object {
    CHECK(object || !_NSHoldsObjects(&_table->keys), "there is no object");
    _NSTableSet(_table, self, object, NULL);
}
- (void)removeObject:(id)object {
    _NSTableRemove(_table, self, object);
}
- (void)removeAllObjects {
    _NSTableClear(_table, self);
}
- (NSArray *)allObjects {
    return _NSTableAll(_table, NO);
}
- (id)anyObject {
    struct place place = {0};
    void *item;
    return _NSTableNext(_table, &place, &item, NULL) ? (id)item : nil;
}
- (NSEnumerator *)objectEnumerator {
    return [[self allObjects] objectEnumerator];
}
- (NSSet *)setRepresentation {
    return [NSSet setWithArray:[self allObjects]];
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    return _NSTableEnumerate(_table, state, buffer, length);
}

#define EACH(item, of) \
    struct place place = {0}; \
    void *item; \
    while (_NSTableNext(table_of(of), &place, &item, NULL))
- (BOOL)intersectsHashTable:(NSHashTable *)other {
    EACH(item, self) if ([other containsObject:item]) return YES;
    return NO;
}
- (BOOL)isSubsetOfHashTable:(NSHashTable *)other {
    EACH(item, self) if (![other containsObject:item]) return NO;
    return YES;
}
- (BOOL)isEqualToHashTable:(NSHashTable *)other {
    return other && [self isSubsetOfHashTable:other] && [other isSubsetOfHashTable:self];
}
- (void)unionHashTable:(NSHashTable *)other {
    if (other == self) return;
    EACH(item, other) _NSTableSet(_table, self, item, NULL);
}
// Another table keeps what goes, so that nothing is taken away from under the feet.
- (void)_removeThose:(BOOL)inside of:(NSHashTable *)other {
    NSUInteger count = 0;
    void **gone = malloc((_table->count + 1) * sizeof(void *));
    EACH(item, self) if ([other containsObject:item] == inside) gone[count++] = item;
    while (count) _NSTableRemove(_table, self, gone[--count]);
    free(gone);
}
- (void)intersectHashTable:(NSHashTable *)other {
    [self _removeThose:NO of:other];
}
- (void)minusHashTable:(NSHashTable *)other {
    [self _removeThose:YES of:other];
}
- (NSUInteger)hash {
    return _table->count;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSHashTable class]] && [self isEqualToHashTable:object]);
}
- (NSString *)description {
    NSMutableString *text = [NSMutableString stringWithString:@"NSHashTable {\n"];
    int number = 0;
    EACH(item, self) [text appendFormat:@"[%d] %@\n", number++, _NSDescribe(&_table->keys, self, item)];
    [text appendString:@"}\n"];
    return text;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(_NSHoldsObjects(&_table->keys), "only objects can be written down");
    [coder encodeInteger:(NSInteger)_table->keys.options forKey:@"$0"];
    [coder _encodeArrayOfObjects:[self allObjects] forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSUInteger options = (NSUInteger)[coder decodeIntegerForKey:@"$0"];
    BOOL is_weak = (options & 0xff) == NSPointerFunctionsWeakMemory || (options & 0xff) == 1;
    options &= NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsCopyIn;
    self = [self initWithOptions:options | (is_weak ? NSPointerFunctionsWeakMemory : 0) capacity:0];
    for (id one in [coder _decodeArrayOfObjectsForKey:@"NS.objects"]) [self addObject:one];
    return self;
}
@end

#pragma mark For pointers of any kind

NSHashTable *NSCreateHashTableWithZone(NSHashTableCallBacks items, NSUInteger capacity, NSZone *zone) {
    struct pointers its = _NSPointersOf(NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality);
    static const char is_old;
    its.old = &is_old;
    its.old_hash = (void *)items.hash;
    its.old_equal = (void *)items.isEqual;
    its.old_retain = (void *)items.retain;
    its.old_release = (void *)items.release;
    its.old_describe = (void *)items.describe;
    NSHashTable *table = [[NSHashTable alloc] initWithOptions:0 capacity:capacity];
    table_of(table)->keys = its;
    return table;
}
NSHashTable *NSCreateHashTable(NSHashTableCallBacks items, NSUInteger capacity) {
    return NSCreateHashTableWithZone(items, capacity, NULL);
}
void NSFreeHashTable(NSHashTable *table) { [table release]; }
void NSResetHashTable(NSHashTable *table) { [table removeAllObjects]; }
BOOL NSCompareHashTables(NSHashTable *one, NSHashTable *other) { return [one isEqualToHashTable:other]; }
NSHashTable *NSCopyHashTableWithZone(NSHashTable *table, NSZone *zone) { return [table copyWithZone:zone]; }
void *NSHashGet(NSHashTable *table, const void *item) { return [table member:(id)item]; }
void NSHashInsert(NSHashTable *table, const void *item) {
    // The new one takes the place of one that is equal.
    _NSTableRemove(table_of(table), table, item);
    _NSTableSet(table_of(table), table, item, NULL);
}
void NSHashInsertKnownAbsent(NSHashTable *table, const void *item) {
    if ([table containsObject:(id)item])
        [NSException raise:NSInvalidArgumentException
                    format:@"*** NSHashInsertKnownAbsent(): item %p is there already", item];
    NSHashInsert(table, item);
}
void *NSHashInsertIfAbsent(NSHashTable *table, const void *item) {
    void *mine = NULL;
    if (_NSTableFind(table_of(table), table, item, &mine, NULL)) return mine;
    NSHashInsert(table, item);
    return NULL;
}
void NSHashRemove(NSHashTable *table, const void *item) { [table removeObject:(id)item]; }
NSHashEnumerator NSEnumerateHashTable(NSHashTable *table) { return (NSHashEnumerator){0, 0, table_of(table)}; }
void *NSNextHashEnumeratorItem(NSHashEnumerator *enumerator) {
    if (!enumerator->_bs) return NULL;
    struct place place = {enumerator->_pi, (struct slot *)enumerator->_si};
    void *item;
    if (!_NSTableNext(enumerator->_bs, &place, &item, NULL)) return NULL;
    enumerator->_pi = place.bucket;
    enumerator->_si = (NSUInteger)place.slot;
    return item;
}
void NSEndHashTableEnumeration(NSHashEnumerator *enumerator) { enumerator->_bs = NULL; }
NSUInteger NSCountHashTable(NSHashTable *table) { return [table count]; }
NSString *NSStringFromHashTable(NSHashTable *table) { return [table description]; }
NSArray *NSAllHashTableObjects(NSHashTable *table) { return [table allObjects]; }

static NSUInteger integer_hash(NSHashTable *table, const void *item) { return (NSUInteger)item; }
static NSUInteger pointer_hash(NSHashTable *table, const void *item) { return (NSUInteger)item >> 4; }
static NSUInteger object_hash(NSHashTable *table, const void *item) { return [(id)item hash]; }
static BOOL same_object(NSHashTable *table, const void *one, const void *other) { return [(id)one isEqual:(id)other]; }
// By the first number in it, as the name says of pointers to a structure.
static NSUInteger struct_hash(NSHashTable *table, const void *item) { return (NSUInteger) * (const int *)item; }
static BOOL same_struct(NSHashTable *table, const void *one, const void *other) {
    return *(const int *)one == *(const int *)other;
}
static void keep(NSHashTable *table, const void *object) { [(id)object retain]; }
static void let(NSHashTable *table, void *object) { [(id)object release]; }
static void let_memory(NSHashTable *table, void *memory) { free(memory); }
static NSString *integer_text(NSHashTable *table, const void *item) {
    return [NSString stringWithFormat:@"%ld", (long)item];
}
static NSString *object_text(NSHashTable *table, const void *object) { return [(id)object description]; }

const NSHashTableCallBacks NSIntegerHashCallBacks = {integer_hash, NULL, NULL, NULL, integer_text};
const NSHashTableCallBacks NSIntHashCallBacks = {integer_hash, NULL, NULL, NULL, integer_text};
const NSHashTableCallBacks NSNonOwnedPointerHashCallBacks = {pointer_hash, NULL, NULL, NULL, NULL};
const NSHashTableCallBacks NSNonRetainedObjectHashCallBacks = {object_hash, same_object, NULL, NULL, object_text};
const NSHashTableCallBacks NSObjectHashCallBacks = {object_hash, same_object, keep, let, object_text};
const NSHashTableCallBacks NSOwnedObjectIdentityHashCallBacks = {pointer_hash, NULL, keep, let, object_text};
const NSHashTableCallBacks NSOwnedPointerHashCallBacks = {pointer_hash, NULL, NULL, let_memory, NULL};
const NSHashTableCallBacks NSPointerToStructHashCallBacks = {struct_hash, same_struct, NULL, NULL, NULL};
