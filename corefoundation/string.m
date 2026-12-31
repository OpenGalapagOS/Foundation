// SPDX-License-Identifier: Apache-2.0
// Strings. NSString and NSMutableString answer everything by the few messages that a subclass must write.
// __NSCFString is the class of CoreFoundation's own strings, which can or can not change.
#include "classes.h"

CF_PRIVATE Boolean __CFStringCanChange(CFStringRef value);
#define STRING(object) ((CFStringRef)(object))
#define CHANGING(object) ((CFMutableStringRef)(object))
#define RANGE(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)

static CFStringCompareFlags flags(NSStringCompareOptions options) {
    return (options & ~(NSStringCompareOptions)NSLiteralSearch) |
           (options & NSLiteralSearch ? 0 : kCFCompareNonliteral);
}

// The same characters as a string of CoreFoundation's own.
static CFMutableStringRef copied(NSString *string, NSRange range) {
    CFMutableStringRef copy = CFStringCreateMutable(NULL, 0);
    unichar buffer[256];
    while (range.length) {
        NSUInteger count = range.length < 256 ? range.length : 256;
        [string getCharacters:buffer range:NSMakeRange(range.location, count)];
        CFStringAppendCharacters(copy, buffer, (CFIndex)count);
        range = NSMakeRange(range.location + count, range.length - count);
    }
    return copy;
}

static CFMutableStringRef copiedWhole(NSString *string) { return copied(string, NSMakeRange(0, [string length])); }

// 1024 is NSRegularExpressionSearch, of which CoreFoundation knows nothing.
CF_PRIVATE CFIndex _CFReplaceMatches(NSMutableString *string, CFStringRef pattern, CFOptionFlags options,
                                     CFRange range, CFStringRef template);

@implementation NSString
- (NSUInteger)length {
    ABSTRACT;
}
- (unichar)characterAtIndex:(NSUInteger)index {
    ABSTRACT;
}

- (void)getCharacters:(unichar *)buffer range:(NSRange)range {
    for (NSUInteger index = 0; index < range.length; index++)
        buffer[index] = [self characterAtIndex:range.location + index];
}

- (CFTypeID)_cfTypeID {
    return CFStringGetTypeID();
}
- (NSString *)description {
    return self;
}
- (NSUInteger)hash {
    return CFStringHashNSString(STRING(self));
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFStringGetTypeID()) && [self isEqualToString:object]);
}
- (BOOL)isEqualToString:(NSString *)string {
    return string && [self length] == [string length] &&
           CFStringCompare(STRING(self), STRING(string), 0) == kCFCompareEqualTo;
}
- (NSComparisonResult)compare:(NSString *)string {
    CHECK(string, "there is no string to compare with");
    return CFStringCompare(STRING(self), STRING(string), flags(0));
}

- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)[self _createSubstringWithRange:NSMakeRange(0, [self length])];
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)copiedWhole(self);
}

- (NSString *)substringFromIndex:(NSUInteger)from {
    CHECK_RANGE(from <= [self length], "the index is beyond the end");
    return [self substringWithRange:NSMakeRange(from, [self length] - from)];
}
- (NSString *)substringToIndex:(NSUInteger)to {
    return [self substringWithRange:NSMakeRange(0, to)];
}
- (NSString *)substringWithRange:(NSRange)range {
    NSUInteger length = [self length];
    CHECK_RANGE(range.location <= length && range.length <= length - range.location, "the range is beyond the end");
    return [(id)[self _createSubstringWithRange:range] autorelease];
}
- (NSString *)stringByAppendingString:(NSString *)string {
    CHECK(string, "there is no string to append");
    CFMutableStringRef both = CFStringCreateMutableCopy(NULL, 0, STRING(self));
    CFStringAppend(both, STRING(string));
    NSString *result = [(id)CFStringCreateCopy(NULL, both) autorelease];
    CFRelease(both);
    return result;
}

- (BOOL)hasPrefix:(NSString *)string {
    return CFStringHasPrefix(STRING(self), STRING(string));
}
- (BOOL)hasSuffix:(NSString *)string {
    return CFStringHasSuffix(STRING(self), STRING(string));
}
- (NSRange)rangeOfString:(NSString *)string {
    CFRange found = CFStringFind(STRING(self), STRING(string), flags(0));
    return found.location == kCFNotFound ? NSMakeRange(NSNotFound, 0)
                                         : NSMakeRange((NSUInteger)found.location, (NSUInteger)found.length);
}

- (NSString *)uppercaseString {
    CFMutableStringRef copy = copiedWhole(self);
    CFStringUppercase(copy, NULL);
    return [(id)copy autorelease];
}
- (NSString *)lowercaseString {
    CFMutableStringRef copy = copiedWhole(self);
    CFStringLowercase(copy, NULL);
    return [(id)copy autorelease];
}

- (const char *)UTF8String {
    // The bytes live as long as the pool that takes the data.
    CFDataRef data = CFStringCreateExternalRepresentation(NULL, STRING(self), kCFStringEncodingUTF8, 0);
    if (!data) return NULL;
    CFMutableDataRef bytes = CFDataCreateMutableCopy(NULL, 0, data);
    CFRelease(data);
    CFDataAppendBytes(bytes, (const UInt8 *)"", 1);
    return (const char *)CFDataGetBytePtr((CFDataRef)[(id)bytes autorelease]);
}
- (int)intValue {
    return CFStringGetIntValue(STRING(self));
}
- (double)doubleValue {
    return CFStringGetDoubleValue(STRING(self));
}

- (void)getLineStart:(NSUInteger *)start
                 end:(NSUInteger *)end
         contentsEnd:(NSUInteger *)contents
            forRange:(NSRange)range {
    CFStringRef copy = copiedWhole(self);
    CFStringGetLineBounds(copy, RANGE(range), (CFIndex *)start, (CFIndex *)end, (CFIndex *)contents);
    CFRelease(copy);
}
- (void)getParagraphStart:(NSUInteger *)start
                      end:(NSUInteger *)end
              contentsEnd:(NSUInteger *)contents
                 forRange:(NSRange)range {
    CFStringRef copy = copiedWhole(self);
    CFStringGetParagraphBounds(copy, RANGE(range), (CFIndex *)start, (CFIndex *)end, (CFIndex *)contents);
    CFRelease(copy);
}

- (Boolean)_encodingCantBeStoredInEightBitCFString {
    return true;
}
- (Boolean)_getCString:(char *)buffer maxLength:(NSUInteger)length encoding:(CFStringEncoding)encoding {
    CFStringRef copy = copiedWhole(self);
    Boolean fits = CFStringGetCString(copy, buffer, (CFIndex)length + 1, encoding);
    CFRelease(copy);
    return fits;
}
- (CFStringEncoding)_fastestEncodingInCFStringEncoding {
    return kCFStringEncodingUnicode;
}
- (CFStringEncoding)_smallestEncodingInCFStringEncoding {
    CFStringRef copy = copiedWhole(self);
    CFStringEncoding encoding = CFStringGetSmallestEncoding(copy);
    CFRelease(copy);
    return encoding;
}
- (CFStringRef)_createSubstringWithRange:(NSRange)range {
    CFMutableStringRef characters = copied(self, range);
    CFStringRef copy = CFStringCreateCopy(NULL, characters);
    CFRelease(characters);
    return copy;
}
- (const unichar *)_fastCharacterContents {
    return NULL;
}
- (const char *)_fastCStringContents:(BOOL)terminated {
    return NULL;
}
@end

@implementation NSMutableString
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    ABSTRACT;
}

- (void)appendString:(NSString *)string {
    [self insertString:string atIndex:[self length]];
}
- (void)insertString:(NSString *)string atIndex:(NSUInteger)index {
    [self replaceCharactersInRange:NSMakeRange(index, 0) withString:string];
}
- (void)deleteCharactersInRange:(NSRange)range {
    [self replaceCharactersInRange:range withString:(NSString *)CFSTR("")];
}
- (void)setString:(NSString *)string {
    [self replaceCharactersInRange:NSMakeRange(0, [self length]) withString:string];
}
- (void)appendCharacters:(const unichar *)characters length:(NSUInteger)length {
    CFStringRef string = CFStringCreateWithCharacters(NULL, characters, (CFIndex)length);
    [self appendString:(NSString *)string];
    CFRelease(string);
}
- (void)_cfAppendCString:(const unsigned char *)bytes length:(NSInteger)length {
    CFStringRef string = CFStringCreateWithBytes(NULL, bytes, length, kCFStringEncodingASCII, false);
    [self appendString:(NSString *)string];
    CFRelease(string);
}

// CoreFoundation changes a copy, and the string takes what came of it.
#define BY_COPY(change) \
    CFMutableStringRef copy = copiedWhole(self); \
    change; \
    [self setString:(NSString *)copy]; \
    CFRelease(copy)

- (NSUInteger)replaceOccurrencesOfString:(NSString *)target
                              withString:(NSString *)replacement
                                 options:(NSStringCompareOptions)options
                                   range:(NSRange)range {
    if (options & 1024)
        return (NSUInteger)_CFReplaceMatches(self, STRING(target), options, RANGE(range), STRING(replacement));
    CFArrayRef places =
        CFStringCreateArrayWithFindResults(NULL, STRING(self), STRING(target), RANGE(range), flags(options));
    if (!places) return 0;
    // From the last to the first, and nothing between them, because what is between may have attributes.
    CFIndex count = CFArrayGetCount(places);
    BOOL backwards = (options & kCFCompareBackwards) != 0;
    for (CFIndex one = 0; one < count; one++) {
        const CFRange *place = CFArrayGetValueAtIndex(places, backwards ? one : count - 1 - one);
        [self replaceCharactersInRange:NSMakeRange((NSUInteger)place->location, (NSUInteger)place->length)
                            withString:replacement];
    }
    CFRelease(places);
    return (NSUInteger)count;
}
- (void)_cfCapitalize:(const void *)locale {
    BY_COPY(CFStringCapitalize(copy, locale));
}
- (void)_cfLowercase:(const void *)locale {
    BY_COPY(CFStringLowercase(copy, locale));
}
- (void)_cfUppercase:(const void *)locale {
    BY_COPY(CFStringUppercase(copy, locale));
}
- (void)_cfNormalize:(CFStringNormalizationForm)form {
    BY_COPY(CFStringNormalize(copy, form));
}
- (void)_cfPad:(CFStringRef)string length:(uint32_t)length padIndex:(uint32_t)index {
    BY_COPY(CFStringPad(copy, string, length, index));
}
- (void)_cfTrim:(CFStringRef)string {
    BY_COPY(CFStringTrim(copy, string));
}
- (void)_cfTrimWS {
    BY_COPY(CFStringTrimWhitespace(copy));
}
@end

@interface __NSCFString : NSMutableString
@end
#define CHANGE CHECK(__CFStringCanChange(STRING(self)), "the string can not change")
#define WITHIN(range) \
    CHECK_RANGE((range).location <= [self length] && (range).length <= [self length] - (range).location, \
                "the range is beyond the end")

@implementation __NSCFString
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
- (NSString *)description {
    return self;
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFStringCreateCopy(NULL, STRING(self));
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFStringCreateMutableCopy(NULL, 0, STRING(self));
}

- (NSUInteger)length {
    return (NSUInteger)CFStringGetLength(STRING(self));
}
- (unichar)characterAtIndex:(NSUInteger)index {
    CHECK_RANGE(index < [self length], "the index is beyond the end");
    return CFStringGetCharacterAtIndex(STRING(self), (CFIndex)index);
}
- (void)getCharacters:(unichar *)buffer range:(NSRange)range {
    WITHIN(range);
    CFStringGetCharacters(STRING(self), RANGE(range), buffer);
}
- (BOOL)isEqualToString:(NSString *)string {
    return [self isEqual:string];
}
- (void)getLineStart:(NSUInteger *)start
                 end:(NSUInteger *)end
         contentsEnd:(NSUInteger *)contents
            forRange:(NSRange)range {
    CFStringGetLineBounds(STRING(self), RANGE(range), (CFIndex *)start, (CFIndex *)end, (CFIndex *)contents);
}
- (void)getParagraphStart:(NSUInteger *)start
                      end:(NSUInteger *)end
              contentsEnd:(NSUInteger *)contents
                 forRange:(NSRange)range {
    CFStringGetParagraphBounds(STRING(self), RANGE(range), (CFIndex *)start, (CFIndex *)end, (CFIndex *)contents);
}
- (Boolean)_encodingCantBeStoredInEightBitCFString {
    return CFStringGetFastestEncoding(STRING(self)) == kCFStringEncodingUnicode;
}
- (Boolean)_getCString:(char *)buffer maxLength:(NSUInteger)length encoding:(CFStringEncoding)encoding {
    return CFStringGetCString(STRING(self), buffer, (CFIndex)length + 1, encoding);
}
- (CFStringEncoding)_fastestEncodingInCFStringEncoding {
    return CFStringGetFastestEncoding(STRING(self));
}
- (CFStringEncoding)_smallestEncodingInCFStringEncoding {
    return CFStringGetSmallestEncoding(STRING(self));
}
- (CFStringRef)_createSubstringWithRange:(NSRange)range {
    return CFStringCreateWithSubstring(NULL, STRING(self), RANGE(range));
}
- (const unichar *)_fastCharacterContents {
    return CFStringGetCharactersPtr(STRING(self));
}
- (const char *)_fastCStringContents:(BOOL)terminated {
    return CFStringGetCStringPtr(STRING(self), CFStringGetFastestEncoding(STRING(self)));
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    CHANGE;
    WITHIN(range);
    CHECK(string, "there is no string to put in");
    CFStringReplace(CHANGING(self), RANGE(range), STRING(string));
}
- (void)appendCharacters:(const unichar *)characters length:(NSUInteger)length {
    CHANGE;
    CFStringAppendCharacters(CHANGING(self), characters, (CFIndex)length);
}
- (NSUInteger)replaceOccurrencesOfString:(NSString *)target
                              withString:(NSString *)replacement
                                 options:(NSStringCompareOptions)options
                                   range:(NSRange)range {
    CHANGE;
    WITHIN(range);
    if (options & 1024)
        return (NSUInteger)_CFReplaceMatches(self, STRING(target), options, RANGE(range), STRING(replacement));
    return (NSUInteger)CFStringFindAndReplace(CHANGING(self), STRING(target), STRING(replacement), RANGE(range),
                                              flags(options));
}
- (void)_cfCapitalize:(const void *)locale {
    CHANGE;
    CFStringCapitalize(CHANGING(self), locale);
}
- (void)_cfLowercase:(const void *)locale {
    CHANGE;
    CFStringLowercase(CHANGING(self), locale);
}
- (void)_cfUppercase:(const void *)locale {
    CHANGE;
    CFStringUppercase(CHANGING(self), locale);
}
- (void)_cfNormalize:(CFStringNormalizationForm)form {
    CHANGE;
    CFStringNormalize(CHANGING(self), form);
}
- (void)_cfPad:(CFStringRef)string length:(uint32_t)length padIndex:(uint32_t)index {
    CHANGE;
    CFStringPad(CHANGING(self), string, length, index);
}
- (void)_cfTrim:(CFStringRef)string {
    CHANGE;
    CFStringTrim(CHANGING(self), string);
}
- (void)_cfTrimWS {
    CHANGE;
    CFStringTrimWhitespace(CHANGING(self));
}
@end

// The strings that the compiler makes. They are never made nor thrown away while a program runs.
@interface __NSCFConstantString : __NSCFString
@end
@implementation __NSCFConstantString
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
NOT_COUNTED
@end
