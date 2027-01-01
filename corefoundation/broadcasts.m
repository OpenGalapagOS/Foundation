// SPDX-License-Identifier: Apache-2.0
// The centers that other programs post to. The one for names alone is that of <notify.h>, and what the distributed one
// has in it comes through the service distnoted. Both tell their observers from the main run loop.
#include "center.h"
#include "xpc_values.h"
#include <dispatch/dispatch.h>
#include <notify.h>
#include <pthread.h>
#include <stdlib.h>
#include <xpc/broadcast.h>

// What its observers want from outside. Only one thread at a time changes it.
struct outside {
    pthread_mutex_t lock;
    CFMutableDictionaryRef names; // what is watched, each with a number of the center's own
};
#define OUTSIDE {.lock = PTHREAD_MUTEX_INITIALIZER}

// Watches the names that have observers, and no others. `name` is one that may be new, and the null stands for all.
static void match(struct outside *outside, struct center *center, CFTypeRef name, int (*begin)(CFTypeRef name),
                  void (*end)(CFTypeRef name, int number)) {
    pthread_mutex_lock(&outside->lock);
    if (!outside->names) {
        outside->names =
            CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    }
    if (name && !CFDictionaryContainsKey(outside->names, name) &&
        _CFCenterHasName(center, name == kCFNull ? nil : (NSString *)name)) {
        int token = begin(name);
        CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &token);
        CFDictionarySetValue(outside->names, name, number);
        CFRelease(number);
    }
    CFIndex count = CFDictionaryGetCount(outside->names);
    const void **names = malloc((count + 1) * sizeof(*names));
    CFDictionaryGetKeysAndValues(outside->names, names, NULL);
    for (CFIndex at = 0; at < count; at++) {
        if (_CFCenterHasName(center, names[at] == kCFNull ? nil : (NSString *)names[at])) continue;
        int token = 0;
        CFNumberGetValue(CFDictionaryGetValue(outside->names, names[at]), kCFNumberIntType, &token);
        end(names[at], token);
        CFDictionaryRemoveValue(outside->names, names[at]);
    }
    free(names);
    pthread_mutex_unlock(&outside->lock);
}

extern id objc_storeWeakOrNil(id *place, id object);

#pragma mark Names alone

@interface __NSDarwinNotificationCenter : NSNotificationCenter
@end
@implementation __NSDarwinNotificationCenter {
    struct outside _outside;
}
+ (instancetype)center {
    static __NSDarwinNotificationCenter *center;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        center = [self new];
        center->_outside = (struct outside)OUTSIDE;
    });
    return center;
}
static int begin_name(CFTypeRef name) {
    char *text = _CFXPCCreateText(name);
    int token = NOTIFY_TOKEN_INVALID;
    CFRetain(name); // for as long as the program runs: a name is small, and one may still be on its way
    if (text) {
        notify_register_dispatch(text, &token, dispatch_get_main_queue(), ^(int which) {
            NSNotification *notification = [[NSNotification alloc] initWithName:(id)name object:nil userInfo:nil];
            [[__NSDarwinNotificationCenter center] _tellAll:notification];
            [notification release];
        });
    }
    free(text);
    return token;
}
static void end_name(CFTypeRef name, int token) {
    if (token != NOTIFY_TOKEN_INVALID) notify_cancel(token);
}
- (void)_tellAll:(NSNotification *)notification {
    [super postNotification:notification];
}
- (void)_add:(__NSObserver *)one {
    if (!one->name) return;
    one->object = NULL;
    NSString *name = [one->name retain];
    [super _add:one];
    match(&_outside, _center, name, begin_name, end_name);
    [name release];
}
- (void)_discard:(const void *)observer name:(NSString *)name object:(const void *)object {
    [super _discard:observer name:name object:NULL];
    match(&_outside, _center, NULL, begin_name, end_name);
}
- (void)_post:(NSString *)name object:(id)object info:(NSDictionary *)info options:(CFOptionFlags)options {
    char *text = name ? _CFXPCCreateText((CFStringRef)name) : NULL;
    if (text) notify_post(text);
    free(text);
}
- (void)postNotification:(NSNotification *)notification {
    [self _post:[notification name] object:nil info:nil options:0];
}
@end

CFNotificationCenterRef CFNotificationCenterGetDarwinNotifyCenter(void) {
    return (CFNotificationCenterRef)[__NSDarwinNotificationCenter center];
}

#pragma mark With something in them

NSString *const NSLocalNotificationCenterType = (NSString *)CFSTR("NSLocalNotificationCenterType");

// A notification that waits until its observer wants to be told again.
@interface __NSHeldNotification : NSObject {
  @public
    __NSObserver *one;
    NSNotification *notification;
}
@end
@implementation __NSHeldNotification
- (void)dealloc {
    [one release];
    [notification release];
    [super dealloc];
}
@end

@interface NSDistributedNotificationCenter : NSNotificationCenter
@end
@implementation NSDistributedNotificationCenter {
    struct outside _outside;
    os_unfair_lock _lock;        // of what follows
    CFMutableSetRef _objects;    // The strings that observers asked for. Equal ones are the same one here.
    CFMutableArrayRef _held;     // What waits, in its order.
    BOOL _suspended;
}
+ (NSDistributedNotificationCenter *)defaultCenter {
    static NSDistributedNotificationCenter *center;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        center = [[NSDistributedNotificationCenter class] new];
        center->_outside = (struct outside)OUTSIDE;
        center->_lock = OS_UNFAIR_LOCK_INIT;
        center->_objects = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
        center->_held = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        xpc_broadcast_set_handler(^(const char *name, const char *object, xpc_object_t info, uint64_t flags) {
            [NSDistributedNotificationCenter _came:name about:object with:info options:flags];
        });
    });
    return center;
}
+ (NSDistributedNotificationCenter *)notificationCenterForType:(NSString *)type {
    CHECK([type isEqual:NSLocalNotificationCenterType], "there is no such type of center");
    return [self defaultCenter];
}

#pragma mark Those who asked

static int begin_all_of(CFTypeRef name) {
    char *text = name == kCFNull ? NULL : _CFXPCCreateText(name);
    if (name == kCFNull || text) xpc_broadcast_watch(text, true);
    free(text);
    return 0;
}
static void end_all_of(CFTypeRef name, int number) {
    char *text = name == kCFNull ? NULL : _CFXPCCreateText(name);
    if (name == kCFNull || text) xpc_broadcast_watch(text, false);
    free(text);
}
// The one of these strings that observers have, or if there is none and it is `new`, this one from now on.
- (const void *)_known:(const void *)object new:(BOOL)new {
    if (!object) return NULL;
    os_unfair_lock_lock(&_lock);
    const void *known = CFSetGetValue(_objects, object);
    if (!known && new) {
        known = CFStringCreateCopy(NULL, object);
        CFSetAddValue(_objects, known);
        CFRelease(known);
    }
    os_unfair_lock_unlock(&_lock);
    return known;
}
- (void)_add:(__NSObserver *)one {
    CFTypeRef name = one->name ? CFRetain(one->name) : CFRetain(kCFNull);
    CHECK(!one->object || [(id)one->object isKindOfClass:[NSString class]], "the object is not a string");
    one->object = [self _known:one->object new:YES];
    if (!one->behavior) one->behavior = CFNotificationSuspensionBehaviorCoalesce;
    [super _add:one];
    match(&_outside, _center, name, begin_all_of, end_all_of);
    CFRelease(name);
}
- (void)_discard:(const void *)observer name:(NSString *)name object:(const void *)object {
    const void *known = [self _known:object new:NO];
    if (object && !known) return;
    [super _discard:observer name:name object:known];
    match(&_outside, _center, NULL, begin_all_of, end_all_of);
}
- (void)addObserver:(id)observer
              selector:(SEL)message
                  name:(NSString *)name
                object:(NSString *)object
    suspensionBehavior:(NSUInteger)behavior {
    CHECK(observer && message, "there is no observer, or no message");
    __NSObserver *one = [__NSObserver new];
    one->observer = observer;
    one->message = message;
    one->is_plain = objc_storeWeakOrNil(&one->weak, observer) == nil;
    one->name = [name copy];
    one->object = object;
    one->behavior = behavior;
    [self _add:one];
    [one release];
}

#pragma mark Posting

- (void)_post:(NSString *)name object:(id)object info:(NSDictionary *)info options:(CFOptionFlags)options {
    CHECK(name, "the notification has no name");
    CHECK(!object || [object isKindOfClass:[NSString class]], "the object is not a string");
    char *text = _CFXPCCreateText((CFStringRef)name);
    char *about = object ? _CFXPCCreateText((CFStringRef)object) : NULL;
    xpc_object_t with = info ? _CFXPCCreateValue(info) : NULL;
    if (text) xpc_broadcast_send(text, about, with, options);
    if (with) xpc_release(with);
    free(about);
    free(text);
}
- (void)postNotification:(NSNotification *)notification {
    CHECK(notification, "there is no notification");
    [self _post:[notification name] object:[notification object] info:[notification userInfo] options:0];
}
- (void)postNotificationName:(NSString *)name object:(NSString *)object {
    [self _post:name object:object info:nil options:0];
}
- (void)postNotificationName:(NSString *)name object:(NSString *)object userInfo:(NSDictionary *)info {
    [self _post:name object:object info:info options:0];
}
- (void)postNotificationName:(NSString *)name
                      object:(NSString *)object
                    userInfo:(NSDictionary *)info
          deliverImmediately:(BOOL)immediately {
    [self _post:name object:object info:info options:immediately ? kCFNotificationDeliverImmediately : 0];
}
- (void)postNotificationName:(NSString *)name
                      object:(NSString *)object
                    userInfo:(NSDictionary *)info
                     options:(NSUInteger)options {
    [self _post:name object:object info:info options:options];
}

#pragma mark Telling them

+ (void)_came:(const char *)name about:(const char *)object with:(xpc_object_t)info options:(uint64_t)options {
    CFStringRef text = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
    CFStringRef about = object ? CFStringCreateWithCString(NULL, object, kCFStringEncodingUTF8) : NULL;
    CFDictionaryRef with = info ? _CFXPCCreateObject(info) : NULL;
    if (text) {
        NSNotification *notification = [[NSNotification alloc] initWithName:(NSString *)text
                                                                     object:(id)about
                                                                   userInfo:(NSDictionary *)with];
        dispatch_async(dispatch_get_main_queue(), ^{ [[self defaultCenter] _tellAll:notification options:options]; });
        [notification release];
        CFRelease(text);
    }
    if (about) CFRelease(about);
    if (with) CFRelease(with);
}
// Whether it waits. One that is to be told at once has what waited before it told first.
- (BOOL)_hold:(NSNotification *)notification for:(__NSObserver *)one options:(uint64_t)options {
    if (one->behavior == CFNotificationSuspensionBehaviorDeliverImmediately ||
        options & kCFNotificationDeliverImmediately) {
        [self _tellHeld:one];
        return NO;
    }
    os_unfair_lock_lock(&_lock);
    BOOL waits = _suspended;
    __NSHeldNotification *old = nil;
    if (waits && one->behavior != CFNotificationSuspensionBehaviorDrop) {
        BOOL is_last = one->behavior == CFNotificationSuspensionBehaviorCoalesce; // Only the last one of a kind waits.
        for (CFIndex at = is_last ? CFArrayGetCount(_held) : 0; at-- > 0;) {
            __NSHeldNotification *held = (id)CFArrayGetValueAtIndex(_held, at);
            id object = [notification object];
            if (held->one == one && [[held->notification name] isEqual:[notification name]] &&
                (object == [held->notification object] || [object isEqual:[held->notification object]])) {
                old = [held retain];
                CFArrayRemoveValueAtIndex(_held, at);
                break;
            }
        }
        __NSHeldNotification *held = [__NSHeldNotification new];
        held->one = [one retain];
        held->notification = [notification retain];
        CFArrayAppendValue(_held, held);
        [held release];
    }
    os_unfair_lock_unlock(&_lock);
    [old release];
    return waits;
}
// Tells what waits for one, or for all.
- (void)_tellHeld:(__NSObserver *)only {
    CFMutableArrayRef now = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    os_unfair_lock_lock(&_lock);
    for (CFIndex at = 0; at < CFArrayGetCount(_held);) {
        __NSHeldNotification *held = (id)CFArrayGetValueAtIndex(_held, at);
        if (only && held->one != only) {
            at++;
            continue;
        }
        CFArrayAppendValue(now, held);
        CFArrayRemoveValueAtIndex(_held, at);
    }
    os_unfair_lock_unlock(&_lock);
    for (CFIndex at = 0, count = CFArrayGetCount(now); at < count; at++) {
        __NSHeldNotification *held = (id)CFArrayGetValueAtIndex(now, at);
        if (!held->one->is_over) _CFCenterTell(self, held->one, held->notification);
    }
    CFRelease(now);
}
- (void)_tellAll:(NSNotification *)notification options:(uint64_t)options {
    const void *object = [self _known:[notification object] new:NO];
    CFArrayRef all = _CFCenterCopyObservers(_center, [notification name], object);
    for (CFIndex at = 0, count = CFArrayGetCount(all); at < count; at++) {
        __NSObserver *one = (__NSObserver *)CFArrayGetValueAtIndex(all, at);
        if (!one->is_over && ![self _hold:notification for:one options:options] && !one->is_over) {
            _CFCenterTell(self, one, notification);
        }
    }
    CFRelease(all);
}
- (BOOL)suspended {
    os_unfair_lock_lock(&_lock);
    BOOL is = _suspended;
    os_unfair_lock_unlock(&_lock);
    return is;
}
- (void)setSuspended:(BOOL)suspended {
    os_unfair_lock_lock(&_lock);
    _suspended = suspended;
    os_unfair_lock_unlock(&_lock);
    if (!suspended) [self _tellHeld:nil];
}
@end

CFNotificationCenterRef CFNotificationCenterGetDistributedCenter(void) {
    return (CFNotificationCenterRef)[NSDistributedNotificationCenter defaultCenter];
}
