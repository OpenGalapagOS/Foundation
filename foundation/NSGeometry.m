// SPDX-License-Identifier: Apache-2.0
// Points, sizes and rectangles.
#import "coder.h"
#include <math.h>
#include <xlocale.h>

const NSPoint NSZeroPoint;
const NSSize NSZeroSize;
const NSRect NSZeroRect;
const NSEdgeInsets NSEdgeInsetsZero;

BOOL NSEqualPoints(NSPoint one, NSPoint other) { return one.x == other.x && one.y == other.y; }
BOOL NSEqualSizes(NSSize one, NSSize other) { return one.width == other.width && one.height == other.height; }
BOOL NSEqualRects(NSRect one, NSRect other) {
    return NSEqualPoints(one.origin, other.origin) && NSEqualSizes(one.size, other.size);
}
BOOL NSEdgeInsetsEqual(NSEdgeInsets one, NSEdgeInsets other) {
    return one.top == other.top && one.left == other.left && one.bottom == other.bottom && one.right == other.right;
}
// One without an area, or with a side that is no number.
BOOL NSIsEmptyRect(NSRect rect) { return !(rect.size.width > 0 && rect.size.height > 0); }

NSRect NSInsetRect(NSRect rect, CGFloat x, CGFloat y) {
    return NSMakeRect(rect.origin.x + x, rect.origin.y + y, rect.size.width - 2 * x, rect.size.height - 2 * y);
}
NSRect NSOffsetRect(NSRect rect, CGFloat x, CGFloat y) {
    rect.origin.x += x;
    rect.origin.y += y;
    return rect;
}
NSRect NSIntegralRect(NSRect rect) {
    if (NSIsEmptyRect(rect)) return NSZeroRect;
    CGFloat x = floor(NSMinX(rect)), y = floor(NSMinY(rect));
    return NSMakeRect(x, y, ceil(NSMaxX(rect)) - x, ceil(NSMaxY(rect)) - y);
}

// Halves go to the side of the larger number, or of the smaller in a view that is upside down.
static CGFloat nearest(CGFloat value, BOOL down) { return down ? ceil(value - 0.5) : floor(value + 0.5); }
// One direction of a rectangle. `options` are those of this direction, moved to where those of x are.
static void align(CGFloat *start, CGFloat *length, unsigned long long options, BOOL flipped) {
    enum { MIN = 1, MAX = 4, LENGTH = 16 };
    CGFloat from = *start, to = from + *length;
    unsigned inward = options & 0xff, outward = (options >> 8) & 0xff, near = (options >> 16) & 0xff;
    if (inward & MIN) from = ceil(from);
    if (outward & MIN) from = floor(from);
    if (near & MIN) from = nearest(from, flipped);
    if (inward & MAX) to = floor(to);
    if (outward & MAX) to = ceil(to);
    if (near & MAX) to = nearest(to, flipped);
    CGFloat size = to - from;
    if ((inward | outward | near) & LENGTH) {
        size = *length;
        if (inward & LENGTH) size = floor(size);
        if (outward & LENGTH) size = ceil(size);
        if (near & LENGTH) size = nearest(size, NO);
        if ((inward | outward | near) & MAX) from = to - size;
    }
    *start = from;
    *length = size > 0 ? size : 0;
}
NSRect NSIntegralRectWithOptions(NSRect rect, NSAlignmentOptions options) {
    enum { X = 0x151515, Y = 0x2a2a2a };
    // Of every direction, two of start, end and length are said, and each in one way.
    for (int direction = 0; direction < 2; direction++) {
        int said = 0;
        for (int which = 0; which < 6; which += 2) {
            int ways = 0;
            for (int way = 0; way < 24; way += 8) ways += (options >> (direction + which + way)) & 1;
            if (ways > 1) said = 9;
            said += ways;
        }
        if (said != 2)
            [NSException raise:NSInvalidArgumentException
                        format:@"NSIntegralRectWithOptions: the options say too little or too much of a direction"];
    }
    if (!(rect.size.width >= 0 && rect.size.height >= 0)) return NSZeroRect;
    align(&rect.origin.x, &rect.size.width, options & X, NO);
    align(&rect.origin.y, &rect.size.height, (options & Y) >> 1, (options & NSAlignRectFlipped) != 0);
    return rect;
}

NSRect NSUnionRect(NSRect one, NSRect other) {
    if (NSIsEmptyRect(one)) return NSIsEmptyRect(other) ? NSZeroRect : other;
    if (NSIsEmptyRect(other)) return one;
    CGFloat x = fmin(NSMinX(one), NSMinX(other)), y = fmin(NSMinY(one), NSMinY(other));
    return NSMakeRect(x, y, fmax(NSMaxX(one), NSMaxX(other)) - x, fmax(NSMaxY(one), NSMaxY(other)) - y);
}
NSRect NSIntersectionRect(NSRect one, NSRect other) {
    if (!NSIntersectsRect(one, other)) return NSZeroRect;
    CGFloat x = fmax(NSMinX(one), NSMinX(other)), y = fmax(NSMinY(one), NSMinY(other));
    return NSMakeRect(x, y, fmin(NSMaxX(one), NSMaxX(other)) - x, fmin(NSMaxY(one), NSMaxY(other)) - y);
}
BOOL NSIntersectsRect(NSRect one, NSRect other) {
    return !NSIsEmptyRect(one) && !NSIsEmptyRect(other) && NSMinX(one) < NSMaxX(other) && NSMinX(other) < NSMaxX(one) &&
           NSMinY(one) < NSMaxY(other) && NSMinY(other) < NSMaxY(one);
}
BOOL NSContainsRect(NSRect rect, NSRect inner) {
    return !NSIsEmptyRect(rect) && !NSIsEmptyRect(inner) && NSMinX(rect) <= NSMinX(inner) &&
           NSMinY(rect) <= NSMinY(inner) && NSMaxX(rect) >= NSMaxX(inner) && NSMaxY(rect) >= NSMaxY(inner);
}
void NSDivideRect(NSRect rect, NSRect *slice, NSRect *rest, CGFloat amount, NSRectEdge edge) {
    NSRect ignored;
    if (!slice) slice = &ignored;
    if (!rest) rest = &ignored;
    if (NSIsEmptyRect(rect)) {
        *slice = *rest = NSZeroRect;
        return;
    }
    BOOL is_x = edge == NSMinXEdge || edge == NSMaxXEdge;
    CGFloat whole = is_x ? rect.size.width : rect.size.height;
    amount = fmin(fmax(amount, 0), whole);
    NSRect cut = rect, left = rect;
    CGFloat *cut_size = is_x ? &cut.size.width : &cut.size.height, *cut_at = is_x ? &cut.origin.x : &cut.origin.y;
    CGFloat *left_size = is_x ? &left.size.width : &left.size.height, *left_at = is_x ? &left.origin.x : &left.origin.y;
    *cut_size = amount;
    *left_size = whole - amount;
    if (edge == NSMinXEdge || edge == NSMinYEdge)
        *left_at += amount;
    else
        *cut_at += whole - amount;
    *slice = cut;
    *rest = left;
}
BOOL NSMouseInRect(NSPoint point, NSRect rect, BOOL isFlipped) {
    if (NSIsEmptyRect(rect) || point.x < NSMinX(rect) || point.x >= NSMaxX(rect)) return NO;
    // The hot spot of the pointer is the upper left corner of its pixel.
    return isFlipped ? point.y >= NSMinY(rect) && point.y < NSMaxY(rect)
                     : point.y > NSMinY(rect) && point.y <= NSMaxY(rect);
}
BOOL NSPointInRect(NSPoint point, NSRect rect) { return NSMouseInRect(point, rect, YES); }

#pragma mark Text

// Enough digits to read the same number again, and no more than are needed for that.
static NSString *number(CGFloat value) {
    char text[40];
    int digits = DBL_DIG;
    do snprintf_l(text, sizeof(text), NULL, "%.*g", digits, value);
    while (digits++ < DBL_DECIMAL_DIG && strtod_l(text, NULL, NULL) != value);
    return [NSString stringWithUTF8String:text];
}
NSString *NSStringFromPoint(NSPoint point) {
    return [NSString stringWithFormat:@"{%@, %@}", number(point.x), number(point.y)];
}
NSString *NSStringFromSize(NSSize size) { return NSStringFromPoint(NSMakePoint(size.width, size.height)); }
NSString *NSStringFromRect(NSRect rect) {
    return [NSString stringWithFormat:@"{%@, %@}", NSStringFromPoint(rect.origin), NSStringFromSize(rect.size)];
}
// The numbers of a text, whatever stands between them. What is missing is 0.
static void read_numbers(NSString *string, CGFloat *into, int count) {
    const char *text = [string UTF8String];
    while (text && *text && count) {
        if (!strchr("+-.0123456789", *text)) {
            text++;
            continue;
        }
        char *end;
        CGFloat value = strtod_l(text, &end, NULL);
        if (end == text) {
            text++;
            continue;
        }
        *into++ = value;
        count--;
        text = end;
    }
}
NSPoint NSPointFromString(NSString *string) {
    NSPoint point = NSZeroPoint;
    read_numbers(string, &point.x, 2);
    return point;
}
NSSize NSSizeFromString(NSString *string) {
    NSSize size = NSZeroSize;
    read_numbers(string, &size.width, 2);
    return size;
}
NSRect NSRectFromString(NSString *string) {
    NSRect rect = NSZeroRect;
    read_numbers(string, &rect.origin.x, 4);
    return rect;
}

#pragma mark Objects

@implementation NSValue (NSValueGeometryExtensions)
#define KIND(type, name, Name) \
    +(NSValue *)valueWith##Name : (type)name { \
        return [NSValue valueWithBytes:&name objCType:@encode(type)]; \
    } \
    -(type)name##Value { \
        type name; \
        [self getValue:&name size:sizeof(name)]; \
        return name; \
    }
// clang-format off
KIND(NSPoint, point, Point)
KIND(NSSize, size, Size)
KIND(NSRect, rect, Rect)
KIND(NSEdgeInsets, edgeInsets, EdgeInsets)
// clang-format on
#undef KIND
@end

@implementation NSCoder (NSGeometryCoding)
- (void)encodePoint:(NSPoint)point {
    [self encodeArrayOfObjCType:@encode(CGFloat) count:2 at:&point];
}
- (NSPoint)decodePoint {
    NSPoint point = NSZeroPoint;
    [self decodeArrayOfObjCType:@encode(CGFloat) count:2 at:&point];
    return point;
}
- (void)encodeSize:(NSSize)size {
    [self encodeArrayOfObjCType:@encode(CGFloat) count:2 at:&size];
}
- (NSSize)decodeSize {
    NSSize size = NSZeroSize;
    [self decodeArrayOfObjCType:@encode(CGFloat) count:2 at:&size];
    return size;
}
- (void)encodeRect:(NSRect)rect {
    [self encodePoint:rect.origin];
    [self encodeSize:rect.size];
}
- (NSRect)decodeRect {
    NSRect rect;
    rect.origin = [self decodePoint];
    rect.size = [self decodeSize];
    return rect;
}
@end
@implementation NSCoder (NSGeometryKeyedCoding)
- (void)encodePoint:(NSPoint)point forKey:(NSString *)key {
    [self encodeObject:NSStringFromPoint(point) forKey:key];
}
- (void)encodeSize:(NSSize)size forKey:(NSString *)key {
    [self encodeObject:NSStringFromSize(size) forKey:key];
}
- (void)encodeRect:(NSRect)rect forKey:(NSString *)key {
    [self encodeObject:NSStringFromRect(rect) forKey:key];
}
- (NSPoint)decodePointForKey:(NSString *)key {
    return NSPointFromString([self decodeObjectOfClass:[NSString class] forKey:key]);
}
- (NSSize)decodeSizeForKey:(NSString *)key {
    return NSSizeFromString([self decodeObjectOfClass:[NSString class] forKey:key]);
}
- (NSRect)decodeRectForKey:(NSString *)key {
    return NSRectFromString([self decodeObjectOfClass:[NSString class] forKey:key]);
}
@end
