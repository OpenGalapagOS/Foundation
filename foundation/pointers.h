// SPDX-License-Identifier: Apache-2.0
// Pointers of any kind in a collection: whose they are, and which are the same.
#import "coder.h"

typedef NSUInteger (*SizeOf)(const void *);
struct pointers {
    NSPointerFunctionsOptions options;
    NSUInteger (*hash)(const void *, SizeOf);
    BOOL (*equal)(const void *, const void *, SizeOf);
    SizeOf size;
    NSString *(*describe)(const void *);
    void (*relinquish)(const void *, SizeOf);
    void *(*acquire)(const void *, SizeOf, BOOL);
    BOOL is_weak;
    // Those of the old tables, which want to know the table.
    const void *old;
    void (*old_retain)(id, const void *);
    void (*old_release)(id, void *);
    NSString *(*old_describe)(id, const void *);
    NSUInteger (*old_hash)(id, const void *);
    BOOL (*old_equal)(id, const void *, const void *);
};

#define HIDDEN __attribute__((visibility("hidden")))
HIDDEN struct pointers _NSPointersOf(NSPointerFunctionsOptions options);
HIDDEN NSPointerFunctions *_NSFunctionsOf(const struct pointers *pointers);
@interface NSPointerFunctions (NSPointers)
- (struct pointers)_pointers;
@end

// Whether what is pointed to is an object.
static inline BOOL _NSHoldsObjects(const struct pointers *pointers) {
    NSUInteger personality = (pointers->options >> 8) & 0xff;
    return !pointers->old && (personality == 0 || personality == 2);
}
// A place for one. What is weak is read with a reference that the pool gives back.
HIDDEN void _NSPut(const struct pointers *pointers, id owner, void **place, const void *item);
HIDDEN void *_NSGet(const struct pointers *pointers, void **place);
HIDDEN void _NSDrop(const struct pointers *pointers, id owner, void **place);
HIDDEN void _NSMove(const struct pointers *pointers, void **to, void **from);
HIDDEN NSString *_NSDescribe(const struct pointers *pointers, id owner, const void *item);

struct slot {
    struct slot *next;
    NSUInteger hash;
    void *key, *value;
};
struct __NSPointerTable {
    struct pointers keys, values;
    BOOL has_values;
    struct slot **buckets;
    NSUInteger bucket_count, count;
    unsigned long changes;
};
typedef struct __NSPointerTable Table;
HIDDEN Table *_NSTableMake(struct pointers keys, const struct pointers *values, NSUInteger capacity);
HIDDEN void _NSTableFree(Table *table, id owner);
HIDDEN void _NSTableClear(Table *table, id owner);
// The slot of a key, and what the key and the value in it are.
HIDDEN struct slot *_NSTableFind(Table *table, id owner, const void *key, void **mine, void **value);
HIDDEN void _NSTableSet(Table *table, id owner, const void *key, const void *value);
HIDDEN void _NSTableRemove(Table *table, id owner, const void *key);
// The next pair after a place, which starts as nothing. One whose weak part is gone is passed over.
struct place {
    NSUInteger bucket;
    struct slot *slot;
};
HIDDEN BOOL _NSTableNext(Table *table, struct place *place, void **key, void **value);
HIDDEN NSUInteger _NSTableEnumerate(Table *table, NSFastEnumerationState *state, id *buffer, NSUInteger length);
HIDDEN NSArray *_NSTableAll(Table *table, BOOL values);
