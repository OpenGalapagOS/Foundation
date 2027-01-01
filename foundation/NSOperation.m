// SPDX-License-Identifier: Apache-2.0
// Pieces of work, what each of them waits for, and the queues that give them threads.
#import "threads.h"
#include <objc/message.h>
#include <pthread.h>

NSExceptionName const NSInvocationOperationVoidResultException = @"NSInvocationOperationVoidResultException";
NSExceptionName const NSInvocationOperationCancelledException = @"NSInvocationOperationCancelledException";

// One lock for what operations know of each other. Nothing that a program wrote is called with it held.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t finished = PTHREAD_COND_INITIALIZER;
#define LOCKED(what) \
    do { \
        pthread_mutex_lock(&lock); \
        what; \
        pthread_mutex_unlock(&lock); \
    } while (0)

enum { WAITS, WORKS, ENDED };
@interface NSOperation () {
  @public
    NSOperationQueue *_queue; // that it is in, which keeps it
    NSMutableArray *_needs;
    NSHashTable *_neededBy;
    void (^_completion)(void);
    NSString *_name;
    NSOperationQueuePriority _priority;
    NSQualityOfService _service;
    double _threadPriority;
    int _state;
    // Whether its end was told, a queue has given it a thread, and it has the queue for itself.
    BOOL _isCancelled, _isOver, _isGiven, _isBarrier, _isReadyNow;
}
- (void)_lookWhetherReady;
@end
@interface NSOperationQueue () {
  @public
    NSMutableArray<NSOperation *> *_operations;
    NSInteger _most, _working;
    BOOL _isSuspended, _isMain;
    NSString *_name;
    NSQualityOfService _service;
    dispatch_queue_t _under;
}
- (void)_giveThreads;
- (void)_isDoneWith:(NSOperation *)operation;
@end

@implementation NSOperation
// The names with "is" are those that are told of. A value without it is the same.
+ (NSSet *)keyPathsForValuesAffectingValueForKey:(NSString *)key {
    static NSDictionary *same;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        same = [@{
            @"ready" : @"isReady",
            @"executing" : @"isExecuting",
            @"finished" : @"isFinished",
            @"cancelled" : @"isCancelled"
        } retain];
    });
    NSString *other = same[key];
    return other ? [NSSet setWithObject:other] : [super keyPathsForValuesAffectingValueForKey:key];
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    return NO;
}
- (instancetype)init {
    if ((self = [super init])) {
        _service = NSQualityOfServiceDefault;
        _threadPriority = 0.5;
    }
    return self;
}
- (void)dealloc {
    [_needs release];
    [_neededBy release];
    [_completion release];
    [_name release];
    [super dealloc];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p isFinished=%s isReady=%s isCancelled=%s isExecuting=%s>", [self class],
                                      self, self.isFinished ? "YES" : "NO", self.isReady ? "YES" : "NO",
                                      self.isCancelled ? "YES" : "NO", self.isExecuting ? "YES" : "NO"];
}

// A class of a program that says itself when it is done tells its observers so, and that is how it is known here.
- (void)didChangeValueForKey:(NSString *)key {
    [super didChangeValueForKey:key];
    if ([key isEqual:@"isFinished"] || [key isEqual:@"finished"]) {
        if (self.isFinished) [self _ended];
    } else if ([key isEqual:@"isReady"] || [key isEqual:@"ready"]) {
        [self _lookWhetherReady];
        NSOperationQueue *queue;
        LOCKED(queue = [_queue retain]);
        [queue _giveThreads];
        [queue release];
    }
}
// A program may say itself when it is ready, so it is asked while nothing is held. Once it was, it stays so, since
// two threads may find it out at the same time.
- (void)_lookWhetherReady {
    if (self.isReady) LOCKED(_isReadyNow = YES);
}
- (void)_readyMayHaveChanged {
    [self willChangeValueForKey:@"isReady"];
    [self didChangeValueForKey:@"isReady"];
}
- (void)_ended {
    BOOL wasOver;
    void (^completion)(void) = nil;
    NSArray *waiting = nil;
    LOCKED({
        wasOver = _isOver;
        _isOver = YES;
        if (!wasOver) {
            completion = _completion;
            _completion = nil;
            waiting = [_neededBy.allObjects retain];
            pthread_cond_broadcast(&finished);
        }
    });
    if (wasOver) return;
    if (completion) {
        dispatch_async(dispatch_get_global_queue(_NSClassOfService(_service), 0), completion);
        [completion release];
    }
    [_queue _isDoneWith:self];
    for (NSOperation *one in waiting) [one _readyMayHaveChanged];
    [waiting release];
}

- (void)start {
    if (self.isFinished) return;
    if (!self.isCancelled) {
        if (self.isExecuting) {
            [NSException raise:NSInvalidArgumentException
                        format:@"*** -[%@ start]: receiver is already executing", [self class]];
        }
        if (!self.isReady) {
            [NSException raise:NSInvalidArgumentException
                        format:@"*** -[%@ start]: receiver is not yet ready to execute", [self class]];
        }
        [self willChangeValueForKey:@"isExecuting"];
        LOCKED(_state = WORKS);
        [self didChangeValueForKey:@"isExecuting"];
    }
    // The end lets go of what keeps it.
    [self retain];
    @try {
        if (!self.isCancelled) [self main];
    } @finally {
        BOOL worked = _state == WORKS;
        if (worked) [self willChangeValueForKey:@"isExecuting"];
        [self willChangeValueForKey:@"isFinished"];
        LOCKED(_state = ENDED);
        if (worked) [self didChangeValueForKey:@"isExecuting"];
        [self didChangeValueForKey:@"isFinished"];
        [self release];
    }
}
- (void)main {
}
- (void)cancel {
    BOOL was;
    LOCKED(was = _isCancelled || _state == ENDED);
    if (was) return;
    [self willChangeValueForKey:@"isCancelled"];
    LOCKED(_isCancelled = YES);
    [self didChangeValueForKey:@"isCancelled"];
    // It waits for nothing any more.
    if (_state == WAITS) [self _readyMayHaveChanged];
}
- (BOOL)isCancelled {
    return _isCancelled;
}
- (BOOL)isExecuting {
    return __atomic_load_n(&_state, __ATOMIC_SEQ_CST) == WORKS;
}
- (BOOL)isFinished {
    return __atomic_load_n(&_state, __ATOMIC_SEQ_CST) == ENDED;
}
- (BOOL)isConcurrent {
    return NO;
}
- (BOOL)isAsynchronous {
    return self.isConcurrent;
}
- (BOOL)isReady {
    BOOL isReady = YES;
    LOCKED({
        if (!_isCancelled)
            for (NSOperation *one in _needs) isReady = isReady && one->_isOver;
    });
    return isReady;
}
- (void)addDependency:(NSOperation *)operation {
    CHECK(operation, "there is no operation");
    if (operation == self) return;
    // One that was done before nobody observed it is known from now on.
    if (operation.isFinished) [operation _ended];
    LOCKED({
        if (!_needs) _needs = [NSMutableArray new];
        if (![_needs containsObject:operation]) {
            [_needs addObject:operation];
            if (!operation->_neededBy) operation->_neededBy = [[NSHashTable weakObjectsHashTable] retain];
            [operation->_neededBy addObject:self];
            _isReadyNow = NO;
        }
    });
    [self _readyMayHaveChanged];
}
- (void)removeDependency:(NSOperation *)operation {
    LOCKED({
        [operation->_neededBy removeObject:self];
        [_needs removeObjectIdenticalTo:operation];
    });
    [self _readyMayHaveChanged];
}
- (NSArray *)dependencies {
    NSArray *needs;
    LOCKED(needs = [[NSArray alloc] initWithArray:_needs ?: @[]]);
    return [needs autorelease];
}
- (void)waitUntilFinished {
    NSOperationQueue *queue;
    LOCKED(queue = [[_queue retain] autorelease]);
    if (queue && queue->_isMain && pthread_main_np()) {
        // Nobody else would do it. Its turn comes later, and finds it done.
        LOCKED({
            if (!_isGiven) queue->_working++;
            _isGiven = YES;
        });
        if (_state == WAITS && self.isReady) [self start];
        if (self.isFinished) return;
    }
    LOCKED({
        while (!_isOver && !(_state == ENDED)) pthread_cond_wait(&finished, &lock);
    });
}

- (NSOperationQueuePriority)queuePriority {
    return _priority;
}
- (void)setQueuePriority:(NSOperationQueuePriority)priority {
    // To the nearest that there is, toward normal.
    _priority = priority <= -8  ? -8
                : priority < 0  ? (priority <= -4 ? -4 : 0)
                : priority >= 8 ? 8
                : priority >= 4 ? 4
                                : 0;
}
- (void (^)(void))completionBlock {
    void (^block)(void);
    LOCKED(block = [[_completion retain] autorelease]);
    return block;
}
- (void)setCompletionBlock:(void (^)(void))block {
    void (^old)(void);
    block = [block copy];
    LOCKED({
        old = _completion;
        _completion = block;
    });
    [old release];
}
- (double)threadPriority {
    return _threadPriority;
}
- (void)setThreadPriority:(double)priority {
    _threadPriority = priority;
}
- (NSQualityOfService)qualityOfService {
    return _service;
}
- (void)setQualityOfService:(NSQualityOfService)service {
    _service = service;
}
- (NSString *)name {
    return _name;
}
- (void)setName:(NSString *)name {
    NSString *old = _name;
    _name = [name copy];
    [old release];
}
@end

@implementation NSBlockOperation {
    NSMutableArray *_blocks;
}
+ (instancetype)blockOperationWithBlock:(void (^)(void))block {
    NSBlockOperation *operation = [[self new] autorelease];
    [operation addExecutionBlock:block];
    return operation;
}
- (void)dealloc {
    [_blocks release];
    [super dealloc];
}
- (void)addExecutionBlock:(void (^)(void))block {
    CHECK(block, "there is no block");
    CHECK(!self.isExecuting && !self.isFinished, "blocks cannot be added after the operation has started or finished");
    void (^copied)(void) = [block copy];
    @synchronized(self) {
        if (!_blocks) _blocks = [NSMutableArray new];
        [_blocks addObject:copied];
    }
    [copied release];
}
- (NSArray *)executionBlocks {
    @synchronized(self) {
        return [NSArray arrayWithArray:_blocks ?: @[]];
    }
}
- (void)main {
    NSArray *blocks = self.executionBlocks;
    if (blocks.count == 1) return ((void (^)(void))blocks[0])();
    dispatch_apply(blocks.count, DISPATCH_APPLY_AUTO, ^(size_t index) {
        @autoreleasepool {
            ((void (^)(void))blocks[index])();
        }
    });
}
@end

@implementation NSInvocationOperation {
    NSInvocation *_invocation;
    NSException *_exception;
}
- (instancetype)init {
    [self release];
    return nil;
}
- (instancetype)initWithTarget:(id)target selector:(SEL)message object:(id)argument {
    NSMethodSignature *types = [target methodSignatureForSelector:message];
    if (!types || types.numberOfArguments > 3) {
        [self release];
        return nil;
    }
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:types];
    invocation.target = target;
    invocation.selector = message;
    if (types.numberOfArguments == 3) [invocation setArgument:&argument atIndex:2];
    return [self initWithInvocation:invocation];
}
- (instancetype)initWithInvocation:(NSInvocation *)invocation {
    if ((self = [super init])) {
        _invocation = [invocation retain];
        [_invocation retainArguments];
    }
    return self;
}
- (void)dealloc {
    [_invocation release];
    [_exception release];
    [super dealloc];
}
- (NSInvocation *)invocation {
    return _invocation;
}
- (void)main {
    @try {
        [_invocation invoke];
    } @catch (NSException *exception) { _exception = [exception retain]; }
}
- (id)result {
    if (_exception) @throw _exception;
    if (self.isCancelled) {
        [NSException raise:NSInvocationOperationCancelledException
                    format:@"*** -[%@ result]: operation was cancelled", [self class]];
    }
    if (!self.isFinished) return nil;
    const char *type = _invocation.methodSignature.methodReturnType;
    if (*type == 'v') {
        [NSException raise:NSInvocationOperationVoidResultException
                    format:@"*** -[%@ result]: void result", [self class]];
    }
    if (*type == '@' || *type == '#') {
        id result = nil;
        [_invocation getReturnValue:&result];
        return result;
    }
    void *room = calloc(1, _invocation.methodSignature.methodReturnLength);
    [_invocation getReturnValue:room];
    NSValue *value = [NSValue valueWithBytes:room objCType:type];
    free(room);
    return value;
}
@end

static pthread_key_t current;
static void __attribute__((constructor)) make_key(void) { pthread_key_create(&current, NULL); }

@implementation NSOperationQueue
+ (NSOperationQueue *)mainQueue {
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [NSOperationQueue new];
        queue->_isMain = YES;
        queue->_most = 1;
        queue->_under = dispatch_get_main_queue();
        queue->_name = @"NSOperationQueue Main Queue";
    });
    return queue;
}
+ (NSOperationQueue *)currentQueue {
    NSOperationQueue *queue = pthread_getspecific(current);
    return queue ?: pthread_main_np() ? [self mainQueue] : nil;
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    return ![key isEqual:@"operations"] && ![key isEqual:@"operationCount"];
}
- (instancetype)init {
    if ((self = [super init])) {
        _operations = [NSMutableArray new];
        _most = NSOperationQueueDefaultMaxConcurrentOperationCount;
        _service = NSQualityOfServiceDefault;
    }
    return self;
}
- (void)dealloc {
    // Each operation in it keeps it, so there are none.
    [_operations release];
    [_name release];
    if (_under) dispatch_release(_under);
    [super dealloc];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p>{name = '%@'}", [self class], self, self.name];
}

// The one that is to have a thread now, with the lock held.
- (NSOperation *)_next {
    NSOperation *best = nil;
    if (_isSuspended || (_most >= 0 && _working >= _most)) return nil;
    BOOL isFirst = YES;
    for (NSOperation *one in _operations) {
        if (one->_isBarrier) {
            // It waits for all before it, and all after it for it.
            if (isFirst && !one->_isGiven) best = one;
            break;
        }
        isFirst = NO;
        if (!one->_isGiven && one->_isReadyNow && (!best || one->_priority > best->_priority)) best = one;
    }
    return best;
}
- (void)_giveThreads {
    for (;;) {
        NSOperation *next;
        dispatch_queue_t under;
        LOCKED({
            if ((next = [[self _next] retain])) {
                next->_isGiven = YES;
                _working++;
            }
            under = _under;
        });
        if (!next) return;
        NSQualityOfService service = next->_service == NSQualityOfServiceDefault ? _service : next->_service;
        dispatch_async(under ?: dispatch_get_global_queue(_NSClassOfService(service), 0), ^{
            void *before = pthread_getspecific(current);
            pthread_setspecific(current, self);
            @autoreleasepool {
                [next start];
            }
            pthread_setspecific(current, before);
        });
        [next release];
    }
}
- (void)_isDoneWith:(NSOperation *)operation {
    [[self retain] autorelease];
    [self willChangeValueForKey:@"operations"];
    [self willChangeValueForKey:@"operationCount"];
    LOCKED({
        if (operation->_isGiven) _working--;
        operation->_queue = nil;
        [_operations removeObjectIdenticalTo:operation];
        pthread_cond_broadcast(&finished);
    });
    [self didChangeValueForKey:@"operationCount"];
    [self didChangeValueForKey:@"operations"];
    // That it was in it kept the queue.
    [self autorelease];
    [self _giveThreads];
}

- (void)addOperation:(NSOperation *)operation {
    CHECK(operation, "there is no operation");
    [self addOperations:@[ operation ] waitUntilFinished:NO];
}
- (void)addOperationWithBlock:(void (^)(void))block {
    [self addOperation:[NSBlockOperation blockOperationWithBlock:block]];
}
- (void)addBarrierBlock:(void (^)(void))barrier {
    NSBlockOperation *operation = [NSBlockOperation blockOperationWithBlock:barrier];
    operation->_isBarrier = YES;
    [self addOperation:operation];
}
- (void)addOperations:(NSArray<NSOperation *> *)operations waitUntilFinished:(BOOL)wait {
    for (NSOperation *one in operations) {
        CHECK(!one.isFinished && !one->_isOver, "the operation is finished and can not be enqueued");
        CHECK(!one.isExecuting, "the operation is executing and can not be enqueued");
    }
    BOOL isTaken = NO;
    [self willChangeValueForKey:@"operations"];
    [self willChangeValueForKey:@"operationCount"];
    LOCKED({
        for (NSOperation *one in operations) isTaken = isTaken || one->_queue;
        if (!isTaken) {
            for (NSOperation *one in operations) {
                one->_queue = [self retain];
                [_operations addObject:one];
            }
        }
    });
    [self didChangeValueForKey:@"operationCount"];
    [self didChangeValueForKey:@"operations"];
    CHECK(!isTaken, "the operation is in a queue already");
    for (NSOperation *one in operations) [one _lookWhetherReady];
    [self _giveThreads];
    if (!wait) return;
    for (NSOperation *one in operations) [one waitUntilFinished];
}
- (NSArray *)operations {
    NSArray *all;
    LOCKED(all = [[NSArray alloc] initWithArray:_operations]);
    return [all autorelease];
}
- (NSUInteger)operationCount {
    NSUInteger count;
    LOCKED(count = _operations.count);
    return count;
}
- (void)cancelAllOperations {
    for (NSOperation *one in self.operations) [one cancel];
}
- (void)waitUntilAllOperationsAreFinished {
    LOCKED({
        while (_operations.count) pthread_cond_wait(&finished, &lock);
    });
}

- (NSInteger)maxConcurrentOperationCount {
    return _most;
}
- (void)setMaxConcurrentOperationCount:(NSInteger)count {
    CHECK(count >= NSOperationQueueDefaultMaxConcurrentOperationCount, "the count is below 0");
    if (_isMain) return;
    LOCKED(_most = count);
    [self _giveThreads];
}
- (BOOL)isSuspended {
    return _isSuspended;
}
- (void)setSuspended:(BOOL)suspended {
    if (_isMain) return;
    LOCKED(_isSuspended = suspended);
    [self _giveThreads];
}
- (NSString *)name {
    return _name ?: [NSString stringWithFormat:@"NSOperationQueue %p", self];
}
- (void)setName:(NSString *)name {
    NSString *old = _name;
    _name = [name copy];
    [old release];
}
- (NSQualityOfService)qualityOfService {
    return _isMain ? NSQualityOfServiceUserInteractive : _service;
}
- (void)setQualityOfService:(NSQualityOfService)service {
    if (!_isMain) _service = service;
}
- (dispatch_queue_t)underlyingQueue {
    return _under;
}
- (void)setUnderlyingQueue:(dispatch_queue_t)queue {
    CHECK(queue != dispatch_get_main_queue(), "the main queue has an operation queue of its own");
    CHECK(!self.operationCount, "there are operations in the queue");
    if (_isMain) return;
    if (queue) dispatch_retain(queue);
    if (_under) dispatch_release(_under);
    _under = queue;
}
@end
