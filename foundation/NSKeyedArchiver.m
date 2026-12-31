// SPDX-License-Identifier: Apache-2.0
// Objects written into a property list. Every object has a number there, and a dictionary with what it wrote by its
// keys, where another object stands as its number. Number 0 is no object.
#import "coder.h"
#include <CoreFoundation/ForFoundationOnly.h>

NSExceptionName const NSInvalidArchiveOperationException = @"NSInvalidArchiveOperationException";
NSString *const NSKeyedArchiveRootObjectKey = @"root";

// What the program calls classes in its archives, for all archivers.
static NSMutableDictionary *names_of_all;
static id names_lock(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names_of_all = [NSMutableDictionary new]; });
    return names_of_all;
}
static NSString *own_name(Class class) { return [NSString stringWithUTF8String:class_getName(class)]; }
static id number_for(NSUInteger value) { return [(id)_CFKeyedArchiverUIDCreate(NULL, (uint32_t)value) autorelease]; }
// A key with a dollar sign before it is one of the archive's own.
static NSString *escaped(NSString *key) { return [key hasPrefix:@"$"] ? [@"$" stringByAppendingString:key] : key; }

@interface NSKeyedArchiver () {
    id<NSKeyedArchiverDelegate> _delegate;
    NSPropertyListFormat _format;
    BOOL _secure, _is_over;
    NSMutableData *_target;
    NSData *_encoded;
    NSMutableDictionary *_top, *_names, *_texts, *_classes;
    NSMutableArray *_objects;
    NSMutableArray *_kept;           // The objects that were written, so that no other gets their address.
    CFMutableDictionaryRef _numbers; // Of these objects.
    CFMutableDictionaryRef _instead; // The object that is written in the place of each.
    CFMutableSetRef _waiting;        // The objects that have a number and are written only if others ask for it.
    // The dictionaries of the objects that are being written, the innermost last, and how much each wrote without keys.
    NSMutableArray *_open;
    NSMutableArray *_counts;
}
@end

@implementation NSKeyedArchiver
+ (void)initialize {
    names_lock();
}
- (instancetype)initRequiringSecureCoding:(BOOL)secure {
    if (!(self = [super init])) return nil;
    _secure = secure;
    _format = NSPropertyListBinaryFormat_v1_0;
    _top = [NSMutableDictionary new];
    _names = [NSMutableDictionary new];
    _texts = [NSMutableDictionary new];
    _classes = [NSMutableDictionary new];
    _objects = [[NSMutableArray alloc] initWithObjects:@"$null", nil];
    _kept = [NSMutableArray new];
    _numbers = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    _instead = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    _waiting = CFSetCreateMutable(NULL, 0, NULL);
    _open = [[NSMutableArray alloc] initWithObjects:_top, nil];
    _counts = [[NSMutableArray alloc] initWithObjects:@0, nil];
    return self;
}
- (instancetype)init {
    return [self initRequiringSecureCoding:NO];
}
- (instancetype)initForWritingWithMutableData:(NSMutableData *)data {
    CHECK(data, "there is no data to write into");
    if ((self = [self initRequiringSecureCoding:NO])) _target = [data retain];
    return self;
}
- (void)dealloc {
    [_target release];
    [_encoded release];
    [_top release];
    [_names release];
    [_texts release];
    [_classes release];
    [_objects release];
    [_kept release];
    [_open release];
    [_counts release];
    if (_numbers) CFRelease(_numbers);
    if (_instead) CFRelease(_instead);
    if (_waiting) CFRelease(_waiting);
    [super dealloc];
}

+ (NSData *)archivedDataWithRootObject:(id)object requiringSecureCoding:(BOOL)secure error:(NSError **)error {
    NSKeyedArchiver *archiver = [[[self alloc] initRequiringSecureCoding:secure] autorelease];
    @try {
        [archiver encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
        return [archiver encodedData];
    } @catch (NSException *exception) {
        NSString *why = [exception reason];
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSCoderInvalidValueError
                                     userInfo:why ? @{NSDebugDescriptionErrorKey : why} : nil];
        return nil;
    }
}
+ (NSData *)archivedDataWithRootObject:(id)object {
    NSKeyedArchiver *archiver = [[[self alloc] init] autorelease];
    [archiver encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
    return [archiver encodedData];
}
+ (BOOL)archiveRootObject:(id)object toFile:(NSString *)path {
    return [[self archivedDataWithRootObject:object] writeToFile:path atomically:YES];
}

#pragma mark Settings

- (id<NSKeyedArchiverDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSKeyedArchiverDelegate>)delegate {
    _delegate = delegate;
}
- (NSPropertyListFormat)outputFormat {
    return _format;
}
- (void)setOutputFormat:(NSPropertyListFormat)format {
    CHECK(format == NSPropertyListXMLFormat_v1_0 || format == NSPropertyListBinaryFormat_v1_0,
          "an archive can not be in this format");
    _format = format;
}
- (BOOL)requiresSecureCoding {
    return _secure;
}
- (void)setRequiresSecureCoding:(BOOL)secure {
    _secure = secure;
}
- (BOOL)allowsKeyedCoding {
    return YES;
}
static void set_name(NSMutableDictionary *names, NSString *name, Class class) {
    if (name)
        [names setObject:[[name copy] autorelease] forKey:own_name(class)];
    else
        [names removeObjectForKey:own_name(class)];
}
+ (void)setClassName:(NSString *)name forClass:(Class)class {
    @synchronized(names_lock()) {
        set_name(names_of_all, name, class);
    }
}
- (void)setClassName:(NSString *)name forClass:(Class)class {
    set_name(_names, name, class);
}
+ (NSString *)classNameForClass:(Class)class {
    @synchronized(names_lock()) {
        return [[[names_of_all objectForKey:own_name(class)] retain] autorelease];
    }
}
- (NSString *)classNameForClass:(Class)class {
    return [_names objectForKey:own_name(class)];
}

#pragma mark Objects

- (NSUInteger)_numberOfClass:(Class)class {
    NSString *name = [self classNameForClass:class];
    if (!name) name = [NSKeyedArchiver classNameForClass:class];
    if (!name) name = own_name(class);
    NSNumber *number = [_classes objectForKey:name];
    if (number) return [number unsignedIntegerValue];
    // The classes it is of, for a program that does not have this one.
    NSMutableArray *names = [NSMutableArray arrayWithObject:name];
    for (Class one = class_getSuperclass(class); one; one = class_getSuperclass(one)) [names addObject:own_name(one)];
    NSMutableDictionary *its =
        [NSMutableDictionary dictionaryWithObjectsAndKeys:name, @"$classname", names, @"$classes", nil];
    NSArray *others = [class classFallbacksForKeyedArchiver];
    if ([others count]) [its setObject:others forKey:@"$classhints"];
    [_objects addObject:its];
    [_classes setObject:@([_objects count] - 1) forKey:name];
    return [_objects count] - 1;
}

- (NSUInteger)_numberOf:(id)object only:(BOOL)only {
    if (!object) return 0;
    const void *known;
    if (CFDictionaryGetValueIfPresent(_numbers, object, &known) && (only || !CFSetContainsValue(_waiting, object)))
        return (NSUInteger)known;
    id written = (id)CFDictionaryGetValue(_instead, object);
    if (!written) {
        written = [object replacementObjectForKeyedArchiver:self];
        if (written && [_delegate respondsToSelector:@selector(archiver:willEncodeObject:)])
            written = [_delegate archiver:self willEncodeObject:written];
        if (written != object) {
            if ([_delegate respondsToSelector:@selector(archiver:willReplaceObject:withObject:)])
                [_delegate archiver:self willReplaceObject:object withObject:written];
            [_kept addObject:object];
            if (written) {
                [_kept addObject:written];
                CFDictionarySetValue(_instead, object, written);
                CFDictionarySetValue(_instead, written, written);
            }
        }
    }
    if (!written) return 0;
    if (written != object) return [self _numberOf:written only:only];

    // Values that a property list has too stand in it as they are, and equal texts only once.
    Class class = [object classForKeyedArchiver];
    BOOL is_text = class == [NSString class];
    if (is_text) {
        NSNumber *same = [_texts objectForKey:object];
        if (same) return [same unsignedIntegerValue];
    }
    NSUInteger number;
    if (CFDictionaryGetValueIfPresent(_numbers, object, &known)) {
        number = (NSUInteger)known;
    } else {
        number = [_objects count];
        // It is nothing until it is written.
        [_objects addObject:@"$null"];
        [_kept addObject:object];
        CFDictionarySetValue(_numbers, object, (const void *)number);
        if (only) CFSetAddValue(_waiting, object);
    }
    if (only) return number;
    CFSetRemoveValue(_waiting, object);

    if (is_text || class == [NSNumber class] || class == [NSData class]) {
        id copy = [[object copy] autorelease];
        [_objects replaceObjectAtIndex:number withObject:copy];
        if (is_text) [_texts setObject:@(number) forKey:copy];
    } else {
        if (_secure && !_NSIsSecure(class))
            [NSException raise:NSInvalidUnarchiveOperationException
                        format:@"This decoder will only decode classes that adopt NSSecureCoding. Class '%@' does not "
                               @"adopt it.",
                               class];
        NSMutableDictionary *its = [NSMutableDictionary dictionary];
        [_objects replaceObjectAtIndex:number withObject:its];
        [_open addObject:its];
        [_counts addObject:@0];
        [object encodeWithCoder:self];
        [_open removeLastObject];
        [_counts removeLastObject];
        [its setObject:number_for([self _numberOfClass:class]) forKey:@"$class"];
    }
    if ([_delegate respondsToSelector:@selector(archiver:didEncodeObject:)])
        [_delegate archiver:self didEncodeObject:object];
    return number;
}

- (void)_set:(id)value forKey:(NSString *)key {
    CHECK(key, "there is no key");
    if (_is_over) [NSException raise:NSInvalidArchiveOperationException format:@"the archive is finished"];
    [[_open lastObject] setObject:value forKey:escaped(key)];
}
- (void)encodeObject:(id)object forKey:(NSString *)key {
    // The place of the dictionary may change only after the object has been written.
    NSUInteger number = [self _numberOf:object only:NO];
    [self _set:number_for(number) forKey:key];
}
- (void)encodeConditionalObject:(id)object forKey:(NSString *)key {
    [self _set:number_for([self _numberOf:object only:YES]) forKey:key];
}
- (void)_encodeArrayOfObjects:(NSArray *)objects forKey:(NSString *)key {
    NSMutableArray *numbers = [NSMutableArray arrayWithCapacity:[objects count]];
    for (id one in objects) [numbers addObject:number_for([self _numberOf:one only:NO])];
    [self _set:numbers forKey:key];
}
- (void)_encodeValue:(id)value forKey:(NSString *)key {
    [self _set:[[value copy] autorelease] forKey:key];
}
- (void)encodeBool:(BOOL)value forKey:(NSString *)key {
    [self _set:value ? @YES : @NO forKey:key];
}
- (void)encodeInt32:(int32_t)value forKey:(NSString *)key {
    [self _set:@(value) forKey:key];
}
- (void)encodeInt64:(int64_t)value forKey:(NSString *)key {
    [self _set:@(value) forKey:key];
}
- (void)encodeFloat:(float)value forKey:(NSString *)key {
    [self _set:@(value) forKey:key];
}
- (void)encodeDouble:(double)value forKey:(NSString *)key {
    [self _set:@(value) forKey:key];
}
- (void)encodeBytes:(const uint8_t *)bytes length:(NSUInteger)length forKey:(NSString *)key {
    [self _set:[NSData dataWithBytes:bytes length:length] forKey:key];
}

#pragma mark Without keys

// The keys are then numbers.
- (void)_add:(id)value {
    NSUInteger count = [[_counts lastObject] unsignedIntegerValue];
    [[_open lastObject] setObject:value forKey:[NSString stringWithFormat:@"$%lu", count]];
    [_counts replaceObjectAtIndex:[_counts count] - 1 withObject:@(count + 1)];
}
- (void)encodeObject:(id)object {
    [self _add:number_for([self _numberOf:object only:NO])];
}
- (void)encodeConditionalObject:(id)object {
    [self _add:number_for([self _numberOf:object only:YES])];
}
- (void)encodeDataObject:(NSData *)data {
    [self encodeObject:data];
}
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)value {
    while (*type && strchr("rnNoORVA", *type)) type++;
    switch (*type) {
    case '@':
    case '#':
        return *type == '@' ? [self encodeObject:*(const id *)value]
                            : [self encodeObject:own_name(*(const Class *)value)];
    case ':': return [self encodeObject:*(const SEL *)value ? NSStringFromSelector(*(const SEL *)value) : nil];
    case '*': {
        const char *text = *(const char *const *)value;
        return [self encodeObject:text ? [NSString stringWithUTF8String:text] : nil];
    }
    case '[': {
        // An array: how many, and then of what.
        char *item;
        NSUInteger count = strtoul(type + 1, &item, 10);
        return [self encodeArrayOfObjCType:item count:count at:value];
    }
    case 'c':
    case 'C':
    case 's':
    case 'S':
    case 'i':
    case 'I':
    case 'q':
    case 'Q':
    case 'l':
    case 'L':
    case 'B':
    case 'f':
    case 'd': return [self _add:[(id)[NSNumber alloc] initWithBytes:value objCType:type]];
    }
    [NSException raise:NSInvalidArchiveOperationException
                format:@"*** -[%@ %s]: this archiver cannot encode structs", [self class], sel_getName(_cmd)];
}

#pragma mark The end

- (void)finishEncoding {
    if (_is_over) return;
    if ([_delegate respondsToSelector:@selector(archiverWillFinish:)]) [_delegate archiverWillFinish:self];
    NSDictionary *all = @{
        @"$version" : @100000,
        @"$archiver" : NSStringFromClass([self class]),
        @"$top" : _top,
        @"$objects" : _objects,
    };
    NSError *error = nil;
    _encoded = [[NSPropertyListSerialization dataWithPropertyList:all format:_format options:0 error:&error] retain];
    if (!_encoded) [NSException raise:NSInvalidArchiveOperationException format:@"%@", error];
    [_target setData:_encoded];
    _is_over = YES;
    if ([_delegate respondsToSelector:@selector(archiverDidFinish:)]) [_delegate archiverDidFinish:self];
}
- (NSData *)encodedData {
    [self finishEncoding];
    return _encoded;
}
@end

@implementation NSObject (NSKeyedArchiverObjectSubstitution)
- (Class)classForKeyedArchiver {
    return [self classForCoder];
}
- (id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver {
    return [self replacementObjectForCoder:archiver];
}
+ (NSArray *)classFallbacksForKeyedArchiver {
    return @[];
}
@end
