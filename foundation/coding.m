// SPDX-License-Identifier: Apache-2.0
// What the classes that CoreFoundation has write into an archive, by the names that macOS has for it. Only the main
// part of an archive counts on these names, so other archives can be read here and those of here there.
#import "coder.h"

#define SECURE \
    + (BOOL)supportsSecureCoding { return YES; }
#define NOTHING \
    do { \
        [self release]; \
        return nil; \
    } while (0)
// The class says that it can be written down here, where it can be, for those who ask at run time.
#define CODING(Class) \
    @interface Class (NSCoding) <NSSecureCoding> \
    @end \
    @implementation Class (NSCoding) \
    SECURE

// clang-format off
CODING(NSString)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder _encodeValue:self forKey:@"NS.string"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *string = [coder _decodeValueOfClass:[NSString class] forKey:@"NS.string"];
    if (!string) NOTHING;
    return [self initWithString:string];
}
@end

CODING(NSData)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder _encodeValue:self forKey:@"NS.data"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSData *data = [coder _decodeValueOfClass:[NSData class] forKey:@"NS.data"];
    if (!data) NOTHING;
    return [self initWithData:data];
}
@end

CODING(NSDate)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeDouble:[self timeIntervalSinceReferenceDate] forKey:@"NS.time"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithTimeIntervalSinceReferenceDate:[coder decodeDoubleForKey:@"NS.time"]];
}
@end

CODING(NSNull)
- (void)encodeWithCoder:(NSCoder *)coder {
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    [self release];
    return [[NSNull null] retain];
}
@end

CODING(NSArray)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder _encodeArrayOfObjects:self forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *objects = [coder _decodeArrayOfObjectsForKey:@"NS.objects"];
    if (!objects) NOTHING;
    return [self initWithArray:objects];
}
@end

CODING(NSSet)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder _encodeArrayOfObjects:[self allObjects] forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *objects = [coder _decodeArrayOfObjectsForKey:@"NS.objects"];
    if (!objects) NOTHING;
    return [self initWithArray:objects];
}
@end

CODING(NSDictionary)
- (void)encodeWithCoder:(NSCoder *)coder {
    NSArray *keys = [self allKeys];
    [coder _encodeArrayOfObjects:keys forKey:@"NS.keys"];
    [coder _encodeArrayOfObjects:[self objectsForKeys:keys notFoundMarker:[NSNull null]] forKey:@"NS.objects"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *keys = [coder _decodeArrayOfObjectsForKey:@"NS.keys"];
    NSArray *objects = [coder _decodeArrayOfObjectsForKey:@"NS.objects"];
    if (!keys || [keys count] != [objects count]) NOTHING;
    return [self initWithObjects:objects forKeys:keys];
}
@end

// Which of the kinds that have names of their own a value is.
enum { POINT = 1, SIZE, RECT, RANGE, INSETS = 12 };
CODING(NSValue)
- (void)encodeWithCoder:(NSCoder *)coder {
    const char *type = [self objCType];
#define KIND(kind, which) \
    if (!strcmp(type, @encode(kind)) && ([coder encodeInteger:which forKey:@"NS.special"], 1))
    KIND(NSPoint, POINT) return [coder encodePoint:[self pointValue] forKey:@"NS.pointval"];
    KIND(NSSize, SIZE) return [coder encodeSize:[self sizeValue] forKey:@"NS.sizeval"];
    KIND(NSRect, RECT) return [coder encodeRect:[self rectValue] forKey:@"NS.rectval"];
    KIND(NSRange, RANGE) {
        // Numbers, as objects of their own.
        NSRange range = [self rangeValue];
        [coder encodeObject:@(range.location) forKey:@"NS.rangeval.location"];
        return [coder encodeObject:@(range.length) forKey:@"NS.rangeval.length"];
    }
    KIND(NSEdgeInsets, INSETS) {
        NSEdgeInsets insets = [self edgeInsetsValue];
        [coder encodeDouble:insets.top forKey:@"NS.edgeval.top"];
        [coder encodeDouble:insets.left forKey:@"NS.edgeval.left"];
        [coder encodeDouble:insets.bottom forKey:@"NS.edgeval.bottom"];
        return [coder encodeDouble:insets.right forKey:@"NS.edgeval.right"];
    }
#undef KIND
    NSUInteger size;
    NSGetSizeAndAlignment(type, &size, NULL);
    char value[size ? size : 1];
    [self getValue:value size:size];
    [coder encodeValueOfObjCType:type at:value];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    switch ([coder decodeIntegerForKey:@"NS.special"]) {
    case POINT: {
        NSPoint point = [coder decodePointForKey:@"NS.pointval"];
        return [self initWithBytes:&point objCType:@encode(NSPoint)];
    }
    case SIZE: {
        NSSize size = [coder decodeSizeForKey:@"NS.sizeval"];
        return [self initWithBytes:&size objCType:@encode(NSSize)];
    }
    case RECT: {
        NSRect rect = [coder decodeRectForKey:@"NS.rectval"];
        return [self initWithBytes:&rect objCType:@encode(NSRect)];
    }
    case RANGE: {
        NSNumber *at = [coder decodeObjectOfClass:[NSNumber class] forKey:@"NS.rangeval.location"];
        NSNumber *length = [coder decodeObjectOfClass:[NSNumber class] forKey:@"NS.rangeval.length"];
        NSRange range = NSMakeRange([at unsignedIntegerValue], [length unsignedIntegerValue]);
        return [self initWithBytes:&range objCType:@encode(NSRange)];
    }
    case INSETS: {
        NSEdgeInsets insets = NSEdgeInsetsMake(
            [coder decodeDoubleForKey:@"NS.edgeval.top"], [coder decodeDoubleForKey:@"NS.edgeval.left"],
            [coder decodeDoubleForKey:@"NS.edgeval.bottom"], [coder decodeDoubleForKey:@"NS.edgeval.right"]);
        return [self initWithBytes:&insets objCType:@encode(NSEdgeInsets)];
    }
    }
    NOTHING;
}
@end

CODING(NSNumber)
- (void)encodeWithCoder:(NSCoder *)coder {
    if (CFGetTypeID(self) == CFBooleanGetTypeID())
        [coder encodeBool:[self boolValue] forKey:@"NS.boolval"];
    else if (CFNumberIsFloatType((CFNumberRef)self))
        [coder encodeDouble:[self doubleValue] forKey:@"NS.dblval"];
    else
        [coder encodeInt64:[self longLongValue] forKey:@"NS.intval"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ([coder containsValueForKey:@"NS.boolval"]) return [self initWithBool:[coder decodeBoolForKey:@"NS.boolval"]];
    if ([coder containsValueForKey:@"NS.dblval"]) return [self initWithDouble:[coder decodeDoubleForKey:@"NS.dblval"]];
    return [self initWithLongLong:[coder decodeInt64ForKey:@"NS.intval"]];
}
@end

CODING(NSURL)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self baseURL] forKey:@"NS.base"];
    [coder encodeObject:[self relativeString] forKey:@"NS.relative"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSURL *base = [coder decodeObjectOfClass:[NSURL class] forKey:@"NS.base"];
    NSString *relative = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.relative"];
    if (!relative) NOTHING;
    return [self initWithString:relative relativeToURL:base];
}
@end

CODING(NSError)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:[self code] forKey:@"NSCode"];
    [coder encodeObject:[self domain] forKey:@"NSDomain"];
    if ([[self userInfo] count]) [coder encodeObject:[self userInfo] forKey:@"NSUserInfo"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *domain = [coder decodeObjectOfClass:[NSString class] forKey:@"NSDomain"];
    NSDictionary *info = [coder _decodePartForKey:@"NSUserInfo" classes:[NSError class], [NSURL class], nil];
    if (!domain || (info && ![info isKindOfClass:[NSDictionary class]])) NOTHING;
    return [self initWithDomain:domain code:[coder decodeIntegerForKey:@"NSCode"] userInfo:info];
}
@end

CODING(NSException)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self name] forKey:@"NS.name"];
    [coder encodeObject:[self reason] forKey:@"NS.reason"];
    [coder encodeObject:[self userInfo] forKey:@"NS.userinfo"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.name"];
    NSString *reason = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.reason"];
    NSDictionary *info = [coder _decodePartForKey:@"NS.userinfo" classes:[NSError class], [NSURL class], nil];
    if (!name || (info && ![info isKindOfClass:[NSDictionary class]])) NOTHING;
    return [self initWithName:name reason:reason userInfo:info];
}
@end

CODING(NSLocale)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self localeIdentifier] forKey:@"NS.identifier"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *identifier = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.identifier"];
    if (!identifier) NOTHING;
    return [self initWithLocaleIdentifier:identifier];
}
@end

CODING(NSTimeZone)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self name] forKey:@"NS.name"];
    [coder encodeObject:[self data] forKey:@"NS.data"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.name"];
    NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"NS.data"];
    if (!name) NOTHING;
    // What this system knows of the zone may be newer than the archive.
    NSTimeZone *known = [NSTimeZone timeZoneWithName:name];
    if (known || ![data length]) return [self initWithName:name];
    return [self initWithName:name data:data];
}
@end

CODING(NSCalendar)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self calendarIdentifier] forKey:@"NS.identifier"];
    [coder encodeObject:[self timeZone] forKey:@"NS.timezone"];
    [coder encodeObject:[self locale] forKey:@"NS.locale"];
    [coder encodeInteger:(NSInteger)[self firstWeekday] forKey:@"NS.firstwkdy"];
    [coder encodeInteger:(NSInteger)[self minimumDaysInFirstWeek] forKey:@"NS.mindays"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *identifier = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.identifier"];
    if (!identifier) NOTHING;
    if (!(self = [self initWithCalendarIdentifier:identifier])) return nil;
    NSTimeZone *zone = [coder decodeObjectOfClass:[NSTimeZone class] forKey:@"NS.timezone"];
    if (zone) [self setTimeZone:zone];
    NSLocale *locale = [coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"];
    if (locale) [self setLocale:locale];
    NSInteger first = [coder decodeIntegerForKey:@"NS.firstwkdy"], least = [coder decodeIntegerForKey:@"NS.mindays"];
    if (first >= 1 && first <= 7) [self setFirstWeekday:(NSUInteger)first];
    if (least >= 1 && least <= 7) [self setMinimumDaysInFirstWeek:(NSUInteger)least];
    return self;
}
@end

CODING(NSCharacterSet)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self bitmapRepresentation] forKey:@"NSBitmapObject"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    // Those that can be made are made by what stands for the class.
    NOTHING;
}
@end

#pragma mark Text with attributes

// The numbers of the runs, of seven bits a byte, the lowest first: the length, and which of the attributes.
static void add_number(NSMutableData *data, NSUInteger value) {
    do {
        uint8_t byte = (value & 0x7f) | (value > 0x7f ? 0x80 : 0);
        [data appendBytes:&byte length:1];
        value >>= 7;
    } while (value);
}
static BOOL next_number(const uint8_t **at, const uint8_t *end, NSUInteger *value) {
    *value = 0;
    for (int shift = 0; *at < end && shift < 64; shift += 7) {
        uint8_t byte = *(*at)++;
        *value |= (NSUInteger)(byte & 0x7f) << shift;
        if (!(byte & 0x80)) return YES;
    }
    return NO;
}
CODING(NSAttributedString)
- (void)encodeWithCoder:(NSCoder *)coder {
    NSMutableArray *kinds = [NSMutableArray array];
    NSMutableData *runs = [NSMutableData data];
    NSUInteger length = [self length];
    NSRange run;
    for (NSUInteger at = 0; at < length; at = NSMaxRange(run)) {
        NSDictionary *its = [self attributesAtIndex:at longestEffectiveRange:&run inRange:NSMakeRange(0, length)];
        NSUInteger which = [kinds indexOfObject:its];
        if (which == NSNotFound) {
            which = [kinds count];
            [kinds addObject:its];
        }
        add_number(runs, run.length);
        add_number(runs, which);
    }
    [coder encodeObject:[self string] forKey:@"NSString"];
    if ([kinds count] == 1) {
        if ([[kinds lastObject] count]) [coder encodeObject:[kinds lastObject] forKey:@"NSAttributes"];
    } else if ([kinds count]) {
        [coder encodeObject:kinds forKey:@"NSAttributes"];
        [coder encodeObject:runs forKey:@"NSAttributeInfo"];
    }
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *string = [coder decodeObjectOfClass:[NSString class] forKey:@"NSString"];
    id kinds = [coder _decodePartForKey:@"NSAttributes" classes:[NSURL class], [NSValue class], nil];
    NSData *runs = [coder decodeObjectOfClass:[NSData class] forKey:@"NSAttributeInfo"];
    if (!string) NOTHING;
    if (![kinds isKindOfClass:[NSArray class]])
        return [self initWithString:string attributes:[kinds isKindOfClass:[NSDictionary class]] ? kinds : nil];
    NSMutableAttributedString *made = [[[NSMutableAttributedString alloc] initWithString:string] autorelease];
    const uint8_t *next = [runs bytes], *end = next + [runs length];
    NSUInteger at = 0, length, which;
    while (next_number(&next, end, &length) && next_number(&next, end, &which)) {
        if (length > [string length] - at || which >= [kinds count]) NOTHING;
        id its = [kinds objectAtIndex:which];
        if ([its isKindOfClass:[NSDictionary class]]) [made setAttributes:its range:NSMakeRange(at, length)];
        at += length;
    }
    return [self initWithAttributedString:made];
}
@end

@interface NSNotification (NSCoding) <NSCoding>
@end
@implementation NSNotification (NSCoding)
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self name] forKey:@"NS.name"];
    [coder encodeObject:[self object] forKey:@"NS.object"];
    [coder encodeObject:[self userInfo] forKey:@"NS.userinfo"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *name = [coder decodeObjectForKey:@"NS.name"];
    if (!name) NOTHING;
    return [self initWithName:name
                       object:[coder decodeObjectForKey:@"NS.object"]
                     userInfo:[coder decodeObjectForKey:@"NS.userinfo"]];
}
@end
