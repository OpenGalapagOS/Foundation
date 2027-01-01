// SPDX-License-Identifier: Apache-2.0
// Locks, and what threads wait for. They are those of pthread(3).
#import "common.h"
#include <errno.h>
#include <pthread.h>

struct state {
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    // For a wait that ends at a time, which a mutex does not have, and for the number of a condition lock.
    pthread_mutex_t other;
    NSInteger number;
    BOOL is_held;
    NSString *name;
};

static struct state *made(int type) {
    struct state *state = calloc(1, sizeof(*state));
    pthread_mutexattr_t kind;
    pthread_mutexattr_init(&kind);
    pthread_mutexattr_settype(&kind, type);
    pthread_mutex_init(&state->mutex, &kind);
    pthread_mutexattr_destroy(&kind);
    pthread_mutex_init(&state->other, NULL);
    pthread_cond_init(&state->condition, NULL);
    return state;
}
static void unmade(struct state *state) {
    if (!state) return;
    pthread_mutex_destroy(&state->mutex);
    pthread_mutex_destroy(&state->other);
    pthread_cond_destroy(&state->condition);
    [state->name release];
    free(state);
}

// The time of a date for pthread(3). Whether it is still to come.
static BOOL is_to_come(NSDate *date, struct timespec *time) {
    NSTimeInterval since = date.timeIntervalSince1970;
    if (!(date.timeIntervalSinceNow > 0)) return NO;
    // The distant future is beyond what fits.
    if (since > INT32_MAX) since = INT32_MAX;
    time->tv_sec = (time_t)since;
    time->tv_nsec = (long)((since - (double)time->tv_sec) * 1e9);
    return YES;
}

// A mutex can not be waited for until a time, so one who does waits to be told of each time that it is let go.
static void let_go(struct state *state) {
    pthread_mutex_unlock(&state->mutex);
    if (__atomic_load_n(&state->number, __ATOMIC_SEQ_CST) == 0) return;
    pthread_mutex_lock(&state->other);
    pthread_cond_broadcast(&state->condition);
    pthread_mutex_unlock(&state->other);
}
static BOOL locked_before(struct state *state, NSDate *limit) {
    struct timespec time;
    if (pthread_mutex_trylock(&state->mutex) == 0) return YES;
    if (!is_to_come(limit, &time)) return NO;
    BOOL has = NO;
    pthread_mutex_lock(&state->other);
    __atomic_add_fetch(&state->number, 1, __ATOMIC_SEQ_CST);
    while (!(has = pthread_mutex_trylock(&state->mutex) == 0)) {
        if (pthread_cond_timedwait(&state->condition, &state->other, &time) == ETIMEDOUT) {
            has = pthread_mutex_trylock(&state->mutex) == 0;
            break;
        }
    }
    __atomic_sub_fetch(&state->number, 1, __ATOMIC_SEQ_CST);
    pthread_mutex_unlock(&state->other);
    return has;
}

#define STATE ((struct state *)_priv)
#define NAMED \
    -(void)dealloc { \
        unmade(STATE); \
        [super dealloc]; \
    } \
    -(NSString *)name { \
        return STATE->name; \
    } \
    -(void)setName : (NSString *)name { \
        NSString *old = STATE->name; \
        STATE->name = [name copy]; \
        [old release]; \
    } \
    -(NSString *)description { \
        return [NSString stringWithFormat:@"<%@: %p>{name = %@}", [self class], self, \
                                          STATE -> name ? [NSString stringWithFormat:@"'%@'", STATE->name] : @"nil"]; \
    }

@implementation NSLock
NAMED
- (instancetype)init {
    if ((self = [super init])) _priv = made(PTHREAD_MUTEX_ERRORCHECK);
    return self;
}
- (void)lock {
    if (pthread_mutex_lock(&STATE->mutex) != EDEADLK) return;
    // On macOS the thread waits for itself for ever, too. This says why.
    NSLog(@"*** -[%@ lock]: deadlock (%@)", [self class], self);
    for (;;) pause();
}
- (void)unlock {
    if (pthread_mutex_trylock(&STATE->mutex) == 0) {
        NSLog(@"*** -[%@ unlock]: lock (%@) unlocked when not locked", [self class], self);
        pthread_mutex_unlock(&STATE->mutex);
        return;
    }
    let_go(STATE);
}
- (BOOL)tryLock {
    return pthread_mutex_trylock(&STATE->mutex) == 0;
}
- (BOOL)lockBeforeDate:(NSDate *)limit {
    return locked_before(STATE, limit);
}
@end

@implementation NSRecursiveLock
NAMED
- (instancetype)init {
    if ((self = [super init])) _priv = made(PTHREAD_MUTEX_RECURSIVE);
    return self;
}
- (void)lock {
    pthread_mutex_lock(&STATE->mutex);
}
- (void)unlock {
    let_go(STATE);
}
- (BOOL)tryLock {
    return pthread_mutex_trylock(&STATE->mutex) == 0;
}
- (BOOL)lockBeforeDate:(NSDate *)limit {
    return locked_before(STATE, limit);
}
@end

@implementation NSCondition
NAMED
- (instancetype)init {
    if ((self = [super init])) _priv = made(PTHREAD_MUTEX_NORMAL);
    return self;
}
- (void)lock {
    pthread_mutex_lock(&STATE->mutex);
}
- (void)unlock {
    pthread_mutex_unlock(&STATE->mutex);
}
- (void)wait {
    pthread_cond_wait(&STATE->condition, &STATE->mutex);
}
- (BOOL)waitUntilDate:(NSDate *)limit {
    struct timespec time;
    return is_to_come(limit, &time) && pthread_cond_timedwait(&STATE->condition, &STATE->mutex, &time) != ETIMEDOUT;
}
- (void)signal {
    pthread_cond_signal(&STATE->condition);
}
- (void)broadcast {
    pthread_cond_broadcast(&STATE->condition);
}
@end

// The mutex is held only for a moment: another thread may let go of the lock.
@implementation NSConditionLock
NAMED
- (instancetype)init {
    return [self initWithCondition:0];
}
- (instancetype)initWithCondition:(NSInteger)condition {
    if ((self = [super init])) {
        _priv = made(PTHREAD_MUTEX_NORMAL);
        STATE->number = condition;
    }
    return self;
}
- (BOOL)_lockWhen:(NSInteger)condition matters:(BOOL)matters before:(NSDate *)limit {
    struct timespec time;
    BOOL has;
    pthread_mutex_lock(&STATE->mutex);
    while (!(has = !STATE->is_held && (!matters || STATE->number == condition))) {
        if (!limit) {
            pthread_cond_wait(&STATE->condition, &STATE->mutex);
        } else if (!is_to_come(limit, &time)) {
            break;
        } else {
            pthread_cond_timedwait(&STATE->condition, &STATE->mutex, &time);
        }
    }
    if (has) STATE->is_held = YES;
    pthread_mutex_unlock(&STATE->mutex);
    return has;
}
- (void)_unlockWith:(const NSInteger *)condition {
    pthread_mutex_lock(&STATE->mutex);
    if (condition) STATE->number = *condition;
    STATE->is_held = NO;
    pthread_cond_broadcast(&STATE->condition);
    pthread_mutex_unlock(&STATE->mutex);
}
- (NSInteger)condition {
    return __atomic_load_n(&STATE->number, __ATOMIC_RELAXED);
}
- (void)lock {
    [self _lockWhen:0 matters:NO before:nil];
}
- (void)lockWhenCondition:(NSInteger)condition {
    [self _lockWhen:condition matters:YES before:nil];
}
- (BOOL)tryLock {
    return [self _lockWhen:0 matters:NO before:[NSDate distantPast]];
}
- (BOOL)tryLockWhenCondition:(NSInteger)condition {
    return [self _lockWhen:condition matters:YES before:[NSDate distantPast]];
}
- (BOOL)lockBeforeDate:(NSDate *)limit {
    return [self _lockWhen:0 matters:NO before:limit ?: [NSDate distantPast]];
}
- (BOOL)lockWhenCondition:(NSInteger)condition beforeDate:(NSDate *)limit {
    return [self _lockWhen:condition matters:YES before:limit ?: [NSDate distantPast]];
}
- (void)unlock {
    [self _unlockWith:NULL];
}
- (void)unlockWithCondition:(NSInteger)condition {
    [self _unlockWith:&condition];
}
@end
