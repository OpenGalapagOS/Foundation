// SPDX-License-Identifier: Apache-2.0
// The messages of values and numbers that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"

// Any value of C: its type and its bytes.
@interface __NSConcreteValue : NSValue {
    char *type;
    NSUInteger size;
    void *kept;
}
@end
@implementation __NSConcreteValue
- (instancetype)initWithBytes:(const void *)value objCType:(const char *)itsType {
    CHECK(value && itsType, "the value or its type is missing");
    if ((self = [super init])) {
        NSGetSizeAndAlignment(itsType, &size, NULL);
        type = strdup(itsType);
        kept = malloc(size ? size : 1);
        memcpy(kept, value, size);
    }
    return self;
}
- (void)dealloc {
    free(type);
    free(kept);
    [super dealloc];
}
- (const char *)objCType {
    return type;
}
- (void)getValue:(void *)value {
    memcpy(value, kept, size);
}
@end

@implementation NSValue (NSValueExtensionMethods)
+ (id)allocWithZone:(NSZone *)zone {
    return class_createInstance(self == [NSValue class] ? [__NSConcreteValue class] : self, 0);
}
- (instancetype)initWithBytes:(const void *)value objCType:(const char *)type {
    ABSTRACT;
}
- (void)getValue:(void *)value size:(NSUInteger)size {
    NSUInteger mine;
    NSGetSizeAndAlignment([self objCType], &mine, NULL);
    CHECK(mine == size, "the room is not of the size of the value");
    [self getValue:value];
}
+ (NSValue *)valueWithBytes:(const void *)value objCType:(const char *)type {
    return [[[self alloc] initWithBytes:value objCType:type] autorelease];
}
+ (NSValue *)value:(const void *)value withObjCType:(const char *)type {
    return [self valueWithBytes:value objCType:type];
}

+ (NSValue *)valueWithNonretainedObject:(id)object {
    return [NSValue valueWithBytes:&object objCType:@encode(void *)];
}
- (id)nonretainedObjectValue {
    return (id)[self pointerValue];
}
+ (NSValue *)valueWithPointer:(const void *)pointer {
    return [NSValue valueWithBytes:&pointer objCType:@encode(void *)];
}
- (void *)pointerValue {
    void *pointer;
    [self getValue:&pointer size:sizeof(pointer)];
    return pointer;
}
+ (NSValue *)valueWithRange:(NSRange)range {
    return [NSValue valueWithBytes:&range objCType:@encode(NSRange)];
}
- (NSRange)rangeValue {
    NSRange range;
    [self getValue:&range size:sizeof(range)];
    return range;
}

static NSData *bytes(NSValue *value) {
    NSUInteger size;
    NSGetSizeAndAlignment([value objCType], &size, NULL);
    NSMutableData *data = [NSMutableData dataWithLength:size];
    [value getValue:[data mutableBytes]];
    return data;
}
- (BOOL)isEqualToValue:(NSValue *)value {
    return value && strcmp([self objCType], [value objCType]) == 0 && [bytes(self) isEqual:bytes(value)];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSValue class]] && [self isEqualToValue:object]);
}
- (NSUInteger)hash {
    return [bytes(self) hash];
}
- (NSString *)description {
    if (strcmp([self objCType], @encode(NSRange)) == 0)
        return [NSString stringWithFormat:@"NSRange: %@", NSStringFromRange([self rangeValue])];
    return [bytes(self) description];
}
@end

#pragma mark Numbers

#define KINDS(KIND) \
    KIND(char, Char) \
    KIND(unsigned char, UnsignedChar) \
    KIND(short, Short) \
    KIND(unsigned short, UnsignedShort) KIND(int, Int) KIND(unsigned int, UnsignedInt) KIND(long, Long) \
        KIND(unsigned long, UnsignedLong) KIND(long long, LongLong) KIND(unsigned long long, UnsignedLongLong) \
            KIND(float, Float) KIND(double, Double) KIND(BOOL, Bool) KIND(NSInteger, Integer) \
                KIND(NSUInteger, UnsignedInteger)

@implementation NSNumber (NSNumberCreation)
+ (id)allocWithZone:(NSZone *)zone {
    static id place;
    static dispatch_once_t once;
    if (self != [NSNumber class]) return class_createInstance(self, 0);
    dispatch_once(&once, ^{ place = class_createInstance(objc_getClass("__NSPlaceholderNumber"), 0); });
    return place;
}
#define INIT(type, Name) \
    -(NSNumber *)initWith##Name : (type)value { \
        return [self initWithBytes:&value objCType:@encode(type)]; \
    }
KINDS(INIT)
- (NSString *)stringValue {
    return [self descriptionWithLocale:nil];
}
- (NSString *)descriptionWithLocale:(id)locale {
    if (!locale) return [self description];
    CFNumberFormatterRef formatter = CFNumberFormatterCreate(NULL, (CFLocaleRef)locale, kCFNumberFormatterDecimalStyle);
    CFStringRef text = CFNumberFormatterCreateStringWithNumber(NULL, formatter, (CFNumberRef)self);
    CFRelease(formatter);
    return [(id)text autorelease];
}
@end

@interface __NSPlaceholderNumber : NSNumber
@end
@implementation __NSPlaceholderNumber
PLACEHOLDER
- (instancetype)initWithBytes:(const void *)value objCType:(const char *)type {
    switch (*type) {
#define MAKE(letter, type, Name) \
    case letter: return (id)[[NSNumber numberWith##Name:*(const type *)value] retain];
        MAKE('C', unsigned char, UnsignedChar)
        MAKE('s', short, Short)
        MAKE('S', unsigned short, UnsignedShort)
        MAKE('i', int, Int) MAKE('I', unsigned int, UnsignedInt) MAKE('l', int, Int)
            MAKE('L', unsigned int, UnsignedInt) MAKE('q', long long, LongLong)
                MAKE('Q', unsigned long long, UnsignedLongLong) MAKE('f', float, Float) MAKE('d', double, Double)
                    MAKE('B', bool, Bool) MAKE('c', char, Char) default
            : CHECK(false, "the type is not that of a number");
    }
    return nil;
}
#if !__OBJC_BOOL_IS_BOOL
// Of the same type as a char then, and yet another thing.
- (NSNumber *)initWithBool:(BOOL)value {
    return [NSNumber numberWithBool:value];
}
#endif
@end
