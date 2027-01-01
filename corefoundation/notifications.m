// SPDX-License-Identifier: Apache-2.0
// Notifications within a program: what one part tells any others that asked for it, without knowing them.
// CoreFoundation's local center and the default one of NSNotificationCenter are one and the same.
#include "center.h"
#include <objc/message.h>
#include <objc/runtime.h>

extern id objc_storeWeakOrNil(id *place, id object);
extern id objc_loadWeakRetained(id *place);
extern void objc_destroyWeak(id *place);

#pragma mark A notification

@interface __NSMadeNotification : NSNotification {
    NSString *_name;
    id _object;
    NSDictionary *_info;
}
@end

@implementation NSNotification
+ (id)allocWithZone:(struct _NSZone *)zone {
    return class_createInstance(self == [NSNotification class] ? [__NSMadeNotification class] : self, 0);
}
+ (instancetype)notificationWithName:(NSString *)name object:(id)object {
    return [self notificationWithName:name object:object userInfo:nil];
}
+ (instancetype)notificationWithName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info {
    return [[[self alloc] initWithName:name object:object userInfo:info] autorelease];
}
- (instancetype)initWithName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info {
    ABSTRACT;
}
- (NSString *)name {
    ABSTRACT;
}
- (id)object {
    ABSTRACT;
}
- (NSDictionary *)userInfo {
    ABSTRACT;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
- (NSUInteger)hash {
    return [[self name] hash];
}
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (![other isKindOfClass:[NSNotification class]] || ![[self name] isEqual:[other name]]) return NO;
    id object = [self object], info = [self userInfo];
    return (object == [other object] || [object isEqual:[other object]]) &&
           (info == [other userInfo] || [info isEqual:[other userInfo]]);
}
- (NSString *)description {
    CFMutableStringRef text = CFStringCreateMutable(NULL, 0);
    CFStringAppendFormat(text, NULL, CFSTR("%s %p {name = %@"), object_getClassName(self), self, [self name]);
    if ([self object]) CFStringAppendFormat(text, NULL, CFSTR("; object = %@"), [self object]);
    if ([self userInfo]) CFStringAppendFormat(text, NULL, CFSTR("; userInfo = %@"), [self userInfo]);
    CFStringAppend(text, CFSTR("}"));
    return [(id)text autorelease];
}
@end

@implementation __NSMadeNotification
- (instancetype)initWithName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info {
    CHECK(name, "the notification has no name");
    _name = [name copy];
    _object = [object retain];
    _info = [info retain];
    return self;
}
- (void)dealloc {
    [_name release];
    [_object release];
    [_info release];
    [super dealloc];
}
- (NSString *)name {
    return _name;
}
- (id)object {
    return _object;
}
- (NSDictionary *)userInfo {
    return _info;
}
@end

#pragma mark Those who asked

@implementation __NSObserver
- (void)dealloc {
    if (message && !is_plain) objc_destroyWeak(&weak);
    [name release];
    [block release];
    [queue release];
    [super dealloc];
}
@end

static struct center *new_center(void) {
    struct center *center = calloc(1, sizeof(*center));
    center->lock = OS_UNFAIR_LOCK_INIT;
    center->by_name =
        CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    center->by_observer = CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
    return center;
}
static const void *named(NSString *name) { return name ? (const void *)name : (const void *)kCFNull; }

static void put(CFMutableDictionaryRef under, const void *key, __NSObserver *one) {
    CFMutableArrayRef there = (CFMutableArrayRef)CFDictionaryGetValue(under, key);
    if (!there) {
        there = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFDictionarySetValue(under, key, there);
        CFRelease(there);
    }
    CFArrayAppendValue(there, one);
}
static void drop(CFMutableDictionaryRef under, const void *key, __NSObserver *one) {
    CFMutableArrayRef there = (CFMutableArrayRef)CFDictionaryGetValue(under, key);
    if (!there) return;
    for (CFIndex at = CFArrayGetCount(there); at-- > 0;)
        if (CFArrayGetValueAtIndex(there, at) == one) CFArrayRemoveValueAtIndex(there, at);
    if (!CFArrayGetCount(there)) CFDictionaryRemoveValue(under, key);
}
static void add(struct center *center, __NSObserver *one) {
    os_unfair_lock_lock(&center->lock);
    one->number = center->number++;
    put(center->by_name, named(one->name), one);
    put(center->by_observer, one->observer, one);
    os_unfair_lock_unlock(&center->lock);
}
// Takes away those of an observer, or of these the ones for a name and an object.
static void discard(struct center *center, const void *observer, NSString *name, const void *object) {
    // They may be the last to hold what they hold, which may ask of the center when it goes.
    CFMutableArrayRef gone = NULL;
    os_unfair_lock_lock(&center->lock);
    CFArrayRef there = CFDictionaryGetValue(center->by_observer, observer);
    for (CFIndex at = there ? CFArrayGetCount(there) : 0; at-- > 0;) {
        __NSObserver *one = (__NSObserver *)CFArrayGetValueAtIndex(there, at);
        if ((object && one->object != object) || (name && ![name isEqual:one->name])) continue;
        if (!gone) gone = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFArrayAppendValue(gone, one);
    }
    for (CFIndex at = gone ? CFArrayGetCount(gone) : 0; at-- > 0;) {
        __NSObserver *one = (__NSObserver *)CFArrayGetValueAtIndex(gone, at);
        one->is_over = YES;
        drop(center->by_name, named(one->name), one);
        drop(center->by_observer, observer, one);
    }
    os_unfair_lock_unlock(&center->lock);
    if (gone) CFRelease(gone);
}

#pragma mark Telling them

@interface NSObject (NSOperations)
+ (id)currentQueue;
+ (id)blockOperationWithBlock:(void (^)(void))block;
- (void)addOperations:(NSArray *)operations waitUntilFinished:(BOOL)waits;
@end

static void collect(CFMutableArrayRef all, CFArrayRef there, const void *object) {
    for (CFIndex at = 0, count = there ? CFArrayGetCount(there) : 0; at < count; at++) {
        __NSObserver *one = (__NSObserver *)CFArrayGetValueAtIndex(there, at);
        if (!one->object || one->object == object) CFArrayAppendValue(all, one);
    }
}
static CFComparisonResult ordered(const void *one, const void *other, void *context) {
    uint64_t a = ((__NSObserver *)one)->number, b = ((__NSObserver *)other)->number;
    return a < b ? kCFCompareLessThan : a > b ? kCFCompareGreaterThan : kCFCompareEqualTo;
}
void _CFCenterTell(NSNotificationCenter *center, __NSObserver *one, NSNotification *notification) {
    if (one->function) {
        one->function((CFNotificationCenterRef)center, (void *)one->observer, (CFStringRef)[notification name],
                      [notification object], (CFDictionaryRef)[notification userInfo]);
    } else if (one->block) {
        Class queues = one->queue ? objc_getClass("NSOperationQueue") : Nil;
        if (!queues || [queues currentQueue] == one->queue) return one->block(notification);
        id operation = [objc_getClass("NSBlockOperation") blockOperationWithBlock:^{ one->block(notification); }];
        CFArrayRef only = CFArrayCreate(NULL, (const void **)&operation, 1, &kCFTypeArrayCallBacks);
        [one->queue addOperations:(NSArray *)only waitUntilFinished:YES];
        CFRelease(only);
    } else {
        id observer = one->is_plain ? [(id)one->observer retain] : objc_loadWeakRetained(&one->weak);
        ((void (*)(id, SEL, id))objc_msgSend)(observer, one->message, notification);
        [observer release];
    }
}
CFArrayRef _CFCenterCopyObservers(struct center *center, NSString *name, const void *object) {
    CFMutableArrayRef all = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    os_unfair_lock_lock(&center->lock);
    CFArrayRef any = CFDictionaryGetValue(center->by_name, kCFNull);
    collect(all, CFDictionaryGetValue(center->by_name, name), object);
    collect(all, any, object);
    os_unfair_lock_unlock(&center->lock);
    CFIndex count = CFArrayGetCount(all);
    if (any && count > 1) CFArraySortValues(all, CFRangeMake(0, count), ordered, NULL);
    return all;
}
bool _CFCenterHasName(struct center *center, NSString *name) {
    os_unfair_lock_lock(&center->lock);
    bool has = CFDictionaryContainsKey(center->by_name, named(name));
    os_unfair_lock_unlock(&center->lock);
    return has;
}
static void post(NSNotificationCenter *center, struct center *its, NSNotification *notification) {
    CFArrayRef all = _CFCenterCopyObservers(its, [notification name], [notification object]);
    @try {
        for (CFIndex at = 0, count = CFArrayGetCount(all); at < count; at++) {
            __NSObserver *one = (__NSObserver *)CFArrayGetValueAtIndex(all, at);
            if (!one->is_over) _CFCenterTell(center, one, notification);
        }
    } @finally { CFRelease(all); }
}

@implementation NSNotificationCenter
static CFTypeID center_type(void) {
    static CFTypeID type;
    static dispatch_once_t once;
    static const CFRuntimeClass class = {.className = "CFNotificationCenter"};
    dispatch_once(&once, ^{ type = _CFRuntimeRegisterClass(&class); });
    return type;
}
+ (NSNotificationCenter *)defaultCenter {
    static NSNotificationCenter *center;
    static dispatch_once_t once;
    dispatch_once(&once,
                  ^{ center = [self == [NSNotificationCenter class] ? self : [NSNotificationCenter class] new]; });
    return center;
}
- (instancetype)init {
    if ((self = [super init])) _center = new_center();
    return self;
}
- (void)dealloc {
    if (_center) {
        CFRelease(_center->by_name);
        CFRelease(_center->by_observer);
        free(_center);
    }
    [super dealloc];
}
- (CFTypeID)_cfTypeID {
    return center_type();
}

- (void)_add:(__NSObserver *)one {
    add(_center, one);
}
- (void)_discard:(const void *)observer name:(NSString *)name object:(const void *)object {
    discard(_center, observer, name, object);
}

- (void)addObserver:(id)observer selector:(SEL)message name:(NSString *)name object:(id)object {
    CHECK(observer, "there is no observer");
    CHECK(message, "there is no message");
    __NSObserver *one = [__NSObserver new];
    one->observer = observer;
    one->message = message;
    one->is_plain = objc_storeWeakOrNil(&one->weak, observer) == nil;
    one->name = [name copy];
    one->object = object;
    [self _add:one];
    [one release];
}
- (id)addObserverForName:(NSString *)name
                  object:(id)object
                   queue:(id)queue
              usingBlock:(void (^)(NSNotification *))block {
    CHECK(block, "there is no block");
    __NSObserver *one = [__NSObserver new];
    one->observer = one;
    one->block = [block copy];
    one->queue = [queue retain];
    one->name = [name copy];
    one->object = object;
    [self _add:one];
    return [one autorelease];
}
- (void)removeObserver:(id)observer {
    if (observer) [self _discard:observer name:nil object:NULL];
}
- (void)removeObserver:(id)observer name:(NSString *)name object:(id)object {
    if (observer) [self _discard:observer name:name object:object];
}
- (void)_post:(NSString *)name object:(id)object info:(NSDictionary *)info options:(CFOptionFlags)options {
    [self postNotificationName:name object:object userInfo:info];
}
- (void)postNotification:(NSNotification *)notification {
    CHECK(notification, "there is no notification");
    post(self, _center, notification);
}
- (void)postNotificationName:(NSString *)name object:(id)object {
    [self postNotificationName:name object:object userInfo:nil];
}
- (void)postNotificationName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info {
    NSNotification *notification = [[NSNotification alloc] initWithName:name object:object userInfo:info];
    @try {
        [self postNotification:notification];
    } @finally { [notification release]; }
}

#pragma mark CoreFoundation's functions

CFTypeID CFNotificationCenterGetTypeID(void) { return center_type(); }
CFNotificationCenterRef CFNotificationCenterGetLocalCenter(void) {
    return (CFNotificationCenterRef)[NSNotificationCenter defaultCenter];
}
void CFNotificationCenterAddObserver(CFNotificationCenterRef center, const void *observer,
                                     CFNotificationCallback function, CFStringRef name, const void *object,
                                     CFNotificationSuspensionBehavior behavior) {
    __NSObserver *one = [__NSObserver new];
    one->observer = observer;
    one->function = function;
    one->name = [(NSString *)name copy];
    one->object = object;
    one->behavior = behavior;
    [(NSNotificationCenter *)center _add:one];
    [one release];
}
void CFNotificationCenterRemoveObserver(CFNotificationCenterRef center, const void *observer, CFStringRef name,
                                        const void *object) {
    [(NSNotificationCenter *)center _discard:observer name:(NSString *)name object:object];
}
void CFNotificationCenterRemoveEveryObserver(CFNotificationCenterRef center, const void *observer) {
    [(NSNotificationCenter *)center _discard:observer name:nil object:NULL];
}
void CFNotificationCenterPostNotificationWithOptions(CFNotificationCenterRef center, CFStringRef name,
                                                     const void *object, CFDictionaryRef info, CFOptionFlags options) {
    [(NSNotificationCenter *)center _post:(NSString *)name object:(id)object info:(NSDictionary *)info options:options];
}
void CFNotificationCenterPostNotification(CFNotificationCenterRef center, CFStringRef name, const void *object,
                                          CFDictionaryRef info, Boolean immediately) {
    CFNotificationCenterPostNotificationWithOptions(center, name, object, info,
                                                    immediately ? kCFNotificationDeliverImmediately : 0);
}
@end
