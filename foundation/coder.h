// SPDX-License-Identifier: Apache-2.0
// What the archivers have for the classes of Foundation alone.
#import "common.h"

@interface NSCoder (NSCollections)
// Lists of objects under one key, which only those with keys can write.
- (void)_encodeArrayOfObjects:(NSArray *)objects forKey:(NSString *)key;
// The classes that are allowed around the list are allowed in it.
- (NSArray *)_decodeArrayOfObjectsForKey:(NSString *)key;
// A text or data that stands in the object itself and not as an object of its own.
- (void)_encodeValue:(id)value forKey:(NSString *)key;
- (id)_decodeValueOfClass:(Class)class forKey:(NSString *)key;
// An object of the classes that are allowed around it, of those of a property list, or of these.
- (id)_decodePartForKey:(NSString *)key classes:(Class)class, ... NS_REQUIRES_NIL_TERMINATION;
@end

// Whether objects of a class may be made from data of anyone: the class that has the way to make them says so.
extern BOOL _NSIsSecure(Class class) __attribute__((visibility("hidden")));

// Numbers of seven bits a byte, the lowest first, and the highest bit where more follow.
static inline void _NSAppendNumber(NSMutableData *data, NSUInteger value) {
    do {
        uint8_t byte = (value & 0x7f) | (value > 0x7f ? 0x80 : 0);
        [data appendBytes:&byte length:1];
        value >>= 7;
    } while (value);
}
static inline BOOL _NSNextNumber(const uint8_t **at, const uint8_t *end, NSUInteger *value) {
    *value = 0;
    for (int shift = 0; *at < end && shift < 64; shift += 7) {
        uint8_t byte = *(*at)++;
        *value |= (NSUInteger)(byte & 0x7f) << shift;
        if (!(byte & 0x80)) return YES;
    }
    return NO;
}
