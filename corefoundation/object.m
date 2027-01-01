// SPDX-License-Identifier: Apache-2.0
// What every value and every object has in common, and which class a value of each type is of.
#include "CFRuntime_Internal.h"
#include "CFInternal.h"
#include "classes.h"
#include "types.h"
#include <Block_private.h>
#include <execinfo.h>
#include <objc/objc-internal.h>

#pragma mark Exceptions

NSString *const NSGenericException = (NSString *)CFSTR("NSGenericException");
NSString *const NSRangeException = (NSString *)CFSTR("NSRangeException");
NSString *const NSInvalidArgumentException = (NSString *)CFSTR("NSInvalidArgumentException");
NSString *const NSInternalInconsistencyException = (NSString *)CFSTR("NSInternalInconsistencyException");

@implementation NSException
+ (NSException *)exceptionWithName:(NSString *)name reason:(NSString *)reason userInfo:(NSDictionary *)userInfo {
    return [[[self alloc] initWithName:name reason:reason userInfo:userInfo] autorelease];
}
- (instancetype)initWithName:(NSString *)aName reason:(NSString *)aReason userInfo:(NSDictionary *)information {
    if ((self = [super init])) {
        name = [aName copyWithZone:NULL];
        reason = [aReason copyWithZone:NULL];
        userInfo = [information copyWithZone:NULL];
    }
    return self;
}
- (void)dealloc {
    [name release];
    [reason release];
    [userInfo release];
    if (addresses) CFRelease(addresses);
    [super dealloc];
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
- (NSString *)name {
    return name;
}
- (NSString *)reason {
    return reason;
}
- (NSDictionary *)userInfo {
    return userInfo;
}
- (NSString *)description {
    return reason ? reason : name;
}
- (NSArray *)callStackReturnAddresses {
    return (NSArray *)addresses;
}
- (void)raise {
    objc_exception_throw(self);
}

// Called for every object that is thrown.
static id thrown(id object) {
    if (![object isKindOfClass:[NSException class]] || ((NSException *)object)->addresses) return object;
    void *frames[128];
    int count = backtrace(frames, 128);
    CFMutableArrayRef addresses = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
    for (int index = 0; index < count; index++) {
        CFNumberRef address = CFNumberCreate(NULL, kCFNumberSInt64Type, &frames[index]);
        CFArrayAppendValue(addresses, address);
        CFRelease(address);
    }
    ((NSException *)object)->addresses = addresses;
    return object;
}

static void uncaught(id object) {
    if ([object isKindOfClass:[NSException class]])
        CFLog(kCFLogLevelError, CFSTR("*** Terminating app due to uncaught exception '%@', reason: '%@'"),
              [object name], [object reason]);
    else
        CFLog(kCFLogLevelError, CFSTR("*** Terminating app due to uncaught exception of class '%s'"),
              object_getClassName(object));
}
@end

static CFStringRef named(id object, SEL message) {
    Class class = object_getClass(object);
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("%c[%s %s]"), class_isMetaClass(class) ? '+' : '-',
                                    class_getName(class_isMetaClass(class) ? (Class)object : class),
                                    sel_getName(message));
}

CF_EXPORT void _CFRuntimeBridgeTypeToClass(CFTypeID type, const void *class);

void _CFObjectThrow(NSString *name, id object, SEL message, const char *why) {
    CFStringRef place = named(object, message);
    CFStringRef reason = CFStringCreateWithFormat(NULL, NULL, CFSTR("*** %@: %s"), place, why);
    CFRelease(place);
    [[NSException exceptionWithName:name reason:[(id)reason autorelease] userInfo:nil] raise];
    abort();
}

// What `for (object in collection)` calls when the collection has changed in between.
static void changed(id collection) {
    CFStringRef reason =
        CFStringCreateWithFormat(NULL, NULL, CFSTR("*** Collection <%s: %p> was mutated while being enumerated."),
                                 object_getClassName(collection), collection);
    [[NSException exceptionWithName:NSGenericException reason:[(id)reason autorelease] userInfo:nil] raise];
}

#pragma mark Objects

@implementation NSObject (CoreFoundation)
- (CFTypeID)_cfTypeID {
    return CFTypeGetTypeID();
}
- (CFStringRef)_copyDescription {
    return (CFStringRef)[[self description] retain];
}
- (CFMutableDictionaryRef)_cfMutableCopy {
    return (CFMutableDictionaryRef)[self mutableCopyWithZone:NULL];
}

+ (NSString *)description {
    return [(id)CFStringCreateWithCString(NULL, class_getName(self), kCFStringEncodingUTF8) autorelease];
}
+ (NSString *)debugDescription {
    return [self description];
}
- (NSString *)description {
    return [(id)CFStringCreateWithFormat(NULL, NULL, CFSTR("<%s: %p>"), object_getClassName(self), self) autorelease];
}
- (NSString *)debugDescription {
    return [self description];
}

__attribute__((noreturn)) static void unrecognized(id object, SEL message, const char *to) {
    CFStringRef place = named(object, message);
    CFStringRef reason =
        CFStringCreateWithFormat(NULL, NULL, CFSTR("%@: unrecognized selector sent to %s %p"), place, to, object);
    CFRelease(place);
    [[NSException exceptionWithName:NSInvalidArgumentException reason:[(id)reason autorelease] userInfo:nil] raise];
    abort();
}
+ (void)doesNotRecognizeSelector:(SEL)message {
    unrecognized(self, message, "class");
}
- (void)doesNotRecognizeSelector:(SEL)message {
    unrecognized(self, message, "instance");
}
@end

@implementation __NSCFType
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription((CFTypeRef)self) autorelease];
}
@end

@implementation NSNull
+ (NSNull *)null {
    return (NSNull *)kCFNull;
}
+ (id)allocWithZone:(struct _NSZone *)zone {
    return (id)kCFNull;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
NOT_COUNTED
- (CFTypeID)_cfTypeID {
    return CFNullGetTypeID();
}
- (NSString *)description {
    return (NSString *)CFSTR("<null>");
}
@end

// A block is an object whose class libSystem leaves room for. The classes are made in that room.

@interface NSBlock : NSObject
@end
@implementation NSBlock
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)_Block_copy(self);
}
- (void)invoke {
    ((void (^)(void))self)();
}
@end

@interface __NSStackBlock : NSBlock
@end
@implementation __NSStackBlock
- (id)retain {
    return self;
}
- (oneway void)release {
}
- (id)autorelease {
    return self;
}
- (NSUInteger)retainCount {
    return 1;
}
@end

@interface __NSGlobalBlock : NSBlock
@end
@implementation __NSGlobalBlock
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
NOT_COUNTED
@end

@interface __NSMallocBlock : NSBlock
@end
@implementation __NSMallocBlock
- (id)retain {
    return (id)_Block_copy(self);
}
- (oneway void)release {
    _Block_release(self);
}
- (NSUInteger)retainCount {
    return 1;
}
- (BOOL)_tryRetain {
    return _Block_tryRetain(self);
}
- (BOOL)_isDeallocating {
    return _Block_isDeallocating(self);
}
@end

static void bridgeBlocks(void) {
    static char metaclasses[3][OBJC_MAX_CLASS_SIZE] __attribute__((aligned(16)));
    const struct {
        Class parent;
        const char *name;
        void *room;
    } classes[] = {
        {[__NSStackBlock class], "__NSStackBlock__", _NSConcreteStackBlock},
        {[__NSGlobalBlock class], "__NSGlobalBlock__", _NSConcreteGlobalBlock},
        {[__NSMallocBlock class], "__NSMallocBlock__", _NSConcreteMallocBlock},
    };
    for (int index = 0; index < 3; index++) {
        Class made = objc_initializeClassPair(classes[index].parent, classes[index].name, (Class)classes[index].room,
                                              (Class)metaclasses[index]);
        if (made) objc_registerClassPair(made);
    }
    // What a block holds is kept and let go as an object.
    static const Block_callbacks_RR callbacks = {
        sizeof(callbacks),
        (void (*)(const void *))objc_retain,
        (void (*)(const void *))objc_release,
        (void (*)(const void *))objc_destructInstance,
    };
    _Block_use_RR2(&callbacks);
}

CF_PRIVATE void __CFBridgeClasses(void) {
    // By name, for the classes that the other files keep to themselves.
    static const struct {
        CFTypeID type;
        const char *name;
    } bridged[] = {
        {_kCFRuntimeIDCFString, "__NSCFString"},
        {_kCFRuntimeIDCFArray, "__NSCFArray"},
        {_kCFRuntimeIDCFDictionary, "__NSCFDictionary"},
        {_kCFRuntimeIDCFSet, "__NSCFSet"},
        {_kCFRuntimeIDCFData, "__NSCFData"},
        {_kCFRuntimeIDCFDate, "__NSCFDate"},
        {_kCFRuntimeIDCFNumber, "__NSCFNumber"},
        {_kCFRuntimeIDCFBoolean, "__NSCFBoolean"},
        {_kCFRuntimeIDCFNull, "NSNull"},
        {_kCFRuntimeIDCFAttributedString, "__NSCFAttributedString"},
        {_kCFRuntimeIDCFCharacterSet, "__NSCFCharacterSet"},
        {_kCFRuntimeIDCFCalendar, "__NSCFCalendar"},
        {_kCFRuntimeIDCFError, "__NSCFError"},
        {_kCFRuntimeIDCFLocale, "__NSCFLocale"},
        {_kCFRuntimeIDCFTimeZone, "__NSCFTimeZone"},
        {_kCFRuntimeIDCFURL, "__NSCFURL"},
        {_kCFRuntimeIDCFRunLoopTimer, "__NSCFTimer"},
        {_kCFRuntimeIDCFReadStream, "__NSCFInputStream"},
        {_kCFRuntimeIDCFWriteStream, "__NSCFOutputStream"},
    };
    for (CFTypeID type = 1; type < __CFRuntimeClassTableSize; type++)
        _CFRuntimeBridgeTypeToClass(type, [__NSCFType class]);
    for (size_t index = 0; index < sizeof(bridged) / sizeof(bridged[0]); index++)
        _CFRuntimeBridgeTypeToClass(bridged[index].type, objc_getClass(bridged[index].name));
    [objc_getClass("__NSCFConstantString") class];
    bridgeBlocks();
    objc_setForwardHandler(_CFUnanswered, _CFUnansweredToMemory);
    objc_setEnumerationMutationHandler(changed);
    objc_setExceptionPreprocessor(thrown);
    objc_setUncaughtExceptionHandler(uncaught);
}

CF_PRIVATE Boolean __CFStringCanChange(CFStringRef value);
CF_PRIVATE Boolean __CFDataCanChange(CFDataRef value);
CF_PRIVATE Boolean __CFArrayCanChange(CFArrayRef value);
CF_PRIVATE Boolean __CFCharacterSetIsMutable(CFCharacterSetRef set);
CF_EXPORT Boolean _CFDictionaryIsMutable(CFDictionaryRef dictionary);
CF_EXPORT Boolean _CFSetIsMutable(CFSetRef set);
// Whether a value of CoreFoundation can change, whose class does not show it. Foundation asks.
CF_EXPORT Boolean _CFValueCanChange(CFTypeRef value) {
    CFTypeID type = CFGetTypeID(value);
    if (type == CFStringGetTypeID()) return __CFStringCanChange(value);
    if (type == CFDataGetTypeID()) return __CFDataCanChange(value);
    if (type == CFArrayGetTypeID()) return __CFArrayCanChange(value);
    if (type == CFCharacterSetGetTypeID()) return __CFCharacterSetIsMutable(value);
    if (type == CFDictionaryGetTypeID()) return _CFDictionaryIsMutable(value);
    if (type == CFSetGetTypeID()) return _CFSetIsMutable(value);
    return type == CFAttributedStringGetTypeID() && !(((const CFRuntimeBase *)value)->_cfinfoa & 1);
}
