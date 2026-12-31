// SPDX-License-Identifier: Apache-2.0
// Pointers of any kind in a collection, and the table that NSMapTable and NSHashTable are.
#import "pointers.h"
#include <mach/mach.h>
#include <objc/objc-auto.h>

extern id objc_loadWeakRetained(id *place);
extern id objc_initWeak(id *place, id object);
extern void objc_destroyWeak(id *place);
extern void objc_moveWeak(id *to, id *from);

#pragma mark What the kinds do

static NSUInteger address_hash(const void *item, SizeOf size) {
    return ((uintptr_t)item >> 4) ^ ((uintptr_t)item >> 9);
}
static NSUInteger integer_hash(const void *item, SizeOf size) { return (NSUInteger)item; }
static NSUInteger object_hash(const void *item, SizeOf size) { return [(id)item hash]; }
static NSUInteger bytes_hash(const uint8_t *bytes, NSUInteger length) {
    NSUInteger hash = 5381;
    while (length--) hash = hash * 33 + *bytes++;
    return hash;
}
static NSUInteger text_hash(const void *item, SizeOf size) { return item ? bytes_hash(item, strlen(item)) : 0; }
static NSUInteger struct_hash(const void *item, SizeOf size) { return item && size ? bytes_hash(item, size(item)) : 0; }
static BOOL same_address(const void *one, const void *other, SizeOf size) { return one == other; }
static BOOL same_object(const void *one, const void *other, SizeOf size) {
    return one == other || [(id)one isEqual:(id)other];
}
static BOOL same_text(const void *one, const void *other, SizeOf size) {
    return one == other || (one && other && !strcmp(one, other));
}
static BOOL same_struct(const void *one, const void *other, SizeOf size) {
    return one == other || (one && other && size && size(one) == size(other) && !memcmp(one, other, size(one)));
}
static NSString *object_text(const void *item) { return [(id)item description]; }
static NSString *address_text(const void *item) { return [NSString stringWithFormat:@"%p", item]; }
static NSString *integer_text(const void *item) { return [NSString stringWithFormat:@"%ld", (long)item]; }
static NSString *c_text(const void *item) { return item ? [NSString stringWithUTF8String:item] : @"(null)"; }

static void *keep_object(const void *item, SizeOf size, BOOL copy) {
    return copy ? [(id)item copy] : [(id)item retain];
}
static void let_object(const void *item, SizeOf size) { [(id)item release]; }
static NSUInteger text_size(const void *item) { return strlen(item) + 1; }
static void *keep_memory(const void *item, SizeOf size, BOOL copy) {
    if (!copy || !item || !size) return (void *)item;
    NSUInteger length = size(item);
    return memcpy(malloc(length), item, length);
}
static void let_memory(const void *item, SizeOf size) { free((void *)item); }
static void *keep_pages(const void *item, SizeOf size, BOOL copy) {
    vm_address_t made = 0;
    if (!copy || !item || !size) return (void *)item;
    vm_size_t length = size(item);
    if (vm_allocate(mach_task_self(), &made, length, VM_FLAGS_ANYWHERE)) return NULL;
    return memcpy((void *)made, item, length);
}
static void let_pages(const void *item, SizeOf size) {
    if (item && size) vm_deallocate(mach_task_self(), (vm_address_t)item, size(item));
}

struct pointers _NSPointersOf(NSPointerFunctionsOptions options) {
    struct pointers its = {.options = options};
    switch ((options >> 8) & 0xff) {
    case 0: its.hash = object_hash; its.equal = same_object; its.describe = object_text; break;
    case 2: its.hash = address_hash; its.equal = same_address; its.describe = object_text; break;
    case 3:
        its.hash = text_hash;
        its.equal = same_text;
        its.describe = c_text;
        its.size = text_size;
        break;
    case 4: its.hash = struct_hash; its.equal = same_struct; its.describe = address_text; break;
    case 5: its.hash = integer_hash; its.equal = same_address; its.describe = integer_text; break;
    default: its.hash = address_hash; its.equal = same_address; its.describe = address_text; break;
    }
    BOOL is_object = _NSHoldsObjects(&its);
    switch (options & 0xff) {
    case NSPointerFunctionsStrongMemory:
        if (is_object) its.acquire = keep_object, its.relinquish = let_object;
        break;
    case NSPointerFunctionsZeroingWeakMemory:
    case NSPointerFunctionsWeakMemory: its.is_weak = is_object; break;
    case NSPointerFunctionsMallocMemory: its.acquire = keep_memory, its.relinquish = let_memory; break;
    case NSPointerFunctionsMachVirtualMemory: its.acquire = keep_pages, its.relinquish = let_pages; break;
    }
    return its;
}

@interface NSPointerFunctions () {
    struct pointers _its;
}
@end
@implementation NSPointerFunctions
- (instancetype)init {
    return [self initWithOptions:0];
}
- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options {
    if ((self = [super init])) {
        _options = options;
        _its = _NSPointersOf(options);
    }
    return self;
}
+ (NSPointerFunctions *)pointerFunctionsWithOptions:(NSPointerFunctionsOptions)options {
    return [[[self alloc] initWithOptions:options] autorelease];
}
NSPointerFunctions *_NSFunctionsOf(const struct pointers *pointers) {
    NSPointerFunctions *functions = [[NSPointerFunctions alloc] initWithOptions:pointers->options];
    functions->_its = *pointers;
    return [functions autorelease];
}
- (struct pointers)_pointers {
    return _its;
}
- (id)copyWithZone:(NSZone *)zone {
    NSPointerFunctions *copy = [[[self class] alloc] initWithOptions:_options];
    copy->_its = _its;
    return copy;
}
#define PROPERTY(result, name, Name, field, ...) \
    -(result(*)(__VA_ARGS__))name { \
        return _its.field; \
    } \
    -(void)set##Name : (result(*)(__VA_ARGS__))function { \
        _its.field = function; \
    }
// clang-format off
PROPERTY(NSUInteger, hashFunction, HashFunction, hash, const void *, SizeOf)
PROPERTY(BOOL, isEqualFunction, IsEqualFunction, equal, const void *, const void *, SizeOf)
PROPERTY(NSUInteger, sizeFunction, SizeFunction, size, const void *)
PROPERTY(NSString *, descriptionFunction, DescriptionFunction, describe, const void *)
PROPERTY(void, relinquishFunction, RelinquishFunction, relinquish, const void *, SizeOf)
PROPERTY(void *, acquireFunction, AcquireFunction, acquire, const void *, SizeOf, BOOL)
// clang-format on
- (BOOL)usesStrongWriteBarrier {
    return (_options & 0xff) == NSPointerFunctionsStrongMemory;
}
- (void)setUsesStrongWriteBarrier:(BOOL)uses {
}
- (BOOL)usesWeakReadAndWriteBarriers {
    return _its.is_weak;
}
- (void)setUsesWeakReadAndWriteBarriers:(BOOL)uses {
    _its.is_weak = uses;
}
@end

#pragma mark A place for one

void _NSPut(const struct pointers *pointers, id owner, void **place, const void *item) {
    *place = NULL;
    if (pointers->old) {
        if (pointers->old_retain) pointers->old_retain(owner, item);
        *place = (void *)item;
    } else if (pointers->is_weak) {
        objc_initWeak((id *)place, (id)item);
    } else {
        *place = pointers->acquire ? pointers->acquire(item, pointers->size,
                                                       (pointers->options & NSPointerFunctionsCopyIn) != 0)
                                   : (void *)item;
    }
}
void *_NSGet(const struct pointers *pointers, void **place) {
    return pointers->is_weak ? [objc_loadWeakRetained((id *)place) autorelease] : *place;
}
void _NSDrop(const struct pointers *pointers, id owner, void **place) {
    if (pointers->old) {
        if (pointers->old_release) pointers->old_release(owner, *place);
    } else if (pointers->is_weak) {
        objc_destroyWeak((id *)place);
    } else if (pointers->relinquish) {
        pointers->relinquish(*place, pointers->size);
    }
    *place = NULL;
}
void _NSMove(const struct pointers *pointers, void **to, void **from) {
    if (pointers->is_weak)
        objc_moveWeak((id *)to, (id *)from);
    else
        *to = *from;
}
NSString *_NSDescribe(const struct pointers *pointers, id owner, const void *item) {
    if (pointers->old_describe) return pointers->old_describe(owner, item);
    return pointers->describe ? pointers->describe(item) : address_text(item);
}

#pragma mark The table

Table *_NSTableMake(struct pointers keys, const struct pointers *values, NSUInteger capacity) {
    Table *table = calloc(1, sizeof(Table));
    table->keys = keys;
    if ((table->has_values = values != NULL)) table->values = *values;
    table->bucket_count = 8;
    while (table->bucket_count < capacity && table->bucket_count < 1 << 20) table->bucket_count *= 2;
    table->buckets = calloc(table->bucket_count, sizeof(struct slot *));
    return table;
}
static NSUInteger hash_of(Table *table, id owner, const void *key) {
    if (table->keys.old_hash) return table->keys.old_hash(owner, key);
    return table->keys.hash ? table->keys.hash(key, table->keys.size) : address_hash(key, NULL);
}
static struct slot **bucket(Table *table, NSUInteger hash) {
    // The high bits count too.
    hash ^= hash >> 32;
    hash ^= hash >> 16;
    return &table->buckets[hash & (table->bucket_count - 1)];
}
static void drop_slot(Table *table, id owner, struct slot **at) {
    struct slot *slot = *at;
    *at = slot->next;
    table->count--;
    table->changes++;
    _NSDrop(&table->keys, owner, &slot->key);
    if (table->has_values) _NSDrop(&table->values, owner, &slot->value);
    free(slot);
}
void _NSTableClear(Table *table, id owner) {
    for (NSUInteger one = 0; one < table->bucket_count; one++)
        while (table->buckets[one]) drop_slot(table, owner, &table->buckets[one]);
}
void _NSTableFree(Table *table, id owner) {
    if (!table) return;
    _NSTableClear(table, owner);
    free(table->buckets);
    free(table);
}
// What is in a slot, or NO when a weak part of it is gone.
static BOOL read_slot(Table *table, struct slot *slot, void **key, void **value) {
    *key = _NSGet(&table->keys, &slot->key);
    if (value) *value = table->has_values ? _NSGet(&table->values, &slot->value) : NULL;
    return !(table->keys.is_weak && !*key) && !(value && table->has_values && table->values.is_weak && !*value);
}
static struct slot **find(Table *table, id owner, const void *key, NSUInteger hash, void **mine) {
    for (struct slot **at = bucket(table, hash); *at; at = &(*at)->next) {
        if ((*at)->hash != hash) continue;
        *mine = _NSGet(&table->keys, &(*at)->key);
        if (table->keys.is_weak && !*mine) continue;
        if (*mine == key || (table->keys.old_equal ? table->keys.old_equal(owner, *mine, key)
                                                   : table->keys.equal && table->keys.equal(*mine, key, table->keys.size)))
            return at;
    }
    return NULL;
}
struct slot *_NSTableFind(Table *table, id owner, const void *key, void **mine, void **value) {
    void *its_key, *its_value;
    struct slot **at = find(table, owner, key, hash_of(table, owner, key), &its_key);
    if (!at) return NULL;
    its_value = table->has_values ? _NSGet(&table->values, &(*at)->value) : NULL;
    if (table->has_values && table->values.is_weak && !its_value) return NULL;
    if (mine) *mine = its_key;
    if (value) *value = its_value;
    return *at;
}
static void grow(Table *table, id owner) {
    // Those that are gone go first, and may leave room enough.
    if (table->keys.is_weak || (table->has_values && table->values.is_weak)) @autoreleasepool {
            for (NSUInteger one = 0; one < table->bucket_count; one++)
                for (struct slot **at = &table->buckets[one]; *at;) {
                    void *key, *value;
                    if (read_slot(table, *at, &key, &value))
                        at = &(*at)->next;
                    else
                        drop_slot(table, owner, at);
                }
        }
    if (table->count < table->bucket_count / 2) return;
    struct slot **old = table->buckets;
    NSUInteger count = table->bucket_count;
    table->bucket_count *= 2;
    table->buckets = calloc(table->bucket_count, sizeof(struct slot *));
    for (NSUInteger one = 0; one < count; one++)
        for (struct slot *slot = old[one], *next; slot; slot = next) {
            next = slot->next;
            struct slot **to = bucket(table, slot->hash);
            slot->next = *to;
            *to = slot;
        }
    free(old);
}
void _NSTableSet(Table *table, id owner, const void *key, const void *value) {
    NSUInteger hash = hash_of(table, owner, key);
    void *mine;
    struct slot **at = find(table, owner, key, hash, &mine);
    if (at) {
        if (!table->has_values) return;
        // The new one is kept before the old one goes, which may hold it.
        void *old;
        struct slot *slot = *at;
        _NSMove(&table->values, &old, &slot->value);
        _NSPut(&table->values, owner, &slot->value, value);
        _NSDrop(&table->values, owner, &old);
        return;
    }
    if (table->count >= table->bucket_count) grow(table, owner);
    struct slot *slot = calloc(1, sizeof(*slot)), **to = bucket(table, hash);
    slot->hash = hash;
    _NSPut(&table->keys, owner, &slot->key, key);
    if (table->has_values) _NSPut(&table->values, owner, &slot->value, value);
    slot->next = *to;
    *to = slot;
    table->count++;
    table->changes++;
}
void _NSTableRemove(Table *table, id owner, const void *key) {
    void *mine;
    struct slot **at = find(table, owner, key, hash_of(table, owner, key), &mine);
    if (at) drop_slot(table, owner, at);
}
BOOL _NSTableNext(Table *table, struct place *place, void **key, void **value) {
    void *ignored;
    for (;;) {
        if (place->slot) place->slot = place->slot->next;
        while (!place->slot && place->bucket < table->bucket_count) place->slot = table->buckets[place->bucket++];
        if (!place->slot) return NO;
        if (read_slot(table, place->slot, key, value ? value : &ignored)) return YES;
    }
}
NSUInteger _NSTableEnumerate(Table *table, NSFastEnumerationState *state, id *buffer, NSUInteger length) {
    struct place place = {state->extra[0], (struct slot *)state->extra[1]};
    if (!state->state) {
        state->state = 1;
        state->mutationsPtr = &table->changes;
    } else if (state->extra[2] != table->changes) {
        // The slot may be gone. The question about changes is asked before anything is used.
        return 1;
    }
    state->extra[2] = table->changes;
    state->itemsPtr = buffer;
    NSUInteger count = 0;
    for (void *key; count < length && _NSTableNext(table, &place, &key, NULL);) buffer[count++] = key;
    state->extra[0] = place.bucket;
    state->extra[1] = (unsigned long)place.slot;
    return count;
}
NSArray *_NSTableAll(Table *table, BOOL values) {
    NSMutableArray *all = [NSMutableArray array];
    struct place place = {0};
    void *key, *value;
    while (_NSTableNext(table, &place, &key, &value)) [all addObject:(id)(values ? value : key)];
    return all;
}
