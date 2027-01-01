// SPDX-License-Identifier: Apache-2.0
// Pieces of work and their queues.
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

// One that is done when it says so, long after `start` has returned.
@interface Slow : NSOperation {
    BOOL _works, _isDone;
}
@end
@implementation Slow
- (BOOL)isAsynchronous {
    return YES;
}
- (void)start {
    [self willChangeValueForKey:@"isExecuting"];
    _works = YES;
    [self didChangeValueForKey:@"isExecuting"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10000000), dispatch_get_global_queue(0, 0), ^{
        [self willChangeValueForKey:@"isExecuting"];
        [self willChangeValueForKey:@"isFinished"];
        self->_works = NO;
        self->_isDone = YES;
        [self didChangeValueForKey:@"isExecuting"];
        [self didChangeValueForKey:@"isFinished"];
    });
}
- (BOOL)isExecuting {
    return _works;
}
- (BOOL)isFinished {
    return _isDone;
}
@end

@interface Listener : NSObject
@property NSMutableArray *told;
@end
@implementation Listener
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    @synchronized(self) {
        [self.told addObject:[NSString stringWithFormat:@"%@ %@", path, change[NSKeyValueChangeNewKey]]];
    }
}
- (int)twice:(NSNumber *)number {
    return number.intValue * 2;
}
- (void)nothing {
}
@end

static void alone(void) {
    NSMutableArray *order = [NSMutableArray array];
    NSBlockOperation *one = [NSBlockOperation blockOperationWithBlock:^{ [order addObject:@1]; }];
    NSBlockOperation *other = [NSBlockOperation blockOperationWithBlock:^{ [order addObject:@2]; }];
    Listener *listener = [Listener new];
    listener.told = [NSMutableArray array];
    for (NSString *key in @[ @"isReady", @"isExecuting", @"finished" ])
        [other addObserver:listener forKeyPath:key options:NSKeyValueObservingOptionNew context:NULL];
    [other addDependency:one];
    CHECK(one.ready && !other.ready && other.dependencies.count == 1);
    THROWS([other start]);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    one.completionBlock = ^{ dispatch_semaphore_signal(done); };
    [one start];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    CHECK(one.finished && other.ready && !other.executing);
    [other start];
    [other start];
    IS(order, (@[ @1, @2 ]));
    IS(listener.told, (@[ @"isReady 0", @"isReady 1", @"isExecuting 1", @"isExecuting 0", @"finished 1" ]));
    for (NSString *key in @[ @"isReady", @"isExecuting", @"finished" ]) [other removeObserver:listener forKeyPath:key];
    THROWS([one addExecutionBlock:^{}]);

    NSOperation *cancelled = [NSBlockOperation blockOperationWithBlock:^{ [order addObject:@3]; }];
    [cancelled addDependency:[NSOperation new]];
    [cancelled cancel];
    CHECK(cancelled.cancelled && cancelled.ready && !cancelled.finished);
    [cancelled start];
    CHECK(cancelled.finished && order.count == 2);

    NSInvocationOperation *twice = [[NSInvocationOperation alloc] initWithTarget:listener
                                                                        selector:@selector(twice:)
                                                                          object:@21];
    CHECK(!twice.result);
    [twice start];
    IS(twice.result, @42);
    twice = [[NSInvocationOperation alloc] initWithTarget:listener selector:@selector(nothing) object:nil];
    [twice start];
    THROWS([twice result]);
}

static void queues(void) {
    NSOperationQueue *queue = [NSOperationQueue new];
    __block int count = 0;
    __block BOOL wrong = NO;
    for (int i = 0; i < 200; i++) {
        [queue addOperationWithBlock:^{
            __sync_fetch_and_add(&count, 1);
            if ([NSOperationQueue currentQueue] != queue || [NSThread isMainThread]) wrong = YES;
        }];
    }
    [queue waitUntilAllOperationsAreFinished];
    CHECK(count == 200 && !wrong && queue.operationCount == 0);

    // In order of what they are worth, one at a time.
    NSMutableArray *order = [NSMutableArray array];
    queue.maxConcurrentOperationCount = 1;
    queue.suspended = YES;
    NSMutableArray *all = [NSMutableArray array];
    for (NSNumber *priority in @[ @(-8), @0, @8, @0, @4 ]) {
        NSOperation *one = [NSBlockOperation blockOperationWithBlock:^{ [order addObject:priority]; }];
        one.queuePriority = priority.integerValue;
        [all addObject:one];
        [queue addOperation:one];
    }
    CHECK(queue.operationCount == 5 && queue.suspended);
    THROWS([queue addOperation:all[0]]);
    queue.suspended = NO;
    [queue waitUntilAllOperationsAreFinished];
    IS(order, (@[ @8, @4, @0, @0, @(-8) ]));
    THROWS([queue addOperation:all[0]]);

    // What needs another waits for it, in whichever queue it is, and so does what is done later.
    NSOperationQueue *other = [NSOperationQueue new];
    queue.maxConcurrentOperationCount = NSOperationQueueDefaultMaxConcurrentOperationCount;
    [order removeAllObjects];
    Slow *slow = [Slow new];
    NSOperation *after = [NSBlockOperation blockOperationWithBlock:^{ [order addObject:@(slow.finished)]; }];
    [after addDependency:slow];
    [queue addOperation:after];
    [other addOperations:@[ slow ] waitUntilFinished:NO];
    [after waitUntilFinished];
    IS(order, (@[ @YES ]));
    CHECK(slow.finished && other.operationCount == 0);

    // A barrier has all before it done and nothing after it begun.
    __block int before = 0, later = 0;
    __block BOOL held = NO;
    for (int i = 0; i < 10; i++)
        [queue addOperationWithBlock:^{
            usleep(1000);
            __sync_fetch_and_add(&before, 1);
        }];
    [queue addBarrierBlock:^{ held = before == 10 && later == 0; }];
    for (int i = 0; i < 10; i++) [queue addOperationWithBlock:^{ __sync_fetch_and_add(&later, 1); }];
    [queue waitUntilAllOperationsAreFinished];
    CHECK(held && later == 10);

    queue.suspended = YES;
    for (int i = 0; i < 5; i++) [queue addOperationWithBlock:^{ __sync_fetch_and_add(&count, 1); }];
    [queue cancelAllOperations];
    queue.suspended = NO;
    [queue waitUntilAllOperationsAreFinished];
    CHECK(count == 200);

    // The first thread's.
    NSOperationQueue *main = [NSOperationQueue mainQueue];
    __block BOOL isMain = NO;
    [queue addOperationWithBlock:^{
        [main addOperationWithBlock:^{ isMain = [NSThread isMainThread] && [NSOperationQueue currentQueue] == main; }];
    }];
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!isMain && limit.timeIntervalSinceNow > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:limit];
    CHECK(isMain && main.maxConcurrentOperationCount == 1 && main.underlyingQueue == dispatch_get_main_queue());
    isMain = NO;
    [main addOperations:@[ [NSBlockOperation blockOperationWithBlock:^{ isMain = YES; }] ] waitUntilFinished:YES];
    CHECK(isMain);
    // And a notification for it, from another thread.
    __block NSString *name = nil;
    id observer = [[NSNotificationCenter defaultCenter] addObserverForName:@"Lands"
                                                                    object:nil
                                                                     queue:queue
                                                                usingBlock:^(NSNotification *note) {
                                                                    if (![NSThread isMainThread]) name = note.name;
                                                                }];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"Lands" object:nil];
    IS(name, @"Lands");
    [[NSNotificationCenter defaultCenter] removeObserver:observer];
    __weak NSOperationQueue *gone;
    @autoreleasepool {
        NSOperationQueue *own = [NSOperationQueue new];
        gone = own;
        [own addOperations:@[ [NSOperation new] ] waitUntilFinished:YES];
        [own waitUntilAllOperationsAreFinished];
    }
    usleep(5000);
    CHECK(!gone);
}

int bench_main(void) {
    @autoreleasepool {
        alone();
        queues();
    }
    return bench_wrong;
}
