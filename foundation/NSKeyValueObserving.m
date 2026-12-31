// SPDX-License-Identifier: Apache-2.0
// Telling others when values of an object change.
//
// An observation is one call of `addObserver:`. It has a watch at every key that its path goes through, and at every
// key that those say they depend on. An object with watches keeps them in a table. Its class is changed for a subclass
// that Foundation makes, whose methods for the watched keys tell of the change around the class's own methods.
#import "keys.h"
#include <objc/message.h>
#include <pthread.h>

NSKeyValueChangeKey const NSKeyValueChangeKindKey = @"kind";
NSKeyValueChangeKey const NSKeyValueChangeNewKey = @"new";
NSKeyValueChangeKey const NSKeyValueChangeOldKey = @"old";
NSKeyValueChangeKey const NSKeyValueChangeIndexesKey = @"indexes";
NSKeyValueChangeKey const NSKeyValueChangeNotificationIsPriorKey = @"notificationIsPrior";

extern id objc_storeWeakOrNil(id *place, id object);
extern id objc_loadWeakRetained(id *place);
extern void objc_destroyWeak(id *place);
extern void _objc_msgForward(void);

// Of the tables, what is in them and the classes made for them. The thread that has it may take it again.
static pthread_mutex_t lock;
__attribute__((constructor)) static void prepare(void) {
    pthread_mutexattr_t kind;
    pthread_mutexattr_init(&kind);
    pthread_mutexattr_settype(&kind, PTHREAD_MUTEX_RECURSIVE);
    pthread_mutex_init(&lock, &kind);
    pthread_mutexattr_destroy(&kind);
}

@interface __NSWatched : NSObject {
@public
    id object;  // Which has this table, so it is not retained.
    NSMutableArray *watches, *observations;
}
@end
@interface __NSObservation : NSObject {
@public
    id object, observer;  // Only to compare.
    id weak_object, weak_observer;
    BOOL observer_is_plain, is_over;
    NSString *path;
    NSKeyValueObservingOptions options;
    void *context;
    NSArray *watches;
}
@end
@interface __NSWatch : NSObject {
@public
    __NSWatched *table;  // Without a reference. None once the object is gone.
    id weak_observation;
    NSString *key, *rest;
    NSArray *beyond;  // The watches at the value of the key, for the rest of the path.
    BOOL is_last, is_automatic;
}
@end

#pragma mark Classes that tell of changes

struct made {
    CFMutableDictionaryRef keys;  // Of the messages that the class has its own methods for.
};
static CFMutableDictionaryRef made_classes;

static Class class_before(id self, SEL _cmd);
// The class that Foundation made for the object, under any that others made of it since.
static Class made_class(id object) {
    Class one = object_getClass(object), made = Nil;
    while (one && class_getMethodImplementation(one, @selector(class)) == (IMP)class_before) {
        made = one;
        one = class_getSuperclass(one);
    }
    return made;
}
static Class class_before(id self, SEL _cmd) {
    Class made = made_class(self);
    return made ? class_getSuperclass(made) : object_getClass(self);
}
static BOOL is_observed(id self, SEL _cmd) { return YES; }

// The method of the class before, and the key that the message is for.
static IMP before(id object, SEL message, NSString **key) {
    Class made = made_class(object);
    *key = nil;
    if (!made) return class_getMethodImplementation(object_getClass(object), message);
    pthread_mutex_lock(&lock);
    *key = (NSString *)CFDictionaryGetValue(((struct made *)object_getIndexedIvars(made))->keys, message);
    pthread_mutex_unlock(&lock);
    return class_getMethodImplementation(class_getSuperclass(made), message);
}

#define KINDS(KIND) \
    KIND('c', char, char) KIND('C', unsigned char, byte) KIND('s', short, short) \
    KIND('S', unsigned short, half) KIND('i', int, int) KIND('I', unsigned, unsigned) KIND('q', long long, long) \
    KIND('Q', unsigned long long, whole) KIND('f', float, float) KIND('d', double, double) KIND('B', bool, bool) \
    KIND('@', id, object) KIND('#', Class, class) KIND('*', char *, text) KIND('^', void *, pointer) \
    KIND(':', SEL, message)

#define KIND(letter, type, name) \
    static void set_##name(id self, SEL _cmd, type value) { \
        NSString *key; \
        IMP set = before(self, _cmd, &key); \
        _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{ ((void (*)(id, SEL, type))set)(self, _cmd, value); }); \
    }
KINDS(KIND)
#undef KIND
static IMP setter(char kind) {
    switch (kind) {
#define KIND(letter, type, name) \
    case letter: return (IMP)set_##name;
        KINDS(KIND)
#undef KIND
    }
    return (IMP)_objc_msgForward;  // For `forward`, which takes any value.
}
static void forward(id self, SEL _cmd, NSInvocation *invocation) {
    NSString *key;
    SEL message = [invocation selector];
    IMP set = before(self, message, &key);
    if (key)
        _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{ [invocation invokeUsingIMP:set]; });
    else
        ((void (*)(id, SEL, id))before(self, _cmd, &key))(self, _cmd, invocation);
}

static void insert_one(id self, SEL _cmd, id object, NSUInteger index) {
    NSString *key;
    IMP insert = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeInsertion, [NSIndexSet indexSetWithIndex:index],
           ^{ ((void (*)(id, SEL, id, NSUInteger))insert)(self, _cmd, object, index); });
}
static void insert_several(id self, SEL _cmd, NSArray *objects, NSIndexSet *indexes) {
    NSString *key;
    IMP insert = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeInsertion, indexes,
           ^{ ((void (*)(id, SEL, id, id))insert)(self, _cmd, objects, indexes); });
}
static void remove_one(id self, SEL _cmd, NSUInteger index) {
    NSString *key;
    IMP remove = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeRemoval, [NSIndexSet indexSetWithIndex:index],
           ^{ ((void (*)(id, SEL, NSUInteger))remove)(self, _cmd, index); });
}
static void remove_several(id self, SEL _cmd, NSIndexSet *indexes) {
    NSString *key;
    IMP remove = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeRemoval, indexes, ^{ ((void (*)(id, SEL, id))remove)(self, _cmd, indexes); });
}
static void replace_one(id self, SEL _cmd, NSUInteger index, id object) {
    NSString *key;
    IMP replace = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeReplacement, [NSIndexSet indexSetWithIndex:index],
           ^{ ((void (*)(id, SEL, NSUInteger, id))replace)(self, _cmd, index, object); });
}
static void replace_several(id self, SEL _cmd, NSIndexSet *indexes, NSArray *objects) {
    NSString *key;
    IMP replace = before(self, _cmd, &key);
    _NSSay(self, key, NSKeyValueChangeReplacement, indexes,
           ^{ ((void (*)(id, SEL, id, id))replace)(self, _cmd, indexes, objects); });
}

#define SET_CHANGE(name, kind, objects) \
    static void name(id self, SEL _cmd, id object) { \
        NSString *key; \
        IMP change = before(self, _cmd, &key); \
        _NSSaySet(self, key, kind, objects, ^{ ((void (*)(id, SEL, id))change)(self, _cmd, object); }); \
    }
SET_CHANGE(add_one, NSKeyValueUnionSetMutation, object ? [NSSet setWithObject:object] : [NSSet set])
SET_CHANGE(add_several, NSKeyValueUnionSetMutation, object)
SET_CHANGE(discard_one, NSKeyValueMinusSetMutation, object ? [NSSet setWithObject:object] : [NSSet set])
SET_CHANGE(discard_several, NSKeyValueMinusSetMutation, object)
SET_CHANGE(intersect, NSKeyValueIntersectSetMutation, object)

// The messages that change a key other than by setting it, with the kinds of what they take.
static const struct {
    const char *name, *takes;
    IMP function;
} changes[] = {
    {"insertObject:in%KAtIndex:", "@Q", (IMP)insert_one},
    {"insert%K:atIndexes:", "@@", (IMP)insert_several},
    {"removeObjectFrom%KAtIndex:", "Q", (IMP)remove_one},
    {"remove%KAtIndexes:", "@", (IMP)remove_several},
    {"replaceObjectIn%KAtIndex:withObject:", "Q@", (IMP)replace_one},
    {"replace%KAtIndexes:with%K:", "@@", (IMP)replace_several},
    {"add%KObject:", "@", (IMP)add_one},
    {"add%K:", "@", (IMP)add_several},
    {"remove%KObject:", "@", (IMP)discard_one},
    {"remove%K:", "@", (IMP)discard_several},
    {"intersect%K:", "@", (IMP)intersect},
};

// The method of the class for the message, where it answers nothing and takes that.
static Method taking(Class class, SEL message, const char *kinds) {
    Method method = class_getInstanceMethod(class, message);
    if (!method || method_getNumberOfArguments(method) != 2 + strlen(kinds)) return NULL;
    char *type = method_copyReturnType(method);
    BOOL fits = _NSKind(type) == 'v';
    free(type);
    for (unsigned one = 0; fits && kinds[one]; one++) {
        type = method_copyArgumentType(method, 2 + one);
        fits = kinds[one] == '?' || _NSKind(type) == kinds[one];
        free(type);
    }
    return fits ? method : NULL;
}
static void give(Class *made, Class class, id object, SEL message, Method method, IMP function, NSString *key) {
    if (!*made) {
        if (!made_classes) made_classes = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
        *made = (Class)CFDictionaryGetValue(made_classes, class);
    }
    if (!*made) {
        char *name;
        if (asprintf(&name, "NSKVONotifying_%s", class_getName(class)) < 0) return;
        *made = objc_allocateClassPair(class, name, sizeof(struct made));
        free(name);
        if (!*made) return;
        ((struct made *)object_getIndexedIvars(*made))->keys =
            CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
        class_addMethod(*made, @selector(class), (IMP)class_before, "#@:");
        class_addMethod(*made, sel_registerName("_isKVOA"), (IMP)is_observed, "B@:");
        objc_registerClassPair(*made);
        CFDictionarySetValue(made_classes, class, *made);
    }
    CFMutableDictionaryRef keys = ((struct made *)object_getIndexedIvars(*made))->keys;
    if (!CFDictionaryContainsKey(keys, message)) {
        CFDictionarySetValue(keys, message, key);
        if (function == (IMP)_objc_msgForward) class_addMethod(*made, @selector(forwardInvocation:), (IMP)forward, "v@:@");
        class_addMethod(*made, message, function, method_getTypeEncoding(method));
    }
    if (object_getClass(object) == class) object_setClass(object, *made);
}
// Has the object tell of changes to the key. An object whose class has no method to set it stays as it is.
static void tell(id object, NSString *key) {
    Class made = made_class(object), class = made ? class_getSuperclass(made) : object_getClass(object);
    static const char *const names[] = {"set%K:", "_set%K:", "setIs%K:"};
    pthread_mutex_lock(&lock);
    for (int one = 0; one < 3; one++) {
        SEL message = _NSKeyMessage(names[one], key);
        Method method = taking(class, message, "?");
        if (!method) continue;
        char *type = method_copyArgumentType(method, 2);
        give(&made, class, object, message, method, setter(_NSKind(type)), key);
        free(type);
    }
    for (int one = 0; one < 11; one++) {
        SEL message = _NSKeyMessage(changes[one].name, key);
        Method method = taking(class, message, changes[one].takes);
        if (method) give(&made, class, object, message, method, changes[one].function, key);
    }
    pthread_mutex_unlock(&lock);
}

#pragma mark Tables

static const char table_key;
static __NSWatched *table_of(id object, BOOL make) {
    __NSWatched *table = objc_getAssociatedObject(object, &table_key);
    if (table || !make) return table;
    table = [__NSWatched new];
    table->object = object;
    table->watches = [NSMutableArray new];
    table->observations = [NSMutableArray new];
    objc_setAssociatedObject(object, &table_key, table, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [table release];
    return table;
}
// Gives the object its own class back once nothing watches it.
static void clean(__NSWatched *table) {
    id object = table->object;
    if (!object || [table->watches count] || [table->observations count]) return;
    Class made = object_getClass(object);
    if (made_class(object) == made) object_setClass(object, class_getSuperclass(made));
    table->object = nil;
    objc_setAssociatedObject(object, &table_key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation __NSWatched
- (void)dealloc {
    // The object is gone.
    pthread_mutex_lock(&lock);
    for (__NSWatch *watch in watches) watch->table = nil;
    pthread_mutex_unlock(&lock);
    [watches release];
    [observations release];
    [super dealloc];
}
@end

// Takes watches off their objects.
static void stop(NSArray *watches) {
    for (__NSWatch *watch in watches) {
        pthread_mutex_lock(&lock);
        __NSWatched *table = [watch->table retain];
        if (table) {
            watch->table = nil;
            [table->watches removeObjectIdenticalTo:watch];
            clean(table);
        }
        NSArray *beyond = watch->beyond;
        watch->beyond = nil;
        pthread_mutex_unlock(&lock);
        [table release];
        stop(beyond);
        [beyond release];
    }
}

@implementation __NSWatch
- (void)dealloc {
    objc_destroyWeak(&weak_observation);
    [key release];
    [rest release];
    [beyond release];
    [super dealloc];
}
@end
@implementation __NSObservation
- (void)dealloc {
    stop(watches);
    [watches release];
    objc_destroyWeak(&weak_object);
    if (!observer_is_plain) objc_destroyWeak(&weak_observer);
    [path release];
    [super dealloc];
}
@end

// The keys gone through on the way to a watch, as those that depend on one another would go on for ever.
struct way {
    const struct way *back;
    id object;
    NSString *path;
};
static void watch(__NSObservation *observation, id object, NSString *path, BOOL is_last, const struct way *back,
                  NSMutableArray *watches) {
    if (!object) return;
    for (const struct way *way = back; way; way = way->back)
        if (way->object == object && [way->path isEqualToString:path]) return;
    if ([object isKindOfClass:[NSArray class]] || [object isKindOfClass:[NSSet class]] ||
        [object isKindOfClass:[NSOrderedSet class]])
        [NSException raise:NSInvalidArgumentException
                    format:@"[%@ addObserver:forKeyPath:options:context:] is not supported. Key path: %@",
                           [object class], path];
    struct way way = {back, object, path};
    NSUInteger dot = [path rangeOfString:@"." options:NSLiteralSearch].location;
    __NSWatch *watch_ = [[__NSWatch new] autorelease];
    watch_->key = [(dot == NSNotFound ? path : [path substringToIndex:dot]) copy];
    watch_->rest = dot == NSNotFound ? nil : [[path substringFromIndex:dot + 1] copy];
    watch_->is_last = is_last && !watch_->rest;
    watch_->is_automatic = [[object class] automaticallyNotifiesObserversForKey:watch_->key];
    objc_storeWeakOrNil(&watch_->weak_observation, observation);
    [watches addObject:watch_];
    if (watch_->is_automatic) tell(object, watch_->key);
    pthread_mutex_lock(&lock);
    watch_->table = table_of(object, YES);
    [watch_->table->watches addObject:watch_];
    pthread_mutex_unlock(&lock);
    for (NSString *other in [[object class] keyPathsForValuesAffectingValueForKey:watch_->key])
        watch(observation, object, other, NO, &way, watches);
    if (!watch_->rest) return;
    NSMutableArray *beyond = [NSMutableArray new];
    watch_->beyond = beyond;
    watch(observation, [object valueForKey:watch_->key], watch_->rest, is_last, &way, beyond);
}

#pragma mark Changes

// One observation that a change is for.
struct told {
    struct told *next;
    __NSObservation *observation;
    __NSWatch *watch;
    BOOL is_exact;  // Whether the change is to the last key of the path, so that its kind is that of the change.
    id old;
};
// The changes of the thread that have begun and not ended, the last first.
struct change {
    struct change *next;
    id object;
    NSString *key;
    BOOL is_ours;  // Said by Foundation's own methods.
    NSKeyValueChange kind;
    NSIndexSet *indexes;
    NSKeyValueSetMutationKind set_kind;
    NSSet *objects;
    struct told *told;
};
static _Thread_local struct change *changes_now;

static id ordered(id value) {
    return [value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSOrderedSet class]] ? value : nil;
}
static id at(id value, NSIndexSet *indexes) {
    return [ordered(value) count] > [indexes lastIndex] ? [value objectsAtIndexes:indexes] : nil;
}
// What is in one set and the other, or only in the one.
static NSSet *less(NSSet *one, NSSet *other, BOOL both) {
    NSMutableSet *left = [[one mutableCopy] autorelease];
    if (both)
        [left intersectSet:other];
    else
        [left minusSet:other];
    return left;
}
static id value_of(struct change *change, struct told *told, BOOL is_new) {
    __NSObservation *observation = told->observation;
    if (told->is_exact && change->set_kind) {
        NSSet *now = [change->object valueForKey:change->key], *objects = change->objects;
        if (is_new) return change->kind == NSKeyValueChangeRemoval ? nil : objects;
        switch (change->set_kind) {
        case NSKeyValueUnionSetMutation: return nil;
        case NSKeyValueMinusSetMutation: return less(now, objects, YES);
        case NSKeyValueIntersectSetMutation:
        case NSKeyValueSetSetMutation: return less(now, objects, NO);
        }
    }
    if (told->is_exact && change->indexes) {
        if (change->kind == (is_new ? NSKeyValueChangeRemoval : NSKeyValueChangeInsertion)) return nil;
        return at([change->object valueForKey:change->key], change->indexes);
    }
    id object = objc_loadWeakRetained(&observation->weak_object);
    id value = [[[object valueForKeyPath:observation->path] retain] autorelease];
    [object release];
    return value ? value : [NSNull null];
}
static void notify(__NSObservation *observation, NSDictionary *change) {
    if (observation->is_over) return;
    id object = objc_loadWeakRetained(&observation->weak_object);
    id observer = observation->observer_is_plain ? [observation->observer retain]
                                                 : objc_loadWeakRetained(&observation->weak_observer);
    if (object)
        [observer observeValueForKeyPath:observation->path
                                ofObject:object
                                  change:change
                                 context:observation->context];
    [observer release];
    [object release];
}
static NSMutableDictionary *described(struct change *change, struct told *told) {
    NSKeyValueChange kind = told->is_exact ? change->kind : NSKeyValueChangeSetting;
    NSMutableDictionary *said = [NSMutableDictionary dictionaryWithObject:@(kind) forKey:NSKeyValueChangeKindKey];
    if (told->is_exact && change->indexes) [said setObject:change->indexes forKey:NSKeyValueChangeIndexesKey];
    if (told->old) [said setObject:told->old forKey:NSKeyValueChangeOldKey];
    return said;
}

static struct change *begin(id object, NSString *key, BOOL is_ours, NSKeyValueChange kind, id what,
                            NSKeyValueSetMutationKind set_kind) {
    struct change *change = calloc(1, sizeof(*change));
    *change = (struct change){changes_now, [object retain], [key copy], is_ours, kind};
    change->set_kind = set_kind;
    if (set_kind)
        change->objects = [what copy];
    else
        change->indexes = [what copy];
    changes_now = change;

    struct told **end = &change->told;
    pthread_mutex_lock(&lock);
    for (__NSWatch *watch in table_of(object, NO)->watches) {
        if (![watch->key isEqualToString:key]) continue;
        __NSObservation *observation = objc_loadWeakRetained(&watch->weak_observation);
        if (!observation) continue;
        struct told *told = calloc(1, sizeof(*told));
        *told = (struct told){NULL, observation, [watch retain], watch->is_last};
        *end = told;
        end = &told->next;
    }
    pthread_mutex_unlock(&lock);

    for (struct told *told = change->told; told; told = told->next)
        if (told->observation->options & NSKeyValueObservingOptionOld)
            told->old = [value_of(change, told, NO) retain];
    for (struct told *told = change->told; told; told = told->next) {
        if (told->observation->options & NSKeyValueObservingOptionPrior) {
            NSMutableDictionary *said = described(change, told);
            [said setObject:@YES forKey:NSKeyValueChangeNotificationIsPriorKey];
            notify(told->observation, said);
        }
        if (told->watch->rest) {
            pthread_mutex_lock(&lock);
            NSArray *beyond = told->watch->beyond;
            told->watch->beyond = nil;
            pthread_mutex_unlock(&lock);
            stop(beyond);
            [beyond release];
        }
    }
    return change;
}
static void drop(struct change *change) {
    for (struct told *told = change->told, *next; told; told = next) {
        next = told->next;
        [told->observation release];
        [told->watch release];
        [told->old release];
        free(told);
    }
    [change->key release];
    [change->indexes release];
    [change->objects release];
    [change->object release];
    free(change);
}
// Takes a change out of those of the thread.
static BOOL take(struct change *change) {
    for (struct change **at = &changes_now; *at; at = &(*at)->next) {
        if (*at != change) continue;
        *at = change->next;
        return YES;
    }
    return NO;
}
static void end(struct change *change) {
    if (!take(change)) return;
    // The value may be another now, so the rest of the path is watched there.
    for (struct told *told = change->told; told; told = told->next) {
        __NSWatch *one = told->watch;
        if (!one->rest || told->observation->is_over) continue;
        NSMutableArray *beyond = [NSMutableArray array];
        BOOL is_last = [told->observation->path hasSuffix:one->rest];
        watch(told->observation, [change->object valueForKey:one->key], one->rest, is_last, NULL, beyond);
        pthread_mutex_lock(&lock);
        NSArray *before = one->beyond;
        one->beyond = [beyond retain];
        pthread_mutex_unlock(&lock);
        stop(before);
        [before release];
    }
    for (struct told *told = change->told; told; told = told->next) {
        // An observation may watch the key in more than one way, but hears of the change once.
        BOOL is_told = NO;
        for (struct told *other = change->told; other != told; other = other->next)
            is_told = is_told || other->observation == told->observation;
        if (is_told || told->observation->is_over) continue;
        NSMutableDictionary *said = described(change, told);
        if (told->observation->options & NSKeyValueObservingOptionNew) {
            id new = value_of(change, told, YES);
            if (new) [said setObject:new forKey:NSKeyValueChangeNewKey];
        }
        notify(told->observation, said);
    }
    drop(change);
}

static const NSKeyValueChange kinds_of_sets[] = {
    [NSKeyValueUnionSetMutation] = NSKeyValueChangeInsertion,
    [NSKeyValueMinusSetMutation] = NSKeyValueChangeRemoval,
    [NSKeyValueIntersectSetMutation] = NSKeyValueChangeRemoval,
    [NSKeyValueSetSetMutation] = NSKeyValueChangeReplacement,
};

static void say(id object, NSString *key, NSKeyValueChange kind, id what, NSKeyValueSetMutationKind set_kind,
                void (^block)(void)) {
    BOOL says = NO;
    if (key && objc_getAssociatedObject(object, &table_key)) {
        pthread_mutex_lock(&lock);
        __NSWatched *table = table_of(object, NO);
        if (table)
            for (__NSWatch *watch in table->watches)
                if (watch->is_automatic && [watch->key isEqualToString:key]) says = YES;
        pthread_mutex_unlock(&lock);
    }
    for (struct change *change = changes_now; says && change; change = change->next)
        if (change->is_ours && change->object == object && [change->key isEqualToString:key]) says = NO;
    if (says && kind != NSKeyValueChangeSetting) {
        // A message may only look like one that changes a collection.
        id value = [object valueForKey:key];
        if (value && !(set_kind ? [value isKindOfClass:[NSSet class]] : ordered(value) != nil)) says = NO;
    }
    if (!says) return block();
    struct change *change = begin(object, key, YES, kind, what, set_kind);
    @try {
        block();
    } @catch (...) {
        if (take(change)) drop(change);
        @throw;
    }
    end(change);
}
void _NSSay(id object, NSString *key, NSKeyValueChange kind, id what, void (^change)(void)) {
    say(object, key, kind, what, 0, change);
}
void _NSSaySet(id object, NSString *key, NSKeyValueSetMutationKind kind, NSSet *what, void (^change)(void)) {
    say(object, key, kinds_of_sets[kind], what, kind, change);
}

static void will(id object, NSString *key, NSKeyValueChange kind, id what, NSKeyValueSetMutationKind set_kind) {
    if (objc_getAssociatedObject(object, &table_key)) begin(object, key, NO, kind, what, set_kind);
}
static void did(id object, NSString *key) {
    for (struct change *change = changes_now; change; change = change->next)
        if (!change->is_ours && change->object == object && [change->key isEqualToString:key]) return end(change);
}

#pragma mark Messages

@implementation NSObject (NSKeyValueObserving)
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    [NSException raise:NSInternalInconsistencyException
                format:@"%@: An -observeValueForKeyPath:ofObject:change:context: message was received but not "
                       @"handled.\nKey path: %@\nObserved object: %@\nChange: %@\nContext: %p",
                       self, path, object, change, context];
}
@end

@implementation NSObject (NSKeyValueObserverRegistration)
- (void)addObserver:(NSObject *)observer
         forKeyPath:(NSString *)path
            options:(NSKeyValueObservingOptions)options
            context:(void *)context {
    CHECK(path, "there is no key path");
    if (!observer) return;
    __NSObservation *observation = [__NSObservation new];
    observation->object = self;
    observation->observer = observer;
    objc_storeWeakOrNil(&observation->weak_object, self);
    observation->observer_is_plain = objc_storeWeakOrNil(&observation->weak_observer, observer) == nil;
    observation->path = [path copy];
    observation->options = options;
    observation->context = context;
    NSMutableArray *watches = [NSMutableArray new];
    observation->watches = watches;
    @try {
        watch(observation, self, observation->path, YES, NULL, watches);
    } @catch (...) {
        [observation release];
        @throw;
    }
    pthread_mutex_lock(&lock);
    [table_of(self, YES)->observations addObject:observation];
    pthread_mutex_unlock(&lock);
    if (options & NSKeyValueObservingOptionInitial) {
        struct change change = {.object = self, .kind = NSKeyValueChangeSetting};
        struct told told = {.observation = observation};
        NSMutableDictionary *said = described(&change, &told);
        if (options & NSKeyValueObservingOptionNew)
            [said setObject:value_of(&change, &told, YES) forKey:NSKeyValueChangeNewKey];
        notify(observation, said);
    }
    [observation release];
}
static void leave(id object, id observer, NSString *path, BOOL has_context, void *context) {
    __NSObservation *found = nil;
    pthread_mutex_lock(&lock);
    __NSWatched *table = [table_of(object, NO) retain];
    if (table)
        for (__NSObservation *one in [table->observations reverseObjectEnumerator])
            if (one->observer == observer && [one->path isEqualToString:path] &&
                (!has_context || one->context == context)) {
                found = [one retain];
                break;
            }
    if (found) {
        found->is_over = YES;
        [table->observations removeObjectIdenticalTo:found];
    }
    pthread_mutex_unlock(&lock);
    if (found) stop(found->watches);
    pthread_mutex_lock(&lock);
    if (table) clean(table);
    pthread_mutex_unlock(&lock);
    [table release];
    if (!found)
        [NSException raise:NSRangeException
                    format:@"Cannot remove an observer <%s %p> for the key path \"%@\" from <%s %p> because it is "
                           @"not registered as an observer.",
                           object_getClassName(observer), observer, path, class_getName([object class]), object];
    [found release];
}
- (void)removeObserver:(NSObject *)observer forKeyPath:(NSString *)path context:(void *)context {
    leave(self, observer, path, YES, context);
}
- (void)removeObserver:(NSObject *)observer forKeyPath:(NSString *)path {
    leave(self, observer, path, NO, NULL);
}
@end

@implementation NSArray (NSKeyValueObserverRegistration)
- (void)addObserver:(NSObject *)observer
    toObjectsAtIndexes:(NSIndexSet *)indexes
            forKeyPath:(NSString *)path
               options:(NSKeyValueObservingOptions)options
               context:(void *)context {
    for (id one in [self objectsAtIndexes:indexes])
        [one addObserver:observer forKeyPath:path options:options context:context];
}
- (void)removeObserver:(NSObject *)observer
    fromObjectsAtIndexes:(NSIndexSet *)indexes
              forKeyPath:(NSString *)path
                 context:(void *)context {
    for (id one in [self objectsAtIndexes:indexes]) [one removeObserver:observer forKeyPath:path context:context];
}
- (void)removeObserver:(NSObject *)observer
    fromObjectsAtIndexes:(NSIndexSet *)indexes
              forKeyPath:(NSString *)path {
    for (id one in [self objectsAtIndexes:indexes]) [one removeObserver:observer forKeyPath:path];
}
@end

@implementation NSObject (NSKeyValueObserverNotification)
- (void)willChangeValueForKey:(NSString *)key {
    will(self, key, NSKeyValueChangeSetting, nil, 0);
}
- (void)didChangeValueForKey:(NSString *)key {
    did(self, key);
}
- (void)willChange:(NSKeyValueChange)kind valuesAtIndexes:(NSIndexSet *)indexes forKey:(NSString *)key {
    will(self, key, kind, indexes, 0);
}
- (void)didChange:(NSKeyValueChange)kind valuesAtIndexes:(NSIndexSet *)indexes forKey:(NSString *)key {
    did(self, key);
}
- (void)willChangeValueForKey:(NSString *)key
              withSetMutation:(NSKeyValueSetMutationKind)kind
                 usingObjects:(NSSet *)objects {
    CHECK(kind >= NSKeyValueUnionSetMutation && kind <= NSKeyValueSetSetMutation, "there is no such change to a set");
    will(self, key, kinds_of_sets[kind], objects, kind);
}
- (void)didChangeValueForKey:(NSString *)key
             withSetMutation:(NSKeyValueSetMutationKind)kind
                usingObjects:(NSSet *)objects {
    did(self, key);
}
@end

@implementation NSObject (NSKeyValueObservingCustomization)
+ (NSSet *)keyPathsForValuesAffectingValueForKey:(NSString *)key {
    SEL message = _NSKeyMessage("keyPathsForValuesAffecting%K", key);
    if (!class_getClassMethod(self, message)) return [NSSet set];
    return ((id(*)(id, SEL))objc_msgSend)(self, message);
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    SEL message = _NSKeyMessage("automaticallyNotifiesObserversOf%K", key);
    return !class_getClassMethod(self, message) || ((BOOL(*)(id, SEL))objc_msgSend)(self, message);
}
- (void *)observationInfo {
    return objc_getAssociatedObject(self, &table_key);
}
- (void)setObservationInfo:(void *)info {
    // Those who keep this pointer give back what they were given, which is kept here all the same.
}
@end
