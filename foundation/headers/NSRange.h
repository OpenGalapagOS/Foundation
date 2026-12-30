// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObjCRuntime.h>

typedef struct _NSRange {
    NSUInteger location;
    NSUInteger length;
} NSRange;
typedef NSRange *NSRangePointer;

NS_INLINE NSRange NSMakeRange(NSUInteger location, NSUInteger length) {
    NSRange range = {location, length};
    return range;
}
NS_INLINE NSUInteger NSMaxRange(NSRange range) { return range.location + range.length; }
NS_INLINE BOOL NSLocationInRange(NSUInteger location, NSRange range) {
    return location >= range.location && location - range.location < range.length;
}
NS_INLINE BOOL NSEqualRanges(NSRange one, NSRange other) {
    return one.location == other.location && one.length == other.length;
}

#if defined(__OBJC__)
@class NSString;
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSRange NSUnionRange(NSRange one, NSRange other);
FOUNDATION_EXPORT NSRange NSIntersectionRange(NSRange one, NSRange other);
FOUNDATION_EXPORT NSString *NSStringFromRange(NSRange range);
FOUNDATION_EXPORT NSRange NSRangeFromString(NSString *string);

NS_ASSUME_NONNULL_END
#endif
