// SPDX-License-Identifier: Apache-2.0
// Notifications that wait for the run loop, and become one where several say the same.
#import "threads.h"

@interface __NSWaiting : NSObject {
  @public
    NSNotification *_notification;
    NSArray *_modes;
    NSPostingStyle _style;
}
@end
@implementation __NSWaiting
- (void)dealloc {
    [_notification release];
    [_modes release];
    [super dealloc];
}
@end

@implementation NSNotificationQueue {
    NSNotificationCenter *_center;
    NSMutableArray<__NSWaiting *> *_waiting;
    CFRunLoopObserverRef _observer;
}
+ (NSNotificationQueue *)defaultQueue {
    NSMutableDictionary *own = [NSThread currentThread].threadDictionary;
    NSNotificationQueue *queue = own[@"NSDefaultNotificationQueue"];
    if (!queue) {
        queue = [[[self alloc] init] autorelease];
        own[@"NSDefaultNotificationQueue"] = queue;
    }
    return queue;
}
- (instancetype)init {
    return [self initWithNotificationCenter:[NSNotificationCenter defaultCenter]];
}
- (instancetype)initWithNotificationCenter:(NSNotificationCenter *)center {
    if ((self = [super init])) {
        _center = [center retain];
        _waiting = [NSMutableArray new];
    }
    return self;
}
- (void)dealloc {
    if (_observer) {
        CFRunLoopObserverInvalidate(_observer);
        CFRelease(_observer);
    }
    [_center release];
    [_waiting release];
    [super dealloc];
}

static void turned(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *of) {
    [(NSNotificationQueue *)of _post:activity == kCFRunLoopBeforeWaiting ? NSPostWhenIdle : NSPostASAP];
}
// Those whose time it is at the latest: before the loop waits, both kinds.
- (void)_post:(NSPostingStyle)least {
    NSString *mode = [[NSRunLoop currentRunLoop] currentMode];
    [[self retain] autorelease];
    for (__NSWaiting *one in [NSArray arrayWithArray:_waiting]) {
        if (one->_style < least || [_waiting indexOfObjectIdenticalTo:one] == NSNotFound) continue;
        if (![one->_modes containsObject:mode] && ![one->_modes containsObject:NSRunLoopCommonModes]) continue;
        [[one retain] autorelease];
        [_waiting removeObjectIdenticalTo:one];
        [_center postNotification:one->_notification];
    }
}
- (void)enqueueNotification:(NSNotification *)notification postingStyle:(NSPostingStyle)style {
    [self enqueueNotification:notification
                 postingStyle:style
                 coalesceMask:NSNotificationCoalescingOnName | NSNotificationCoalescingOnSender
                     forModes:nil];
}
- (void)enqueueNotification:(NSNotification *)notification
               postingStyle:(NSPostingStyle)style
               coalesceMask:(NSNotificationCoalescing)mask
                   forModes:(NSArray<NSRunLoopMode> *)modes {
    CHECK(notification, "there is no notification");
    if (mask != NSNotificationNoCoalescing) [self dequeueNotificationsMatching:notification coalesceMask:mask];
    if (!modes.count) modes = @[ NSDefaultRunLoopMode ];
    if (style == NSPostNow) {
        NSString *mode = [[NSRunLoop currentRunLoop] currentMode];
        if (!mode || [modes containsObject:mode] || [modes containsObject:NSRunLoopCommonModes])
            [_center postNotification:notification];
        return;
    }
    __NSWaiting *one = [__NSWaiting new];
    one->_notification = [notification retain];
    one->_modes = [modes copy];
    one->_style = style;
    [_waiting addObject:one];
    [one release];
    CFRunLoopRef loop = CFRunLoopGetCurrent();
    if (!_observer) {
        CFRunLoopObserverContext context = {.info = self};
        _observer = CFRunLoopObserverCreate(NULL, kCFRunLoopBeforeTimers | kCFRunLoopBeforeWaiting | kCFRunLoopExit,
                                            true, 0, turned, &context);
    }
    for (NSRunLoopMode mode in modes) CFRunLoopAddObserver(loop, _observer, _NSMode(mode));
    CFRunLoopWakeUp(loop);
}
- (void)dequeueNotificationsMatching:(NSNotification *)notification coalesceMask:(NSUInteger)mask {
    for (__NSWaiting *one in [NSArray arrayWithArray:_waiting]) {
        if (mask & NSNotificationCoalescingOnName && ![one->_notification.name isEqual:notification.name]) continue;
        if (mask & NSNotificationCoalescingOnSender && one->_notification.object != notification.object) continue;
        [_waiting removeObjectIdenticalTo:one];
    }
}
@end
