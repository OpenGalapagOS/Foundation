// SPDX-License-Identifier: Apache-2.0
// Numbers, data and dates.
#include "classes.h"

CF_PRIVATE Boolean __CFDataCanChange(CFDataRef value);

#pragma mark Numbers

@implementation NSValue
- (const char *)objCType {
    ABSTRACT;
}
- (void)getValue:(void *)value {
    ABSTRACT;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
@end

// Each kind of number: the C type, its name in the messages, and CoreFoundation's name for what keeps all its values.
#define KINDS(KIND) \
    KIND(char, char, Char, SInt8) \
    KIND(unsigned char, unsignedChar, UnsignedChar, SInt16) KIND(short, short, Short, SInt16) \
        KIND(unsigned short, unsignedShort, UnsignedShort, SInt32) KIND(int, int, Int, SInt32) \
            KIND(unsigned int, unsignedInt, UnsignedInt, SInt64) KIND(long, long, Long, SInt64) \
                KIND(long long, longLong, LongLong, SInt64) KIND(NSInteger, integer, Integer, SInt64) \
                    KIND(float, float, Float, Float32) KIND(double, double, Double, Float64)
// A number without a sign that has 64 bits may need more than a signed one of 64 bits has.
#define WIDE(KIND) \
    KIND(unsigned long, unsignedLong, UnsignedLong) \
    KIND(unsigned long long, unsignedLongLong, UnsignedLongLong) KIND(NSUInteger, unsignedInteger, UnsignedInteger)
typedef SInt8 as_SInt8;
typedef SInt16 as_SInt16;
typedef SInt32 as_SInt32;
typedef SInt64 as_SInt64;
typedef Float32 as_Float32;
typedef Float64 as_Float64;
#define NUMBER(object) ((CFNumberRef)(object))

@implementation NSNumber
#define MAKE(type, small, Large, kept) \
    +(NSNumber *)numberWith##Large : (type)value { \
        as_##kept number = (as_##kept)value; \
        return [(id)CFNumberCreate(NULL, kCFNumber##kept##Type, &number) autorelease]; \
    }
KINDS(MAKE)
#define MAKE_WIDE(type, small, Large) \
    +(NSNumber *)numberWith##Large : (type)value { \
        CFSInt128Struct wide = {0, value}; \
        SInt64 number = (SInt64)value; \
        return [(id)(number < 0 ? CFNumberCreate(NULL, kCFNumberSInt128Type, &wide) \
                                : CFNumberCreate(NULL, kCFNumberSInt64Type, &number)) autorelease]; \
    }
WIDE(MAKE_WIDE)
+ (NSNumber *)numberWithBool:(BOOL)value {
    return (NSNumber *)(value ? kCFBooleanTrue : kCFBooleanFalse);
}

// A class of a program's own says what it keeps by its type; everything else is made of that.
- (CFNumberRef)_copied {
    union {
        char c;
        short s;
        int i;
        long long q;
        float f;
        double d;
    } value = {0};
    NSNumber *number;
    const char *type = [self objCType];
    [self getValue:&value];
    switch (*type) {
    case 'c': number = [NSNumber numberWithChar:value.c]; break;
    case 'C': number = [NSNumber numberWithUnsignedChar:(unsigned char)value.c]; break;
    case 'B': number = [NSNumber numberWithBool:value.c]; break;
    case 's': number = [NSNumber numberWithShort:value.s]; break;
    case 'S': number = [NSNumber numberWithUnsignedShort:(unsigned short)value.s]; break;
    case 'i': number = [NSNumber numberWithInt:value.i]; break;
    case 'I': number = [NSNumber numberWithUnsignedInt:(unsigned int)value.i]; break;
    case 'l':
    case 'q': number = [NSNumber numberWithLongLong:value.q]; break;
    case 'L':
    case 'Q': number = [NSNumber numberWithUnsignedLongLong:(unsigned long long)value.q]; break;
    case 'f': number = [NSNumber numberWithFloat:value.f]; break;
    case 'd': number = [NSNumber numberWithDouble:value.d]; break;
    default: CHECK(false, "the type is not that of a number");
    }
    return (CFNumberRef)[number retain];
}
- (Boolean)_getValue:(void *)value forType:(CFNumberType)type {
    CFNumberRef number = [self _copied];
    Boolean exact = [(NSNumber *)number _getValue:value forType:type];
    CFRelease(number);
    return exact;
}
- (CFNumberType)_cfNumberType {
    CFNumberRef number = [self _copied];
    CFNumberType type = [(NSNumber *)number _cfNumberType];
    CFRelease(number);
    return type;
}

#define ANSWER(type, small, Large, kept) \
    -(type)small##Value { \
        type number = 0; \
        if ([self _isFloat]) { \
            double real; \
            [self _getValue:&real forType:kCFNumberFloat64Type]; \
            number = (type)real; \
        } else { \
            CFSInt128Struct whole; \
            [self _getValue:&whole forType:kCFNumberSInt128Type]; \
            number = whole.high > 0 || (whole.high == 0 && (SInt64)whole.low < 0) ? (type)whole.low \
                                                                                  : (type)(SInt64)whole.low; \
        } \
        return number; \
    }
#define ANSWER_WIDE(type, small, Large) ANSWER(type, small, Large, )
- (BOOL)_isFloat {
    CFNumberType type = [self _cfNumberType];
    return type == kCFNumberFloat32Type || type == kCFNumberFloat64Type;
}
KINDS(ANSWER)
WIDE(ANSWER_WIDE)
- (BOOL)boolValue {
    return [self doubleValue] != 0;
}

- (CFTypeID)_cfTypeID {
    return CFNumberGetTypeID();
}
- (NSComparisonResult)compare:(NSNumber *)other {
    CFNumberRef number = [self _copied];
    NSComparisonResult result = [(NSNumber *)number compare:other];
    CFRelease(number);
    return result;
}
- (CFComparisonResult)_reverseCompare:(NSNumber *)other {
    return -[self compare:other];
}
- (NSUInteger)hash {
    CFNumberRef number = [self _copied];
    NSUInteger hash = [(NSNumber *)number hash];
    CFRelease(number);
    return hash;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSNumber class]] && [self isEqualToNumber:object]);
}
- (BOOL)isEqualToNumber:(NSNumber *)number {
    return number && [self compare:number] == kCFCompareEqualTo;
}
- (CFStringRef)_copyDescription {
    CFNumberRef number = [self _copied];
    CFStringRef description = CFCopyDescription(number);
    CFRelease(number);
    return description;
}
- (NSString *)description {
    CFNumberRef number = [self _copied];
    NSString *text = [[[(NSNumber *)number description] retain] autorelease];
    CFRelease(number);
    return text;
}
@end

@interface __NSCFNumber : NSNumber
@end
@implementation __NSCFNumber
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
- (CFNumberRef)_copied {
    return (CFNumberRef)[self retain];
}
- (NSString *)description {
    // With as many digits as always come back the same from text, where CFNumber's own has two more.
    CFNumberType type = [self _cfNumberType];
    double real;
    if (type != kCFNumberFloat32Type && type != kCFNumberFloat64Type)
        return [(id)CFStringCreateWithFormat(NULL, NULL, CFSTR("%@"), self) autorelease];
    CFNumberGetValue(NUMBER(self), kCFNumberFloat64Type, &real);
    if (isnan(real)) return (NSString *)CFSTR("nan");
    return [(id)CFStringCreateWithFormat(NULL, NULL, type == kCFNumberFloat32Type ? CFSTR("%0.7g") : CFSTR("%0.16g"),
                                         real) autorelease];
}
- (BOOL)isEqual:(id)object {
    if (is(object, CFBooleanGetTypeID())) object = [NSNumber numberWithInt:[object boolValue]];
    return object && _CFNonObjCEqual((CFTypeRef)self, (CFTypeRef)object);
}
- (CFNumberType)_cfNumberType {
    return _CFNumberGetType2(NUMBER(self));
}
- (Boolean)_getValue:(void *)value forType:(CFNumberType)type {
    return CFNumberGetValue(NUMBER(self), type, value);
}
- (NSComparisonResult)compare:(NSNumber *)other {
    if (is(other, CFBooleanGetTypeID())) other = [NSNumber numberWithInt:[other boolValue]];
    return CFNumberCompare(NUMBER(self), NUMBER(other), NULL);
}
- (const char *)objCType {
    switch ([self _cfNumberType]) {
    case kCFNumberSInt8Type: return @encode(char);
    case kCFNumberSInt16Type: return @encode(short);
    case kCFNumberSInt32Type: return @encode(int);
    case kCFNumberSInt128Type: return @encode(unsigned long long);
    case kCFNumberFloat32Type: return @encode(float);
    case kCFNumberFloat64Type: return @encode(double);
    default: return @encode(long long);
    }
}
- (void)getValue:(void *)value {
    CFNumberType type = [self _cfNumberType];
    CFSInt128Struct wide;
    if (type != kCFNumberSInt128Type) {
        CFNumberGetValue(NUMBER(self), type, value);
        return;
    }
    CFNumberGetValue(NUMBER(self), type, &wide);
    *(unsigned long long *)value = wide.low;
}
@end

@interface __NSCFBoolean : NSNumber
@end
@implementation __NSCFBoolean
KNOWN_BY_COREFOUNDATION
NOT_COUNTED
- (NSString *)description {
    return (NSString *)([self boolValue] ? CFSTR("1") : CFSTR("0"));
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFNumberGetTypeID()) && [self isEqualToNumber:object]);
}
- (CFNumberRef)_copied {
    return (CFNumberRef)[[NSNumber numberWithInt:[self boolValue]] retain];
}
- (BOOL)boolValue {
    return (CFBooleanRef)self == kCFBooleanTrue;
}
- (const char *)objCType {
    return @encode(char);
}
- (void)getValue:(void *)value {
    *(char *)value = [self boolValue];
}
- (CFNumberType)_cfNumberType {
    return kCFNumberCharType;
}
@end

#pragma mark Data

#define DATA(object) ((CFDataRef)(object))
#define RANGE(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)
#define WITHIN(range) \
    CHECK_RANGE((range).location <= [self length] && (range).length <= [self length] - (range).location, \
                "the range is beyond the end")

@implementation NSData
- (NSUInteger)length {
    ABSTRACT;
}
- (const void *)bytes {
    ABSTRACT;
}
- (void)getBytes:(void *)buffer range:(NSRange)range {
    WITHIN(range);
    memcpy(buffer, (const char *)[self bytes] + range.location, range.length);
}

- (CFTypeID)_cfTypeID {
    return CFDataGetTypeID();
}
- (NSUInteger)hash {
    return CFHashBytes((UInt8 *)[self bytes], (CFIndex)([self length] < 80 ? [self length] : 80));
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFDataGetTypeID()) && [self isEqualToData:object]);
}
- (BOOL)isEqualToData:(NSData *)data {
    return data && [data length] == [self length] && memcmp([data bytes], [self bytes], [self length]) == 0;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFDataCreate(NULL, [self bytes], (CFIndex)[self length]);
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    CFMutableDataRef copy = CFDataCreateMutable(NULL, 0);
    CFDataAppendBytes(copy, [self bytes], (CFIndex)[self length]);
    return (id)copy;
}
- (CFStringRef)_copyDescription {
    CFDataRef copy = (CFDataRef)[self copyWithZone:NULL];
    CFStringRef description = CFCopyDescription(copy);
    CFRelease(copy);
    return description;
}
- (NSString *)description {
    return [(id)[self _copyDescription] autorelease];
}
@end

@implementation NSMutableData
- (void *)mutableBytes {
    ABSTRACT;
}
- (void)setLength:(NSUInteger)length {
    ABSTRACT;
}

- (void)increaseLengthBy:(NSUInteger)length {
    [self setLength:[self length] + length];
}
- (void)appendBytes:(const void *)bytes length:(NSUInteger)length {
    NSUInteger before = [self length];
    [self setLength:before + length];
    memcpy((char *)[self mutableBytes] + before, bytes, length);
}
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes length:(NSUInteger)length {
    WITHIN(range);
    NSUInteger before = [self length], after = before - range.length + length;
    NSUInteger end = range.location + range.length;
    if (after > before) [self setLength:after];
    char *all = [self mutableBytes];
    memmove(all + range.location + length, all + end, before - end);
    if (bytes)
        memcpy(all + range.location, bytes, length);
    else
        memset(all + range.location, 0, length);
    if (after < before) [self setLength:after];
}
@end

@interface __NSCFData : NSMutableData
@end
#define CHANGING ((CFMutableDataRef)self)
#define CHANGE CHECK(__CFDataCanChange(DATA(self)), "the data can not change")

@implementation __NSCFData
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSUInteger)length {
    return (NSUInteger)CFDataGetLength(DATA(self));
}
- (const void *)bytes {
    return CFDataGetBytePtr(DATA(self));
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFDataCreateCopy(NULL, DATA(self));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFDataCreateMutableCopy(NULL, 0, DATA(self));
}
- (void *)mutableBytes {
    CHANGE;
    return CFDataGetMutableBytePtr(CHANGING);
}
- (void)setLength:(NSUInteger)length {
    CHANGE;
    CFDataSetLength(CHANGING, (CFIndex)length);
}
- (void)appendBytes:(const void *)bytes length:(NSUInteger)length {
    CHANGE;
    CFDataAppendBytes(CHANGING, bytes, (CFIndex)length);
}
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes length:(NSUInteger)length {
    CHANGE;
    if (!bytes) {
        [super replaceBytesInRange:range withBytes:bytes length:length];
        return;
    }
    WITHIN(range);
    CFDataReplaceBytes(CHANGING, RANGE(range), bytes, (CFIndex)length);
}
@end

#pragma mark Dates

@implementation NSDate
- (NSTimeInterval)timeIntervalSinceReferenceDate {
    ABSTRACT;
}
- (NSTimeInterval)timeIntervalSinceDate:(NSDate *)date {
    return [self timeIntervalSinceReferenceDate] - [date timeIntervalSinceReferenceDate];
}
- (NSComparisonResult)compare:(NSDate *)date {
    NSTimeInterval mine = [self timeIntervalSinceReferenceDate], other = [date timeIntervalSinceReferenceDate];
    return mine < other ? kCFCompareLessThan : mine > other ? kCFCompareGreaterThan : kCFCompareEqualTo;
}
- (CFTypeID)_cfTypeID {
    return CFDateGetTypeID();
}
- (NSUInteger)hash {
    return (NSUInteger)(float)floor([self timeIntervalSinceReferenceDate]);
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFDateGetTypeID()) &&
                              [self timeIntervalSinceReferenceDate] == [object timeIntervalSinceReferenceDate]);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
- (CFStringRef)_copyDescription {
    CFDateRef copy = CFDateCreate(NULL, [self timeIntervalSinceReferenceDate]);
    CFStringRef description = CFCopyDescription(copy);
    CFRelease(copy);
    return description;
}
- (NSString *)description {
    return [(id)[self _copyDescription] autorelease];
}
@end

@interface __NSCFDate : NSDate
@end
@implementation __NSCFDate
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSTimeInterval)timeIntervalSinceReferenceDate {
    return CFDateGetAbsoluteTime((CFDateRef)self);
}
@end
