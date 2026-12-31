// SPDX-License-Identifier: Apache-2.0
// Objects that are kept for as long as there is room. Those that were not asked for the longest go first.
#import "common.h"
#include <os/lock.h>

struct entry {
    struct entry *newer, *older;
    id key, object;
    NSUInteger cost;
};
struct __NSCacheState {
    os_unfair_lock lock;
    CFMutableDictionaryRef entries;
    struct entry *newest, *oldest;
    NSUInteger cost, most_cost, most_count;
    BOOL keeps_discarded;
    NSString *name;
    id<NSCacheDelegate> delegate;
};
typedef struct __NSCacheState State;

static void unlink_entry(State *state, struct entry *entry) {
    *(entry->newer ? &entry->newer->older : &state->newest) = entry->older;
    *(entry->older ? &entry->older->newer : &state->oldest) = entry->newer;
}
static void link_first(State *state, struct entry *entry) {
    entry->newer = NULL;
    entry->older = state->newest;
    *(state->newest ? &state->newest->newer : &state->oldest) = entry;
    state->newest = entry;
}
// Takes an entry out, and gives it to a list of those to be let go when the lock is open again.
static void take(State *state, struct entry *entry, struct entry **gone) {
    CFDictionaryRemoveValue(state->entries, entry->key);
    unlink_entry(state, entry);
    state->cost -= entry->cost;
    entry->older = *gone;
    *gone = entry;
}

@implementation NSCache
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _state = calloc(1, sizeof(State));
    // The entries hold the keys.
    CFDictionaryKeyCallBacks keys = kCFTypeDictionaryKeyCallBacks;
    keys.retain = NULL;
    keys.release = NULL;
    _state->entries = CFDictionaryCreateMutable(NULL, 0, &keys, NULL);
    _state->name = @"";
    return self;
}
- (void)_let:(struct entry *)gone tell:(BOOL)tell {
    id<NSCacheDelegate> delegate = tell ? _state->delegate : nil;
    BOOL asks = [delegate respondsToSelector:@selector(cache:willEvictObject:)];
    for (struct entry *next; gone; gone = next) {
        next = gone->older;
        if (asks) [delegate cache:self willEvictObject:gone->object];
        [gone->key release];
        [gone->object release];
        free(gone);
    }
}
- (void)dealloc {
    // The delegate may be gone by now.
    struct entry *gone = NULL;
    while (_state->oldest) take(_state, _state->oldest, &gone);
    [self _let:gone tell:NO];
    CFRelease(_state->entries);
    [_state->name release];
    free(_state);
    [super dealloc];
}

- (id)objectForKey:(id)key {
    if (!key) return nil;
    struct entry *gone = NULL;
    os_unfair_lock_lock(&_state->lock);
    struct entry *entry = (struct entry *)CFDictionaryGetValue(_state->entries, key);
    id object = nil;
    if (entry) {
        object = [entry->object retain];
        if (!_state->keeps_discarded && [object respondsToSelector:@selector(isContentDiscarded)] &&
            [object isContentDiscarded]) {
            take(_state, entry, &gone);
            [object release];
            object = nil;
        } else {
            unlink_entry(_state, entry);
            link_first(_state, entry);
        }
    }
    os_unfair_lock_unlock(&_state->lock);
    [self _let:gone tell:YES];
    return [object autorelease];
}
// Under the lock.
static void make_room(State *state, struct entry **gone) {
    while (state->oldest && ((state->most_cost && state->cost > state->most_cost) ||
                             (state->most_count && (NSUInteger)CFDictionaryGetCount(state->entries) > state->most_count)))
        take(state, state->oldest, gone);
}
- (void)setObject:(id)object forKey:(id)key cost:(NSUInteger)cost {
    CHECK(object, "there is no object");
    CHECK(key, "there is no key");
    struct entry *entry = calloc(1, sizeof(*entry)), *gone = NULL, *replaced = NULL;
    entry->key = [key retain];
    entry->object = [object retain];
    entry->cost = cost;
    os_unfair_lock_lock(&_state->lock);
    struct entry *old = (struct entry *)CFDictionaryGetValue(_state->entries, key);
    if (old) take(_state, old, &replaced);
    CFDictionarySetValue(_state->entries, entry->key, entry);
    link_first(_state, entry);
    _state->cost += cost;
    make_room(_state, &gone);
    os_unfair_lock_unlock(&_state->lock);
    [self _let:replaced tell:YES];
    [self _let:gone tell:YES];
}
- (void)setObject:(id)object forKey:(id)key {
    [self setObject:object forKey:key cost:0];
}
- (void)removeObjectForKey:(id)key {
    if (!key) return;
    struct entry *gone = NULL;
    os_unfair_lock_lock(&_state->lock);
    struct entry *entry = (struct entry *)CFDictionaryGetValue(_state->entries, key);
    if (entry) take(_state, entry, &gone);
    os_unfair_lock_unlock(&_state->lock);
    [self _let:gone tell:YES];
}
- (void)removeAllObjects {
    struct entry *gone = NULL;
    os_unfair_lock_lock(&_state->lock);
    while (_state->oldest) take(_state, _state->oldest, &gone);
    os_unfair_lock_unlock(&_state->lock);
    [self _let:gone tell:YES];
}

- (NSString *)name {
    os_unfair_lock_lock(&_state->lock);
    NSString *name = [_state->name retain];
    os_unfair_lock_unlock(&_state->lock);
    return [name autorelease];
}
- (void)setName:(NSString *)name {
    NSString *copy = [name copy];
    os_unfair_lock_lock(&_state->lock);
    NSString *old = _state->name;
    _state->name = copy ? copy : @"";
    os_unfair_lock_unlock(&_state->lock);
    [old release];
}
- (id<NSCacheDelegate>)delegate {
    return _state->delegate;
}
- (void)setDelegate:(id<NSCacheDelegate>)delegate {
    _state->delegate = delegate;
}
- (NSUInteger)totalCostLimit {
    return _state->most_cost;
}
- (NSUInteger)countLimit {
    return _state->most_count;
}
- (void)_set:(NSUInteger *)limit to:(NSUInteger)value {
    struct entry *gone = NULL;
    os_unfair_lock_lock(&_state->lock);
    *limit = value;
    make_room(_state, &gone);
    os_unfair_lock_unlock(&_state->lock);
    [self _let:gone tell:YES];
}
- (void)setTotalCostLimit:(NSUInteger)value {
    [self _set:&_state->most_cost to:value];
}
- (void)setCountLimit:(NSUInteger)value {
    [self _set:&_state->most_count to:value];
}
- (BOOL)evictsObjectsWithDiscardedContent {
    return !_state->keeps_discarded;
}
- (void)setEvictsObjectsWithDiscardedContent:(BOOL)value {
    _state->keeps_discarded = !value;
}
@end

#pragma mark Content that may be thrown away

// Passes everything on to an object whose content stays for as long as this lives.
@interface __NSContentProxy : NSProxy {
  @public
    id its;
}
@end
@implementation __NSContentProxy
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    return [its methodSignatureForSelector:selector];
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    [invocation invokeWithTarget:its];
}
- (id)forwardingTargetForSelector:(SEL)selector {
    return its;
}
- (void)dealloc {
    [its endContentAccess];
    [its release];
    [super dealloc];
}
@end
@implementation NSObject (NSDiscardableContentProxy)
- (id)autoContentAccessingProxy {
    if (![self conformsToProtocol:@protocol(NSDiscardableContent)]) return self;
    if (![(id)self beginContentAccess]) return nil;
    __NSContentProxy *proxy = [__NSContentProxy alloc];
    proxy->its = [self retain];
    return [proxy autorelease];
}
@end
