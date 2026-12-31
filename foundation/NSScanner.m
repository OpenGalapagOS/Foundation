// SPDX-License-Identifier: Apache-2.0
// A text read from its start to its end, a number or a word at a time.
#import "common.h"
#include <math.h>
#include <xlocale.h>

@interface __NSConcreteScanner : NSScanner {
    NSString *_string;
    NSUInteger _at;
    NSCharacterSet *_skipped;
    BOOL _isExact;
    id _locale;
}
@end
@implementation __NSConcreteScanner
- (instancetype)initWithString:(NSString *)string {
    CHECK(string, "there is no string");
    if ((self = [super initWithString:string])) {
        _string = [string copy];
        _skipped = [[NSCharacterSet whitespaceAndNewlineCharacterSet] copy];
    }
    return self;
}
- (void)dealloc {
    [_string release];
    [_skipped release];
    [_locale release];
    [super dealloc];
}
- (NSString *)string {
    return _string;
}
- (NSUInteger)scanLocation {
    return _at;
}
- (void)setScanLocation:(NSUInteger)at {
    if (at > [_string length]) [NSException raise:NSRangeException format:@"%@", @"Index out of bounds"];
    _at = at;
}
- (NSCharacterSet *)charactersToBeSkipped {
    return _skipped;
}
- (void)setCharactersToBeSkipped:(NSCharacterSet *)set {
    [_skipped autorelease];
    _skipped = [set copy];
}
- (BOOL)caseSensitive {
    return _isExact;
}
- (void)setCaseSensitive:(BOOL)exact {
    _isExact = exact;
}
- (id)locale {
    return _locale;
}
- (void)setLocale:(id)locale {
    [_locale autorelease];
    _locale = [locale retain];
}
@end

@implementation NSScanner
+ (id)allocWithZone:(NSZone *)zone {
    return class_createInstance(self == [NSScanner class] ? [__NSConcreteScanner class] : self, 0);
}
- (instancetype)init {
    return [self initWithString:@""];
}
- (instancetype)initWithString:(NSString *)string {
    return [super init];
}
- (id)copyWithZone:(NSZone *)zone {
    NSScanner *copy = [[[self class] alloc] initWithString:[self string]];
    [copy setCharactersToBeSkipped:[self charactersToBeSkipped]];
    [copy setCaseSensitive:[self caseSensitive]];
    [copy setLocale:[self locale]];
    [copy setScanLocation:[self scanLocation]];
    return copy;
}
- (NSString *)string {
    ABSTRACT;
}
- (NSUInteger)scanLocation {
    ABSTRACT;
}
- (void)setScanLocation:(NSUInteger)at {
    ABSTRACT;
}
- (NSCharacterSet *)charactersToBeSkipped {
    return nil;
}
- (void)setCharactersToBeSkipped:(NSCharacterSet *)set {
}
- (BOOL)caseSensitive {
    return NO;
}
- (void)setCaseSensitive:(BOOL)exact {
}
- (id)locale {
    return nil;
}
- (void)setLocale:(id)locale {
}
@end

@implementation NSScanner (NSExtendedScanner)
+ (instancetype)scannerWithString:(NSString *)string {
    return [[[self alloc] initWithString:string] autorelease];
}
+ (id)localizedScannerWithString:(NSString *)string {
    NSScanner *scanner = [self scannerWithString:string];
    [scanner setLocale:[NSLocale currentLocale]];
    return scanner;
}

// The place after the characters of the set, from a place on. The other way round: the place of the next one.
static NSUInteger beyond(NSString *string, NSUInteger at, NSCharacterSet *set, BOOL inside) {
    NSRange left = NSMakeRange(at, [string length] - at);
    NSRange found = [string rangeOfCharacterFromSet:inside ? [set invertedSet] : set options:0 range:left];
    return found.location == NSNotFound ? NSMaxRange(left) : found.location;
}
- (NSUInteger)_start {
    NSUInteger at = [self scanLocation];
    NSCharacterSet *skipped = [self charactersToBeSkipped];
    return skipped ? beyond([self string], at, skipped, YES) : at;
}
- (BOOL)isAtEnd {
    return [self _start] == [[self string] length];
}
- (BOOL)_take:(NSRange)range into:(NSString **)result {
    if (!range.length) return NO;
    if (result) *result = [[self string] substringWithRange:range];
    [self setScanLocation:NSMaxRange(range)];
    return YES;
}
- (BOOL)scanString:(NSString *)wanted intoString:(NSString **)result {
    NSString *string = [self string];
    NSUInteger at = [self _start];
    NSStringCompareOptions options = NSAnchoredSearch | ([self caseSensitive] ? 0 : NSCaseInsensitiveSearch);
    NSRange found = [string rangeOfString:wanted options:options range:NSMakeRange(at, [string length] - at)];
    return found.location != NSNotFound && [self _take:found into:result];
}
- (BOOL)scanUpToString:(NSString *)wanted intoString:(NSString **)result {
    NSString *string = [self string];
    NSUInteger at = [self _start], end = [string length];
    NSStringCompareOptions options = [self caseSensitive] ? 0 : NSCaseInsensitiveSearch;
    NSRange found = [string rangeOfString:wanted options:options range:NSMakeRange(at, end - at)];
    if (found.location != NSNotFound) end = found.location;
    return [self _take:NSMakeRange(at, end - at) into:result];
}
- (BOOL)scanCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)result {
    NSUInteger at = [self _start];
    return [self _take:NSMakeRange(at, beyond([self string], at, set, YES) - at) into:result];
}
- (BOOL)scanUpToCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)result {
    NSUInteger at = [self _start];
    return [self _take:NSMakeRange(at, beyond([self string], at, set, NO) - at) into:result];
}

#pragma mark Numbers

// The value of a digit, or -1.
static int digit(unichar character, unsigned base) {
    if (character >= '0' && character <= '9') return character - '0';
    unichar letter = character | 0x20;
    return base == 16 && letter >= 'a' && letter <= 'f' ? letter - 'a' + 10 : -1;
}
static unichar character(NSString *string, NSUInteger at) {
    return at < [string length] ? [string characterAtIndex:at] : 0;
}
// A whole number. One that is too large is the largest there is, and all its digits are read.
- (BOOL)_scan:(unsigned long long *)result base:(unsigned)base most:(unsigned long long)most negative:(BOOL *)negative {
    NSString *string = [self string];
    NSUInteger at = [self _start];
    BOOL less = NO;
    if (negative || base == 10) {
        unichar sign = character(string, at);
        if (sign == '-' || sign == '+') at++;
        less = sign == '-';
    }
    if (base == 16 && character(string, at) == '0' && (character(string, at + 1) | 0x20) == 'x' &&
        digit(character(string, at + 2), 16) >= 0)
        at += 2;
    NSUInteger first = at;
    unsigned long long value = 0;
    BOOL is_over = NO;
    for (int next; (next = digit(character(string, at), base)) >= 0; at++)
        is_over = __builtin_mul_overflow(value, base, &value) || __builtin_add_overflow(value, next, &value) || is_over;
    if (at == first) return NO;
    // The least number is one further from 0 than the most.
    unsigned long long limit = most + (negative && less ? 1 : 0);
    *result = is_over || value > limit ? limit : value;
    if (negative)
        *negative = less;
    else if (less)
        *result = is_over || value > limit ? limit : -value;
    [self setScanLocation:at];
    return YES;
}
- (BOOL)scanLongLong:(long long *)result {
    unsigned long long value;
    BOOL negative;
    if (![self _scan:&value base:10 most:LLONG_MAX negative:&negative]) return NO;
    if (result) *result = (long long)(negative ? -value : value);
    return YES;
}
- (BOOL)scanInteger:(NSInteger *)result {
    long long value;
    if (![self scanLongLong:&value]) return NO;
    if (result) *result = value;
    return YES;
}
- (BOOL)scanInt:(int *)result {
    long long value;
    if (![self scanLongLong:&value]) return NO;
    if (result) *result = value > INT_MAX ? INT_MAX : value < INT_MIN ? INT_MIN : (int)value;
    return YES;
}
- (BOOL)scanUnsignedLongLong:(unsigned long long *)result {
    unsigned long long value;
    if (![self _scan:&value base:10 most:ULLONG_MAX negative:NULL]) return NO;
    if (result) *result = value;
    return YES;
}
- (BOOL)scanHexLongLong:(unsigned long long *)result {
    unsigned long long value;
    if (![self _scan:&value base:16 most:ULLONG_MAX negative:NULL]) return NO;
    if (result) *result = value;
    return YES;
}
- (BOOL)scanHexInt:(unsigned *)result {
    unsigned long long value;
    if (![self scanHexLongLong:&value]) return NO;
    if (result) *result = value > UINT_MAX ? UINT_MAX : (unsigned)value;
    return YES;
}

// One with a fraction and an exponent, as the text that C reads.
- (BOOL)_scanDouble:(double *)result base:(unsigned)base {
    NSString *string = [self string], *point = @".";
    id locale = [self locale];
    if (locale) point = [locale objectForKey:NSLocaleDecimalSeparator];
    unichar separator = [point length] ? [point characterAtIndex:0] : '.';
    NSUInteger at = [self _start], digits = 0;
    NSMutableData *text = [NSMutableData data];
#define ADD(what) [text appendBytes:&(char){(char)(what)} length:1]
#define DIGITS(base) \
    for (int next; (next = digit(character(string, at), base)) >= 0; at++, digits++) ADD("0123456789abcdef"[next])
    unichar sign = character(string, at);
    if (sign == '-' || sign == '+') {
        ADD(sign);
        at++;
    }
    if (base == 16) {
        if (character(string, at) != '0' || (character(string, at + 1) | 0x20) != 'x') return NO;
        at += 2;
        [text appendBytes:"0x" length:2];
    }
    DIGITS(base);
    if (character(string, at) == separator) {
        // The separator alone is no number, and after digits it may end a sentence and is still read.
        at++;
        ADD('.');
        DIGITS(base);
    }
    if (!digits) return NO;
    if ((character(string, at) | 0x20) == (base == 16 ? 'p' : 'e')) {
        NSUInteger exponent = at + 1;
        unichar its = character(string, exponent);
        if (its == '-' || its == '+') exponent++;
        if (digit(character(string, exponent), 10) >= 0) {
            ADD(base == 16 ? 'p' : 'e');
            if (its == '-') ADD('-');
            at = exponent;
            DIGITS(10);
        }
    }
    ADD(0);
#undef DIGITS
#undef ADD
    *result = strtod_l([text bytes], NULL, NULL);
    [self setScanLocation:at];
    return YES;
}
- (BOOL)scanDouble:(double *)result {
    double value;
    if (![self _scanDouble:&value base:10]) return NO;
    if (result) *result = value;
    return YES;
}
- (BOOL)scanFloat:(float *)result {
    double value;
    if (![self _scanDouble:&value base:10]) return NO;
    if (result) *result = (float)value;
    return YES;
}
- (BOOL)scanHexDouble:(double *)result {
    double value;
    if (![self _scanDouble:&value base:16]) return NO;
    if (result) *result = value;
    return YES;
}
- (BOOL)scanHexFloat:(float *)result {
    double value;
    if (![self _scanDouble:&value base:16]) return NO;
    if (result) *result = (float)value;
    return YES;
}
@end
