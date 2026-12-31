// SPDX-License-Identifier: Apache-2.0
// Messages kept as objects, and what becomes of a message that an object has no method for.
#include "classes.h"
#include "types.h"
#include <objc/message.h>
#include <objc/objc-internal.h>
#include <os/lock.h>

#pragma mark The types of a message

@implementation NSMethodSignature
static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
// There is one for each text of types, for as long as the program runs.
static CFMutableDictionaryRef made;

static const void *kept(CFAllocatorRef allocator, const void *text) { return strdup(text); }
static Boolean same(const void *one, const void *other) { return !strcmp(one, other); }
static CFHashCode hashed(const void *text) { return CFHashBytes((UInt8 *)text, (CFIndex)strlen(text)); }

+ (NSMethodSignature *)signatureWithObjCTypes:(const char *)types {
    CHECK(types && *types, "there are no types");
    os_unfair_lock_lock(&lock);
    if (!made) {
        const CFDictionaryKeyCallBacks texts = {0, kept, NULL, NULL, same, hashed};
        made = CFDictionaryCreateMutable(NULL, 0, &texts, NULL);
    }
    NSMethodSignature *its = (id)CFDictionaryGetValue(made, types);
    if (!its) {
        its = class_createInstance(self, 0);
        its->_signature = _CFSignatureMake(types);
        CFDictionarySetValue(made, types, its);
    }
    os_unfair_lock_unlock(&lock);
    return its;
}
NOT_COUNTED

- (struct signature *)_signature {
    return _signature;
}
- (NSUInteger)numberOfArguments {
    return (NSUInteger)_signature->count;
}
- (const char *)getArgumentTypeAtIndex:(NSUInteger)index {
    CHECK(index < (NSUInteger)_signature->count, "the message has fewer arguments");
    return _signature->arguments[index].type;
}
- (NSUInteger)frameLength {
    return _signature->stack + 8 * WORDS + 16 * VECTORS;
}
- (BOOL)isOneway {
    return _signature->oneway;
}
- (const char *)methodReturnType {
    return _signature->result.type;
}
- (NSUInteger)methodReturnLength {
    return _signature->result.size;
}
- (NSString *)debugDescription {
    CFMutableStringRef text = CFStringCreateMutable(NULL, 0);
    CFStringAppendFormat(text, NULL, CFSTR("<NSMethodSignature: %p> %s"), self, _signature->result.type);
    for (int one = 0; one < _signature->count; one++)
        CFStringAppendFormat(text, NULL, CFSTR(" %s"), _signature->arguments[one].type);
    return [(id)text autorelease];
}
@end

#pragma mark A message

@implementation NSInvocation
+ (NSInvocation *)invocationWithMethodSignature:(NSMethodSignature *)signature {
    CHECK(signature, "there is no signature");
    NSInvocation *made = class_createInstance(self, 0);
    made->_types = signature;
    made->_values = calloc(1, [signature _signature]->values);
    return [made autorelease];
}
- (instancetype)init {
    ABSTRACT;
}
#define SIGNATURE ([_types _signature])

// What a value holds on to: an object, a block or a text.
static char holds(const char *type) {
    while (*type && strchr("rnNoORVA", *type)) type++;
    return *type == '@' ? (type[1] == '?' ? '?' : '@') : *type == '*' ? '*' : 0;
}
static void hold(const char *type, void *value) {
    void **at = value;
    switch (holds(type)) {
    case '@': [(id)*at retain]; break;
    case '?': *at = [(id)*at copyWithZone:NULL]; break;
    case '*': *at = *at ? strdup(*at) : NULL; break;
    }
}
static void let_go(const char *type, void *value) {
    void **at = value;
    char kind = holds(type);
    if (kind == '*')
        free(*at);
    else if (kind)
        [(id)*at release];
}
- (void)retainArguments {
    if (_holds) return;
    _holds = YES;
    for (int one = 0; one < SIGNATURE->count; one++) {
        struct place *place = &SIGNATURE->arguments[one];
        hold(place->type, _values + place->offset);
    }
}
- (BOOL)argumentsRetained {
    return _holds;
}
- (void)dealloc {
    if (_holds)
        for (int one = 0; one < SIGNATURE->count; one++) {
            struct place *place = &SIGNATURE->arguments[one];
            let_go(place->type, _values + place->offset);
        }
    [_heldResult release];
    free(_values);
    [super dealloc];
}

- (NSMethodSignature *)methodSignature {
    return _types;
}
- (void)getReturnValue:(void *)value {
    memcpy(value, _values + SIGNATURE->result.offset, SIGNATURE->result.size);
}
- (void)setReturnValue:(void *)value {
    memcpy(_values + SIGNATURE->result.offset, value, SIGNATURE->result.size);
    [self _holdResult];
}
- (void)_holdResult {
    if (!_holds || !strchr("@?", holds(SIGNATURE->result.type)) || !holds(SIGNATURE->result.type)) return;
    id old = _heldResult;
    _heldResult = [*(id *)(void *)(_values + SIGNATURE->result.offset) retain];
    [old release];
}
- (void)getArgument:(void *)value atIndex:(NSInteger)index {
    CHECK(index >= 0 && index < SIGNATURE->count, "the message has fewer arguments");
    struct place *place = &SIGNATURE->arguments[index];
    memcpy(value, _values + place->offset, place->size);
}
- (void)setArgument:(void *)value atIndex:(NSInteger)index {
    CHECK(index >= 0 && index < SIGNATURE->count, "the message has fewer arguments");
    struct place *place = &SIGNATURE->arguments[index];
    void *at = _values + place->offset, *old = NULL;
    if (_holds && holds(place->type)) old = *(void **)at;
    memcpy(at, value, place->size);
    if (_holds) hold(place->type, at);
    if (old) let_go(place->type, &old);
}
- (id)target {
    id target;
    [self getArgument:&target atIndex:0];
    return target;
}
- (void)setTarget:(id)target {
    [self setArgument:&target atIndex:0];
}
- (SEL)selector {
    SEL message;
    [self getArgument:&message atIndex:1];
    return message;
}
- (void)setSelector:(SEL)message {
    [self setArgument:&message atIndex:1];
}

- (void)invokeUsingIMP:(IMP)function {
    CHECK(function, "there is no function");
    struct signature *signature = SIGNATURE;
    void *result = _values + signature->result.offset;
    size_t copies = 0;
    for (int one = 0; one < signature->count; one++)
        if (signature->arguments[one].copied) copies += (signature->arguments[one].size + 15) / 16 * 16;
    __attribute__((aligned(16))) unsigned char stack[signature->stack + 1], room[copies + 1];
    struct call call = {.stack = stack, .length = signature->stack};
#if defined(__x86_64__)
    call.extra = VECTORS;
    if (signature->to_memory) call.words[0] = (unsigned long)result;
#else
    call.extra = (unsigned long)result;
#endif
    unsigned char *copy = room;
    for (int one = 0; one < signature->count; one++) {
        struct place *place = &signature->arguments[one];
        _CFPlacePut(place, _values + place->offset, &call, copy);
        if (place->copied) copy += (place->size + 15) / 16 * 16;
    }
    for (int one = 0; one < signature->result.count; one++) call.tops += signature->result.parts[one].kind == TOP;
    _CFCall(&call, (void (*)(void))function);
    if (!signature->to_memory) _CFPlaceGet(&signature->result, result, &call);
    [self _holdResult];
}
- (void)invoke {
    if (![self target]) {
        // As from nil: nothing, or zeros.
        memset(_values + SIGNATURE->result.offset, 0, SIGNATURE->result.size);
        return;
    }
    IMP send = (IMP)objc_msgSend;
#if defined(__x86_64__)
    if (SIGNATURE->to_memory) send = (IMP)objc_msgSend_stret;
#endif
    [self invokeUsingIMP:send];
}
- (void)invokeWithTarget:(id)target {
    [self setTarget:target];
    [self invoke];
}
- (NSString *)debugDescription {
    CFStringRef format = CFSTR("<NSInvocation: %p> target: %p selector: %s");
    return [(id)CFStringCreateWithFormat(NULL, NULL, format, self, [self target], sel_getName([self selector]))
        autorelease];
}

// Between it and a call that came.
- (void)_takeFrom:(const struct call *)call {
    struct signature *signature = SIGNATURE;
    for (int one = 0; one < signature->count; one++)
        _CFPlaceGet(&signature->arguments[one], _values + signature->arguments[one].offset, call);
}
- (void)_answerTo:(struct call *)call at:(void *)memory {
    struct place *result = &SIGNATURE->result;
    const void *value = _values + result->offset;
    call->tops = 0;
    if (SIGNATURE->to_memory) {
        memcpy(memory, value, result->size);
        call->words[0] = (unsigned long)memory;
        return;
    }
    for (int one = 0; one < result->count; one++) call->tops += result->parts[one].kind == TOP;
    _CFPlacePut(result, value, call, NULL);
}
@end

#pragma mark A message without a method

CF_PRIVATE void (*_CFForward(struct call *call, bool to_memory))(void) {
    // On x86_64 the address for a big result comes before the object.
    unsigned long *words = call->words + to_memory;
    id object = (id)words[0];
    SEL message = (SEL)words[1];
#if defined(__x86_64__)
    void *memory = (void *)call->words[0];
#else
    void *memory = (void *)call->extra;
#endif
    Class class = object_getClass(object);
    if (class_respondsToSelector(class, @selector(forwardingTargetForSelector:))) {
        id other = [object forwardingTargetForSelector:message];
        if (other && other != object) {
            words[0] = (unsigned long)other;
#if defined(__x86_64__)
            if (to_memory) return (void (*)(void))objc_msgSend_stret;
#endif
            return (void (*)(void))objc_msgSend;
        }
    }
    NSMethodSignature *signature = nil;
    if (class_respondsToSelector(class, @selector(methodSignatureForSelector:)))
        signature = [object methodSignatureForSelector:message];
    if (signature && class_respondsToSelector(class, @selector(forwardInvocation:))) {
        NSInvocation *invocation = [[NSInvocation invocationWithMethodSignature:signature] retain];
        [invocation _takeFrom:call];
        [object forwardInvocation:invocation];
        [invocation _answerTo:call at:memory];
        [invocation release];
        return NULL;
    }
    if (class_respondsToSelector(class, @selector(doesNotRecognizeSelector:)))
        [object doesNotRecognizeSelector:message];
    _CFObjectThrow(NSInvalidArgumentException, nil, message, "the object has no method for it");
}

// The types of a message that a class has a method for, or that one of its protocols names.
static NSMethodSignature *types(Class class, SEL message, BOOL instance) {
    if (!message) return nil;
    Method method = class_getInstanceMethod(class, message);
    if (method) return [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    for (Class one = class_isMetaClass(class) ? Nil : class; one; one = class_getSuperclass(one)) {
        unsigned count = 0;
        Protocol *__unsafe_unretained *protocols = class_copyProtocolList(one, &count);
        const char *found = NULL;
        for (unsigned index = 0; index < count && !found; index++)
            for (int required = 1; required >= 0 && !found; required--)
                found = protocol_getMethodDescription(protocols[index], message, required, instance).types;
        free(protocols);
        if (found) return [NSMethodSignature signatureWithObjCTypes:found];
    }
    return nil;
}

@implementation NSObject (NSForwarding)
+ (NSMethodSignature *)instanceMethodSignatureForSelector:(SEL)message {
    return types(self, message, YES);
}
+ (NSMethodSignature *)methodSignatureForSelector:(SEL)message {
    return types(object_getClass(self), message, NO);
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message {
    return types(object_getClass(self), message, YES);
}
+ (void)forwardInvocation:(NSInvocation *)invocation {
    [self doesNotRecognizeSelector:[invocation selector]];
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    [self doesNotRecognizeSelector:[invocation selector]];
}
@end

#pragma mark Objects that stand for others

__attribute__((objc_root_class))
@interface NSProxy<NSObject> {
    Class isa;
}
@end
@implementation NSProxy
+ (void)initialize {
    if (self != [NSProxy class]) return;
    // These are for the other object to say.
    const struct {
        SEL message;
        const char *types;
    } passed[] = {{@selector(respondsToSelector:), "B24@0:8:16"},
                  {@selector(conformsToProtocol:), "B24@0:8@16"},
                  {@selector(isKindOfClass:), "B24@0:8#16"},
                  {@selector(isMemberOfClass:), "B24@0:8#16"}};
    for (size_t one = 0; one < sizeof(passed) / sizeof(passed[0]); one++)
        class_addMethod(self, passed[one].message, _objc_msgForward, passed[one].types);
}
+ (id)alloc {
    return [self allocWithZone:NULL];
}
+ (id)allocWithZone:(struct _NSZone *)zone {
    return class_createInstance(self, 0);
}
+ (Class)class {
    return self;
}
+ (Class)superclass {
    return class_getSuperclass(self);
}
+ (NSString *)description {
    return [(id)CFStringCreateWithCString(NULL, class_getName(self), kCFStringEncodingUTF8) autorelease];
}
+ (BOOL)respondsToSelector:(SEL)message {
    return class_respondsToSelector(object_getClass(self), message);
}
+ (id)retain {
    return self;
}
+ (oneway void)release {
}
+ (id)autorelease {
    return self;
}
+ (NSUInteger)retainCount {
    return NSUIntegerMax;
}
- (void)dealloc {
    _objc_rootDealloc(self);
}
- (id)self {
    return self;
}
- (Class)class {
    return object_getClass(self);
}
- (Class)superclass {
    return class_getSuperclass(object_getClass(self));
}
- (BOOL)isProxy {
    return YES;
}
- (NSUInteger)hash {
    return (NSUInteger)self >> 4;
}
- (BOOL)isEqual:(id)object {
    return self == object;
}
- (id)retain {
    return _objc_rootRetain(self);
}
- (oneway void)release {
    _objc_rootRelease(self);
}
- (id)autorelease {
    return _objc_rootAutorelease(self);
}
- (NSUInteger)retainCount {
    return _objc_rootRetainCount(self);
}
- (BOOL)_tryRetain {
    return _objc_rootTryRetain(self);
}
- (BOOL)_isDeallocating {
    return _objc_rootIsDeallocating(self);
}
- (BOOL)allowsWeakReference {
    return YES;
}
- (BOOL)retainWeakReference {
    return [self _tryRetain];
}
- (struct _NSZone *)zone {
    return NULL;
}
- (id)performSelector:(SEL)message {
    return ((id(*)(id, SEL))objc_msgSend)(self, message);
}
- (id)performSelector:(SEL)message withObject:(id)object {
    return ((id(*)(id, SEL, id))objc_msgSend)(self, message, object);
}
- (id)performSelector:(SEL)message withObject:(id)object withObject:(id)other {
    return ((id(*)(id, SEL, id, id))objc_msgSend)(self, message, object, other);
}
- (NSString *)description {
    CFStringRef format = CFSTR("<%s: %p>");
    return [(id)CFStringCreateWithFormat(NULL, NULL, format, object_getClassName(self), self) autorelease];
}
- (NSString *)debugDescription {
    return [self description];
}
- (CFStringRef)_copyDescription {
    return (CFStringRef)[[self description] retain];
}
- (CFTypeID)_cfTypeID {
    return _kCFRuntimeNotATypeID;
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message {
    _CFObjectThrow(NSInvalidArgumentException, self, message, "the proxy does not say its types");
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    _CFObjectThrow(NSInvalidArgumentException, self, [invocation selector], "the proxy has no one to give it to");
}
- (void)doesNotRecognizeSelector:(SEL)message {
    _CFObjectThrow(NSInvalidArgumentException, self, message, "the proxy has no method for it");
}
@end
