// SPDX-License-Identifier: Apache-2.0
// An array that says whose the objects in it are, and that can hold nothing in a place.
#import "pointers.h"

struct __NSPointerList {
    struct pointers its;
    void **items;
    NSUInteger count, room;
    unsigned long changes;
};
typedef struct __NSPointerList List;

@implementation NSPointerArray
static List *make(struct pointers its) {
    List *list = calloc(1, sizeof(List));
    list->its = its;
    return list;
}
- (instancetype)init {
    return [self initWithOptions:0];
}
- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options {
    if ((self = [super init])) _list = make(_NSPointersOf(options));
    return self;
}
- (instancetype)initWithPointerFunctions:(NSPointerFunctions *)functions {
    CHECK(functions, "there are no functions");
    if ((self = [super init])) _list = make([functions _pointers]);
    return self;
}
+ (NSPointerArray *)pointerArrayWithOptions:(NSPointerFunctionsOptions)options {
    return [[[self alloc] initWithOptions:options] autorelease];
}
+ (NSPointerArray *)pointerArrayWithPointerFunctions:(NSPointerFunctions *)functions {
    return [[[self alloc] initWithPointerFunctions:functions] autorelease];
}
- (void)dealloc {
    if (_list) {
        [self setCount:0];
        free(_list->items);
        free(_list);
    }
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    NSPointerArray *copy = [[[self class] alloc] init];
    copy->_list->its = _list->its;
    for (NSUInteger at = 0; at < _list->count; at++) [copy addPointer:[self pointerAtIndex:at]];
    return copy;
}
- (NSPointerFunctions *)pointerFunctions {
    return _NSFunctionsOf(&_list->its);
}

- (void)_put:(void *)item at:(NSUInteger)at {
    // Nothing is no one's.
    if (item)
        _NSPut(&_list->its, self, &_list->items[at], item);
    else
        _list->items[at] = NULL;
}
- (void)_drop:(NSUInteger)at {
    if (_list->items[at] || _list->its.is_weak) _NSDrop(&_list->its, self, &_list->items[at]);
}
- (void *)pointerAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, _list->count);
    return _NSGet(&_list->its, &_list->items[index]);
}
- (void)insertPointer:(void *)item atIndex:(NSUInteger)index {
    CHECK_INDEX(index, _list->count + 1);
    if (_list->count == _list->room) {
        NSUInteger room = _list->room ? _list->room * 2 : 8;
        void **items = calloc(room, sizeof(void *));
        for (NSUInteger at = 0; at < _list->count; at++) _NSMove(&_list->its, &items[at], &_list->items[at]);
        free(_list->items);
        _list->items = items;
        _list->room = room;
    }
    for (NSUInteger at = _list->count++; at > index; at--)
        _NSMove(&_list->its, &_list->items[at], &_list->items[at - 1]);
    [self _put:item at:index];
    _list->changes++;
}
- (void)addPointer:(void *)pointer {
    [self insertPointer:pointer atIndex:_list->count];
}
- (void)removePointerAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, _list->count);
    [self _drop:index];
    _list->count--;
    for (NSUInteger at = index; at < _list->count; at++)
        _NSMove(&_list->its, &_list->items[at], &_list->items[at + 1]);
    _list->changes++;
}
- (void)replacePointerAtIndex:(NSUInteger)index withPointer:(void *)item {
    CHECK_INDEX(index, _list->count);
    void *old;
    _NSMove(&_list->its, &old, &_list->items[index]);
    [self _put:item at:index];
    if (old || _list->its.is_weak) _NSDrop(&_list->its, self, &old);
    _list->changes++;
}
- (NSUInteger)count {
    return _list->count;
}
- (void)setCount:(NSUInteger)count {
    while (_list->count > count) [self removePointerAtIndex:_list->count - 1];
    while (_list->count < count) [self addPointer:NULL];
}
- (void)compact {
    NSUInteger to = 0, count = _list->count;
    for (NSUInteger at = 0; at < count; at++) {
        if (!_NSGet(&_list->its, &_list->items[at])) {
            [self _drop:at];
            continue;
        }
        if (to != at) _NSMove(&_list->its, &_list->items[to], &_list->items[at]);
        to++;
    }
    _list->count = to;
    _list->changes++;
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)length {
    state->mutationsPtr = &_list->changes;
    state->itemsPtr = buffer;
    NSUInteger count = 0;
    while (count < length && state->state < _list->count) buffer[count++] = [self pointerAtIndex:state->state++];
    return count;
}
- (NSUInteger)hash {
    return _list->count;
}
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSPointerArray class]] || [object count] != _list->count) return NO;
    for (NSUInteger at = 0; at < _list->count; at++) {
        void *mine = [self pointerAtIndex:at], *its = [object pointerAtIndex:at];
        if (mine != its && (!mine || !its || !_list->its.equal(mine, its, _list->its.size))) return NO;
    }
    return YES;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(_NSHoldsObjects(&_list->its), "only objects can be written down");
    NSMutableArray *all = [NSMutableArray array];
    for (NSUInteger at = 0; at < _list->count; at++) {
        id one = [self pointerAtIndex:at];
        [all addObject:one ? one : [NSNull null]];
    }
    [coder encodeInteger:(NSInteger)_list->its.options forKey:@"$0"];
    [coder encodeObject:all forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSUInteger options = (NSUInteger)[coder decodeIntegerForKey:@"$0"];
    BOOL is_weak = (options & 0xff) == NSPointerFunctionsWeakMemory || (options & 0xff) == 1;
    options &= NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsCopyIn;
    self = [self initWithOptions:options | (is_weak ? NSPointerFunctionsWeakMemory : 0)];
    NSArray *all = [coder _decodePartForKey:@"NS.objects" classes:[NSNull class], nil];
    if ([all isKindOfClass:[NSArray class]])
        for (id one in all) [self addPointer:one == [NSNull null] ? nil : one];
    return self;
}
@end

@implementation NSPointerArray (NSPointerArrayConveniences)
+ (NSPointerArray *)strongObjectsPointerArray {
    return [self pointerArrayWithOptions:0];
}
+ (NSPointerArray *)weakObjectsPointerArray {
    return [self pointerArrayWithOptions:NSPointerFunctionsWeakMemory];
}
- (NSArray *)allObjects {
    NSMutableArray *all = [NSMutableArray array];
    for (NSUInteger at = 0; at < _list->count; at++) {
        id one = [self pointerAtIndex:at];
        if (one) [all addObject:one];
    }
    return all;
}
@end
