// SPDX-License-Identifier: Apache-2.0
// Threads, and messages that are sent on another one.
#import "threads.h"
#include <errno.h>
#include <execinfo.h>
#include <objc/message.h>
#include <pthread.h>
#include <sched.h>
#include <time.h>

NSNotificationName const NSWillBecomeMultiThreadedNotification = @"NSWillBecomeMultiThreadedNotification";
NSNotificationName const NSDidBecomeSingleThreadedNotification = @"NSDidBecomeSingleThreadedNotification";
NSNotificationName const NSThreadWillExitNotification = @"NSThreadWillExitNotification";

// CoreFoundation's, for this library alone.
extern CFRunLoopRef _CFRunLoopGet0(pthread_t thread);
extern pthread_t pthread_main_thread_np(void);

qos_class_t _NSClassOfService(NSQualityOfService service) {
    switch (service) {
    case NSQualityOfServiceUserInteractive: return QOS_CLASS_USER_INTERACTIVE;
    case NSQualityOfServiceUserInitiated: return QOS_CLASS_USER_INITIATED;
    case NSQualityOfServiceUtility: return QOS_CLASS_UTILITY;
    case NSQualityOfServiceBackground: return QOS_CLASS_BACKGROUND;
    default: return QOS_CLASS_DEFAULT;
    }
}

// A message that waits for its thread, and perhaps a thread that waits for the message.
@interface __NSPerformer : NSObject {
  @public
    id _target, _argument;
    SEL _message;
    NSArray *_modes;
    NSCondition *_done;
    BOOL _isDone;
}
@end
@implementation __NSPerformer
- (void)dealloc {
    [_target release];
    [_argument release];
    [_modes release];
    [_done release];
    [super dealloc];
}
- (void)end {
    if (!_done) return;
    [_done lock];
    _isDone = YES;
    [_done broadcast];
    [_done unlock];
}
- (void)perform {
    @try {
        SEND(_target, _message, _argument);
    } @finally { [self end]; }
}
@end

enum { MADE, STARTED, WORKS, FINISHED };
@interface NSThread () {
  @public
    pthread_t _thread;
    id _target, _argument;
    SEL _message;
    void (^_block)(void);
    NSMutableDictionary *_dictionary;
    NSString *_name;
    NSUInteger _stackSize;
    NSQualityOfService _service;
    double _priority;
    int _state;
    BOOL _isCancelled;
    // The messages for it, and what its run loop has to notice them.
    NSMutableArray *_performers;
    CFRunLoopSourceRef _source;
}
@end

static pthread_key_t key;
static NSThread *mainThread;
static BOOL areMany;

static void left(void *thread);
static void once(void *nothing) {
    pthread_key_create(&key, left);
    mainThread = [NSThread new];
    mainThread->_state = WORKS;
    mainThread->_thread = pthread_main_thread_np();
}
static void start(void) {
    static dispatch_once_t done;
    dispatch_once_f(&done, NULL, once);
}

// The thread ends, with Foundation's own or without.
static void finished(NSThread *thread) {
    if (__atomic_exchange_n(&thread->_state, FINISHED, __ATOMIC_SEQ_CST) == FINISHED) return;
    @autoreleasepool {
        @synchronized(thread) {
            for (__NSPerformer *one in thread->_performers) [one end];
            [thread->_performers removeAllObjects];
            if (thread->_source) CFRunLoopSourceInvalidate(thread->_source);
        }
    }
}
static void left(void *of) {
    NSThread *thread = of;
    // The rest that is done at the end of a thread may ask which thread this is.
    pthread_setspecific(key, thread);
    finished(thread);
    pthread_setspecific(key, NULL);
    [thread release];
}

static void *begun(void *of) {
    NSThread *thread = of;
    pthread_setspecific(key, thread);
    thread->_thread = pthread_self();
    if (thread->_name) pthread_setname_np(thread->_name.UTF8String);
    __atomic_store_n(&thread->_state, WORKS, __ATOMIC_SEQ_CST);
    @autoreleasepool {
        [thread main];
    }
    @autoreleasepool {
        [NSThread exit];
    }
    return NULL;
}

static NSArray *commonModes(void) { return @[ (id)kCFRunLoopCommonModes ]; }

static void performed(void *of) {
    NSThread *thread = of;
    NSString *mode = [(id)CFRunLoopCopyCurrentMode(CFRunLoopGetCurrent()) autorelease];
    NSMutableArray *now = [NSMutableArray array];
    @synchronized(thread) {
        for (__NSPerformer *one in thread->_performers) {
            if ([one->_modes containsObject:mode]) {
                [now addObject:one];
                continue;
            }
            if (![one->_modes containsObject:(id)kCFRunLoopCommonModes]) continue;
            CFRunLoopRef loop = CFRunLoopGetCurrent();
            // The source is among the common ones in each of their modes.
            if (CFRunLoopContainsSource(loop, thread->_source, _NSMode(mode))) [now addObject:one];
        }
        [thread->_performers removeObjectsInArray:now];
        if (thread->_performers.count) CFRunLoopSourceSignal(thread->_source);
    }
    NSUInteger count = 0;
    @try {
        for (__NSPerformer *one in now) {
            count++;
            [one perform];
        }
    } @finally {
        // One that threw does not take the others with it.
        for (; count < now.count; count++) {
            @synchronized(thread) {
                [thread->_performers addObject:now[count]];
                CFRunLoopSourceSignal(thread->_source);
            }
        }
    }
}

static void perform(NSThread *thread, id target, SEL message, id argument, BOOL waits, NSArray *modes) {
    if (!modes.count) return;
    BOOL isOwn = thread == [NSThread currentThread];
    if (waits && isOwn) {
        SEND(target, message, argument);
        return;
    }
    __NSPerformer *one = [[__NSPerformer new] autorelease];
    one->_target = [target retain];
    one->_argument = [argument retain];
    one->_message = message;
    one->_modes = [modes copy];
    if (waits) one->_done = [NSCondition new];
    @synchronized(thread) {
        if (thread->_state == FINISHED || thread->_state == MADE) {
            [NSException raise:NSDestinationInvalidException
                        format:@"*** -[%@ performSelector:onThread:withObject:waitUntilDone:modes:]: target thread"
                                " exited while waiting for the perform",
                               [target class]];
        }
        if (!thread->_performers) {
            thread->_performers = [NSMutableArray new];
            CFRunLoopSourceContext context = {.info = thread, .perform = performed};
            thread->_source = CFRunLoopSourceCreate(NULL, 0, &context);
        }
        [thread->_performers addObject:one];
        // It has a place from before its first instruction on.
        while (!__atomic_load_n(&thread->_thread, __ATOMIC_SEQ_CST)) sched_yield();
        CFRunLoopRef loop = _CFRunLoopGet0(thread->_thread);
        for (NSString *mode in modes) CFRunLoopAddSource(loop, thread->_source, _NSMode(mode));
        CFRunLoopSourceSignal(thread->_source);
        CFRunLoopWakeUp(loop);
    }
    if (!waits) return;
    [one->_done lock];
    while (!one->_isDone) [one->_done wait];
    [one->_done unlock];
}

@implementation NSThread
+ (NSThread *)mainThread {
    start();
    return mainThread;
}
+ (NSThread *)currentThread {
    start();
    if (pthread_main_np()) return mainThread;
    NSThread *thread = pthread_getspecific(key);
    if (!thread) {
        // One that was not made here.
        thread = [NSThread new];
        thread->_state = WORKS;
        thread->_thread = pthread_self();
        pthread_setspecific(key, thread);
    }
    return thread;
}
+ (BOOL)isMainThread {
    return pthread_main_np() != 0;
}
+ (BOOL)isMultiThreaded {
    return areMany;
}
+ (void)detachNewThreadWithBlock:(void (^)(void))block {
    NSThread *thread = [[self alloc] initWithBlock:block];
    [thread start];
    [thread release];
}
+ (void)detachNewThreadSelector:(SEL)message toTarget:(id)target withObject:(id)argument {
    NSThread *thread = [[self alloc] initWithTarget:target selector:message object:argument];
    [thread start];
    [thread release];
}
+ (void)sleepUntilDate:(NSDate *)date {
    NSTimeInterval rest;
    while ((rest = date.timeIntervalSinceNow) > 0) [self sleepForTimeInterval:rest];
}
+ (void)sleepForTimeInterval:(NSTimeInterval)interval {
    if (!(interval > 0)) return;
    if (interval > INT32_MAX) interval = INT32_MAX;
    struct timespec time = {(time_t)interval, (long)((interval - floor(interval)) * 1e9)}, rest;
    while (nanosleep(&time, &rest) != 0 && errno == EINTR) time = rest;
}
+ (void)exit {
    NSThread *thread = [self currentThread];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSThreadWillExitNotification object:thread];
    finished(thread);
    pthread_exit(NULL);
}
+ (double)threadPriority {
    return [self currentThread].threadPriority;
}
+ (BOOL)setThreadPriority:(double)priority {
    struct sched_param how;
    int policy;
    if (!(priority >= 0 && priority <= 1) || pthread_getschedparam(pthread_self(), &policy, &how) != 0) return NO;
    int least = sched_get_priority_min(policy), most = sched_get_priority_max(policy);
    how.sched_priority = least + (int)lround(priority * (most - least));
    if (pthread_setschedparam(pthread_self(), policy, &how) != 0) return NO;
    [self currentThread]->_priority = priority;
    return YES;
}
+ (NSArray *)callStackReturnAddresses {
    void *frames[512];
    int count = backtrace(frames, 512);
    NSMutableArray *addresses = [NSMutableArray array];
    for (int index = 1; index < count; index++) [addresses addObject:@((NSUInteger)frames[index])];
    return addresses;
}
+ (NSArray *)callStackSymbols {
    void *frames[512];
    int count = backtrace(frames, 512);
    char **names = backtrace_symbols(frames, count);
    NSMutableArray *symbols = [NSMutableArray array];
    for (int index = 1; names && index < count; index++) [symbols addObject:@(names[index])];
    free(names);
    return symbols;
}

- (instancetype)init {
    if ((self = [super init])) {
        _service = NSQualityOfServiceDefault;
        _priority = 0.5;
        _stackSize = 512 * 1024;
    }
    return self;
}
- (instancetype)initWithTarget:(id)target selector:(SEL)message object:(id)argument {
    CHECK(target && message, "there is no target or no message");
    if ((self = [self init])) {
        _target = [target retain];
        _argument = [argument retain];
        _message = message;
    }
    return self;
}
- (instancetype)initWithBlock:(void (^)(void))block {
    CHECK(block, "there is no block");
    if ((self = [self init])) _block = [block copy];
    return self;
}
- (void)dealloc {
    [_target release];
    [_argument release];
    [_block release];
    [_dictionary release];
    [_name release];
    [_performers release];
    if (_source) CFRelease(_source);
    [super dealloc];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p>{number = %@, name = %@}", [self class], self,
                                      self.isMainThread ? @"1"
                                      : _thread         ? @(pthread_mach_thread_np(_thread))
                                                        : @"(null)",
                                      _name
                                          ?: self.isMainThread ? @"main"
                                                               : nil];
}

- (void)start {
    start();
    if (!areMany) {
        // Each of two threads that are made at once may say so.
        areMany = YES;
        [[NSNotificationCenter defaultCenter] postNotificationName:NSWillBecomeMultiThreadedNotification object:nil];
    }
    int made = MADE;
    CHECK(__atomic_compare_exchange_n(&_state, &made, STARTED, NO, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST),
          "the thread was started before");
    pthread_attr_t how;
    pthread_attr_init(&how);
    pthread_attr_setdetachstate(&how, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&how, MAX(_stackSize, (NSUInteger)PTHREAD_STACK_MIN));
    if (_service != NSQualityOfServiceDefault) pthread_attr_set_qos_class_np(&how, _NSClassOfService(_service), 0);
    // It lets go of itself at its end.
    [self retain];
    int error = pthread_create(&_thread, &how, begun, self);
    pthread_attr_destroy(&how);
    if (error) {
        _state = FINISHED;
        [self release];
        [NSException raise:NSGenericException format:@"a thread can not be made: %s", strerror(error)];
    }
}
- (void)main {
    if (_block) return _block();
    if (_target) SEND(_target, _message, _argument);
}
- (void)cancel {
    _isCancelled = YES;
}
- (BOOL)isCancelled {
    return _isCancelled;
}
- (BOOL)isExecuting {
    return __atomic_load_n(&_state, __ATOMIC_SEQ_CST) == WORKS;
}
- (BOOL)isFinished {
    return __atomic_load_n(&_state, __ATOMIC_SEQ_CST) == FINISHED;
}
- (BOOL)isMainThread {
    return self == [NSThread mainThread];
}
- (NSMutableDictionary *)threadDictionary {
    @synchronized(self) {
        if (!_dictionary) _dictionary = [NSMutableDictionary new];
        return _dictionary;
    }
}
- (NSString *)name {
    return _name;
}
- (void)setName:(NSString *)name {
    NSString *old = _name;
    _name = [name copy];
    [old release];
    // A thread can only say its own name.
    if (_state == WORKS && pthread_equal(_thread, pthread_self())) pthread_setname_np(_name ? _name.UTF8String : "");
}
- (NSUInteger)stackSize {
    return _stackSize;
}
- (void)setStackSize:(NSUInteger)size {
    // In whole pages, and only before it starts.
    if (_state == MADE && size) _stackSize = (size + 0x3FFF) & ~(NSUInteger)0x3FFF;
}
- (NSQualityOfService)qualityOfService {
    return _service;
}
- (void)setQualityOfService:(NSQualityOfService)service {
    if (_state == MADE) _service = service;
}
- (double)threadPriority {
    return _priority;
}
- (void)setThreadPriority:(double)priority {
    if (_state == WORKS && pthread_equal(_thread, pthread_self()))
        [NSThread setThreadPriority:priority];
    else if (priority >= 0 && priority <= 1)
        _priority = priority;
}
@end

@implementation NSObject (NSThreadPerformAdditions)
- (void)performSelectorOnMainThread:(SEL)message
                         withObject:(id)argument
                      waitUntilDone:(BOOL)wait
                              modes:(NSArray<NSString *> *)modes {
    perform([NSThread mainThread], self, message, argument, wait, modes);
}
- (void)performSelectorOnMainThread:(SEL)message withObject:(id)argument waitUntilDone:(BOOL)wait {
    perform([NSThread mainThread], self, message, argument, wait, commonModes());
}
- (void)performSelector:(SEL)message
               onThread:(NSThread *)thread
             withObject:(id)argument
          waitUntilDone:(BOOL)wait
                  modes:(NSArray<NSString *> *)modes {
    if (thread) perform(thread, self, message, argument, wait, modes);
}
- (void)performSelector:(SEL)message onThread:(NSThread *)thread withObject:(id)argument waitUntilDone:(BOOL)wait {
    if (thread) perform(thread, self, message, argument, wait, commonModes());
}
- (void)performSelectorInBackground:(SEL)message withObject:(id)argument {
    [NSThread detachNewThreadSelector:message toTarget:self withObject:argument];
}
@end
