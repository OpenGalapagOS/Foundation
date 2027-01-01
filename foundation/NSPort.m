// SPDX-License-Identifier: Apache-2.0
// Ports, which take messages from other threads and programs. Each is one of Mach.
#import "threads.h"
#include <CoreFoundation/CFMachPort.h>
#include <mach/mach.h>

NSNotificationName const NSPortDidBecomeInvalidNotification = @"NSPortDidBecomeInvalidNotification";

// A message has its ports first, as the kernel wants it, and then a line for each part: its kind, its length and
// what it is.
enum { A_PORT = 1, BYTES = 2, LONGEST = 1 << 20 };
struct message {
    mach_msg_header_t header;
    mach_msg_body_t body;
};
struct part {
    uint32_t kind, length;
};

@interface NSMachPort () {
    CFMachPortRef _port;
    CFRunLoopSourceRef _source;
    id _delegate;
    NSMachPortOptions _options;
}
- (void)_received:(struct message *)message;
@end

@implementation NSPort
+ (id)allocWithZone:(NSZone *)zone {
    return [super allocWithZone:zone];
}
+ (NSPort *)port {
    return [[[self == [NSPort class] ? [NSMachPort class] : self alloc] init] autorelease];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (void)invalidate {
    ABSTRACT;
}
- (BOOL)isValid {
    ABSTRACT;
}
- (id<NSPortDelegate>)delegate {
    ABSTRACT;
}
- (void)setDelegate:(id<NSPortDelegate>)delegate {
    ABSTRACT;
}
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
    ABSTRACT;
}
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
    ABSTRACT;
}
- (NSUInteger)reservedSpaceLength {
    return 0;
}
- (BOOL)sendBeforeDate:(NSDate *)limit
            components:(NSMutableArray *)components
                  from:(NSPort *)reply
              reserved:(NSUInteger)reserved {
    return [self sendBeforeDate:limit msgid:0 components:components from:reply reserved:reserved];
}
- (BOOL)sendBeforeDate:(NSDate *)limit
                 msgid:(NSUInteger)number
            components:(NSMutableArray *)components
                  from:(NSPort *)reply
              reserved:(NSUInteger)reserved {
    ABSTRACT;
}
@end

static void received(CFMachPortRef port, void *message, CFIndex size, void *info) {
    [(NSMachPort *)info _received:message];
}
static void invalidated(CFMachPortRef port, void *info) {
    [[NSNotificationCenter defaultCenter] postNotificationName:NSPortDidBecomeInvalidNotification object:(id)info];
}

@implementation NSMachPort
+ (NSPort *)portWithMachPort:(uint32_t)port {
    return [[[self alloc] initWithMachPort:port] autorelease];
}
+ (NSPort *)portWithMachPort:(uint32_t)port options:(NSMachPortOptions)options {
    return [[[self alloc] initWithMachPort:port options:options] autorelease];
}
- (instancetype)init {
    return [self initWithMachPort:MACH_PORT_NULL options:NSMachPortDeallocateNone];
}
- (instancetype)initWithMachPort:(uint32_t)port {
    return [self initWithMachPort:port options:NSMachPortDeallocateNone];
}
- (instancetype)initWithMachPort:(uint32_t)port options:(NSMachPortOptions)options {
    if ((self = [super init])) {
        // The port does not keep this object, which keeps the port.
        CFMachPortContext context = {.info = self};
        _port = port ? CFMachPortCreateWithPort(NULL, port, received, &context, NULL)
                     : CFMachPortCreate(NULL, received, &context, NULL);
        if (!_port) {
            [self release];
            return nil;
        }
        CFMachPortSetInvalidationCallBack(_port, invalidated);
        _options = options;
    }
    return self;
}
- (void)dealloc {
    if (_port) {
        CFMachPortSetInvalidationCallBack(_port, NULL);
        if (_source) CFRunLoopSourceInvalidate(_source);
        mach_port_t name = CFMachPortGetPort(_port);
        CFMachPortInvalidate(_port);
        CFRelease(_port);
        if (_options & NSMachPortDeallocateSendRight) mach_port_deallocate(mach_task_self(), name);
        if (_options & NSMachPortDeallocateReceiveRight)
            mach_port_mod_refs(mach_task_self(), name, MACH_PORT_RIGHT_RECEIVE, -1);
    }
    if (_source) CFRelease(_source);
    [super dealloc];
}
- (CFTypeID)_cfTypeID {
    return CFMachPortGetTypeID();
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSMachPort class]] && [object machPort] == self.machPort);
}
- (NSUInteger)hash {
    return self.machPort;
}
- (uint32_t)machPort {
    return CFMachPortGetPort(_port);
}
- (void)invalidate {
    if (_source) CFRunLoopSourceInvalidate(_source);
    CFMachPortInvalidate(_port);
}
- (BOOL)isValid {
    return CFMachPortIsValid(_port);
}
- (id<NSMachPortDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSMachPortDelegate>)delegate {
    _delegate = delegate;
}
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
    if (!_source) _source = CFMachPortCreateRunLoopSource(NULL, _port, 0);
    if (_source) CFRunLoopAddSource([loop getCFRunLoop], _source, _NSMode(mode));
}
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
    if (_source) CFRunLoopRemoveSource([loop getCFRunLoop], _source, _NSMode(mode));
}

- (BOOL)sendBeforeDate:(NSDate *)limit
                 msgid:(NSUInteger)number
            components:(NSMutableArray *)components
                  from:(NSPort *)reply
              reserved:(NSUInteger)reserved {
    NSMutableData *data = [NSMutableData dataWithLength:sizeof(struct message)], *parts = [NSMutableData data];
    mach_msg_size_t ports = 0;
    for (id one in components) {
        struct part part = {[one isKindOfClass:[NSMachPort class]] ? A_PORT : BYTES, 0};
        if (part.kind == A_PORT) {
            mach_msg_port_descriptor_t port = {
                .name = [one machPort], .disposition = MACH_MSG_TYPE_MAKE_SEND, .type = MACH_MSG_PORT_DESCRIPTOR};
            [data appendBytes:&port length:sizeof(port)];
            ports++;
            [parts appendBytes:&part length:sizeof(part)];
            continue;
        }
        CHECK([one isKindOfClass:[NSData class]], "a part of a message is data or a port");
        part.length = (uint32_t)[one length];
        [parts appendBytes:&part length:sizeof(part)];
        [parts appendData:one];
        [parts increaseLengthBy:-part.length & 7];
    }
    [data appendData:parts];
    if (data.length > LONGEST) return NO;
    struct message *message = data.mutableBytes;
    message->header = (mach_msg_header_t){
        .msgh_bits =
            MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, reply ? MACH_MSG_TYPE_MAKE_SEND : 0) | MACH_MSGH_BITS_COMPLEX,
        .msgh_size = (mach_msg_size_t)data.length,
        .msgh_remote_port = self.machPort,
        .msgh_local_port = reply ? [(NSMachPort *)reply machPort] : MACH_PORT_NULL,
        .msgh_id = (mach_msg_id_t)number,
    };
    message->body.msgh_descriptor_count = ports;
    NSTimeInterval rest = MIN(MAX(limit.timeIntervalSinceNow, 0), INT32_MAX / 1000);
    return mach_msg(&message->header, MACH_SEND_MSG | MACH_SEND_TIMEOUT, message->header.msgh_size, 0, MACH_PORT_NULL,
                    (mach_msg_timeout_t)(rest * 1000), MACH_PORT_NULL) == KERN_SUCCESS;
}
- (void)_received:(struct message *)message {
    if ([_delegate respondsToSelector:@selector(handleMachMessage:)]) return [_delegate handleMachMessage:message];
    if (![_delegate respondsToSelector:@selector(handlePortMessage:)]) return;
    NSMutableArray *components = [NSMutableArray array];
    const mach_msg_port_descriptor_t *port = (void *)(message + 1);
    const char *end = (const char *)message + message->header.msgh_size;
    BOOL is_complex = (message->header.msgh_bits & MACH_MSGH_BITS_COMPLEX) != 0;
    uint32_t ports = is_complex ? message->body.msgh_descriptor_count : 0;
    // Another program may have written it, so nothing that it says is taken for granted.
    if ((size_t)(end - (const char *)message) < sizeof(*message) ||
        ports > (size_t)(end - (const char *)port) / sizeof(*port))
        return;
    const char *at = (const char *)(port + ports);
    while (is_complex && (size_t)(end - at) >= sizeof(struct part)) {
        struct part part;
        memcpy(&part, at, sizeof(part));
        at += sizeof(part);
        if (part.kind == A_PORT && ports) {
            if (port->type == MACH_MSG_PORT_DESCRIPTOR)
                [components addObject:[NSMachPort portWithMachPort:port->name options:NSMachPortDeallocateSendRight]];
            port++;
            ports--;
        } else if (part.kind == BYTES && part.length <= (size_t)(end - at)) {
            [components addObject:[NSData dataWithBytes:at length:part.length]];
            at += MIN(((size_t)part.length + 7) & ~(size_t)7, (size_t)(end - at));
        } else {
            break;
        }
    }
    mach_port_t from = message->header.msgh_remote_port;
    NSPortMessage *whole = [[NSPortMessage alloc]
        initWithSendPort:from ? [NSMachPort portWithMachPort:from options:NSMachPortDeallocateSendRight] : nil
             receivePort:self
              components:components];
    whole.msgid = (uint32_t)message->header.msgh_id;
    [_delegate handlePortMessage:whole];
    [whole release];
}
@end

@implementation NSPortMessage {
    NSPort *_to, *_reply;
    NSArray *_components;
    uint32_t _number;
}
- (instancetype)init {
    return [self initWithSendPort:nil receivePort:nil components:nil];
}
- (instancetype)initWithSendPort:(NSPort *)to receivePort:(NSPort *)reply components:(NSArray *)components {
    if ((self = [super init])) {
        _to = [to retain];
        _reply = [reply retain];
        _components = [components copy];
    }
    return self;
}
- (void)dealloc {
    [_to release];
    [_reply release];
    [_components release];
    [super dealloc];
}
- (NSArray *)components {
    return _components;
}
- (NSPort *)receivePort {
    return _reply;
}
- (NSPort *)sendPort {
    return _to;
}
- (uint32_t)msgid {
    return _number;
}
- (void)setMsgid:(uint32_t)number {
    _number = number;
}
- (BOOL)sendBeforeDate:(NSDate *)date {
    return [_to sendBeforeDate:date
                         msgid:_number
                    components:[NSMutableArray arrayWithArray:_components ?: @[]]
                          from:_reply
                      reserved:0];
}
@end
