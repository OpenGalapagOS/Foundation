// SPDX-License-Identifier: Apache-2.0
// The centers of notifications that other programs post to, with notifyd and distnoted behind them.
#include <services.h>
#import <Foundation/Foundation.h>
#include <xpc/broadcast.h>

#define main distnoted_main
#define forget forget_listener
#define find find_listener
#include "src/launchd/distnoted/main.c"
#undef main
#undef forget
#undef find

static void *run_distnoted(void *nothing) {
    distnoted_main();
    return NULL;
}

struct program programs[] = {{"/usr/sbin/notifyd", run_notifyd}, {"/usr/sbin/distnoted", run_distnoted}, {}};

@interface Listener : NSObject {
  @public
    NSMutableArray *heard;
}
@end
@implementation Listener
- (instancetype)init {
    if ((self = [super init])) heard = [NSMutableArray new];
    return self;
}
- (void)hear:(NSNotification *)notification {
    CHECK([NSThread isMainThread]);
    [heard addObject:[NSString stringWithFormat:@"%@ %@ %@", notification.name, notification.object ?: @"-",
                                                notification.userInfo[@"number"] ?: @"-"]];
}
@end

// Lets the main run loop work until so many came, or for a moment to see that no more do.
static NSString *after(Listener *listener, NSUInteger count) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5];
    while (listener->heard.count < count && end.timeIntervalSinceNow > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    NSString *all = [listener->heard componentsJoinedByString:@", "];
    [listener->heard removeAllObjects];
    return all;
}
#define HEARD(listener, count, text) do { \
    NSString *heard_ = after(listener, count); \
    if (![heard_ isEqual:text]) printf("%d: %s\n", __LINE__, heard_.UTF8String); \
} while (0)

static void call(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object,
                 CFDictionaryRef info) {
    CHECK([NSThread isMainThread] && !object && !info);
    [((Listener *)observer)->heard addObject:(NSString *)name];
}

static void names_alone(void) {
    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    Listener *one = [Listener new], *other = [Listener new];
    CFNotificationCenterAddObserver(center, one, call, CFSTR("org.example.name"), NULL, 0);
    CFNotificationCenterAddObserver(center, other, call, CFSTR("org.example.name"), NULL, 0);
    SAME(notify_post("org.example.name"), 0);
    SAME(notify_post("org.example.other"), 0);
    HEARD(one, 1, @"org.example.name");
    HEARD(other, 1, @"org.example.name");
    CFNotificationCenterRemoveObserver(center, one, CFSTR("org.example.name"), NULL);
    CFNotificationCenterPostNotification(center, CFSTR("org.example.name"), NULL, NULL, true);
    HEARD(other, 1, @"org.example.name");
    HEARD(one, 0, @"");
    CFNotificationCenterRemoveEveryObserver(center, other);
    SAME(notify_post("org.example.name"), 0);
    HEARD(other, 0, @"");
}

static void with_something(void) {
    NSDistributedNotificationCenter *center = [NSDistributedNotificationCenter defaultCenter];
    Listener *one = [Listener new], *all = [Listener new];
    CHECK((CFNotificationCenterRef)center == CFNotificationCenterGetDistributedCenter());
    CHECK(center != (id)[NSNotificationCenter defaultCenter]);
    [center addObserver:one selector:@selector(hear:) name:@"A" object:nil];
    [center addObserver:one selector:@selector(hear:) name:@"B" object:[NSMutableString stringWithString:@"mine"]];
    [center postNotificationName:@"A" object:nil];
    [center postNotificationName:@"A" object:@"x" userInfo:@{@"number": @1.5} deliverImmediately:NO];
    [center postNotificationName:@"B" object:@"yours"];
    [center postNotificationName:@"B" object:@"mine"];
    [center postNotificationName:@"C" object:nil];
    HEARD(one, 3, @"A - -, A x 1.5, B mine -");

    // Another program posts, which has nothing but the service.
    xpc_object_t info = xpc_dictionary_create_empty();
    xpc_dictionary_set_int64(info, "number", 9);
    SAME(xpc_broadcast_send("A", "other", info, 0), 0);
    HEARD(one, 1, @"A other 9");

    // One that asked for all, by block. It ends before the others.
    id token = [center addObserverForName:nil object:nil queue:nil usingBlock:^(NSNotification *n) { [all hear:n]; }];
    [center postNotificationName:@"C" object:nil];
    HEARD(all, 1, @"C - -");
    [center removeObserver:token];
    [center postNotificationName:@"C" object:nil];
    HEARD(all, 0, @"");

    // While the center is suspended.
    Listener *drops = [Listener new], *holds = [Listener new], *now = [Listener new];
    [center addObserver:drops selector:@selector(hear:) name:@"A" object:nil
        suspensionBehavior:NSNotificationSuspensionBehaviorDrop];
    [center addObserver:holds selector:@selector(hear:) name:@"A" object:nil
        suspensionBehavior:NSNotificationSuspensionBehaviorHold];
    [center addObserver:now selector:@selector(hear:) name:@"A" object:nil
        suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    center.suspended = YES;
    for (int i = 1; i <= 3; i++) [center postNotificationName:@"A" object:nil userInfo:@{@"number": @(i)}];
    HEARD(now, 3, @"A - 1, A - 2, A - 3");
    HEARD(one, 0, @"");
    HEARD(holds, 0, @"");
    center.suspended = NO;
    HEARD(one, 1, @"A - 3");
    HEARD(holds, 3, @"A - 1, A - 2, A - 3");
    HEARD(drops, 0, @"");
    center.suspended = YES;
    [center postNotificationName:@"A" object:nil userInfo:@{@"number": @4}];
    [center postNotificationName:@"A" object:nil userInfo:@{@"number": @5} deliverImmediately:YES];
    HEARD(holds, 2, @"A - 4, A - 5");
    HEARD(drops, 1, @"A - 5");
    center.suspended = NO;
    for (Listener *each in @[one, drops, holds, now]) [center removeObserver:each];
    [now->heard removeAllObjects];
    [center postNotificationName:@"A" object:nil];
    HEARD(now, 0, @"");

    BOOL raised = NO;
    @try {
        [center postNotificationName:@"A" object:(id)@1];
    } @catch (NSException *exception) { raised = YES; }
    CHECK(raised);
}

int bench_main(void) {
    static const char DESCRIPTION[] = {
#embed "src/launchd/distnoted/org.opengalapagos.distnoted.plist"
    };
    begin_launchd();
    load_notifyd();
    load(DESCRIPTION, sizeof(DESCRIPTION));
    @autoreleasepool {
        names_alone();
        with_something();
    }
    return 0;
}
