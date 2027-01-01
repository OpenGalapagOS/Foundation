// SPDX-License-Identifier: Apache-2.0
// Timers. Each is one of a run loop of CoreFoundation.
#include "classes.h"
#include <objc/message.h>

// What a timer does.
@interface __NSTimed : NSObject {
  @public
    id _target, _info;
    SEL _message;
    void (^_block)(NSTimer *);
}
@end
@implementation __NSTimed
- (void)dealloc {
    [_target release];
    [_info release];
    [_block release];
    [super dealloc];
}
@end

static void fired(CFRunLoopTimerRef timer, void *of) {
    __NSTimed *timed = of;
    if (timed->_block)
        timed->_block((NSTimer *)timer);
    else
        ((void (*)(id, SEL, id))objc_msgSend)(timed->_target, timed->_message, (id)timer);
}
static id made(__NSTimed *timed, NSDate *date, NSTimeInterval interval, BOOL repeats) {
    CFRunLoopTimerContext context = {0, timed, CFRetain, CFRelease, NULL};
    // So that it does not fire without an end.
    if (!(interval > 0)) interval = 0.0001;
    CFAbsoluteTime when = date ? [date timeIntervalSinceReferenceDate] : CFAbsoluteTimeGetCurrent() + interval;
    id timer = (id)CFRunLoopTimerCreate(NULL, when, repeats ? interval : 0, 0, 0, fired, &context);
    [timed release];
    return timer;
}
static id told(id target, SEL message, id info, NSDate *date, NSTimeInterval interval, BOOL repeats) {
    __NSTimed *timed = [__NSTimed new];
    timed->_target = [target retain];
    timed->_message = message;
    timed->_info = [info retain];
    return made(timed, date, interval, repeats);
}
static id called(void (^block)(NSTimer *), NSDate *date, NSTimeInterval interval, BOOL repeats) {
    __NSTimed *timed = [__NSTimed new];
    timed->_block = [block copy];
    return made(timed, date, interval, repeats);
}
static id scheduled(id timer) {
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), (CFRunLoopTimerRef)timer, kCFRunLoopDefaultMode);
    return timer;
}

@implementation NSTimer
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval
                            target:(id)target
                          selector:(SEL)message
                          userInfo:(id)info
                           repeats:(BOOL)repeats {
    return [told(target, message, info, nil, interval, repeats) autorelease];
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
                                     target:(id)target
                                   selector:(SEL)message
                                   userInfo:(id)info
                                    repeats:(BOOL)repeats {
    return [scheduled(told(target, message, info, nil, interval, repeats)) autorelease];
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval
                        invocation:(NSInvocation *)invocation
                           repeats:(BOOL)repeats {
    [invocation retainArguments];
    return [told(invocation, @selector(invoke), nil, nil, interval, repeats) autorelease];
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
                                 invocation:(NSInvocation *)invocation
                                    repeats:(BOOL)repeats {
    return scheduled([self timerWithTimeInterval:interval invocation:invocation repeats:repeats]);
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval repeats:(BOOL)repeats block:(void (^)(NSTimer *))block {
    return [called(block, nil, interval, repeats) autorelease];
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
                                    repeats:(BOOL)repeats
                                      block:(void (^)(NSTimer *))block {
    return [scheduled(called(block, nil, interval, repeats)) autorelease];
}
- (instancetype)initWithFireDate:(NSDate *)date
                        interval:(NSTimeInterval)interval
                          target:(id)target
                        selector:(SEL)message
                        userInfo:(id)info
                         repeats:(BOOL)repeats {
    [self release];
    return told(target, message, info, date, interval, repeats);
}
- (instancetype)initWithFireDate:(NSDate *)date
                        interval:(NSTimeInterval)interval
                         repeats:(BOOL)repeats
                           block:(void (^)(NSTimer *))block {
    [self release];
    return called(block, date, interval, repeats);
}
- (void)fire {
    ABSTRACT;
}
- (BOOL)isValid {
    ABSTRACT;
}
- (void)invalidate {
    ABSTRACT;
}
- (NSDate *)fireDate {
    ABSTRACT;
}
- (void)setFireDate:(NSDate *)date {
    ABSTRACT;
}
- (NSTimeInterval)timeInterval {
    ABSTRACT;
}
- (NSTimeInterval)tolerance {
    return 0;
}
- (void)setTolerance:(NSTimeInterval)tolerance {
}
- (id)userInfo {
    return nil;
}
- (CFAbsoluteTime)_cffireTime {
    return [[self fireDate] timeIntervalSinceReferenceDate];
}
@end

@interface __NSCFTimer : NSTimer
@end
#define TIMER ((CFRunLoopTimerRef)self)
@implementation __NSCFTimer
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription(TIMER) autorelease];
}
- (BOOL)isValid {
    return CFRunLoopTimerIsValid(TIMER);
}
- (void)invalidate {
    CFRunLoopTimerInvalidate(TIMER);
}
- (void)fire {
    CFRunLoopTimerContext context = {0};
    if (!CFRunLoopTimerIsValid(TIMER)) return;
    CFRunLoopTimerGetContext(TIMER, &context);
    // One that a program made with CoreFoundation has a function of its own, which nothing tells.
    if (![(id)context.info isKindOfClass:[__NSTimed class]]) return;
    [[self retain] autorelease];
    [[(id)context.info retain] autorelease];
    fired(TIMER, context.info);
    if (!CFRunLoopTimerDoesRepeat(TIMER)) CFRunLoopTimerInvalidate(TIMER);
}
- (NSDate *)fireDate {
    return [(id)CFDateCreate(NULL, CFRunLoopTimerGetNextFireDate(TIMER)) autorelease];
}
- (void)setFireDate:(NSDate *)date {
    CFRunLoopTimerSetNextFireDate(TIMER, [date timeIntervalSinceReferenceDate]);
}
- (NSTimeInterval)timeInterval {
    return CFRunLoopTimerGetInterval(TIMER);
}
- (NSTimeInterval)tolerance {
    return CFRunLoopTimerGetTolerance(TIMER);
}
- (void)setTolerance:(NSTimeInterval)tolerance {
    CFRunLoopTimerSetTolerance(TIMER, tolerance);
}
- (id)userInfo {
    CFRunLoopTimerContext context = {0};
    CHECK(CFRunLoopTimerIsValid(TIMER), "the timer is not valid any more");
    CFRunLoopTimerGetContext(TIMER, &context);
    return [(id)context.info isKindOfClass:[__NSTimed class]] ? ((__NSTimed *)context.info)->_info : nil;
}
@end
