// SPDX-License-Identifier: Apache-2.0
// Numbers that no one else has.
#import "coder.h"

@implementation NSUUID
+ (instancetype)UUID {
    return [[[self alloc] init] autorelease];
}
- (instancetype)init {
    if ((self = [super init])) uuid_generate_random(_bytes);
    return self;
}
- (instancetype)initWithUUIDString:(NSString *)string {
    uuid_t bytes;
    const char *text = [string UTF8String];
    if (text && strlen(text) == 36 && uuid_parse(text, bytes) == 0) return [self initWithUUIDBytes:bytes];
    [self release];
    return nil;
}
- (instancetype)initWithUUIDBytes:(const uuid_t)bytes {
    if ((self = [super init]) && bytes) uuid_copy(_bytes, bytes);
    return self;
}
- (void)getUUIDBytes:(uuid_t)bytes {
    uuid_copy(bytes, _bytes);
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSUInteger)hash {
    NSUInteger parts[2];
    memcpy(parts, _bytes, sizeof(parts));
    return parts[0] ^ parts[1];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSUUID class]] && [self compare:object] == NSOrderedSame);
}
- (NSComparisonResult)compare:(NSUUID *)other {
    CHECK(other, "there is nothing to compare with");
    uuid_t bytes;
    [other getUUIDBytes:bytes];
    int result = memcmp(_bytes, bytes, sizeof(bytes));
    return result < 0 ? NSOrderedAscending : result ? NSOrderedDescending : NSOrderedSame;
}
- (NSString *)UUIDString {
    uuid_string_t text;
    uuid_unparse_upper(_bytes, text);
    return [NSString stringWithUTF8String:text];
}
- (NSString *)description {
    return [self UUIDString];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeBytes:_bytes length:sizeof(_bytes) forKey:@"NS.uuidbytes"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSUInteger length = 0;
    const uint8_t *bytes = [coder decodeBytesForKey:@"NS.uuidbytes" returnedLength:&length];
    if (length == sizeof(uuid_t)) return [self initWithUUIDBytes:bytes];
    [self release];
    return nil;
}
@end
