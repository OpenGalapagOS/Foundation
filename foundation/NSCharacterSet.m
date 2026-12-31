// SPDX-License-Identifier: Apache-2.0
// The messages of sets of characters that CoreFoundation does not send. CoreFoundation has the classes.
#import "common.h"

// clang-format off
#define KNOWN_SETS \
    ONE(controlCharacterSet, kCFCharacterSetControl) \
    ONE(whitespaceCharacterSet, kCFCharacterSetWhitespace) \
    ONE(whitespaceAndNewlineCharacterSet, kCFCharacterSetWhitespaceAndNewline) \
    ONE(decimalDigitCharacterSet, kCFCharacterSetDecimalDigit) \
    ONE(letterCharacterSet, kCFCharacterSetLetter) \
    ONE(lowercaseLetterCharacterSet, kCFCharacterSetLowercaseLetter) \
    ONE(uppercaseLetterCharacterSet, kCFCharacterSetUppercaseLetter) \
    ONE(nonBaseCharacterSet, kCFCharacterSetNonBase) \
    ONE(alphanumericCharacterSet, kCFCharacterSetAlphaNumeric) \
    ONE(decomposableCharacterSet, kCFCharacterSetDecomposable) \
    ONE(illegalCharacterSet, kCFCharacterSetIllegal) \
    ONE(punctuationCharacterSet, kCFCharacterSetPunctuation) \
    ONE(capitalizedLetterCharacterSet, kCFCharacterSetCapitalizedLetter) \
    ONE(symbolCharacterSet, kCFCharacterSetSymbol) \
    ONE(newlineCharacterSet, kCFCharacterSetNewline)
// clang-format on

@implementation NSCharacterSet (NSExtendedCharacterSet)
#define ONE(name, which) \
    +(id)name { \
        return (id)CFCharacterSetGetPredefined(which); \
    }
KNOWN_SETS
#undef ONE
+ (id)characterSetWithRange:(NSRange)range {
    return [(id)CFCharacterSetCreateWithCharactersInRange(NULL, CF_RANGE(range)) autorelease];
}
+ (id)characterSetWithCharactersInString:(NSString *)string {
    CHECK(string, "there is no string");
    return [(id)CFCharacterSetCreateWithCharactersInString(NULL, (CFStringRef)string) autorelease];
}
+ (id)characterSetWithBitmapRepresentation:(NSData *)data {
    CHECK(data, "there is no data");
    return [(id)CFCharacterSetCreateWithBitmapRepresentation(NULL, (CFDataRef)data) autorelease];
}
- (BOOL)isSupersetOfSet:(NSCharacterSet *)set {
    return set && CFCharacterSetIsSupersetOfSet((CFCharacterSetRef)self, (CFCharacterSetRef)set);
}
@end

@implementation NSMutableCharacterSet (NSExtendedCharacterSet)
#define ONE(name, which) \
    +(id)name { \
        return [[[NSCharacterSet name] mutableCopy] autorelease]; \
    }
KNOWN_SETS
+ (id)characterSetWithRange:(NSRange)range {
    return [[[NSCharacterSet characterSetWithRange:range] mutableCopy] autorelease];
}
+ (id)characterSetWithCharactersInString:(NSString *)string {
    return [[[NSCharacterSet characterSetWithCharactersInString:string] mutableCopy] autorelease];
}
+ (id)characterSetWithBitmapRepresentation:(NSData *)data {
    return [[[NSCharacterSet characterSetWithBitmapRepresentation:data] mutableCopy] autorelease];
}
@end

@interface __NSPlaceholderCharacterSet : NSMutableCharacterSet {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderCharacterSet
PLACEHOLDER
- (instancetype)init {
    CFMutableCharacterSetRef empty = CFCharacterSetCreateMutable(NULL);
    if (changing) return (id)empty;
    CFCharacterSetRef set = CFCharacterSetCreateCopy(NULL, empty);
    CFRelease(empty);
    return (id)set;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSData *bits = [coder decodeObjectOfClass:[NSData class] forKey:@"NSBitmapObject"];
    if (!bits) return nil;
    return
        [[(changing ? [NSMutableCharacterSet class] : [NSCharacterSet class]) characterSetWithBitmapRepresentation:bits]
            retain];
}
@end
@implementation NSCharacterSet (NSPlaceholder)
PLACEHOLDERS(NSCharacterSet, NSMutableCharacterSet, __NSPlaceholderCharacterSet)
@end
