// SPDX-License-Identifier: Apache-2.0
#import <CoreFoundation/CFCGTypes.h>
#import <Foundation/NSObjCRuntime.h>

typedef CGPoint NSPoint;
typedef NSPoint *NSPointPointer;
typedef NSPoint *NSPointArray;
typedef CGSize NSSize;
typedef NSSize *NSSizePointer;
typedef NSSize *NSSizeArray;
typedef CGRect NSRect;
typedef NSRect *NSRectPointer;
typedef NSRect *NSRectArray;

typedef NS_ENUM(NSUInteger, NSRectEdge) {
    NSRectEdgeMinX = CGRectMinXEdge,
    NSRectEdgeMinY = CGRectMinYEdge,
    NSRectEdgeMaxX = CGRectMaxXEdge,
    NSRectEdgeMaxY = CGRectMaxYEdge,
    NSMinXEdge = NSRectEdgeMinX,
    NSMinYEdge = NSRectEdgeMinY,
    NSMaxXEdge = NSRectEdgeMaxX,
    NSMaxYEdge = NSRectEdgeMaxY
};

typedef struct NSEdgeInsets {
    CGFloat top;
    CGFloat left;
    CGFloat bottom;
    CGFloat right;
} NSEdgeInsets;

typedef NS_OPTIONS(unsigned long long, NSAlignmentOptions) {
    NSAlignMinXInward = 1ULL << 0,
    NSAlignMinYInward = 1ULL << 1,
    NSAlignMaxXInward = 1ULL << 2,
    NSAlignMaxYInward = 1ULL << 3,
    NSAlignWidthInward = 1ULL << 4,
    NSAlignHeightInward = 1ULL << 5,
    NSAlignMinXOutward = 1ULL << 8,
    NSAlignMinYOutward = 1ULL << 9,
    NSAlignMaxXOutward = 1ULL << 10,
    NSAlignMaxYOutward = 1ULL << 11,
    NSAlignWidthOutward = 1ULL << 12,
    NSAlignHeightOutward = 1ULL << 13,
    NSAlignMinXNearest = 1ULL << 16,
    NSAlignMinYNearest = 1ULL << 17,
    NSAlignMaxXNearest = 1ULL << 18,
    NSAlignMaxYNearest = 1ULL << 19,
    NSAlignWidthNearest = 1ULL << 20,
    NSAlignHeightNearest = 1ULL << 21,
    NSAlignRectFlipped = 1ULL << 63,
    NSAlignAllEdgesInward = NSAlignMinXInward | NSAlignMaxXInward | NSAlignMinYInward | NSAlignMaxYInward,
    NSAlignAllEdgesOutward = NSAlignMinXOutward | NSAlignMaxXOutward | NSAlignMinYOutward | NSAlignMaxYOutward,
    NSAlignAllEdgesNearest = NSAlignMinXNearest | NSAlignMaxXNearest | NSAlignMinYNearest | NSAlignMaxYNearest
};

FOUNDATION_EXPORT const NSPoint NSZeroPoint;
FOUNDATION_EXPORT const NSSize NSZeroSize;
FOUNDATION_EXPORT const NSRect NSZeroRect;
FOUNDATION_EXPORT const NSEdgeInsets NSEdgeInsetsZero;

NS_INLINE NSPoint NSMakePoint(CGFloat x, CGFloat y) { return (NSPoint){x, y}; }
NS_INLINE NSSize NSMakeSize(CGFloat width, CGFloat height) { return (NSSize){width, height}; }
NS_INLINE NSRect NSMakeRect(CGFloat x, CGFloat y, CGFloat width, CGFloat height) {
    return (NSRect){{x, y}, {width, height}};
}
NS_INLINE NSEdgeInsets NSEdgeInsetsMake(CGFloat top, CGFloat left, CGFloat bottom, CGFloat right) {
    return (NSEdgeInsets){top, left, bottom, right};
}
NS_INLINE CGFloat NSMaxX(NSRect rect) { return rect.origin.x + rect.size.width; }
NS_INLINE CGFloat NSMaxY(NSRect rect) { return rect.origin.y + rect.size.height; }
NS_INLINE CGFloat NSMidX(NSRect rect) { return rect.origin.x + rect.size.width * 0.5; }
NS_INLINE CGFloat NSMidY(NSRect rect) { return rect.origin.y + rect.size.height * 0.5; }
NS_INLINE CGFloat NSMinX(NSRect rect) { return rect.origin.x; }
NS_INLINE CGFloat NSMinY(NSRect rect) { return rect.origin.y; }
NS_INLINE CGFloat NSWidth(NSRect rect) { return rect.size.width; }
NS_INLINE CGFloat NSHeight(NSRect rect) { return rect.size.height; }
NS_INLINE NSRect NSRectFromCGRect(CGRect rect) { return rect; }
NS_INLINE CGRect NSRectToCGRect(NSRect rect) { return rect; }
NS_INLINE NSPoint NSPointFromCGPoint(CGPoint point) { return point; }
NS_INLINE CGPoint NSPointToCGPoint(NSPoint point) { return point; }
NS_INLINE NSSize NSSizeFromCGSize(CGSize size) { return size; }
NS_INLINE CGSize NSSizeToCGSize(NSSize size) { return size; }

FOUNDATION_EXPORT BOOL NSEqualPoints(NSPoint one, NSPoint other);
FOUNDATION_EXPORT BOOL NSEqualSizes(NSSize one, NSSize other);
FOUNDATION_EXPORT BOOL NSEqualRects(NSRect one, NSRect other);
FOUNDATION_EXPORT BOOL NSIsEmptyRect(NSRect rect);
FOUNDATION_EXPORT BOOL NSEdgeInsetsEqual(NSEdgeInsets one, NSEdgeInsets other);
FOUNDATION_EXPORT NSRect NSInsetRect(NSRect rect, CGFloat x, CGFloat y);
FOUNDATION_EXPORT NSRect NSIntegralRect(NSRect rect);
FOUNDATION_EXPORT NSRect NSIntegralRectWithOptions(NSRect rect, NSAlignmentOptions options);
FOUNDATION_EXPORT NSRect NSUnionRect(NSRect one, NSRect other);
FOUNDATION_EXPORT NSRect NSIntersectionRect(NSRect one, NSRect other);
FOUNDATION_EXPORT NSRect NSOffsetRect(NSRect rect, CGFloat x, CGFloat y);
#if defined(__OBJC__)
#import <Foundation/NSCoder.h>
#import <Foundation/NSValue.h>
@class NSString;
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT void NSDivideRect(NSRect rect, NSRect *slice, NSRect *rest, CGFloat amount, NSRectEdge edge);
FOUNDATION_EXPORT BOOL NSPointInRect(NSPoint point, NSRect rect);
FOUNDATION_EXPORT BOOL NSMouseInRect(NSPoint point, NSRect rect, BOOL isFlipped);
FOUNDATION_EXPORT BOOL NSContainsRect(NSRect rect, NSRect inner);
FOUNDATION_EXPORT BOOL NSIntersectsRect(NSRect one, NSRect other);
FOUNDATION_EXPORT NSString *NSStringFromPoint(NSPoint point);
FOUNDATION_EXPORT NSString *NSStringFromSize(NSSize size);
FOUNDATION_EXPORT NSString *NSStringFromRect(NSRect rect);
FOUNDATION_EXPORT NSPoint NSPointFromString(NSString *string);
FOUNDATION_EXPORT NSSize NSSizeFromString(NSString *string);
FOUNDATION_EXPORT NSRect NSRectFromString(NSString *string);

@interface NSValue (NSValueGeometryExtensions)
+ (NSValue *)valueWithPoint:(NSPoint)point;
+ (NSValue *)valueWithSize:(NSSize)size;
+ (NSValue *)valueWithRect:(NSRect)rect;
+ (NSValue *)valueWithEdgeInsets:(NSEdgeInsets)insets;
@property(readonly) NSPoint pointValue;
@property(readonly) NSSize sizeValue;
@property(readonly) NSRect rectValue;
@property(readonly) NSEdgeInsets edgeInsetsValue;
@end

@interface NSCoder (NSGeometryCoding)
- (void)encodePoint:(NSPoint)point;
- (NSPoint)decodePoint;
- (void)encodeSize:(NSSize)size;
- (NSSize)decodeSize;
- (void)encodeRect:(NSRect)rect;
- (NSRect)decodeRect;
@end
@interface NSCoder (NSGeometryKeyedCoding)
- (void)encodePoint:(NSPoint)point forKey:(NSString *)key;
- (void)encodeSize:(NSSize)size forKey:(NSString *)key;
- (void)encodeRect:(NSRect)rect forKey:(NSString *)key;
- (NSPoint)decodePointForKey:(NSString *)key;
- (NSSize)decodeSizeForKey:(NSString *)key;
- (NSRect)decodeRectForKey:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
#endif
