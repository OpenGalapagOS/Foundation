// SPDX-License-Identifier: Apache-2.0
// The messages of strings that CoreFoundation does not send. CoreFoundation has the classes and does the work.
#import "common.h"
#include <_foundation_unicode/ubrk.h>

#define STRING(object) ((CFStringRef)(object))
#define ENCODING(encoding) CFStringConvertNSStringEncodingToEncoding(encoding)

static CFStringCompareFlags flags(NSStringCompareOptions options) {
    // That it is a regular expression is seen to before.
    return (CFStringCompareFlags)((options & ~(NSUInteger)(NSLiteralSearch | NSRegularExpressionSearch)) |
                                  (options & NSLiteralSearch ? 0 : kCFCompareNonliteral));
}

static NSRange ranged(CFRange range) {
    return range.location == kCFNotFound ? NSMakeRange(NSNotFound, 0)
                                         : NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length);
}

// What `%@` stands for.
static CFStringRef described(void *object, const void *locale) {
    id value = (id)object;
    NSString *text = locale && [value respondsToSelector:@selector(descriptionWithLocale:)]
                         ? [value descriptionWithLocale:(id)locale]
                         : [value description];
    return (CFStringRef)[(text ? text : @"(null)")retain];
}

static NSString *formatted(NSString *format, id locale, va_list arguments) {
    return [(id)_CFStringCreateWithFormatAndArgumentsAux2(NULL, described, NULL, (CFDictionaryRef)locale,
                                                          STRING(format), arguments) autorelease];
}
// A changed copy.
#define COPIED(change) \
    CFMutableStringRef copy = CFStringCreateMutableCopy(NULL, 0, STRING(self)); \
    change; \
    return [(id)copy autorelease]

static CFLocaleRef current(void) { return (CFLocaleRef)[(id)CFLocaleCopyCurrent() autorelease]; }

NSExceptionName const NSCharacterConversionException = @"NSCharacterConversionException";
NSExceptionName const NSParseErrorException = @"NSParseErrorException";

@implementation NSString (NSStringExtensionMethods)
#pragma mark Comparing and finding

- (NSComparisonResult)compare:(NSString *)string options:(NSStringCompareOptions)mask {
    return [self compare:string options:mask range:NSMakeRange(0, [self length]) locale:nil];
}
- (NSComparisonResult)compare:(NSString *)string options:(NSStringCompareOptions)mask range:(NSRange)range {
    return [self compare:string options:mask range:range locale:nil];
}
- (NSComparisonResult)compare:(NSString *)string
                      options:(NSStringCompareOptions)mask
                        range:(NSRange)range
                       locale:(id)locale {
    CHECK(string, "there is no string to compare with");
    CHECK_RANGE(range, [self length]);
    return (NSComparisonResult)CFStringCompareWithOptionsAndLocale(STRING(self), STRING(string), CF_RANGE(range),
                                                                   flags(mask) | (locale ? kCFCompareLocalized : 0),
                                                                   (CFLocaleRef)locale);
}
- (NSComparisonResult)caseInsensitiveCompare:(NSString *)string {
    return [self compare:string options:NSCaseInsensitiveSearch];
}
- (NSComparisonResult)localizedCompare:(NSString *)string {
    return [self compare:string options:0 range:NSMakeRange(0, [self length]) locale:(id)current()];
}
- (NSComparisonResult)localizedCaseInsensitiveCompare:(NSString *)string {
    return [self compare:string
                 options:NSCaseInsensitiveSearch
                   range:NSMakeRange(0, [self length])
                  locale:(id)current()];
}
- (NSComparisonResult)localizedStandardCompare:(NSString *)string {
    return [self compare:string
                 options:NSCaseInsensitiveSearch | NSNumericSearch | NSWidthInsensitiveSearch | NSForcedOrderingSearch
                   range:NSMakeRange(0, [self length])
                  locale:(id)current()];
}
- (NSString *)commonPrefixWithString:(NSString *)string options:(NSStringCompareOptions)mask {
    NSUInteger mine = 0, its = 0, length = [self length], other = [string length];
    while (mine < length && its < other) {
        NSRange one = [self rangeOfComposedCharacterSequenceAtIndex:mine];
        NSRange two = [string rangeOfComposedCharacterSequenceAtIndex:its];
        if ([[self substringWithRange:one] compare:[string substringWithRange:two] options:mask]) break;
        mine = NSMaxRange(one);
        its = NSMaxRange(two);
    }
    return [self substringToIndex:mine];
}

- (BOOL)containsString:(NSString *)string {
    return [self rangeOfString:string].length != 0;
}
- (BOOL)localizedCaseInsensitiveContainsString:(NSString *)string {
    return [self rangeOfString:string
                       options:NSCaseInsensitiveSearch
                         range:NSMakeRange(0, [self length])
                        locale:(NSLocale *)current()]
               .length != 0;
}
- (BOOL)localizedStandardContainsString:(NSString *)string {
    return [self localizedStandardRangeOfString:string].length != 0;
}
- (NSRange)localizedStandardRangeOfString:(NSString *)string {
    return [self rangeOfString:string
                       options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch
                         range:NSMakeRange(0, [self length])
                        locale:(NSLocale *)current()];
}
- (NSRange)rangeOfString:(NSString *)string options:(NSStringCompareOptions)mask {
    return [self rangeOfString:string options:mask range:NSMakeRange(0, [self length]) locale:nil];
}
- (NSRange)rangeOfString:(NSString *)string options:(NSStringCompareOptions)mask range:(NSRange)range {
    return [self rangeOfString:string options:mask range:range locale:nil];
}
- (NSRange)rangeOfString:(NSString *)string
                 options:(NSStringCompareOptions)mask
                   range:(NSRange)range
                  locale:(NSLocale *)locale {
    CFRange found;
    CHECK(string, "there is no string to look for");
    CHECK_RANGE(range, [self length]);
    if (mask & NSRegularExpressionSearch) {
        NSRegularExpressionOptions how = mask & NSCaseInsensitiveSearch ? NSRegularExpressionCaseInsensitive : 0;
        NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:string
                                                                                    options:how
                                                                                      error:NULL];
        NSMatchingOptions anchored = mask & NSAnchoredSearch ? NSMatchingAnchored : 0;
        return expression ? [expression rangeOfFirstMatchInString:self options:anchored range:range]
                          : NSMakeRange(NSNotFound, 0);
    }
    if (!CFStringFindWithOptionsAndLocale(STRING(self), STRING(string), CF_RANGE(range),
                                          flags(mask) | (locale ? kCFCompareLocalized : 0), (CFLocaleRef)locale,
                                          &found))
        return NSMakeRange(NSNotFound, 0);
    return ranged(found);
}
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set {
    return [self rangeOfCharacterFromSet:set options:0 range:NSMakeRange(0, [self length])];
}
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set options:(NSStringCompareOptions)mask {
    return [self rangeOfCharacterFromSet:set options:mask range:NSMakeRange(0, [self length])];
}
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set options:(NSStringCompareOptions)mask range:(NSRange)range {
    CFRange found;
    CHECK(set, "there is no set of characters");
    CHECK_RANGE(range, [self length]);
    if (!CFStringFindCharacterFromSet(STRING(self), (CFCharacterSetRef)set, CF_RANGE(range), flags(mask), &found))
        return NSMakeRange(NSNotFound, 0);
    return ranged(found);
}
- (NSRange)rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, [self length]);
    return ranged(CFStringGetRangeOfComposedCharactersAtIndex(STRING(self), (CFIndex)index));
}
- (NSRange)rangeOfComposedCharacterSequencesForRange:(NSRange)range {
    NSUInteger length = [self length];
    CHECK_RANGE(range, length);
    if (range.location == length) return range;
    NSRange first = [self rangeOfComposedCharacterSequenceAtIndex:range.location];
    if (range.length <= 1) return range.length ? first : NSMakeRange(first.location, 0);
    return NSUnionRange(first, [self rangeOfComposedCharacterSequenceAtIndex:NSMaxRange(range) - 1]);
}

#pragma mark Numbers

- (float)floatValue {
    return (float)[self doubleValue];
}
- (NSInteger)integerValue {
    return (NSInteger)[self longLongValue];
}
- (long long)longLongValue {
    // Digits after white space, up to the first thing that is none, and no further than the type goes.
    NSUInteger index = 0, length = [self length];
    CFCharacterSetRef spaces = CFCharacterSetGetPredefined(kCFCharacterSetWhitespaceAndNewline);
    while (index < length && CFCharacterSetIsCharacterMember(spaces, [self characterAtIndex:index])) index++;
    unichar sign = index < length ? [self characterAtIndex:index] : 0;
    if (sign == '-' || sign == '+') index++;
    // Counted below zero, where there is room for one more.
    long long value = 0;
    for (; index < length; index++) {
        unichar digit = [self characterAtIndex:index];
        if (digit < '0' || digit > '9') break;
        if (__builtin_mul_overflow(value, 10, &value) || __builtin_sub_overflow(value, digit - '0', &value))
            return sign == '-' ? LLONG_MIN : LLONG_MAX;
    }
    if (sign == '-') return value;
    return value == LLONG_MIN ? LLONG_MAX : -value;
}
- (BOOL)boolValue {
    NSUInteger index = 0, length = [self length];
    CFCharacterSetRef spaces = CFCharacterSetGetPredefined(kCFCharacterSetWhitespaceAndNewline);
    while (index < length && CFCharacterSetIsCharacterMember(spaces, [self characterAtIndex:index])) index++;
    if (index < length && ([self characterAtIndex:index] == '-' || [self characterAtIndex:index] == '+')) index++;
    while (index < length && [self characterAtIndex:index] == '0') index++;
    unichar first = index < length ? [self characterAtIndex:index] : 0;
    return first == 'Y' || first == 'y' || first == 'T' || first == 't' || (first >= '1' && first <= '9');
}

#pragma mark Other forms

- (NSString *)capitalizedString {
    return [self capitalizedStringWithLocale:nil];
}
- (NSString *)localizedUppercaseString {
    return [self uppercaseStringWithLocale:(NSLocale *)current()];
}
- (NSString *)localizedLowercaseString {
    return [self lowercaseStringWithLocale:(NSLocale *)current()];
}
- (NSString *)localizedCapitalizedString {
    return [self capitalizedStringWithLocale:(NSLocale *)current()];
}
- (NSString *)uppercaseStringWithLocale:(NSLocale *)locale {
    COPIED(CFStringUppercase(copy, (CFLocaleRef)locale));
}
- (NSString *)lowercaseStringWithLocale:(NSLocale *)locale {
    COPIED(CFStringLowercase(copy, (CFLocaleRef)locale));
}
- (NSString *)capitalizedStringWithLocale:(NSLocale *)locale {
    COPIED(CFStringCapitalize(copy, (CFLocaleRef)locale));
}
- (NSString *)decomposedStringWithCanonicalMapping {
    COPIED(CFStringNormalize(copy, kCFStringNormalizationFormD));
}
- (NSString *)precomposedStringWithCanonicalMapping {
    COPIED(CFStringNormalize(copy, kCFStringNormalizationFormC));
}
- (NSString *)decomposedStringWithCompatibilityMapping {
    COPIED(CFStringNormalize(copy, kCFStringNormalizationFormKD));
}
- (NSString *)precomposedStringWithCompatibilityMapping {
    COPIED(CFStringNormalize(copy, kCFStringNormalizationFormKC));
}
- (NSString *)stringByFoldingWithOptions:(NSStringCompareOptions)options locale:(NSLocale *)locale {
    COPIED(CFStringFold(copy, options, (CFLocaleRef)locale));
}
- (NSString *)stringByApplyingTransform:(NSStringTransform)transform reverse:(BOOL)reverse {
    NSMutableString *copy = [[self mutableCopy] autorelease];
    return [copy applyTransform:transform reverse:reverse range:NSMakeRange(0, [copy length]) updatedRange:NULL] ? copy
                                                                                                                 : nil;
}
- (NSString *)stringByAppendingFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    NSString *more = formatted(format, nil, arguments);
    va_end(arguments);
    return [self stringByAppendingString:more];
}
- (NSString *)stringByPaddingToLength:(NSUInteger)length withString:(NSString *)pad startingAtIndex:(NSUInteger)index {
    CHECK([pad length], "there is nothing to pad with");
    CHECK_INDEX(index, [pad length]);
    COPIED(CFStringPad(copy, STRING(pad), (CFIndex)length, (CFIndex)index));
}
- (NSString *)stringByTrimmingCharactersInSet:(NSCharacterSet *)set {
    NSUInteger start = 0, end = [self length];
    CHECK(set, "there is no set of characters");
    while (start < end) {
        NSRange one = [self rangeOfCharacterFromSet:set options:NSAnchoredSearch range:NSMakeRange(start, end - start)];
        if (one.location == NSNotFound) break;
        start = NSMaxRange(one);
    }
    while (end > start) {
        NSRange one = [self rangeOfCharacterFromSet:set
                                            options:NSAnchoredSearch | NSBackwardsSearch
                                              range:NSMakeRange(start, end - start)];
        if (one.location == NSNotFound) break;
        end = one.location;
    }
    return [self substringWithRange:NSMakeRange(start, end - start)];
}
- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)target
                                        withString:(NSString *)replacement
                                           options:(NSStringCompareOptions)options
                                             range:(NSRange)range {
    CHECK(target && replacement, "a string is missing");
    CHECK_RANGE(range, [self length]);
    if (options & NSRegularExpressionSearch) {
        NSMutableString *copy = [NSMutableString stringWithString:self];
        [copy replaceOccurrencesOfString:target withString:replacement options:options range:range];
        return copy;
    }
    COPIED(CFStringFindAndReplace(copy, STRING(target), STRING(replacement), CF_RANGE(range), flags(options)));
}
- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)target withString:(NSString *)replacement {
    return [self stringByReplacingOccurrencesOfString:target
                                           withString:replacement
                                              options:0
                                                range:NSMakeRange(0, [self length])];
}
- (NSString *)stringByReplacingCharactersInRange:(NSRange)range withString:(NSString *)replacement {
    CHECK(replacement, "there is no string to put in");
    CHECK_RANGE(range, [self length]);
    COPIED(CFStringReplace(copy, CF_RANGE(range), STRING(replacement)));
}

#pragma mark Parts

- (NSArray *)componentsSeparatedByString:(NSString *)separator {
    CHECK(separator, "there is no separator");
    NSMutableArray *parts = [NSMutableArray array];
    NSUInteger start = 0, length = [self length];
    for (NSRange found; (found = [self rangeOfString:separator
                                             options:NSLiteralSearch
                                               range:NSMakeRange(start, length - start)])
                            .length;) {
        [parts addObject:[self substringWithRange:NSMakeRange(start, found.location - start)]];
        start = NSMaxRange(found);
    }
    [parts addObject:[self substringFromIndex:start]];
    return parts;
}
- (NSArray *)componentsSeparatedByCharactersInSet:(NSCharacterSet *)separator {
    NSMutableArray *parts = [NSMutableArray array];
    NSUInteger start = 0, length = [self length];
    for (NSRange found; (found = [self rangeOfCharacterFromSet:separator
                                                       options:NSLiteralSearch
                                                         range:NSMakeRange(start, length - start)])
                            .length;) {
        [parts addObject:[self substringWithRange:NSMakeRange(start, found.location - start)]];
        start = NSMaxRange(found);
    }
    [parts addObject:[self substringFromIndex:start]];
    return parts;
}
- (NSRange)lineRangeForRange:(NSRange)range {
    NSUInteger start, end;
    CHECK_RANGE(range, [self length]);
    [self getLineStart:&start end:&end contentsEnd:NULL forRange:range];
    return NSMakeRange(start, end - start);
}
- (NSRange)paragraphRangeForRange:(NSRange)range {
    NSUInteger start, end;
    CHECK_RANGE(range, [self length]);
    [self getParagraphStart:&start end:&end contentsEnd:NULL forRange:range];
    return NSMakeRange(start, end - start);
}
- (void)enumerateLinesUsingBlock:(void (^)(NSString *line, BOOL *stop))block {
    [self enumerateSubstringsInRange:NSMakeRange(0, [self length])
                             options:NSStringEnumerationByLines
                          usingBlock:^(NSString *line, NSRange range, NSRange enclosing, BOOL *stop) {
                              block(line, stop);
                          }];
}
- (void)enumerateSubstringsInRange:(NSRange)range
                           options:(NSStringEnumerationOptions)options
                        usingBlock:(void (^)(NSString *, NSRange, NSRange, BOOL *))block {
    CHECK(block, "there is no block");
    CHECK_RANGE(range, [self length]);
    // First where the parts are, and then the calls: the order may be from the end.
    NSMutableData *found = [NSMutableData data];
    NSUInteger end = NSMaxRange(range), kind = options & 0xFF;
    if (kind == NSStringEnumerationByWords || kind == NSStringEnumerationBySentences) {
        NSString *name = options & NSStringEnumerationLocalized ? (NSString *)CFLocaleGetIdentifier(current()) : @"";
        NSMutableData *text = [NSMutableData dataWithLength:range.length * sizeof(unichar)];
        UErrorCode wrong = U_ZERO_ERROR;
        [self getCharacters:[text mutableBytes] range:range];
        UBreakIterator *breaks = ubrk_open(kind == NSStringEnumerationByWords ? UBRK_WORD : UBRK_SENTENCE,
                                           [name UTF8String], [text bytes], (int32_t)range.length, &wrong);
        CHECK(U_SUCCESS(wrong), "the text can not be divided");
        for (int32_t start = 0, next; (next = ubrk_next(breaks)) != UBRK_DONE; start = next) {
            // White space and the like between two words is a part of its own, and no word.
            if (kind == NSStringEnumerationByWords && ubrk_getRuleStatus(breaks) < UBRK_WORD_NONE_LIMIT) continue;
            NSRange both[2];
            both[0] = both[1] = NSMakeRange(range.location + (NSUInteger)start, (NSUInteger)(next - start));
            [found appendBytes:both length:sizeof(both)];
        }
        ubrk_close(breaks);
        // What is around a word belongs to it: up to the next one, and before the first.
        NSRange(*parts)[2] = [found mutableBytes];
        NSUInteger count = [found length] / sizeof(*parts);
        for (NSUInteger index = 0; index < count; index++) {
            NSUInteger start = index ? parts[index][0].location : range.location;
            parts[index][1] = NSMakeRange(start, (index + 1 < count ? parts[index + 1][0].location : end) - start);
        }
    } else {
        for (NSUInteger place = range.location; place < end;) {
            NSUInteger start = place, next = place, contents = place;
            if (kind == NSStringEnumerationByLines)
                [self getLineStart:NULL end:&next contentsEnd:&contents forRange:NSMakeRange(place, 0)];
            else if (kind == NSStringEnumerationByParagraphs)
                [self getParagraphStart:NULL end:&next contentsEnd:&contents forRange:NSMakeRange(place, 0)];
            else
                next = contents = NSMaxRange([self rangeOfComposedCharacterSequenceAtIndex:place]);
            next = MIN(next, end);
            contents = MIN(contents, end);
            NSRange both[2] = {NSMakeRange(start, contents - start), NSMakeRange(start, next - start)};
            [found appendBytes:both length:sizeof(both)];
            place = next;
        }
    }
    NSRange(*parts)[2] = [found mutableBytes];
    NSUInteger count = [found length] / sizeof(*parts);
    BOOL stop = NO;
    for (NSUInteger index = 0; index < count && !stop; index++) {
        NSRange *part = parts[options & NSStringEnumerationReverse ? count - 1 - index : index];
        @autoreleasepool {
            block(options & NSStringEnumerationSubstringNotRequired ? nil : [self substringWithRange:part[0]], part[0],
                  part[1], &stop);
        }
    }
}

#pragma mark Bytes

- (NSStringEncoding)fastestEncoding {
    return CFStringConvertEncodingToNSStringEncoding(CFStringGetFastestEncoding(STRING(self)));
}
- (NSStringEncoding)smallestEncoding {
    return CFStringConvertEncodingToNSStringEncoding(CFStringGetSmallestEncoding(STRING(self)));
}
- (NSData *)dataUsingEncoding:(NSStringEncoding)encoding {
    return [self dataUsingEncoding:encoding allowLossyConversion:NO];
}
- (NSData *)dataUsingEncoding:(NSStringEncoding)encoding allowLossyConversion:(BOOL)lossy {
    return
        [(id)CFStringCreateExternalRepresentation(NULL, STRING(self), ENCODING(encoding), lossy ? '?' : 0) autorelease];
}
- (BOOL)canBeConvertedToEncoding:(NSStringEncoding)encoding {
    CFRange all = CFRangeMake(0, (CFIndex)[self length]);
    return CFStringGetBytes(STRING(self), all, ENCODING(encoding), 0, false, NULL, 0, NULL) == all.length;
}
- (const char *)cStringUsingEncoding:(NSStringEncoding)encoding {
    NSUInteger length = [self length], used, size = [self maximumLengthOfBytesUsingEncoding:encoding];
    // An encoding whose units are of four bytes ends with four.
    NSMutableData *room = [NSMutableData dataWithLength:size + 4];
    NSRange rest;
    [self getBytes:[room mutableBytes]
             maxLength:size
            usedLength:&used
              encoding:encoding
               options:0
                 range:NSMakeRange(0, length)
        remainingRange:&rest];
    return rest.length ? NULL : [room bytes];
}
- (BOOL)getCString:(char *)buffer maxLength:(NSUInteger)size encoding:(NSStringEncoding)encoding {
    return size && CFStringGetCString(STRING(self), buffer, (CFIndex)size, ENCODING(encoding));
}
- (BOOL)getBytes:(void *)buffer
         maxLength:(NSUInteger)size
        usedLength:(NSUInteger *)used
          encoding:(NSStringEncoding)encoding
           options:(NSStringEncodingConversionOptions)options
             range:(NSRange)range
    remainingRange:(NSRangePointer)rest {
    CFIndex length = 0;
    CHECK_RANGE(range, [self length]);
    CFIndex done = CFStringGetBytes(
        STRING(self), CF_RANGE(range), ENCODING(encoding), options & NSStringEncodingConversionAllowLossy ? '?' : 0,
        (options & NSStringEncodingConversionExternalRepresentation) != 0, buffer, (CFIndex)size, &length);
    if (used) *used = (NSUInteger)length;
    if (rest) *rest = NSMakeRange(range.location + (NSUInteger)done, range.length - (NSUInteger)done);
    return done > 0;
}
- (NSUInteger)maximumLengthOfBytesUsingEncoding:(NSStringEncoding)encoding {
    CFIndex size = CFStringGetMaximumSizeForEncoding((CFIndex)[self length], ENCODING(encoding));
    return size == kCFNotFound ? 0 : (NSUInteger)size;
}
- (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)encoding {
    CFRange all = CFRangeMake(0, (CFIndex)[self length]);
    CFIndex size = 0;
    return CFStringGetBytes(STRING(self), all, ENCODING(encoding), 0, false, NULL, 0, &size) == all.length
               ? (NSUInteger)size
               : 0;
}
+ (const NSStringEncoding *)availableStringEncodings {
    static NSStringEncoding *encodings;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const CFStringEncoding *known = CFStringGetListOfAvailableEncodings();
        NSUInteger count = 0;
        while (known[count] != kCFStringEncodingInvalidId) count++;
        encodings = calloc(count + 1, sizeof(*encodings));
        for (NSUInteger index = 0; index < count; index++)
            encodings[index] = CFStringConvertEncodingToNSStringEncoding(known[index]);
    });
    return encodings;
}
+ (NSString *)localizedNameOfStringEncoding:(NSStringEncoding)encoding {
    NSString *name = (NSString *)CFStringGetNameOfEncoding(ENCODING(encoding));
    return name ? name : @"";
}
+ (NSStringEncoding)defaultCStringEncoding {
    return CFStringConvertEncodingToNSStringEncoding(CFStringGetSystemEncoding());
}

#pragma mark Making

// Everything comes down to initWithString:, which a class of a program's own writes if it wants the others.
- (instancetype)initWithString:(NSString *)string {
    ABSTRACT;
}

- (instancetype)initWithCharacters:(const unichar *)characters length:(NSUInteger)length {
    return [self initWithString:[(id)CFStringCreateWithCharacters(NULL, characters, (CFIndex)length) autorelease]];
}
- (instancetype)initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)done {
    self = [self initWithCharacters:characters length:length];
    if (done) free(characters);
    return self;
}
- (instancetype)initWithCharactersNoCopy:(unichar *)characters
                                  length:(NSUInteger)length
                             deallocator:(void (^)(unichar *, NSUInteger))deallocator {
    self = [self initWithCharacters:characters length:length];
    if (deallocator) deallocator(characters, length);
    return self;
}
- (instancetype)initWithBytes:(const void *)bytes length:(NSUInteger)length encoding:(NSStringEncoding)encoding {
    CFStringRef made = CFStringCreateWithBytes(NULL, bytes, (CFIndex)length, ENCODING(encoding), true);
    if (made) return [self initWithString:[(id)made autorelease]];
    [self release];
    return nil;
}
- (instancetype)initWithBytesNoCopy:(void *)bytes
                             length:(NSUInteger)length
                           encoding:(NSStringEncoding)encoding
                       freeWhenDone:(BOOL)done {
    self = [self initWithBytes:bytes length:length encoding:encoding];
    if (self && done) free(bytes);
    return self;
}
- (instancetype)initWithBytesNoCopy:(void *)bytes
                             length:(NSUInteger)length
                           encoding:(NSStringEncoding)encoding
                        deallocator:(void (^)(void *, NSUInteger))deallocator {
    self = [self initWithBytes:bytes length:length encoding:encoding];
    if (self && deallocator) deallocator(bytes, length);
    return self;
}
- (instancetype)initWithData:(NSData *)data encoding:(NSStringEncoding)encoding {
    return [self initWithBytes:[data bytes] length:[data length] encoding:encoding];
}
- (instancetype)initWithCString:(const char *)text encoding:(NSStringEncoding)encoding {
    CHECK(text, "there is no text");
    CFStringRef made = CFStringCreateWithCString(NULL, text, ENCODING(encoding));
    if (made) return [self initWithString:[(id)made autorelease]];
    [self release];
    return nil;
}
- (instancetype)initWithUTF8String:(const char *)text {
    return [self initWithCString:text encoding:NSUTF8StringEncoding];
}
- (instancetype)initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)arguments {
    CHECK(format, "there is no format");
    return [self initWithString:formatted(format, locale, arguments)];
}
- (instancetype)initWithFormat:(NSString *)format arguments:(va_list)arguments {
    return [self initWithFormat:format locale:nil arguments:arguments];
}
- (instancetype)initWithFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    self = [self initWithFormat:format locale:nil arguments:arguments];
    va_end(arguments);
    return self;
}
- (instancetype)initWithFormat:(NSString *)format locale:(id)locale, ... {
    va_list arguments;
    va_start(arguments, locale);
    self = [self initWithFormat:format locale:locale arguments:arguments];
    va_end(arguments);
    return self;
}

+ (instancetype)string {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)stringWithString:(NSString *)string {
    return [[[self alloc] initWithString:string] autorelease];
}
+ (instancetype)stringWithCharacters:(const unichar *)characters length:(NSUInteger)length {
    return [[[self alloc] initWithCharacters:characters length:length] autorelease];
}
+ (instancetype)stringWithUTF8String:(const char *)text {
    return [[[self alloc] initWithUTF8String:text] autorelease];
}
+ (instancetype)stringWithCString:(const char *)text encoding:(NSStringEncoding)encoding {
    return [[[self alloc] initWithCString:text encoding:encoding] autorelease];
}
+ (instancetype)stringWithFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    id made = [[[self alloc] initWithFormat:format locale:nil arguments:arguments] autorelease];
    va_end(arguments);
    return made;
}
+ (instancetype)localizedStringWithFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    id made = [[[self alloc] initWithFormat:format locale:(id)current() arguments:arguments] autorelease];
    va_end(arguments);
    return made;
}
@end

#pragma mark Strings that change

// A transform's name, and CoreFoundation's or ICU's name for it.
#define TRANSFORMS(TRANSFORM) \
    TRANSFORM(LatinToKatakana, "Latin-Katakana") \
    TRANSFORM(LatinToHiragana, "Latin-Hiragana") \
    TRANSFORM(LatinToHangul, "Latin-Hangul") \
    TRANSFORM(LatinToArabic, "Latin-Arabic") TRANSFORM(LatinToHebrew, "Latin-Hebrew") \
        TRANSFORM(LatinToThai, "Latin-Thai") TRANSFORM(LatinToCyrillic, "Latin-Cyrillic") \
            TRANSFORM(LatinToGreek, "Latin-Greek") TRANSFORM(ToLatin, "Any-Latin") \
                TRANSFORM(MandarinToLatin, "Han-Latin") TRANSFORM(HiraganaToKatakana, "Hiragana-Katakana") \
                    TRANSFORM(FullwidthToHalfwidth, "Fullwidth-Halfwidth") TRANSFORM(ToXMLHex, "Any-Hex/XML") \
                        TRANSFORM(ToUnicodeName, "Any-Name") TRANSFORM(StripCombiningMarks, "NFD; [:Mn:]Remove; NFC") \
                            TRANSFORM(StripDiacritics, "NFD; [:Diacritic:]Remove; NFC")
#define NAMED(name, icu) NSStringTransform const NSStringTransform##name = @icu;
TRANSFORMS(NAMED)

@implementation NSMutableString (NSMutableStringExtensionMethods)
- (void)appendFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    [self appendString:formatted(format, nil, arguments)];
    va_end(arguments);
}
- (BOOL)applyTransform:(NSStringTransform)transform
               reverse:(BOOL)reverse
                 range:(NSRange)range
          updatedRange:(NSRangePointer)result {
    CHECK_RANGE(range, [self length]);
    CFMutableStringRef part = CFStringCreateMutableCopy(NULL, 0, STRING([self substringWithRange:range]));
    BOOL done = CFStringTransform(part, NULL, STRING(transform), reverse);
    if (done) {
        [self replaceCharactersInRange:range withString:(NSString *)part];
        if (result) *result = NSMakeRange(range.location, (NSUInteger)CFStringGetLength(part));
    }
    CFRelease(part);
    return done;
}
- (NSMutableString *)initWithCapacity:(NSUInteger)capacity {
    return [self init];
}
+ (NSMutableString *)stringWithCapacity:(NSUInteger)capacity {
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}
@end

@interface __NSPlaceholderString : NSMutableString {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderString
PLACEHOLDER
- (instancetype)init {
    return changing ? (id)CFStringCreateMutable(NULL, 0) : (id)CFSTR("");
}
- (instancetype)initWithString:(NSString *)string {
    CHECK(string, "there is no string");
    return changing ? (id)CFStringCreateMutableCopy(NULL, 0, STRING(string))
                    : (id)CFStringCreateCopy(NULL, STRING(string));
}
@end

@implementation NSString (NSPlaceholder)
PLACEHOLDERS(NSString, NSMutableString, __NSPlaceholderString)
@end
