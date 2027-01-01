// SPDX-License-Identifier: Apache-2.0
// Run loops: CoreFoundation's, and the messages that wait for a turn or for a time of one.
#import "threads.h"

// A message for later.
@interface __NSLater : NSObject {
  @public
    id _target, _argument;
    SEL _message;
    NSUInteger _order;
    NSArray *_modes;
    NSTimer *_timer;
}
- (BOOL)isFor:(id)target message:(SEL)message argument:(id)argument;
@end

@interface NSRunLoop () {
  @public
    CFRunLoopRef _loop;
    // Those with a time, and those with a place in the next turn.
    NSMutableArray *_timed, *_ordered;
    CFRunLoopSourceRef _source;
}
@end

@implementation __NSLater
- (void)dealloc {
    [_target release];
    [_argument release];
    [_modes release];
    [super dealloc];
}
- (BOOL)isFor:(id)target message:(SEL)message argument:(id)argument {
    return _target == target &&
           (!message || (_message == message && (_argument == argument || [_argument isEqual:argument])));
}
- (void)fired:(NSTimer *)timer {
    // Before it, so that what it does may ask for the same again.
    [[NSRunLoop currentRunLoop]->_timed removeObjectIdenticalTo:self];
    SEND(_target, _message, _argument);
}
@end

static __NSLater *later(id target, SEL message, id argument) {
    __NSLater *one = [[__NSLater new] autorelease];
    one->_target = [target retain];
    one->_message = message;
    one->_argument = [argument retain];
    return one;
}

static NSRunLoop *loopOf(CFRunLoopRef loop) {
    static char key;
    NSRunLoop *its = objc_getAssociatedObject((id)loop, &key);
    if (its) return its;
    @synchronized([NSRunLoop class]) {
        its = objc_getAssociatedObject((id)loop, &key);
        if (!its) {
            its = [NSRunLoop new];
            its->_loop = loop;
            objc_setAssociatedObject((id)loop, &key, its, OBJC_ASSOCIATION_RETAIN);
            [its release];
        }
    }
    return its;
}

static void performed(void *of) {
    NSRunLoop *loop = of;
    NSString *mode = [(id)CFRunLoopCopyCurrentMode(loop->_loop) autorelease];
    // What these ask for waits for the next turn.
    NSArray *now = [NSArray arrayWithArray:loop->_ordered];
    now = [now sortedArrayWithOptions:NSSortStable
                      usingComparator:^(__NSLater *one, __NSLater *other) {
                          return one->_order < other->_order ? NSOrderedAscending : one->_order > other->_order;
                      }];
    for (__NSLater *one in now) {
        if (![one->_modes containsObject:mode] && ![one->_modes containsObject:NSRunLoopCommonModes]) continue;
        // One before it may have taken it back.
        if ([loop->_ordered indexOfObjectIdenticalTo:one] == NSNotFound) continue;
        [loop->_ordered removeObjectIdenticalTo:one];
        SEND(one->_target, one->_message, one->_argument);
    }
    if (loop->_ordered.count) CFRunLoopSourceSignal(loop->_source);
}

@implementation NSRunLoop
+ (NSRunLoop *)currentRunLoop {
    return loopOf(CFRunLoopGetCurrent());
}
+ (NSRunLoop *)_runLoopOf:(CFRunLoopRef)loop {
    return loopOf(loop);
}
+ (NSRunLoop *)mainRunLoop {
    return loopOf(CFRunLoopGetMain());
}
- (instancetype)init {
    if ((self = [super init])) {
        _timed = [NSMutableArray new];
        _ordered = [NSMutableArray new];
    }
    return self;
}
- (void)dealloc {
    [_timed release];
    [_ordered release];
    if (_source) CFRelease(_source);
    [super dealloc];
}
- (NSString *)description {
    return [(id)CFCopyDescription(_loop) autorelease];
}
- (CFRunLoopRef)getCFRunLoop {
    return _loop;
}
- (NSRunLoopMode)currentMode {
    return [(id)CFRunLoopCopyCurrentMode(_loop) autorelease];
}
- (void)addTimer:(NSTimer *)timer forMode:(NSRunLoopMode)mode {
    CHECK(timer && mode, "there is no timer or no mode");
    CFRunLoopAddTimer(_loop, (CFRunLoopTimerRef)timer, _NSMode(mode));
}
- (void)addPort:(NSPort *)port forMode:(NSRunLoopMode)mode {
    [port scheduleInRunLoop:self forMode:mode];
}
- (void)removePort:(NSPort *)port forMode:(NSRunLoopMode)mode {
    [port removeFromRunLoop:self forMode:mode];
}
- (NSDate *)limitDateForMode:(NSRunLoopMode)mode {
    if (CFRunLoopRunInMode(_NSMode(mode), -1, true) == kCFRunLoopRunFinished) return nil;
    CFAbsoluteTime next = CFRunLoopGetNextTimerFireDate(_loop, _NSMode(mode));
    return next > 0 ? [NSDate dateWithTimeIntervalSinceReferenceDate:next] : [NSDate distantFuture];
}
- (void)acceptInputForMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limit {
    [self runMode:mode beforeDate:limit];
}

- (BOOL)runMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limit {
    return CFRunLoopRunInMode(_NSMode(mode), limit.timeIntervalSinceNow, true) != kCFRunLoopRunFinished;
}
- (void)run {
    [self runUntilDate:[NSDate distantFuture]];
}
- (void)runUntilDate:(NSDate *)limit {
    BOOL goes = YES;
    // Once at least, and what one turn leaves behind does not wait for the last.
    do {
        @autoreleasepool {
            goes = [self runMode:NSDefaultRunLoopMode beforeDate:limit];
        }
    } while (goes && limit.timeIntervalSinceNow > 0);
}
- (void)performInModes:(NSArray<NSRunLoopMode> *)modes block:(void (^)(void))block {
    CFRunLoopPerformBlock(_loop, (CFArrayRef)modes, block);
    CFRunLoopWakeUp(_loop);
}
- (void)performBlock:(void (^)(void))block {
    CFRunLoopPerformBlock(_loop, kCFRunLoopDefaultMode, block);
    CFRunLoopWakeUp(_loop);
}

- (void)performSelector:(SEL)message
                 target:(id)target
               argument:(id)argument
                  order:(NSUInteger)order
                  modes:(NSArray<NSRunLoopMode> *)modes {
    __NSLater *one = later(target, message, argument);
    one->_order = order;
    one->_modes = [modes copy];
    [_ordered addObject:one];
    if (!_source) {
        CFRunLoopSourceContext context = {.info = self, .perform = performed};
        _source = CFRunLoopSourceCreate(NULL, 0, &context);
    }
    for (NSString *mode in modes) CFRunLoopAddSource(_loop, _source, _NSMode(mode));
    CFRunLoopSourceSignal(_source);
    CFRunLoopWakeUp(_loop);
}
- (void)_cancelFor:(id)target message:(SEL)message argument:(id)argument in:(NSMutableArray *)all {
    for (__NSLater *one in [NSArray arrayWithArray:all]) {
        if (![one isFor:target message:message argument:argument]) continue;
        [one->_timer invalidate];
        [all removeObjectIdenticalTo:one];
    }
}
- (void)cancelPerformSelector:(SEL)message target:(id)target argument:(id)argument {
    [self _cancelFor:target message:message argument:argument in:_ordered];
}
- (void)cancelPerformSelectorsWithTarget:(id)target {
    [self _cancelFor:target message:NULL argument:nil in:_ordered];
}
@end

@implementation NSObject (NSDelayedPerforming)
- (void)performSelector:(SEL)message
             withObject:(id)argument
             afterDelay:(NSTimeInterval)delay
                inModes:(NSArray<NSRunLoopMode> *)modes {
    if (!modes.count) return;
    NSRunLoop *loop = [NSRunLoop currentRunLoop];
    __NSLater *one = later(self, message, argument);
    one->_timer = [NSTimer timerWithTimeInterval:delay target:one selector:@selector(fired:) userInfo:nil repeats:NO];
    [loop->_timed addObject:one];
    for (NSRunLoopMode mode in modes) [loop addTimer:one->_timer forMode:mode];
}
- (void)performSelector:(SEL)message withObject:(id)argument afterDelay:(NSTimeInterval)delay {
    [self performSelector:message withObject:argument afterDelay:delay inModes:@[ NSDefaultRunLoopMode ]];
}
+ (void)cancelPreviousPerformRequestsWithTarget:(id)target selector:(SEL)message object:(id)argument {
    NSRunLoop *loop = [NSRunLoop currentRunLoop];
    [loop _cancelFor:target message:message argument:argument in:loop->_timed];
}
+ (void)cancelPreviousPerformRequestsWithTarget:(id)target {
    NSRunLoop *loop = [NSRunLoop currentRunLoop];
    [loop _cancelFor:target message:NULL argument:nil in:loop->_timed];
}
@end
