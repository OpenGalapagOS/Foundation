// SPDX-License-Identifier: Apache-2.0
// Objects made again from an archive of NSKeyedArchiver, whose file says what the archive is like. What is in it may
// come from anyone, so nothing is taken for granted.
#import "coder.h"
#include <CoreFoundation/ForFoundationOnly.h>

NSExceptionName const NSInvalidUnarchiveOperationException = @"NSInvalidUnarchiveOperationException";

static NSMutableDictionary *classes_of_all;
static id classes_lock(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ classes_of_all = [NSMutableDictionary new]; });
    return classes_of_all;
}
static NSString *escaped(NSString *key) { return [key hasPrefix:@"$"] ? [@"$" stringByAppendingString:key] : key; }
static BOOL is_number(id value) { return value && CFGetTypeID(value) == _CFKeyedArchiverUIDGetTypeID(); }

@interface NSKeyedUnarchiver () {
    id<NSKeyedUnarchiverDelegate> _delegate;
    BOOL _secure, _is_over;
    NSDecodingFailurePolicy _policy;
    NSError *_error;
    NSArray *_objects;
    id *_made; // By their numbers.
    NSUInteger _count;
    NSMutableDictionary *_classes;
    NSMutableArray *_open, *_places; // The dictionaries of the objects that are being made, and how far each has read.
    NSSet *_allowed;
    BOOL _inside; // Whether the allowed classes are those that were asked for around this object.
}
@end

@implementation NSKeyedUnarchiver
+ (void)initialize {
    classes_lock();
}
- (NSError *)_wrong:(NSInteger)code why:(NSString *)why {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:@{NSDebugDescriptionErrorKey : why}];
}
- (instancetype)initForReadingFromData:(NSData *)data error:(NSError **)error {
    CHECK(data, "there is no data");
    if (!(self = [super init])) return nil;
    _secure = YES;
    _policy = NSDecodingFailurePolicySetErrorAndReturn;
    _classes = [NSMutableDictionary new];
    NSDictionary *all = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    NSDictionary *top = nil;
    if ([all isKindOfClass:[NSDictionary class]]) {
        top = [all objectForKey:@"$top"];
        _objects = [[all objectForKey:@"$objects"] retain];
    }
    if ([top isKindOfClass:[NSDictionary class]] && [_objects isKindOfClass:[NSArray class]] &&
        [[all objectForKey:@"$version"] isKindOfClass:[NSNumber class]]) {
        _count = [_objects count];
        _made = calloc(_count + 1, sizeof(id));
        _open = [[NSMutableArray alloc] initWithObjects:top, nil];
        _places = [[NSMutableArray alloc] initWithObjects:@0, nil];
        return self;
    }
    if (error)
        *error = [self _wrong:NSCoderReadCorruptError why:@"non-keyed archive cannot be decoded by NSKeyedUnarchiver"];
    [self release];
    return nil;
}
- (instancetype)initForReadingWithData:(NSData *)data {
    NSError *error = nil;
    self = [self initForReadingFromData:data error:&error];
    if (!self)
        [NSException raise:NSInvalidArgumentException
                    format:@"*** -[NSKeyedUnarchiver %s]: incomprehensible archive", sel_getName(_cmd)];
    _secure = NO;
    _policy = NSDecodingFailurePolicyRaiseException;
    return self;
}
- (void)dealloc {
    for (NSUInteger one = 0; one < _count; one++) [_made[one] release];
    free(_made);
    [_error release];
    [_objects release];
    [_classes release];
    [_open release];
    [_places release];
    [_allowed release];
    [super dealloc];
}

#pragma mark All at once

+ (id)unarchivedObjectOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error {
    NSKeyedUnarchiver *its = [[[self alloc] initForReadingFromData:data error:error] autorelease];
    return [its decodeTopLevelObjectOfClasses:classes forKey:NSKeyedArchiveRootObjectKey error:error];
}
+ (id)unarchivedObjectOfClass:(Class)class fromData:(NSData *)data error:(NSError **)error {
    return [self unarchivedObjectOfClasses:[NSSet setWithObject:class] fromData:data error:error];
}
#define WHOLE(expression) \
    NSKeyedUnarchiver *its = [[[self alloc] initForReadingFromData:data error:error] autorelease]; \
    id whole = nil; \
    if (!its) return nil; \
    @try { \
        whole = expression; \
    } @catch (NSException * exception) { \
        [its failWithError:[its _wrong:NSCoderReadCorruptError why:[exception reason]]]; \
    } \
    if (![its error]) return whole; \
    if (error) *error = [its error]; \
    return nil
+ (NSArray *)unarchivedArrayOfObjectsOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error {
    WHOLE([its decodeArrayOfObjectsOfClasses:classes forKey:NSKeyedArchiveRootObjectKey]);
}
+ (NSArray *)unarchivedArrayOfObjectsOfClass:(Class)class fromData:(NSData *)data error:(NSError **)error {
    return [self unarchivedArrayOfObjectsOfClasses:[NSSet setWithObject:class] fromData:data error:error];
}
+ (NSDictionary *)unarchivedDictionaryWithKeysOfClasses:(NSSet *)keys
                                       objectsOfClasses:(NSSet *)objects
                                               fromData:(NSData *)data
                                                  error:(NSError **)error {
    WHOLE([its decodeDictionaryWithKeysOfClasses:keys objectsOfClasses:objects forKey:NSKeyedArchiveRootObjectKey]);
}
+ (NSDictionary *)unarchivedDictionaryWithKeysOfClass:(Class)keys
                                       objectsOfClass:(Class)objects
                                             fromData:(NSData *)data
                                                error:(NSError **)error {
    return [self unarchivedDictionaryWithKeysOfClasses:[NSSet setWithObject:keys]
                                      objectsOfClasses:[NSSet setWithObject:objects]
                                              fromData:data
                                                 error:error];
}
+ (id)unarchiveObjectWithData:(NSData *)data {
    if (!data) return nil;
    NSKeyedUnarchiver *its = [[[self alloc] initForReadingWithData:data] autorelease];
    id object = [its decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    [its finishDecoding];
    return object;
}
+ (id)unarchiveTopLevelObjectWithData:(NSData *)data error:(NSError **)error {
    NSKeyedUnarchiver *its = [[[self alloc] initForReadingFromData:data error:error] autorelease];
    [its setRequiresSecureCoding:NO];
    return [its decodeTopLevelObjectForKey:NSKeyedArchiveRootObjectKey error:error];
}
+ (id)unarchiveObjectWithFile:(NSString *)path {
    return [self unarchiveObjectWithData:[NSData dataWithContentsOfFile:path]];
}

#pragma mark Settings

- (id<NSKeyedUnarchiverDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSKeyedUnarchiverDelegate>)delegate {
    _delegate = delegate;
}
- (BOOL)allowsKeyedCoding {
    return YES;
}
- (BOOL)requiresSecureCoding {
    return _secure;
}
- (void)setRequiresSecureCoding:(BOOL)secure {
    _secure = secure;
}
- (NSDecodingFailurePolicy)decodingFailurePolicy {
    return _policy;
}
- (void)setDecodingFailurePolicy:(NSDecodingFailurePolicy)policy {
    _policy = policy;
}
- (NSSet *)allowedClasses {
    return _allowed;
}
- (NSError *)error {
    return _error;
}
- (void)failWithError:(NSError *)error {
    if (_policy == NSDecodingFailurePolicyRaiseException) return [super failWithError:error];
    // The first is what the others come from.
    if (!_error) _error = [error copy];
}
static void set_class(NSMutableDictionary *classes, Class class, NSString *name) {
    if (class)
        [classes setObject:class forKey:name];
    else
        [classes removeObjectForKey:name];
}
+ (void)setClass:(Class)class forClassName:(NSString *)name {
    @synchronized(classes_lock()) {
        set_class(classes_of_all, class, name);
    }
}
- (void)setClass:(Class)class forClassName:(NSString *)name {
    set_class(_classes, class, name);
}
+ (Class)classForClassName:(NSString *)name {
    @synchronized(classes_lock()) {
        return [classes_of_all objectForKey:name];
    }
}
- (Class)classForClassName:(NSString *)name {
    return [_classes objectForKey:name];
}

#pragma mark Objects

- (id)_fail:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
    va_list arguments;
    va_start(arguments, format);
    NSString *why = [[[NSString alloc] initWithFormat:format arguments:arguments] autorelease];
    va_end(arguments);
    [self failWithError:[self _wrong:NSCoderReadCorruptError why:why]];
    return nil;
}
- (Class)_known:(NSString *)name {
    Class class = [self classForClassName:name];
    if (!class) class = [NSKeyedUnarchiver classForClassName:name];
    return class ? class : NSClassFromString(name);
}
- (Class)_classOf:(NSDictionary *)its {
    id number = [its objectForKey:@"$class"];
    NSUInteger at = is_number(number) ? _CFKeyedArchiverUIDGetValue((const void *)number) : 0;
    NSDictionary *described = at && at < _count ? [_objects objectAtIndex:at] : nil;
    NSString *name = [described isKindOfClass:[NSDictionary class]] ? [described objectForKey:@"$classname"] : nil;
    if (![name isKindOfClass:[NSString class]]) {
        [self _fail:@"the archive does not say of what class an object is"];
        return Nil;
    }
    Class class = [self _known:name];
    NSArray *others = [described objectForKey:@"$classhints"];
    if (!class && [others isKindOfClass:[NSArray class]])
        for (NSString *one in others)
            if ([one isKindOfClass:[NSString class]] && (class = [self _known:one])) break;
    if (!class && [_delegate respondsToSelector:@selector(unarchiver:cannotDecodeObjectOfClassName:originalClasses:)]) {
        NSArray *names = [described objectForKey:@"$classes"];
        if (![names isKindOfClass:[NSArray class]]) names = @[ name ];
        class = [_delegate unarchiver:self cannotDecodeObjectOfClassName:name originalClasses:names];
    }
    if (!class)
        [self _fail:@"cannot decode object of class (%@) for key (%@) because no class named \"%@\" was found; the "
                    @"containing bundle or framework may not be loaded",
                    name, @"root", name];
    return [class classForKeyedUnarchiver];
}
- (BOOL)_allows:(Class)class {
    if (!_secure) return YES;
    // What a property list may hold can do no harm inside of what was asked for.
    static Class const *plain;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class some[] = {[NSString class], [NSNumber class], [NSData class],
                        [NSDate class],   [NSArray class],  [NSDictionary class]};
        plain = memcpy(malloc(sizeof(some)), some, sizeof(some));
    });
    for (Class one in _allowed)
        if ([class isSubclassOfClass:one]) return YES;
    if (_inside)
        for (int one = 0; one < 6; one++)
            if ([class isSubclassOfClass:plain[one]]) return YES;
    NSMutableArray *names = [NSMutableArray array];
    for (Class one in _allowed) [names addObject:NSStringFromClass(one)];
    [self _fail:@"value was of unexpected class '%@'. Allowed classes are: {%@}", class,
                [names componentsJoinedByString:@", "]];
    return NO;
}

- (id)_objectOf:(id)number {
    if (!is_number(number)) return [self _fail:@"there is a value where the archive should have an object"];
    NSUInteger at = _CFKeyedArchiverUIDGetValue((const void *)number);
    if (!at || _error) return nil;
    if (at >= _count) return [self _fail:@"the archive has no object of the number %lu", at];
    id its = [_objects objectAtIndex:at];
    if (_made[at]) return [self _allows:[_made[at] class]] ? _made[at] : nil;
    if (![its isKindOfClass:[NSDictionary class]]) {
        if ([its isEqual:@"$null"]) return nil;
        return [self _allows:[its class]] ? its : nil;
    }
    Class class = [self _classOf:its];
    if (!class || ![self _allows:class]) return nil;
    if (![class conformsToProtocol:@protocol(NSCoding)] &&
        ![class instancesRespondToSelector:@selector(initWithCoder:)])
        return [self _fail:@"the class '%@' can not be decoded", class];
    if (_secure && !_NSIsSecure(class))
        return [self _fail:@"This decoder will only decode classes that adopt NSSecureCoding. Class '%@' does not "
                           @"adopt it.",
                           class];

    [_open addObject:its];
    [_places addObject:@0];
    BOOL inside = _inside;
    _inside = YES;
    id object = [class allocWithZone:NULL], first = object;
    // Those in it may ask for the object around them. One that only stands for others is not it.
    BOOL is_itself = strncmp(object_getClassName(object), "__NSPlaceholder", 15) != 0;
    if (is_itself) _made[at] = [object retain];
    @try {
        object = [object initWithCoder:self];
        if (object) object = [object awakeAfterUsingCoder:self];
    } @finally {
        _inside = inside;
        [_open removeLastObject];
        [_places removeLastObject];
        if (is_itself) {
            // Without it the object may be gone already.
            _made[at] = nil;
            if (object != first) [first release];
        }
    }
    if (is_itself && object == first) [first release];
    if (object && [_delegate respondsToSelector:@selector(unarchiver:didDecodeObject:)]) {
        id before = object;
        object = [_delegate unarchiver:self didDecodeObject:object];
        if (object != before && [_delegate respondsToSelector:@selector(unarchiver:willReplaceObject:withObject:)])
            [_delegate unarchiver:self willReplaceObject:before withObject:object];
    }
    if (_error) {
        [object autorelease];
        return nil;
    }
    return _made[at] = object;
}

- (id)_valueForKey:(NSString *)key {
    CHECK(key, "there is no key");
    if (_is_over) [NSException raise:NSInvalidUnarchiveOperationException format:@"the archive is finished"];
    return _error ? nil : [[_open lastObject] objectForKey:escaped(key)];
}
- (BOOL)containsValueForKey:(NSString *)key {
    return [self _valueForKey:key] != nil;
}
- (id)decodeObjectForKey:(NSString *)key {
    id value = [self _valueForKey:key];
    if (!value) return nil;
    return [[[self _objectOf:value] retain] autorelease];
}
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key {
    if (!classes) classes = [NSSet set];
    NSSet *before = _allowed;
    BOOL inside = _inside;
    // Asked for with the classes that are allowed already, it is a part of what was asked for.
    _inside = _inside && classes == before;
    _allowed = [classes retain];
    @try {
        id object = [self decodeObjectForKey:key];
        if (!object || _secure) return object;
        // One that is not asked to be careful still says no to what is something else.
        for (Class one in classes)
            if ([object isKindOfClass:one]) return object;
        return [classes count] ? [self _fail:@"value for key '%@' was of unexpected class '%@'", key, [object class]]
                               : object;
    } @finally {
        [_allowed release];
        _allowed = before;
        _inside = inside;
    }
}
- (NSArray *)_decodeArrayOfObjectsForKey:(NSString *)key {
    NSArray *numbers = [self _valueForKey:key];
    if (!numbers) return [super _decodeArrayOfObjectsForKey:key];
    if (![numbers isKindOfClass:[NSArray class]]) return [self _fail:@"there is no list for the key '%@'", key];
    NSMutableArray *objects = [NSMutableArray arrayWithCapacity:[numbers count]];
    for (id one in numbers) {
        id object = [self _objectOf:one];
        if (_error) return nil;
        // There can be no nothing in a collection.
        if (!object) return [self _fail:@"there is an object missing in the list for the key '%@'", key];
        [objects addObject:object];
    }
    return objects;
}

- (id)_decodeValueOfClass:(Class)class forKey:(NSString *)key {
    id value = [self _valueForKey:key];
    if (!value || is_number(value)) return [self decodeObjectOfClass:class forKey:key];
    return [value isKindOfClass:class] ? value : [self _fail:@"value for key (%@) is not a %@", key, class];
}
- (NSNumber *)_numberForKey:(NSString *)key {
    id value = [self _valueForKey:key];
    if (!value || [value isKindOfClass:[NSNumber class]]) return value;
    return [self _fail:@"value for key (%@) is not a number", key];
}
- (BOOL)decodeBoolForKey:(NSString *)key {
    return [[self _numberForKey:key] boolValue];
}
- (int64_t)decodeInt64ForKey:(NSString *)key {
    return [[self _numberForKey:key] longLongValue];
}
- (int32_t)decodeInt32ForKey:(NSString *)key {
    long long value = [[self _numberForKey:key] longLongValue];
    if (value < INT32_MIN || value > UINT32_MAX)
        [NSException raise:NSRangeException
                    format:@"*** -[%@ %s]: value (%lld) for key (%@) too large to fit in 32-bit integer", [self class],
                           sel_getName(_cmd), value, key];
    return (int32_t)value;
}
- (float)decodeFloatForKey:(NSString *)key {
    return [[self _numberForKey:key] floatValue];
}
- (double)decodeDoubleForKey:(NSString *)key {
    return [[self _numberForKey:key] doubleValue];
}
- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)length {
    NSData *data = [self _valueForKey:key];
    if (data && ![data isKindOfClass:[NSData class]]) data = [self _fail:@"value for key (%@) is not data", key];
    if (length) *length = [data length];
    return [data bytes];
}

#pragma mark Without keys

- (id)_next {
    if (_error) return nil;
    NSUInteger place = [[_places lastObject] unsignedIntegerValue];
    id value = [[_open lastObject] objectForKey:[NSString stringWithFormat:@"$%lu", place]];
    if (!value) return [self _fail:@"there is nothing more in the object"];
    [_places replaceObjectAtIndex:[_places count] - 1 withObject:@(place + 1)];
    return value;
}
- (id)decodeObject {
    id value = [self _next];
    return value ? [[[self _objectOf:value] retain] autorelease] : nil;
}
- (NSData *)decodeDataObject {
    return [self decodeObject];
}
- (NSInteger)versionForClassName:(NSString *)name {
    return NSNotFound;
}
- (void)decodeValueOfObjCType:(const char *)type at:(void *)value size:(NSUInteger)size {
    while (*type && strchr("rnNoORVA", *type)) type++;
    if (*type == '[') {
        char *item;
        NSUInteger count = strtoul(type + 1, &item, 10);
        return [self decodeArrayOfObjCType:item count:count at:value];
    }
    NSUInteger room;
    NSGetSizeAndAlignment(type, &room, NULL);
    CHECK(size >= room, "there is not enough room for the value");
    if (strchr("@#:*", *type)) {
        id object = [self decodeObject];
        switch (*type) {
        case '@': *(id *)value = [object retain]; return;
        case '#': *(Class *)value = object ? NSClassFromString(object) : Nil; return;
        case ':': *(SEL *)value = object ? NSSelectorFromString(object) : NULL; return;
        case '*': *(const char **)value = [object UTF8String]; return;
        }
    }
    NSNumber *number = [self _next];
    if (number && ![number isKindOfClass:[NSNumber class]]) number = [self _fail:@"the value is not a number"];
    switch (*type) {
#define KIND(letter, kind, message) \
    case letter: *(kind *)value = [number message]; return;
        KIND('c', char, charValue)
        KIND('C', unsigned char, unsignedCharValue)
        KIND('s', short, shortValue)
        KIND('S', unsigned short, unsignedShortValue)
        KIND('i', int, intValue)
        KIND('I', unsigned, unsignedIntValue)
        KIND('l', int, intValue)
        KIND('L', unsigned, unsignedIntValue)
        KIND('q', long long, longLongValue)
        KIND('Q', unsigned long long, unsignedLongLongValue)
        KIND('B', bool, boolValue)
        KIND('f', float, floatValue)
        KIND('d', double, doubleValue)
#undef KIND
    }
    [self _fail:@"this unarchiver cannot decode structs"];
}
- (void)finishDecoding {
    if (_is_over) return;
    if ([_delegate respondsToSelector:@selector(unarchiverWillFinish:)]) [_delegate unarchiverWillFinish:self];
    _is_over = YES;
    if ([_delegate respondsToSelector:@selector(unarchiverDidFinish:)]) [_delegate unarchiverDidFinish:self];
}
@end

@implementation NSObject (NSKeyedUnarchiverObjectSubstitution)
+ (Class)classForKeyedUnarchiver {
    return self;
}
@end
