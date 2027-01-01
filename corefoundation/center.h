// SPDX-License-Identifier: Apache-2.0
// A center of notifications, for those that get them from other programs.
#pragma once
#include "classes.h"
#include <os/lock.h>

// One that asked for notifications. It is what `addObserverForName:` gives, and then its own observer.
@interface __NSObserver : NSObject {
  @public
    const void *observer; // Only to compare, except for CoreFoundation, whose functions are given it.
    id weak;
    BOOL is_plain, is_over;
    NSString *name;
    const void *object; // Only to compare.
    SEL message;
    CFNotificationCallback function;
    void (^block)(NSNotification *);
    id queue;
    uint64_t number; // Its place among all that asked.
    CFNotificationSuspensionBehavior behavior; // For a center that other programs post to.
}
@end

struct center {
    os_unfair_lock lock;
    CFMutableDictionaryRef by_name;     // Arrays of those that asked. Those that asked for any name are at a null.
    CFMutableDictionaryRef by_observer; // The same ones once more, by who they are.
    uint64_t number;
};

// All that is asked of a center comes to the first two, and what CoreFoundation is to post to the last.
@interface NSNotificationCenter (observers)
- (void)_add:(__NSObserver *)one;
- (void)_discard:(const void *)observer name:(NSString *)name object:(const void *)object;
- (void)_post:(NSString *)name object:(id)object info:(NSDictionary *)info options:(CFOptionFlags)options;
@end

// Those for a name and an object, in the order they asked.
CF_PRIVATE CFArrayRef _CFCenterCopyObservers(struct center *center, NSString *name, const void *object);
CF_PRIVATE bool _CFCenterHasName(struct center *center, NSString *name);
CF_PRIVATE void _CFCenterTell(NSNotificationCenter *center, __NSObserver *one, NSNotification *notification);
