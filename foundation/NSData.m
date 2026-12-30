// SPDX-License-Identifier: Apache-2.0
// The messages of data that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"

#define DATA(object) ((CFDataRef)(object))

@implementation NSData (NSExtendedData)
- (NSString *)description {
    // All of it where it is short, and else the start and the end.
    NSUInteger length = [self length];
    const unsigned char *bytes = [self bytes];
    NSMutableString *text = [NSMutableString stringWithFormat:@"{length = %lu, bytes = 0x", length];
    for (NSUInteger index = 0; index < length; index++) {
        if (length > 24 && index == 16) {
            [text appendString:@" ... "];
            index = length - 8;
        } else if (length > 24 && index && index % 4 == 0) {
            [text appendString:@" "];
        }
        [text appendFormat:@"%02x", bytes[index]];
    }
    [text appendString:length > 24 ? @" }" : @"}"];
    return text;
}
- (void)getBytes:(void *)buffer length:(NSUInteger)length {
    [self getBytes:buffer range:NSMakeRange(0, MIN(length, [self length]))];
}
- (NSData *)subdataWithRange:(NSRange)range {
    CHECK_RANGE(range, [self length]);
    return [NSData dataWithBytes:(const char *)[self bytes] + range.location length:range.length];
}
- (NSRange)rangeOfData:(NSData *)data options:(NSDataSearchOptions)options range:(NSRange)range {
    CHECK(data, "there is no data to look for");
    CHECK_RANGE(range, [self length]);
    NSUInteger length = [data length];
    if (!length || length > range.length) return NSMakeRange(NSNotFound, 0);
    const char *start = (const char *)[self bytes] + range.location, *its = [data bytes];
    NSUInteger last = range.length - length;
    for (NSUInteger step = 0; step <= (options & NSDataSearchAnchored ? 0 : last); step++) {
        NSUInteger place = options & NSDataSearchBackwards ? last - step : step;
        if (memcmp(start + place, its, length) == 0) return NSMakeRange(range.location + place, length);
    }
    return NSMakeRange(NSNotFound, 0);
}
- (void)enumerateByteRangesUsingBlock:(void (^)(const void *, NSRange, BOOL *))block {
    BOOL stop = NO;
    if ([self length]) block([self bytes], NSMakeRange(0, [self length]), &stop);
}
@end

#pragma mark Making

@implementation NSData (NSDataCreation)
- (instancetype)initWithBytes:(const void *)bytes length:(NSUInteger)length {
    ABSTRACT;
}

- (instancetype)initWithBytesNoCopy:(void *)bytes
                             length:(NSUInteger)length
                        deallocator:(void (^)(void *, NSUInteger))deallocator {
    self = [self initWithBytes:bytes length:length];
    if (deallocator) deallocator(bytes, length);
    return self;
}
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)done {
    self = [self initWithBytes:bytes length:length];
    if (done) free(bytes);
    return self;
}
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length {
    return [self initWithBytesNoCopy:bytes length:length freeWhenDone:YES];
}
- (instancetype)initWithData:(NSData *)data {
    return [self initWithBytes:[data bytes] length:[data length]];
}
+ (instancetype)data {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)dataWithBytes:(const void *)bytes length:(NSUInteger)length {
    return [[[self alloc] initWithBytes:bytes length:length] autorelease];
}
+ (instancetype)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length {
    return [[[self alloc] initWithBytesNoCopy:bytes length:length] autorelease];
}
+ (instancetype)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)done {
    return [[[self alloc] initWithBytesNoCopy:bytes length:length freeWhenDone:done] autorelease];
}
+ (instancetype)dataWithData:(NSData *)data {
    return [[[self alloc] initWithData:data] autorelease];
}
@end

@interface __NSPlaceholderData : NSMutableData {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderData
PLACEHOLDER
- (instancetype)initWithBytes:(const void *)bytes length:(NSUInteger)length {
    if (!changing) return (id)CFDataCreate(NULL, bytes, (CFIndex)length);
    CFMutableDataRef data = CFDataCreateMutable(NULL, 0);
    if (bytes)
        CFDataAppendBytes(data, bytes, (CFIndex)length);
    else
        CFDataSetLength(data, (CFIndex)length);
    return (id)data;
}
- (instancetype)init {
    return [self initWithBytes:"" length:0];
}
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)done {
    if (changing) return [super initWithBytesNoCopy:bytes length:length freeWhenDone:done];
    return (id)CFDataCreateWithBytesNoCopy(NULL, bytes, (CFIndex)length, done ? kCFAllocatorMalloc : kCFAllocatorNull);
}
@end
@implementation NSData (NSPlaceholder)
PLACEHOLDERS(NSData, NSMutableData, __NSPlaceholderData)
@end

#pragma mark Base 64

@implementation NSData (NSDataBase64Encoding)
- (NSData *)base64EncodedDataWithOptions:(NSDataBase64EncodingOptions)options {
    static const char letters[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    NSUInteger length = [self length], used = 0, column = 0;
    NSUInteger line = options & NSDataBase64Encoding64CharacterLineLength   ? 64
                      : options & NSDataBase64Encoding76CharacterLineLength ? 76
                                                                            : 0;
    // Both ends where neither is asked for.
    BOOL feed = options & NSDataBase64EncodingEndLineWithLineFeed,
         back = options & NSDataBase64EncodingEndLineWithCarriageReturn;
    if (!feed && !back) feed = back = YES;
    const unsigned char *bytes = [self bytes];
    NSUInteger size = (length + 2) / 3 * 4;
    char *text = malloc(size + (line ? size / line * 2 : 0) + 1);
    for (NSUInteger index = 0; index < length; index += 3) {
        NSUInteger left = length - index;
        unsigned bits =
            (unsigned)bytes[index] << 16 | (left > 1 ? bytes[index + 1] << 8 : 0) | (left > 2 ? bytes[index + 2] : 0);
        if (line && column == line) {
            if (back) text[used++] = '\r';
            if (feed) text[used++] = '\n';
            column = 0;
        }
        text[used++] = letters[bits >> 18];
        text[used++] = letters[bits >> 12 & 63];
        text[used++] = left > 1 ? letters[bits >> 6 & 63] : '=';
        text[used++] = left > 2 ? letters[bits & 63] : '=';
        column += 4;
    }
    return [NSData dataWithBytesNoCopy:text length:used];
}
- (NSString *)base64EncodedStringWithOptions:(NSDataBase64EncodingOptions)options {
    return [[[NSString alloc] initWithData:[self base64EncodedDataWithOptions:options]
                                  encoding:NSASCIIStringEncoding] autorelease];
}
- (instancetype)initWithBase64EncodedData:(NSData *)data options:(NSDataBase64DecodingOptions)options {
    NSUInteger length = [data length], used = 0, count = 0, ends = 0;
    const unsigned char *text = [data bytes];
    unsigned char *bytes = malloc(length / 4 * 3 + 3);
    unsigned bits = 0;
    BOOL good = data != nil;
    for (NSUInteger index = 0; good && index < length; index++) {
        unsigned char one = text[index];
        int value = one >= 'A' && one <= 'Z'   ? one - 'A'
                    : one >= 'a' && one <= 'z' ? one - 'a' + 26
                    : one >= '0' && one <= '9' ? one - '0' + 52
                    : one == '+'               ? 62
                    : one == '/'               ? 63
                                               : -1;
        if (one == '=') {
            ends++;
        } else if (value < 0) {
            good = (options & NSDataBase64DecodingIgnoreUnknownCharacters) != 0;
        } else {
            // Nothing comes after the end.
            good = !ends;
            bits = bits << 6 | (unsigned)value;
            if (++count % 4 == 0) {
                bytes[used++] = (unsigned char)(bits >> 16);
                bytes[used++] = (unsigned char)(bits >> 8);
                bytes[used++] = (unsigned char)bits;
            }
        }
    }
    if (count % 4 == 2) bytes[used++] = (unsigned char)(bits >> 4);
    if (count % 4 == 3) {
        bytes[used++] = (unsigned char)(bits >> 10);
        bytes[used++] = (unsigned char)(bits >> 2);
    }
    good = good && (count + ends) % 4 == 0 && ends < 3 && count % 4 != 1;
    if (good) return [self initWithBytesNoCopy:bytes length:used freeWhenDone:YES];
    free(bytes);
    [self release];
    return nil;
}
- (instancetype)initWithBase64EncodedString:(NSString *)string options:(NSDataBase64DecodingOptions)options {
    return [self initWithBase64EncodedData:[string dataUsingEncoding:NSUTF8StringEncoding] options:options];
}
@end

#pragma mark Data that changes

@implementation NSMutableData (NSExtendedMutableData)
- (void)appendData:(NSData *)data {
    [self appendBytes:[data bytes] length:[data length]];
}
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes {
    if (NSMaxRange(range) > [self length]) {
        CHECK_RANGE(NSMakeRange(range.location, 0), [self length]);
        [self setLength:NSMaxRange(range)];
    }
    memmove((char *)[self mutableBytes] + range.location, bytes, range.length);
}
- (void)resetBytesInRange:(NSRange)range {
    if (NSMaxRange(range) > [self length]) {
        CHECK_RANGE(NSMakeRange(range.location, 0), [self length]);
        [self setLength:NSMaxRange(range)];
    }
    memset((char *)[self mutableBytes] + range.location, 0, range.length);
}
- (void)setData:(NSData *)data {
    [self replaceBytesInRange:NSMakeRange(0, [self length]) withBytes:[data bytes] length:[data length]];
}
@end

@implementation NSMutableData (NSMutableDataCreation)
- (instancetype)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
- (instancetype)initWithLength:(NSUInteger)length {
    if ((self = [self init])) [self setLength:length];
    return self;
}
+ (instancetype)dataWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
+ (instancetype)dataWithLength:(NSUInteger)length {
    return [[[self alloc] initWithLength:length] autorelease];
}
@end
