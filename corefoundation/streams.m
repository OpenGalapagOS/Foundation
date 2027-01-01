// SPDX-License-Identifier: Apache-2.0
// Streams. Each is one of CoreFoundation, or of a class that a program wrote.
#import "classes.h"
#include <CoreFoundation/CFStreamAbstract.h>
#include <errno.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <pthread.h>

// Two streams, of which one gives what the other took.

typedef struct {
    pthread_mutex_t lock;
    pthread_cond_t changed;
    int uses;
    CFIndex size, first, count;
    CFReadStreamRef reader; // While it is open. Neither keeps the other.
    CFWriteStreamRef writer;
    Boolean readerIsGone, writerIsGone;
    UInt8 bytes[];
} Pair;

// A pair is unlocked again with every way out.
static void letGo(Pair **pair) { pthread_mutex_unlock(&(*pair)->lock); }
#define LOCKED(of) \
    Pair *pair __attribute__((cleanup(letGo))) = of; \
    pthread_mutex_lock(&pair->lock)

// Delayed, so that whoever listens is not called with the lock.
static void tellReader(Pair *pair) {
    if (!pair->reader) return;
    if (pair->count)
        _CFReadStreamSignalEventDelayed(pair->reader, kCFStreamEventHasBytesAvailable, NULL);
    else if (pair->writerIsGone)
        _CFReadStreamSignalEventDelayed(pair->reader, kCFStreamEventEndEncountered, NULL);
}
static void tellWriter(Pair *pair) {
    if (pair->writer && (pair->count < pair->size || pair->readerIsGone))
        _CFWriteStreamSignalEventDelayed(pair->writer, kCFStreamEventCanAcceptBytes, NULL);
}
static void *begin(void *info) {
    LOCKED(info);
    pair->uses++;
    return pair;
}
static void end(Pair *pair) {
    pthread_mutex_lock(&pair->lock);
    int uses = --pair->uses;
    pthread_mutex_unlock(&pair->lock);
    if (uses) return;
    pthread_mutex_destroy(&pair->lock);
    pthread_cond_destroy(&pair->changed);
    free(pair);
}

static void *beginRead(CFReadStreamRef stream, void *info) { return begin(info); }
static void *beginWrite(CFWriteStreamRef stream, void *info) { return begin(info); }
static Boolean openRead(CFReadStreamRef stream, CFErrorRef *error, Boolean *isOpen, void *info) {
    LOCKED(info);
    *isOpen = TRUE;
    pair->reader = stream;
    tellReader(pair);
    return TRUE;
}
static Boolean openWrite(CFWriteStreamRef stream, CFErrorRef *error, Boolean *isOpen, void *info) {
    LOCKED(info);
    *isOpen = TRUE;
    pair->writer = stream;
    tellWriter(pair);
    return TRUE;
}
static void closeRead(CFReadStreamRef stream, void *info) {
    LOCKED(info);
    pair->reader = NULL;
    pair->readerIsGone = TRUE;
    pthread_cond_broadcast(&pair->changed);
    tellWriter(pair);
}
static void closeWrite(CFWriteStreamRef stream, void *info) {
    LOCKED(info);
    pair->writer = NULL;
    pair->writerIsGone = TRUE;
    pthread_cond_broadcast(&pair->changed);
    tellReader(pair);
}
static void endRead(CFReadStreamRef stream, void *info) {
    closeRead(stream, info);
    end(info);
}
static void endWrite(CFWriteStreamRef stream, void *info) {
    closeWrite(stream, info);
    end(info);
}
static CFIndex give(CFReadStreamRef stream, UInt8 *buffer, CFIndex length, CFErrorRef *error, Boolean *isAtEnd,
                    void *info) {
    LOCKED(info);
    while (!pair->count && !pair->writerIsGone) pthread_cond_wait(&pair->changed, &pair->lock);
    CFIndex given = length < pair->count ? length : pair->count;
    for (CFIndex left = given; left;) {
        CFIndex here = pair->size - pair->first < left ? pair->size - pair->first : left;
        memcpy(buffer, pair->bytes + pair->first, (size_t)here);
        pair->first = (pair->first + here) % pair->size;
        buffer += here;
        left -= here;
    }
    pair->count -= given;
    *isAtEnd = !pair->count && pair->writerIsGone;
    pthread_cond_broadcast(&pair->changed);
    tellWriter(pair);
    if (pair->count) tellReader(pair);
    return given;
}
static CFIndex take(CFWriteStreamRef stream, const UInt8 *buffer, CFIndex length, CFErrorRef *error, void *info) {
    LOCKED(info);
    while (pair->count == pair->size && !pair->readerIsGone) pthread_cond_wait(&pair->changed, &pair->lock);
    if (pair->readerIsGone) {
        *error = CFErrorCreate(NULL, kCFErrorDomainPOSIX, EPIPE, NULL);
        return -1;
    }
    CFIndex taken = length < pair->size - pair->count ? length : pair->size - pair->count;
    for (CFIndex left = taken; left;) {
        CFIndex at = (pair->first + pair->count) % pair->size, here = pair->size - at < left ? pair->size - at : left;
        memcpy(pair->bytes + at, buffer, (size_t)here);
        pair->count += here;
        buffer += here;
        left -= here;
    }
    pthread_cond_broadcast(&pair->changed);
    tellReader(pair);
    if (pair->count < pair->size) tellWriter(pair);
    return taken;
}
static Boolean canGive(CFReadStreamRef stream, CFErrorRef *error, void *info) {
    LOCKED(info);
    return pair->count || pair->writerIsGone;
}
static Boolean canTake(CFWriteStreamRef stream, CFErrorRef *error, void *info) {
    LOCKED(info);
    return pair->count < pair->size || pair->readerIsGone;
}
static void listenRead(CFReadStreamRef stream, CFRunLoopRef loop, CFStringRef mode, void *info) {
    LOCKED(info);
    tellReader(pair);
}
static void listenWrite(CFWriteStreamRef stream, CFRunLoopRef loop, CFStringRef mode, void *info) {
    LOCKED(info);
    tellWriter(pair);
}

CF_EXPORT void CFStreamCreateBoundPair(CFAllocatorRef allocator, CFReadStreamRef *reader, CFWriteStreamRef *writer,
                                       CFIndex size) {
    static const CFReadStreamCallBacks reads = {
        .version = 2,
        .create = beginRead,
        .finalize = endRead,
        .open = openRead,
        .read = give,
        .canRead = canGive,
        .close = closeRead,
        .schedule = listenRead,
    };
    static const CFWriteStreamCallBacks writes = {
        .version = 2,
        .create = beginWrite,
        .finalize = endWrite,
        .open = openWrite,
        .write = take,
        .canWrite = canTake,
        .close = closeWrite,
        .schedule = listenWrite,
    };
    if (size <= 0) size = 4096;
    Pair *pair = calloc(1, sizeof(Pair) + (size_t)size);
    pthread_mutex_init(&pair->lock, NULL);
    pthread_cond_init(&pair->changed, NULL);
    pair->uses = 1;
    pair->size = size;
    CFReadStreamRef one = CFReadStreamCreate(allocator, &reads, pair);
    CFWriteStreamRef other = CFWriteStreamCreate(allocator, &writes, pair);
    end(pair);
    if (reader)
        *reader = one;
    else
        CFRelease(one);
    if (writer)
        *writer = other;
    else
        CFRelease(other);
}

// Listens for a function of CoreFoundation to a stream of a class that a program wrote.
@interface __NSStreamListener : NSObject {
  @public
    CFOptionFlags _events;
    void (*_call)(CFTypeRef, CFStreamEventType, void *);
    CFStreamClientContext _context;
}
@end
@implementation __NSStreamListener
- (void)stream:(NSStream *)stream handleEvent:(NSUInteger)event {
    if (event & _events) _call(stream, event, _context.info);
}
- (void)dealloc {
    if (_context.release && _context.info) _context.release(_context.info);
    [super dealloc];
}
@end

CF_INLINE CFStringRef named(NSString *mode) {
    return [mode isEqual:(id)kCFRunLoopCommonModes] ? kCFRunLoopCommonModes : (CFStringRef)mode;
}
CF_INLINE CFRunLoopRef looped(id loop) {
    return (CFRunLoopRef)((id(*)(id, SEL))objc_msgSend)(loop, sel_getUid("getCFRunLoop"));
}

@implementation NSStream
+ (void)getBoundStreamsWithBufferSize:(NSUInteger)size
                          inputStream:(NSInputStream **)input
                         outputStream:(NSOutputStream **)output {
    CFReadStreamRef reader;
    CFWriteStreamRef writer;
    CFStreamCreateBoundPair(NULL, &reader, &writer, (CFIndex)size);
    [(id)reader autorelease];
    [(id)writer autorelease];
    if (input) *input = (id)reader;
    if (output) *output = (id)writer;
}
- (void)open {
    ABSTRACT;
}
- (void)close {
    ABSTRACT;
}
- (id)delegate {
    ABSTRACT;
}
- (void)setDelegate:(id)delegate {
    ABSTRACT;
}
- (id)propertyForKey:(NSString *)key {
    ABSTRACT;
}
- (BOOL)setProperty:(id)property forKey:(NSString *)key {
    ABSTRACT;
}
- (void)scheduleInRunLoop:(id)loop forMode:(NSString *)mode {
    ABSTRACT;
}
- (void)removeFromRunLoop:(id)loop forMode:(NSString *)mode {
    ABSTRACT;
}
- (NSUInteger)streamStatus {
    ABSTRACT;
}
- (NSError *)streamError {
    ABSTRACT;
}

// What the functions of CoreFoundation ask of a stream of another class.
- (CFStreamError)_cfStreamError {
    NSError *error = [self streamError];
    if (!error) return (CFStreamError){0, 0};
    CFStreamErrorDomain domain = kCFStreamErrorDomainCustom;
    if ([[error domain] isEqual:(id)kCFErrorDomainPOSIX]) domain = kCFStreamErrorDomainPOSIX;
    if ([[error domain] isEqual:(id)kCFErrorDomainOSStatus]) domain = kCFStreamErrorDomainMacOSStatus;
    return (CFStreamError){domain, (SInt32)[error code]};
}
- (BOOL)_setCFClientFlags:(CFOptionFlags)events callback:(void *)call context:(CFStreamClientContext *)context {
    static char key;
    __NSStreamListener *listener = nil;
    if (call) {
        listener = [[__NSStreamListener new] autorelease];
        listener->_events = events;
        listener->_call = call;
        if (context) listener->_context = *context;
        if (context && context->retain && context->info) listener->_context.info = context->retain(context->info);
    }
    [self setDelegate:listener];
    objc_setAssociatedObject(self, &key, listener, OBJC_ASSOCIATION_RETAIN);
    return YES;
}
static id loopOf(CFRunLoopRef loop) {
    Class NSRunLoop = objc_getClass("NSRunLoop");
    return ((id(*)(id, SEL, CFRunLoopRef))objc_msgSend)(NSRunLoop, sel_getUid("_runLoopOf:"), loop);
}
- (void)_scheduleInCFRunLoop:(CFRunLoopRef)loop forMode:(CFStringRef)mode {
    [self scheduleInRunLoop:loopOf(loop) forMode:(NSString *)mode];
}
- (void)_unscheduleFromCFRunLoop:(CFRunLoopRef)loop forMode:(CFStringRef)mode {
    [self removeFromRunLoop:loopOf(loop) forMode:(NSString *)mode];
}
@end

// A subclass is its own stream. Everything else is one of CoreFoundation.
#define MADE(Class, by) \
    if (object_getClass(self) != [Class class]) return [super init]; \
    [self release]; \
    return (id)by

CF_INLINE CFURLRef fileOf(NSString *path) {
    return (
        CFURLRef)[(id)CFURLCreateWithFileSystemPath(NULL, (CFStringRef)path, kCFURLPOSIXPathStyle, FALSE) autorelease];
}

@implementation NSInputStream
+ (instancetype)inputStreamWithData:(NSData *)data {
    return [[[self alloc] initWithData:data] autorelease];
}
+ (instancetype)inputStreamWithFileAtPath:(NSString *)path {
    return [[[self alloc] initWithFileAtPath:path] autorelease];
}
+ (instancetype)inputStreamWithURL:(NSURL *)url {
    return [[[self alloc] initWithURL:url] autorelease];
}
- (instancetype)initWithData:(NSData *)data {
    MADE(NSInputStream, CFReadStreamCreateWithData(NULL, (CFDataRef)data));
}
- (instancetype)initWithURL:(NSURL *)url {
    MADE(NSInputStream, (url ? CFReadStreamCreateWithFile(NULL, (CFURLRef)url) : NULL));
}
- (instancetype)initWithFileAtPath:(NSString *)path {
    if (path) return [self initWithURL:(NSURL *)fileOf(path)];
    [self release];
    return nil;
}
- (CFTypeID)_cfTypeID {
    return CFReadStreamGetTypeID();
}
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length {
    ABSTRACT;
}
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length {
    return NO;
}
- (BOOL)hasBytesAvailable {
    ABSTRACT;
}
@end

@implementation NSOutputStream
+ (instancetype)outputStreamToMemory {
    return [[[self alloc] initToMemory] autorelease];
}
+ (instancetype)outputStreamToBuffer:(uint8_t *)buffer capacity:(NSUInteger)capacity {
    return [[[self alloc] initToBuffer:buffer capacity:capacity] autorelease];
}
+ (instancetype)outputStreamToFileAtPath:(NSString *)path append:(BOOL)appends {
    return [[[self alloc] initToFileAtPath:path append:appends] autorelease];
}
+ (instancetype)outputStreamWithURL:(NSURL *)url append:(BOOL)appends {
    return [[[self alloc] initWithURL:url append:appends] autorelease];
}
- (instancetype)init {
    return [self initToMemory];
}
- (instancetype)initToMemory {
    MADE(NSOutputStream, CFWriteStreamCreateWithAllocatedBuffers(NULL, kCFAllocatorDefault));
}
- (instancetype)initToBuffer:(uint8_t *)buffer capacity:(NSUInteger)capacity {
    MADE(NSOutputStream, CFWriteStreamCreateWithBuffer(NULL, buffer, (CFIndex)capacity));
}
static CFWriteStreamRef toFile(NSURL *url, BOOL appends) {
    CFWriteStreamRef stream = url ? CFWriteStreamCreateWithFile(NULL, (CFURLRef)url) : NULL;
    if (stream && appends) CFWriteStreamSetProperty(stream, kCFStreamPropertyAppendToFile, kCFBooleanTrue);
    return stream;
}
- (instancetype)initWithURL:(NSURL *)url append:(BOOL)appends {
    MADE(NSOutputStream, toFile(url, appends));
}
- (instancetype)initToFileAtPath:(NSString *)path append:(BOOL)appends {
    if (path) return [self initWithURL:(NSURL *)fileOf(path) append:appends];
    [self release];
    return nil;
}
- (CFTypeID)_cfTypeID {
    return CFWriteStreamGetTypeID();
}
- (NSInteger)write:(const uint8_t *)buffer maxLength:(NSUInteger)length {
    ABSTRACT;
}
- (BOOL)hasSpaceAvailable {
    ABSTRACT;
}
@end

// The delegate is what the client of the stream has. Nothing keeps it.
static void told(CFTypeRef stream, CFStreamEventType event, void *delegate) {
    SEL message = @selector(stream:handleEvent:);
    if (![(id)delegate respondsToSelector:message]) return;
    [[(id)delegate retain] autorelease];
    ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)((id)delegate, message, (id)stream, event);
}
static const CFOptionFlags every = kCFStreamEventOpenCompleted | kCFStreamEventHasBytesAvailable |
                                   kCFStreamEventCanAcceptBytes | kCFStreamEventErrorOccurred |
                                   kCFStreamEventEndEncountered;

#define STREAM(Kind) \
    COUNTED_BY_COREFOUNDATION \
    KNOWN_BY_COREFOUNDATION \
    COMPARED_BY_COREFOUNDATION \
    DESCRIBED_BY_COREFOUNDATION \
    -(NSString *)description { \
        return [(id)CFCopyDescription((CFTypeRef)self) autorelease]; \
    } \
    -(void)open { \
        Kind##Open((Kind##Ref)self); \
    } \
    -(void)close { \
        Kind##Close((Kind##Ref)self); \
    } \
    -(id)delegate { \
        return (id)_##Kind##GetClient((Kind##Ref)self) ?: self; \
    } \
    -(void)setDelegate : (id)delegate { \
        CFStreamClientContext context = {.info = delegate == self ? nil : delegate}; \
        BOOL is = context.info != nil; \
        Kind##SetClient((Kind##Ref)self, is ? every : 0, is ? (Kind##ClientCallBack)told : NULL, \
                        is ? &context : NULL); \
    } \
    -(id)propertyForKey : (NSString *)key { \
        return [(id)Kind##CopyProperty((Kind##Ref)self, (CFStringRef)key) autorelease]; \
    } \
    -(BOOL)setProperty : (id)property forKey : (NSString *)key { \
        return Kind##SetProperty((Kind##Ref)self, (CFStringRef)key, (CFTypeRef)property); \
    } \
    -(void)scheduleInRunLoop : (id)loop forMode : (NSString *)mode { \
        Kind##ScheduleWithRunLoop((Kind##Ref)self, looped(loop), named(mode)); \
    } \
    -(void)removeFromRunLoop : (id)loop forMode : (NSString *)mode { \
        Kind##UnscheduleFromRunLoop((Kind##Ref)self, looped(loop), named(mode)); \
    } \
    -(NSUInteger)streamStatus { \
        return (NSUInteger)Kind##GetStatus((Kind##Ref)self); \
    } \
    -(NSError *)streamError { \
        return [(id)Kind##CopyError((Kind##Ref)self) autorelease]; \
    } \
    -(CFStreamError)_cfStreamError { \
        return Kind##GetError((Kind##Ref)self); \
    }

@interface __NSCFInputStream : NSInputStream
@end
@implementation __NSCFInputStream
STREAM(CFReadStream)
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length {
    return CFReadStreamRead((CFReadStreamRef)self, buffer, (CFIndex)length);
}
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length {
    CFIndex count = 0;
    *buffer = (uint8_t *)CFReadStreamGetBuffer((CFReadStreamRef)self, LONG_MAX, &count);
    *length = *buffer && count > 0 ? (NSUInteger)count : 0;
    return *buffer != NULL;
}
- (BOOL)hasBytesAvailable {
    return CFReadStreamHasBytesAvailable((CFReadStreamRef)self);
}
@end

@interface __NSCFOutputStream : NSOutputStream
@end
@implementation __NSCFOutputStream
STREAM(CFWriteStream)
- (NSInteger)write:(const uint8_t *)buffer maxLength:(NSUInteger)length {
    return CFWriteStreamWrite((CFWriteStreamRef)self, buffer, (CFIndex)length);
}
- (BOOL)hasSpaceAvailable {
    return CFWriteStreamCanAcceptBytes((CFWriteStreamRef)self);
}
@end
