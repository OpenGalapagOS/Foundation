// SPDX-License-Identifier: Apache-2.0
// Classes and messages by name, the log, the sizes of types, ranges, zones and pools.
#import "common.h"
#include <mach/mach_init.h>
#include <mach/vm_page_size.h>
#include <objc/objc-internal.h>
#include <os/log.h>
#include <pthread.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

// Programs ask whether it is at least that of a release of macOS. As CoreFoundation's, it is a guess: larger than
// every one that is published.
double NSFoundationVersionNumber = 4400.0;

#pragma mark Names

NSString *NSStringFromSelector(SEL selector) {
    return selector ? [NSString stringWithUTF8String:sel_getName(selector)] : nil;
}
SEL NSSelectorFromString(NSString *name) { return name ? sel_registerName([name UTF8String]) : NULL; }
NSString *NSStringFromClass(Class class) { return class ? [NSString stringWithUTF8String:class_getName(class)] : nil; }
Class NSClassFromString(NSString *name) { return name ? objc_lookUpClass([name UTF8String]) : Nil; }
NSString *NSStringFromProtocol(Protocol *protocol) {
    return protocol ? [NSString stringWithUTF8String:protocol_getName(protocol)] : nil;
}
Protocol *NSProtocolFromString(NSString *name) { return name ? objc_getProtocol([name UTF8String]) : nil; }

#pragma mark Types

extern const char *_CFTypeMeasure(const char *type, size_t *size, size_t *alignment,
                                  void (^leaf)(char, size_t, size_t));

const char *NSGetSizeAndAlignment(const char *type, NSUInteger *size, NSUInteger *alignment) {
    NSUInteger one, other;
    type = _CFTypeMeasure(type, &one, &other, NULL);
    if (size) *size = one;
    if (alignment) *alignment = other;
    while (isdigit(*type) || *type == '-' || *type == '+') type++;
    return type;
}

#pragma mark The log

void NSLog(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSLogv(format, arguments);
    va_end(arguments);
}

void NSLogv(NSString *format, va_list arguments) {
    @autoreleasepool {
        NSString *text = [[[NSString alloc] initWithFormat:format arguments:arguments] autorelease];
        const char *bytes = [text UTF8String];
        struct timeval now;
        struct tm parts;
        char day[32];
        uint64_t thread = 0;
        os_log(OS_LOG_DEFAULT, "%{public}s", bytes);
        gettimeofday(&now, NULL);
        localtime_r(&now.tv_sec, &parts);
        strftime(day, sizeof(day), "%Y-%m-%d %H:%M:%S", &parts);
        pthread_threadid_np(NULL, &thread);
        size_t length = strlen(bytes);
        // In one piece, so that two threads do not write into each other's line.
        fprintf(stderr, "%s.%03d %s[%d:%llu] %s%s", day, (int)(now.tv_usec / 1000), getprogname(), getpid(), thread,
                bytes, length && bytes[length - 1] == '\n' ? "" : "\n");
    }
}

#pragma mark Ranges

NSRange NSUnionRange(NSRange one, NSRange other) {
    NSUInteger start = MIN(one.location, other.location);
    return NSMakeRange(start, MAX(NSMaxRange(one), NSMaxRange(other)) - start);
}
NSRange NSIntersectionRange(NSRange one, NSRange other) {
    NSUInteger start = MAX(one.location, other.location), end = MIN(NSMaxRange(one), NSMaxRange(other));
    return start < end ? NSMakeRange(start, end - start) : NSMakeRange(0, 0);
}
NSString *NSStringFromRange(NSRange range) {
    return [NSString stringWithFormat:@"{%lu, %lu}", range.location, range.length];
}
NSRange NSRangeFromString(NSString *string) {
    unsigned long found[2] = {0, 0};
    const char *text = [string UTF8String];
    for (int index = 0; text && *text && index < 2;) {
        if (isdigit(*text))
            found[index++] = strtoul(text, (char **)&text, 10);
        else
            text++;
    }
    return NSMakeRange(found[0], found[1]);
}

#pragma mark Memory

NSZone *NSDefaultMallocZone(void) { return (NSZone *)malloc_default_zone(); }
void *NSZoneMalloc(NSZone *zone, NSUInteger size) { return malloc(size); }
void *NSZoneCalloc(NSZone *zone, NSUInteger count, NSUInteger size) { return calloc(count, size); }
void *NSZoneRealloc(NSZone *zone, void *room, NSUInteger size) { return realloc(room, size); }
void NSZoneFree(NSZone *zone, void *room) { free(room); }
NSUInteger NSPageSize(void) { return vm_page_size; }
NSUInteger NSRoundUpToMultipleOfPageSize(NSUInteger bytes) { return (bytes + vm_page_mask) & ~vm_page_mask; }

id NSAllocateObject(Class class, NSUInteger extra, NSZone *zone) { return class_createInstance(class, extra); }
void NSDeallocateObject(id object) { object_dispose(object); }
id NSCopyObject(id object, NSUInteger extra, NSZone *zone) {
    return object ? object_copy(object, class_getInstanceSize(object_getClass(object)) + extra) : nil;
}
BOOL NSShouldRetainWithZone(id object, NSZone *zone) { return YES; }
void NSIncrementExtraRefCount(id object) { _objc_rootRetain(object); }
BOOL NSDecrementExtraRefCountWasZero(id object) { return _objc_rootReleaseWasZero(object); }
NSUInteger NSExtraRefCount(id object) { return _objc_rootRetainCount(object) - 1; }

@implementation NSAutoreleasePool
+ (void)addObject:(id)object {
    [object autorelease];
}
- (instancetype)init {
    if ((self = [super init])) _token = objc_autoreleasePoolPush();
    return self;
}
- (void)addObject:(id)object {
    [object autorelease];
}
- (id)retain {
    CHECK(false, "a pool can not be kept");
    return self;
}
- (id)autorelease {
    CHECK(false, "a pool can not be put into a pool");
    return self;
}
- (void)drain {
    [self release];
}
- (void)dealloc {
    objc_autoreleasePoolPop(_token);
    [super dealloc];
}
@end
