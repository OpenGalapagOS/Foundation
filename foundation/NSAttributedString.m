// SPDX-License-Identifier: Apache-2.0
// The messages of strings with attributes that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"

@implementation NSAttributedString (NSAttributedStringCreation)
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
    ABSTRACT;
}
- (instancetype)initWithString:(NSString *)string {
    return [self initWithString:string attributes:nil];
}
- (instancetype)initWithAttributedString:(NSAttributedString *)string {
    ABSTRACT;
}

// Goes over a range in parts that have the same, from its start or from its end.
static void each(NSAttributedString *string, NSString *name, NSRange range,
                 NSAttributedStringEnumerationOptions options, void (^block)(id, NSRange, BOOL *)) {
    NSRange left = range;
    BOOL stop = NO, reverse = (options & NSAttributedStringEnumerationReverse) != 0;
    while (left.length && !stop) {
        NSUInteger at = reverse ? NSMaxRange(left) - 1 : left.location, before = [string length];
        NSRange run;
        id value = nil;
        if (options & NSAttributedStringEnumerationLongestEffectiveRangeNotRequired) {
            value = name ? [string attribute:name atIndex:at effectiveRange:&run]
                         : [string attributesAtIndex:at effectiveRange:&run];
            run = NSIntersectionRange(run, left);
        } else {
            value = name ? [string attribute:name atIndex:at longestEffectiveRange:&run inRange:left]
                         : [string attributesAtIndex:at longestEffectiveRange:&run inRange:left];
        }
        @autoreleasepool {
            block(value, run, &stop);
        }
        // The block may have made the part longer or shorter.
        NSUInteger end = NSMaxRange(left) + [string length] - before;
        if (reverse)
            left.length = run.location - left.location;
        else
            left = NSMakeRange(NSMaxRange(run) + [string length] - before, 0),
            left.length = end > left.location ? end - left.location : 0;
    }
}
- (void)enumerateAttributesInRange:(NSRange)range
                           options:(NSAttributedStringEnumerationOptions)options
                        usingBlock:(void (^)(NSDictionary *, NSRange, BOOL *))block {
    CHECK_RANGE(range, [self length]);
    each(self, nil, range, options, block);
}
- (void)enumerateAttribute:(NSAttributedStringKey)name
                   inRange:(NSRange)range
                   options:(NSAttributedStringEnumerationOptions)options
                usingBlock:(void (^)(id, NSRange, BOOL *))block {
    CHECK(name, "the attribute has no name");
    CHECK_RANGE(range, [self length]);
    each(self, name, range, options, block);
}
@end

@implementation NSMutableAttributedString (NSAttributedStringCreation)
// A class of a program's own has its first characters put in.
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
    CHECK(string, "there is no string");
    if ((self = [self init])) {
        [self replaceCharactersInRange:NSMakeRange(0, [self length]) withString:string];
        if (attributes) [self setAttributes:attributes range:NSMakeRange(0, [string length])];
    }
    return self;
}
- (instancetype)initWithAttributedString:(NSAttributedString *)string {
    if ((self = [self init])) [self setAttributedString:string];
    return self;
}

- (void)insertAttributedString:(NSAttributedString *)string atIndex:(NSUInteger)index {
    [self replaceCharactersInRange:NSMakeRange(index, 0) withAttributedString:string];
}
- (void)appendAttributedString:(NSAttributedString *)string {
    [self insertAttributedString:string atIndex:[self length]];
}
- (void)deleteCharactersInRange:(NSRange)range {
    [self replaceCharactersInRange:range withString:@""];
}
- (void)setAttributedString:(NSAttributedString *)string {
    CHECK(string, "there is no string");
    [self replaceCharactersInRange:NSMakeRange(0, [self length]) withAttributedString:string];
}
@end

@interface __NSPlaceholderAttributedString : NSMutableAttributedString {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderAttributedString
PLACEHOLDER
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
    CHECK(string, "there is no string");
    CFAttributedStringRef made = CFAttributedStringCreate(NULL, (CFStringRef)string, (CFDictionaryRef)attributes);
    if (!changing) return (id)made;
    CFMutableAttributedStringRef copy = CFAttributedStringCreateMutableCopy(NULL, 0, made);
    CFRelease(made);
    return (id)copy;
}
- (instancetype)init {
    return [self initWithString:@"" attributes:nil];
}
- (instancetype)initWithAttributedString:(NSAttributedString *)string {
    CHECK(string, "there is no string");
    return changing ? [string mutableCopy] : [string copy];
}
@end
@implementation NSAttributedString (NSPlaceholder)
PLACEHOLDERS(NSAttributedString, NSMutableAttributedString, __NSPlaceholderAttributedString)
@end
