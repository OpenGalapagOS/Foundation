// SPDX-License-Identifier: Apache-2.0
// Strings with attributes. A program's own class says its string and the attributes at a place, and one that
// changes also takes other characters and other attributes. All the rest comes from these.
#include "classes.h"

#define END(range) ((range).location + (range).length)
#define WITHIN(range, end) \
    CHECK_RANGE((range).location <= (end) && (range).length <= (end) - (range).location, "the range is beyond the " \
                                                                                         "end")
#define CHARACTERS(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)

@implementation NSAttributedString
- (NSString *)string {
    ABSTRACT;
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRange *)range {
    ABSTRACT;
}
- (NSUInteger)length {
    return [[self string] length];
}
- (id)attribute:(NSString *)name atIndex:(NSUInteger)index effectiveRange:(NSRange *)range {
    NSDictionary *attributes = [self attributesAtIndex:index effectiveRange:range];
    return name ? [attributes objectForKey:name] : nil;
}

static BOOL same(id one, id other) { return one == other || [one isEqual:other]; }

// The attributes at a place, or the one with a name, and how far around it they stay the same.
static id longest(NSAttributedString *string, NSString *name, NSUInteger index, NSRange *range, NSRange limit) {
    NSRange run;
    id wanted = name ? [string attribute:name atIndex:index effectiveRange:&run]
                     : [string attributesAtIndex:index effectiveRange:&run];
    if (!range) return wanted;
    NSUInteger start = run.location, end = END(run);
    while (start > limit.location) {
        id other = name ? [string attribute:name atIndex:start - 1 effectiveRange:&run]
                        : [string attributesAtIndex:start - 1 effectiveRange:&run];
        if (!same(other, wanted)) break;
        start = run.location;
    }
    while (end < END(limit)) {
        id other = name ? [string attribute:name atIndex:end effectiveRange:&run]
                        : [string attributesAtIndex:end effectiveRange:&run];
        if (!same(other, wanted)) break;
        end = END(run);
    }
    if (start < limit.location) start = limit.location;
    if (end > END(limit)) end = END(limit);
    *range = NSMakeRange(start, end - start);
    return wanted;
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)index longestEffectiveRange:(NSRange *)range inRange:(NSRange)limit {
    WITHIN(limit, [self length]);
    return longest(self, nil, index, range, limit);
}
- (id)attribute:(NSString *)name
                  atIndex:(NSUInteger)index
    longestEffectiveRange:(NSRange *)range
                  inRange:(NSRange)limit {
    WITHIN(limit, [self length]);
    CHECK(name, "the attribute has no name");
    return longest(self, name, index, range, limit);
}

// The same characters and attributes as a string of CoreFoundation's own.
static CFMutableAttributedStringRef copied(NSAttributedString *string, NSRange range) {
    CFMutableAttributedStringRef copy = CFAttributedStringCreateMutable(NULL, 0);
    CFStringRef characters = CFStringCreateWithSubstring(NULL, (CFStringRef)[string string], CHARACTERS(range));
    CFAttributedStringReplaceString(copy, CFRangeMake(0, 0), characters);
    CFRelease(characters);
    NSRange run;
    for (NSUInteger at = range.location; at < END(range); at = END(run)) {
        NSDictionary *attributes = [string attributesAtIndex:at effectiveRange:&run];
        run = NSMakeRange(at, (END(run) < END(range) ? END(run) : END(range)) - at);
        CFRange its = CFRangeMake((CFIndex)(at - range.location), (CFIndex)run.length);
        if (attributes) CFAttributedStringSetAttributes(copy, its, (CFDictionaryRef)attributes, true);
    }
    return copy;
}
static CFAttributedStringRef fixed(CFMutableAttributedStringRef string) {
    CFAttributedStringRef copy = CFAttributedStringCreateCopy(NULL, string);
    CFRelease(string);
    return copy;
}
- (CFAttributedStringRef)_createAttributedSubstringWithRange:(NSRange)range {
    WITHIN(range, [self length]);
    return fixed(copied(self, range));
}
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range {
    return [(id)[self _createAttributedSubstringWithRange:range] autorelease];
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)fixed(copied(self, NSMakeRange(0, [self length])));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)copied(self, NSMakeRange(0, [self length]));
}

- (CFTypeID)_cfTypeID {
    return CFAttributedStringGetTypeID();
}
- (NSUInteger)hash {
    return [[self string] hash];
}
- (BOOL)isEqualToAttributedString:(NSAttributedString *)other {
    if (![[self string] isEqual:[other string]]) return NO;
    NSRange all = NSMakeRange(0, [self length]), run, its;
    for (NSUInteger at = 0; at < all.length; at = END(run) < END(its) ? END(run) : END(its))
        if (!same([self attributesAtIndex:at effectiveRange:&run], [other attributesAtIndex:at effectiveRange:&its]))
            return NO;
    return YES;
}
- (BOOL)isEqual:(id)object {
    return object == self ||
           (is(object, CFAttributedStringGetTypeID()) && [self isEqualToAttributedString:(NSAttributedString *)object]);
}
- (NSString *)description {
    CFMutableStringRef text = CFStringCreateMutable(NULL, 0);
    NSRange run;
    for (NSUInteger at = 0; at < [self length]; at = END(run)) {
        NSDictionary *attributes = [self attributesAtIndex:at effectiveRange:&run];
        CFStringRef part = CFStringCreateWithSubstring(NULL, (CFStringRef)[self string], CHARACTERS(run));
        CFStringAppend(text, part);
        CFStringAppend(text, (CFStringRef)[attributes description]);
        CFRelease(part);
    }
    return [(id)text autorelease];
}
@end

#pragma mark Strings that change

// The characters of a string with attributes, as a string of their own that changes both.
@interface __NSAttributedMutableString : NSMutableString {
    NSMutableAttributedString *_whole;
}
- (instancetype)initWithWhole:(NSMutableAttributedString *)whole;
@end
@implementation __NSAttributedMutableString
- (instancetype)initWithWhole:(NSMutableAttributedString *)whole {
    if ((self = [super init])) _whole = [whole retain];
    return self;
}
- (void)dealloc {
    [_whole release];
    [super dealloc];
}
- (NSUInteger)length {
    return [_whole length];
}
- (unichar)characterAtIndex:(NSUInteger)index {
    return [[_whole string] characterAtIndex:index];
}
- (void)getCharacters:(unichar *)buffer range:(NSRange)range {
    [[_whole string] getCharacters:buffer range:range];
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    [_whole replaceCharactersInRange:range withString:string];
}
@end

@implementation NSMutableAttributedString
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    ABSTRACT;
}
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range {
    ABSTRACT;
}
- (NSMutableString *)mutableString {
    return [[[__NSAttributedMutableString alloc] initWithWhole:self] autorelease];
}
- (void)beginEditing {
}
- (void)endEditing {
}

// Gives each part of a range the attributes that a block makes of its old ones.
static void change(NSMutableAttributedString *string, NSRange range, void (^block)(CFMutableDictionaryRef)) {
    NSRange run;
    [string beginEditing];
    for (NSUInteger at = range.location; at < END(range); at = END(run)) {
        CFDictionaryRef old = (CFDictionaryRef)[string attributesAtIndex:at effectiveRange:&run];
        run = NSMakeRange(at, (END(run) < END(range) ? END(run) : END(range)) - at);
        CFMutableDictionaryRef attributes =
            old ? CFDictionaryCreateMutableCopy(NULL, 0, old)
                : CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        block(attributes);
        [string setAttributes:(NSDictionary *)attributes range:run];
        CFRelease(attributes);
    }
    [string endEditing];
}
- (void)addAttribute:(NSString *)name value:(id)value range:(NSRange)range {
    CHECK(name && value, "an attribute has a name and a value");
    WITHIN(range, [self length]);
    change(self, range, ^(CFMutableDictionaryRef attributes) { CFDictionarySetValue(attributes, name, value); });
}
- (void)addAttributes:(NSDictionary *)attributes range:(NSRange)range {
    WITHIN(range, [self length]);
    change(self, range, ^(CFMutableDictionaryRef its) {
        for (NSString *name in attributes) CFDictionarySetValue(its, name, [attributes objectForKey:name]);
    });
}
- (void)removeAttribute:(NSString *)name range:(NSRange)range {
    CHECK(name, "the attribute has no name");
    WITHIN(range, [self length]);
    change(self, range, ^(CFMutableDictionaryRef attributes) { CFDictionaryRemoveValue(attributes, name); });
}
- (void)replaceCharactersInRange:(NSRange)range withAttributedString:(NSAttributedString *)string {
    // The other string may be this one.
    CFAttributedStringRef its = (CFAttributedStringRef)[[string copy] autorelease];
    CFIndex length = its ? CFAttributedStringGetLength(its) : 0;
    [self beginEditing];
    [self replaceCharactersInRange:range withString:its ? [(NSAttributedString *)its string] : (NSString *)CFSTR("")];
    CFRange run;
    for (CFIndex at = 0; at < length; at = run.location + run.length) {
        CFDictionaryRef attributes = CFAttributedStringGetAttributes(its, at, &run);
        [self setAttributes:(NSDictionary *)attributes
                      range:NSMakeRange(range.location + (NSUInteger)at, (NSUInteger)(run.location + run.length - at))];
    }
    [self endEditing];
}
@end

#pragma mark CoreFoundation's

@interface __NSCFAttributedString : NSMutableAttributedString
@end
#define TEXT ((CFAttributedStringRef)self)
#define CHANGING ((CFMutableAttributedStringRef)self)
// CoreFoundation marks one that can not change with the first bit.
#define CHANGE CHECK(!(((const CFRuntimeBase *)self)->_cfinfoa & 1), "the string can not change")

@implementation __NSCFAttributedString
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFAttributedStringCreateCopy(NULL, TEXT);
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFAttributedStringCreateMutableCopy(NULL, 0, TEXT);
}
- (NSUInteger)length {
    return (NSUInteger)CFAttributedStringGetLength(TEXT);
}
- (NSString *)string {
    return (NSString *)CFAttributedStringGetString(TEXT);
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRange *)range {
    CHECK_RANGE(index < [self length], "the index is beyond the end");
    return (NSDictionary *)CFAttributedStringGetAttributes(TEXT, (CFIndex)index, (CFRange *)range);
}
- (CFAttributedStringRef)_createAttributedSubstringWithRange:(NSRange)range {
    WITHIN(range, [self length]);
    return CFAttributedStringCreateWithSubstring(NULL, TEXT, CHARACTERS(range));
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    CHANGE;
    CHECK(string, "there is no string");
    WITHIN(range, [self length]);
    CFAttributedStringReplaceString(CHANGING, CHARACTERS(range), (CFStringRef)string);
}
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range {
    CHANGE;
    WITHIN(range, [self length]);
    CFDictionaryRef its = (CFDictionaryRef)attributes;
    if (!its) its = (CFDictionaryRef)[NSDictionary dictionaryWithObjects:NULL forKeys:NULL count:0];
    CFAttributedStringSetAttributes(CHANGING, CHARACTERS(range), its, true);
}
- (void)addAttribute:(NSString *)name value:(id)value range:(NSRange)range {
    CHANGE;
    CHECK(name && value, "an attribute has a name and a value");
    WITHIN(range, [self length]);
    CFAttributedStringSetAttribute(CHANGING, CHARACTERS(range), (CFStringRef)name, value);
}
- (void)removeAttribute:(NSString *)name range:(NSRange)range {
    CHANGE;
    CHECK(name, "the attribute has no name");
    WITHIN(range, [self length]);
    CFAttributedStringRemoveAttribute(CHANGING, CHARACTERS(range), (CFStringRef)name);
}
@end
