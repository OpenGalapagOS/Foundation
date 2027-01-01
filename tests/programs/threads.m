// SPDX-License-Identifier: Apache-2.0
// Threads, locks, timers, run loops and what is sent from one thread to another.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)
#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)
// For what another thread does soon.
#define SOON(what) \
    do { \
        NSDate *limit_ = [NSDate dateWithTimeIntervalSinceNow:10]; \
        while (!(what) && limit_.timeIntervalSinceNow > 0) \
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode \
                                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; \
        CHECK(what); \
    } while (0)

@interface Worker : NSObject <NSMachPortDelegate>
@property(retain) NSMutableArray *said;
@property(retain) NSThread *where;
@property(retain) NSPortMessage *message;
@property NSTimer *timer;
@property BOOL stops;
@end
@implementation Worker
- (instancetype)init {
    if ((self = [super init])) _said = [NSMutableArray array];
    return self;
}
- (void)say:(id)what {
    @synchronized(_said) {
        [_said addObject:what ?: @"nil"];
    }
    self.where = [NSThread currentThread];
}
- (void)fail:(id)what {
    [NSException raise:@"Fails" format:@"%@", what];
}
- (void)loop:(id)nothing {
    [[NSRunLoop currentRunLoop] addPort:[NSPort port] forMode:NSDefaultRunLoopMode];
    while (!self.stops) {
        @autoreleasepool {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]];
        }
    }
    [self say:@"ends"];
}
- (void)stop {
    self.stops = YES;
}
- (void)tick:(NSTimer *)timer {
    [self say:timer.userInfo];
    if (self.said.count == 3) [timer invalidate];
}
- (void)handlePortMessage:(NSPortMessage *)message {
    self.message = message;
}
@end

static void locks(void) {
    NSLock *lock = [NSLock new];
    lock.name = @"finch";
    __block int count = 0;
    dispatch_apply(4, dispatch_get_global_queue(0, 0), ^(size_t one) {
        for (int i = 0; i < 500; i++) {
            [lock lock];
            count++;
            [lock unlock];
        }
    });
    CHECK(count == 2000 && [lock tryLock] && ![lock tryLock]);
    CHECK(![lock lockBeforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]] &&
          ![lock lockBeforeDate:[NSDate distantPast]]);
    __block BOOL got = NO;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        got = [lock lockBeforeDate:[NSDate dateWithTimeIntervalSinceNow:10]];
        [lock unlock];
        dispatch_semaphore_signal(done);
    });
    [NSThread sleepForTimeInterval:0.02];
    [lock unlock];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    CHECK(got && [lock lockBeforeDate:[NSDate distantFuture]]);
    [lock unlock];

    NSRecursiveLock *again = [NSRecursiveLock new];
    [again lock];
    CHECK([again tryLock]);
    [again unlock];
    dispatch_sync(dispatch_queue_create("other", NULL), ^{});
    __block BOOL free = YES;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        free = [again tryLock];
        dispatch_semaphore_signal(done);
    });
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    CHECK(!free);
    [again unlock];

    // One makes and the other takes, in turn.
    NSConditionLock *turns = [[NSConditionLock alloc] initWithCondition:0];
    NSMutableArray *order = [NSMutableArray array];
    [NSThread detachNewThreadWithBlock:^{
        for (int i = 0; i < 20; i++) {
            [turns lockWhenCondition:1];
            [order addObject:@(-i)];
            [turns unlockWithCondition:0];
        }
        [turns lockWhenCondition:0];
        [turns unlockWithCondition:2];
    }];
    for (int i = 0; i < 20; i++) {
        [turns lockWhenCondition:0];
        [order addObject:@(i)];
        [turns unlockWithCondition:1];
    }
    CHECK([turns lockWhenCondition:2 beforeDate:[NSDate dateWithTimeIntervalSinceNow:10]] && order.count == 40);
    [turns unlock];
    for (int i = 0; i < 20; i++) CHECK([order[2 * i] intValue] == i && [order[2 * i + 1] intValue] == -i);
    CHECK(turns.condition == 2 && ![turns tryLockWhenCondition:3] && [turns tryLock] && ![turns tryLock]);
    CHECK(![turns lockWhenCondition:2 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]);
    [turns unlock];

    NSCondition *condition = [NSCondition new];
    __block BOOL ready = NO;
    [NSThread detachNewThreadWithBlock:^{
        [condition lock];
        ready = YES;
        [condition signal];
        [condition unlock];
    }];
    [condition lock];
    while (!ready) CHECK([condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:10]]);
    CHECK(![condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]);
    [condition unlock];
}

static void threads(void) {
    CHECK([NSThread isMainThread] && [NSThread currentThread] == [NSThread mainThread] && [NSThread isMultiThreaded]);
    Worker *worker = [Worker new];
    NSThread *thread = [[NSThread alloc] initWithTarget:worker selector:@selector(loop:) object:nil];
    thread.name = @"finch";
    thread.stackSize = 1 << 20;
    THROWS([worker performSelector:@selector(say:) onThread:thread withObject:@"early" waitUntilDone:NO]);
    __block int exits = 0;
    id observer = [[NSNotificationCenter defaultCenter] addObserverForName:NSThreadWillExitNotification
                                                                    object:thread
                                                                     queue:nil
                                                                usingBlock:^(NSNotification *note) { exits++; }];
    CHECK(!thread.executing && !thread.finished);
    [thread start];
    THROWS([thread start]);
    [worker performSelector:@selector(say:) onThread:thread withObject:@"one" waitUntilDone:YES];
    CHECK(worker.where == thread && thread.executing && !thread.isMainThread);
    [worker performSelector:@selector(say:) onThread:thread withObject:@"two" waitUntilDone:NO];
    [worker performSelector:@selector(say:) onThread:thread withObject:nil waitUntilDone:YES];
    IS(worker.said, (@[ @"one", @"two", @"nil" ]));
    [thread cancel];
    CHECK(thread.cancelled && !thread.finished);
    [worker performSelector:@selector(stop) onThread:thread withObject:nil waitUntilDone:NO];
    SOON(thread.finished);
    CHECK(!thread.executing && exits == 1);
    IS(worker.said.lastObject, @"ends");
    THROWS([worker performSelector:@selector(say:) onThread:thread withObject:@"late" waitUntilDone:YES]);
    [[NSNotificationCenter defaultCenter] removeObserver:observer];

    // To the first thread, from another.
    worker = [Worker new];
    __block BOOL came = NO;
    [NSThread detachNewThreadWithBlock:^{
        [worker performSelectorOnMainThread:@selector(say:) withObject:@"main" waitUntilDone:YES];
        came = worker.where == [NSThread mainThread];
        [NSThread currentThread].threadDictionary[@"a"] = @"b";
        CHECK([[NSThread currentThread].threadDictionary[@"a"] isEqual:@"b"]);
    }];
    SOON(came);
    CHECK(![NSThread mainThread].threadDictionary[@"a"]);
    [worker performSelectorInBackground:@selector(say:) withObject:@"back"];
    SOON(worker.said.count == 2);
    CHECK(worker.where != [NSThread mainThread]);
    // A thread that Foundation did not make.
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        CHECK([NSThread currentThread] == [NSThread currentThread] && ![NSThread isMainThread]);
        dispatch_semaphore_signal(done);
    });
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    CHECK([NSThread callStackReturnAddresses].count > 1 && [NSThread callStackSymbols].count > 1);
}

static void timers(void) {
    Worker *worker = [Worker new];
    NSRunLoop *loop = [NSRunLoop currentRunLoop];
    CHECK(loop == [NSRunLoop mainRunLoop] && [loop getCFRunLoop] == CFRunLoopGetMain() && !loop.currentMode);
    NSDate *begin = [NSDate date];
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:0.01
                                                      target:worker
                                                    selector:@selector(tick:)
                                                    userInfo:@"tick"
                                                     repeats:YES];
    CHECK(timer.valid && timer.timeInterval == 0.01 && timer.fireDate.timeIntervalSinceNow <= 0.01);
    CHECK([timer isKindOfClass:[NSTimer class]] && CFRunLoopTimerDoesRepeat((__bridge CFRunLoopTimerRef)timer));
    SOON(!timer.valid);
    IS(worker.said, (@[ @"tick", @"tick", @"tick" ]));
    CHECK(-begin.timeIntervalSinceNow >= 0.029);
    __block int fires = 0;
    __weak id object;
    NSTimer *once;
    @autoreleasepool {
        id held = [NSObject new];
        object = held;
        once = [NSTimer timerWithTimeInterval:0.005
                                      repeats:NO
                                        block:^(NSTimer *own) {
                                            fires += held != nil;
                                            CHECK([loop.currentMode isEqual:NSDefaultRunLoopMode]);
                                        }];
    }
    CHECK(object);
    [loop addTimer:once forMode:NSRunLoopCommonModes];
    SOON(!once.valid);
    CHECK(fires == 1 && !object && once.timeInterval == 0);
    NSTimer *far = [[NSTimer alloc] initWithFireDate:[NSDate distantFuture]
                                            interval:1
                                             repeats:YES
                                               block:^(NSTimer *own) { fires++; }];
    [loop addTimer:far forMode:@"other"];
    [far fire];
    CHECK(fires == 2 && far.valid);
    far.fireDate = [NSDate dateWithTimeIntervalSinceNow:0.01];
    far.tolerance = 0.001;
    CHECK(far.tolerance == 0.001);
    CHECK([loop runMode:@"other" beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]] && fires == 3);
    [far invalidate];
    CHECK(![loop runMode:@"other" beforeDate:[NSDate distantFuture]] && ![loop limitDateForMode:@"other"]);

    // Messages for later, and those that are taken back.
    [worker.said removeAllObjects];
    [worker performSelector:@selector(say:) withObject:@"c" afterDelay:0.02];
    [worker performSelector:@selector(say:) withObject:@"b" afterDelay:0.01];
    [worker performSelector:@selector(say:) withObject:@"a" afterDelay:0];
    [worker performSelector:@selector(say:) withObject:@"never" afterDelay:0];
    [NSObject cancelPreviousPerformRequestsWithTarget:worker selector:@selector(say:) object:@"never"];
    SOON(worker.said.count == 3);
    IS(worker.said, (@[ @"a", @"b", @"c" ]));
    [worker performSelector:@selector(say:) withObject:@"never" afterDelay:0];
    [NSObject cancelPreviousPerformRequestsWithTarget:worker];
    for (NSNumber *order in @[ @3, @1, @2, @0 ])
        [loop performSelector:@selector(say:)
                       target:worker
                     argument:order
                        order:order.unsignedIntegerValue
                        modes:@[ NSDefaultRunLoopMode ]];
    [loop cancelPerformSelector:@selector(say:) target:worker argument:@2];
    [loop performBlock:^{ fires = 100; }];
    [loop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    IS(worker.said, (@[ @"a", @"b", @"c", @0, @1, @3 ]));
    CHECK(fires == 100);
    // The work of libdispatch for the first thread is done in the loop too.
    __block BOOL came = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ came = YES; });
    SOON(came);
}

static void ports(void) {
    Worker *worker = [Worker new];
    NSPort *port = [NSPort port], *reply = [NSMachPort port];
    port.delegate = worker;
    [[NSRunLoop currentRunLoop] addPort:port forMode:NSDefaultRunLoopMode];
    NSPortMessage *message =
        [[NSPortMessage alloc] initWithSendPort:port
                                    receivePort:reply
                                     components:@[ [NSData dataWithBytes:"finch" length:5], reply, [NSData data] ]];
    message.msgid = 7;
    [NSThread detachNewThreadWithBlock:^{ CHECK([message sendBeforeDate:[NSDate dateWithTimeIntervalSinceNow:1]]); }];
    SOON(worker.message);
    CHECK(worker.message.msgid == 7 && worker.message.components.count == 3);
    IS(worker.message.components[0], [NSData dataWithBytes:"finch" length:5]);
    IS(worker.message.components[1], reply);
    IS(worker.message.sendPort, reply);
    CHECK(worker.message.receivePort == port);
    __block int told = 0;
    id observer = [[NSNotificationCenter defaultCenter] addObserverForName:NSPortDidBecomeInvalidNotification
                                                                    object:port
                                                                     queue:nil
                                                                usingBlock:^(NSNotification *note) { told++; }];
    [port invalidate];
    CHECK(!port.valid && told == 1 && reply.valid);
    [[NSNotificationCenter defaultCenter] removeObserver:observer];
}

int bench_main(void) {
    @autoreleasepool {
        locks();
        threads();
        timers();
        ports();
    }
    return bench_wrong;
}
