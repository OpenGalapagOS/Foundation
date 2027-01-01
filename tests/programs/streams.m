// SPDX-License-Identifier: Apache-2.0
// Streams of data, of memory, of files and of each other.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)

static NSData *dataOf(NSString *text) { return [text dataUsingEncoding:NSUTF8StringEncoding]; }
static NSData *all(NSInputStream *stream) {
    NSMutableData *data = [NSMutableData data];
    uint8_t buffer[7];
    for (NSInteger count; (count = [stream read:buffer maxLength:sizeof(buffer)]) > 0;)
        [data appendBytes:buffer length:count];
    return data;
}

@interface Listener : NSObject <NSStreamDelegate>
@property NSMutableArray *told;
@property NSMutableData *data;
@property NSData *toSend;
@property NSUInteger sent;
@property BOOL isOver;
@end
@implementation Listener
- (instancetype)init {
    if ((self = [super init])) {
        _told = [NSMutableArray array];
        _data = [NSMutableData data];
    }
    return self;
}
- (void)stream:(NSStream *)stream handleEvent:(NSStreamEvent)event {
    [_told addObject:@(event)];
    if (event == NSStreamEventHasBytesAvailable) {
        uint8_t buffer[100];
        NSInteger count = [(NSInputStream *)stream read:buffer maxLength:sizeof(buffer)];
        if (count > 0) [_data appendBytes:buffer length:count];
    }
    if (event == NSStreamEventHasSpaceAvailable) {
        NSInteger count = [(NSOutputStream *)stream write:(const uint8_t *)_toSend.bytes + _sent
                                                maxLength:_toSend.length - _sent];
        if (count > 0) _sent += count;
        if (_sent == _toSend.length) [stream close];
    }
    if (event == NSStreamEventEndEncountered || event == NSStreamEventErrorOccurred) _isOver = YES;
}
@end

// One that a program wrote.
@interface Count : NSInputStream {
    int _next;
    NSStreamStatus _status;
    __unsafe_unretained id _delegate;
}
@end
@implementation Count
- (void)open {
    _status = NSStreamStatusOpen;
}
- (void)close {
    _status = NSStreamStatusClosed;
}
- (NSStreamStatus)streamStatus {
    return _status;
}
- (NSError *)streamError {
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:5 userInfo:nil];
}
- (id)delegate {
    return _delegate;
}
- (void)setDelegate:(id)delegate {
    _delegate = delegate;
}
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
    CHECK(loop == [NSRunLoop currentRunLoop] && [mode isEqual:NSDefaultRunLoopMode]);
    [_delegate stream:self handleEvent:NSStreamEventHasBytesAvailable];
}
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
}
- (BOOL)hasBytesAvailable {
    return _next < 10;
}
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length {
    if (_next == 10) return 0;
    *buffer = '0' + _next++;
    return 1;
}
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length {
    return NO;
}
@end

static void data(void) {
    NSData *some = dataOf(@"A finch on an island");
    NSInputStream *in = [NSInputStream inputStreamWithData:some];
    CHECK([in isKindOfClass:[NSInputStream class]] && ![in isKindOfClass:[NSOutputStream class]]);
    CHECK(CFGetTypeID((__bridge CFTypeRef)in) == CFReadStreamGetTypeID());
    CHECK(in.streamStatus == NSStreamStatusNotOpen && in.delegate == (id)in);
    uint8_t one[4], *bytes;
    CHECK([in read:one maxLength:4] == -1);
    [in open];
    CHECK(in.streamStatus == NSStreamStatusOpen && in.hasBytesAvailable);
    CHECK([in read:one maxLength:2] == 2 && one[0] == 'A');
    NSUInteger length = 0;
    CHECK([in getBuffer:&bytes length:&length] && length == some.length - 2 && bytes[0] == 'f');
    CHECK([in read:one maxLength:4] == 0 && in.streamStatus == NSStreamStatusAtEnd && !in.streamError);
    [in close];
    CHECK(in.streamStatus == NSStreamStatusClosed);

    NSOutputStream *out = [NSOutputStream outputStreamToMemory];
    [out open];
    CHECK(out.hasSpaceAvailable);
    for (int i = 0; i < 100; i++) CHECK([out write:some.bytes maxLength:some.length] == (NSInteger)some.length);
    NSData *written = [out propertyForKey:NSStreamDataWrittenToMemoryStreamKey];
    CHECK(written.length == 100 * some.length);
    IS([written subdataWithRange:NSMakeRange(99 * some.length, some.length)], some);
    uint8_t room[6] = {0};
    out = [[NSOutputStream alloc] initToBuffer:room capacity:sizeof(room)];
    [out open];
    CHECK([out write:some.bytes maxLength:4] == 4 && [out write:some.bytes maxLength:2] == 2);
    CHECK(!out.hasSpaceAvailable && !memcmp(room, "A fiA ", 6));
    CHECK([out write:some.bytes maxLength:1] == -1 && out.streamError.code == ENOMEM);
}

static void files(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"streams.txt"];
    for (int i = 0; i < 2; i++) {
        NSOutputStream *out = [NSOutputStream outputStreamToFileAtPath:path append:i];
        [out open];
        CHECK([out write:(const uint8_t *)"finch" maxLength:5] == 5);
        [out close];
    }
    NSInputStream *in = [NSInputStream inputStreamWithFileAtPath:path];
    [in open];
    CHECK([in setProperty:@3 forKey:NSStreamFileCurrentOffsetKey]);
    IS(all(in), dataOf(@"chfinch"));
    IS([in propertyForKey:NSStreamFileCurrentOffsetKey], @10);
    [in close];
    in = [NSInputStream inputStreamWithURL:[NSURL fileURLWithPath:@"/no/such/file"]];
    [in open];
    CHECK(in.streamStatus == NSStreamStatusError);
    IS(in.streamError.domain, NSPOSIXErrorDomain);
    CHECK(in.streamError.code == ENOENT);

    in = [NSInputStream inputStreamWithFileAtPath:path];
    Listener *listener = [Listener new];
    in.delegate = listener;
    CHECK(in.delegate == listener);
    [in scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:NSDefaultRunLoopMode];
    [in open];
    for (int i = 0; i < 20 && !listener.isOver; i++)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:1]];
    IS(listener.data, dataOf(@"finchfinch"));
    IS(listener.told.firstObject, @(NSStreamEventOpenCompleted));
    IS(listener.told.lastObject, @(NSStreamEventEndEncountered));
    [in close];
    in.delegate = nil;
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

static void pairs(void) {
    NSMutableData *much = [NSMutableData data];
    for (int i = 0; i < 1000; i++) [much appendBytes:&i length:sizeof(i)];
    NSInputStream *in;
    NSOutputStream *out;
    [NSStream getBoundStreamsWithBufferSize:64 inputStream:&in outputStream:&out];
    [in open];
    CHECK(!in.hasBytesAvailable);
    [NSThread detachNewThreadWithBlock:^{
        [out open];
        for (NSUInteger sent = 0; sent < much.length;)
            sent += [out write:(const uint8_t *)much.bytes + sent maxLength:much.length - sent];
        [out close];
    }];
    IS(all(in), much);
    [in close];

    // Both on one run loop.
    [NSStream getBoundStreamsWithBufferSize:60 inputStream:&in outputStream:&out];
    Listener *reads = [Listener new], *writes = [Listener new];
    writes.toSend = much;
    in.delegate = reads;
    out.delegate = writes;
    for (NSStream *stream in @[ in, out ]) {
        [stream scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:NSDefaultRunLoopMode];
        [stream open];
    }
    for (int i = 0; i < 1000 && !reads.isOver; i++)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:1]];
    CHECK(reads.isOver);
    IS(reads.data, much);
    [in close];
    in.delegate = out.delegate = nil;

    // Nobody reads any more.
    [NSStream getBoundStreamsWithBufferSize:60 inputStream:&in outputStream:&out];
    [out open];
    [in open];
    [in close];
    CHECK([out write:(const uint8_t *)"a" maxLength:1] == -1 && out.streamError.code == EPIPE);
}

static void heard(CFReadStreamRef stream, CFStreamEventType event, void *info) {
    CHECK(event == kCFStreamEventHasBytesAvailable);
    ++*(int *)info;
}
static void own(void) {
    Count *mine = [Count new];
    CFReadStreamRef stream = (__bridge CFReadStreamRef)mine;
    CHECK(CFReadStreamOpen(stream) && CFReadStreamGetStatus(stream) == kCFStreamStatusOpen);
    UInt8 one[4];
    CHECK(CFReadStreamRead(stream, one, 4) == 1 && one[0] == '0');
    CFStreamError error = CFReadStreamGetError(stream);
    CHECK(error.domain == kCFStreamErrorDomainPOSIX && error.error == 5);
    int count = 0;
    CFStreamClientContext context = {.info = &count};
    CHECK(CFReadStreamSetClient(stream, kCFStreamEventHasBytesAvailable, heard, &context));
    CFReadStreamScheduleWithRunLoop(stream, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    CHECK(count == 1);
    CFReadStreamUnscheduleFromRunLoop(stream, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    CFReadStreamSetClient(stream, 0, NULL, NULL);
    CHECK(!mine.delegate);
    IS(all(mine), dataOf(@"123456789"));
    [mine close];
}

@interface Names : NSObject <NSXMLParserDelegate>
@property NSMutableArray *names;
@end
@implementation Names
- (void)parser:(NSXMLParser *)parser
    didStartElement:(NSString *)name
       namespaceURI:(NSString *)uri
      qualifiedName:(NSString *)qualified
         attributes:(NSDictionary *)attributes {
    [self.names addObject:name];
}
@end

// What reads and writes more than bytes.
static void others(void) {
    NSDictionary *bird = @{@"name" : @"finch", @"eggs" : @4};
    NSError *error = nil;
    for (int i = 0; i < 2; i++) {
        NSOutputStream *out = [NSOutputStream outputStreamToMemory];
        [out open];
        NSInteger length = i ? [NSJSONSerialization writeJSONObject:bird toStream:out options:0 error:&error]
                             : [NSPropertyListSerialization writePropertyList:bird
                                                                     toStream:out
                                                                       format:NSPropertyListBinaryFormat_v1_0
                                                                      options:0
                                                                        error:&error];
        NSData *written = [out propertyForKey:NSStreamDataWrittenToMemoryStreamKey];
        CHECK(length > 0 && length == (NSInteger)written.length);
        NSInputStream *in = [NSInputStream inputStreamWithData:written];
        [in open];
        IS((i ? [NSJSONSerialization JSONObjectWithStream:in options:0 error:&error]
              : [NSPropertyListSerialization propertyListWithStream:in options:0 format:NULL error:&error]),
           bird);
    }
    Names *names = [Names new];
    names.names = [NSMutableArray array];
    NSXMLParser *parser =
        [[NSXMLParser alloc] initWithStream:[NSInputStream inputStreamWithData:dataOf(@"<a><b>c</b><d/></a>")]];
    parser.delegate = names;
    CHECK([parser parse]);
    IS(names.names, (@[ @"a", @"b", @"d" ]));
}

int bench_main(void) {
    @autoreleasepool {
        data();
        files();
        pairs();
        own();
        others();
    }
    return bench_wrong;
}
