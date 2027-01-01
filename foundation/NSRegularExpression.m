// SPDX-License-Identifier: Apache-2.0
// Regular expressions and what they match. ICU does the work, through CoreFoundation.
#import "coder.h"
#include <CoreFoundation/CFRegularExpression.h>

extern CFStringRef _CFMatchCreateReplacement(CFStringRef string, const CFRange *groups, CFIndex count,
                                             CFStringRef replacement);

#pragma mark Results

#define NAME(name) NSTextCheckingKey const NSTextChecking##name##Key = @ #name;
// clang-format off
NAME(Name) NAME(JobTitle) NAME(Organization) NAME(Street) NAME(City) NAME(State) NAME(ZIP) NAME(Country)
NAME(Phone) NAME(Airline) NAME(Flight)
    // clang-format on

    @interface __NSMadeResult : NSTextCheckingResult {
  @public
    NSTextCheckingType _type;
    NSRegularExpression *_expression;
    NSString *_replacement;
    id _found; // the date, the link, the number, or the parts of an address
    NSTimeZone *_zone;
    NSTimeInterval _duration;
    NSUInteger _count;
    NSRange _ranges[];
}
@end
static __NSMadeResult *make(NSTextCheckingType type, const NSRange *ranges, NSUInteger count) {
    __NSMadeResult *result = class_createInstance([__NSMadeResult class], count * sizeof(NSRange));
    result->_type = type;
    result->_count = count;
    memcpy(result->_ranges, ranges, count * sizeof(NSRange));
    return [result autorelease];
}
@implementation NSTextCheckingResult
- (NSTextCheckingType)resultType {
    ABSTRACT;
}
- (NSRange)range {
    ABSTRACT;
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    NSUInteger count = [self numberOfRanges];
    NSMutableData *ranges = [NSMutableData dataWithLength:count * 2 * sizeof(uint64_t)];
    uint64_t *numbers = [ranges mutableBytes];
    for (NSUInteger one = 0; one < count; one++) {
        NSRange range = [self rangeAtIndex:one];
        numbers[2 * one] = CFSwapInt64HostToLittle(range.location);
        numbers[2 * one + 1] = CFSwapInt64HostToLittle(range.length);
    }
    [coder encodeInt64:(int64_t)[self resultType] forKey:@"NSResultType"];
    [coder _encodeValue:ranges forKey:@"NSRanges"];
    [coder encodeObject:[self regularExpression] forKey:@"NSRegularExpression"];
    [coder encodeObject:[self replacementString] forKey:@"NSReplacementString"];
    [coder encodeObject:self.date ?: self.URL ?: self.phoneNumber ?: (id)self.components forKey:@"NSFound"];
    [coder encodeObject:self.timeZone forKey:@"NSTimeZone"];
    [coder encodeDouble:self.duration forKey:@"NSDuration"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    [self release];
    NSData *ranges = [coder _decodeValueOfClass:[NSData class] forKey:@"NSRanges"];
    NSUInteger count = [ranges length] / (2 * sizeof(uint64_t));
    if (!count) return nil;
    NSRange *made = malloc(count * sizeof(NSRange));
    for (NSUInteger one = 0; one < count; one++) {
        uint64_t numbers[2];
        [ranges getBytes:numbers range:NSMakeRange(one * sizeof(numbers), sizeof(numbers))];
        made[one] = NSMakeRange(CFSwapInt64LittleToHost(numbers[0]), CFSwapInt64LittleToHost(numbers[1]));
    }
    __NSMadeResult *result = [make((NSTextCheckingType)[coder decodeInt64ForKey:@"NSResultType"], made, count) retain];
    free(made);
    result->_expression = [[coder decodeObjectOfClass:[NSRegularExpression class]
                                               forKey:@"NSRegularExpression"] retain];
    result->_replacement = [[coder decodeObjectOfClass:[NSString class] forKey:@"NSReplacementString"] copy];
    NSSet *classes = [NSSet setWithObjects:[NSDate class], [NSURL class], [NSString class], [NSDictionary class], nil];
    result->_found = [[coder decodeObjectOfClasses:classes forKey:@"NSFound"] retain];
    result->_zone = [[coder decodeObjectOfClass:[NSTimeZone class] forKey:@"NSTimeZone"] retain];
    result->_duration = [coder decodeDoubleForKey:@"NSDuration"];
    return (id)result;
}
@end
@implementation NSTextCheckingResult (NSTextCheckingResultOptional)
- (NSString *)replacementString {
    return nil;
}
- (NSRegularExpression *)regularExpression {
    return nil;
}
#define NONE(type, name) \
    -(type)name { \
        return 0; \
    }
// clang-format off
NONE(NSDate *, date)
NONE(NSTimeZone *, timeZone)
NONE(NSTimeInterval, duration)
NONE(NSURL *, URL)
NONE(NSString *, phoneNumber)
NONE(NSDictionary *, components)
// clang-format on
- (NSDictionary *)addressComponents {
    return self.resultType == NSTextCheckingTypeAddress ? self.components : nil;
}
- (NSUInteger)numberOfRanges {
    return 1;
}
- (NSRange)rangeAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, 1);
    return [self range];
}
- (NSRange)rangeWithName:(NSString *)name {
    return NSMakeRange(NSNotFound, 0);
}
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)offset {
    ABSTRACT;
}
@end
@implementation NSTextCheckingResult (NSTextCheckingResultCreation)
+ (NSTextCheckingResult *)regularExpressionCheckingResultWithRanges:(NSRangePointer)ranges
                                                              count:(NSUInteger)count
                                                  regularExpression:(NSRegularExpression *)expression {
    CHECK(count, "there is no range");
    __NSMadeResult *result = make(NSTextCheckingTypeRegularExpression, ranges, count);
    result->_expression = [expression copy];
    return result;
}
+ (NSTextCheckingResult *)replacementCheckingResultWithRange:(NSRange)range replacementString:(NSString *)string {
    __NSMadeResult *result = make(NSTextCheckingTypeReplacement, &range, 1);
    result->_replacement = [string copy];
    return result;
}
+ (NSTextCheckingResult *)correctionCheckingResultWithRange:(NSRange)range replacementString:(NSString *)string {
    __NSMadeResult *result = make(NSTextCheckingTypeCorrection, &range, 1);
    result->_replacement = [string copy];
    return result;
}
+ (NSTextCheckingResult *)spellCheckingResultWithRange:(NSRange)range {
    return make(NSTextCheckingTypeSpelling, &range, 1);
}
static __NSMadeResult *found(NSTextCheckingType type, NSRange range, id what) {
    __NSMadeResult *result = make(type, &range, 1);
    result->_found = [what copy];
    return result;
}
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range date:(NSDate *)date {
    return found(NSTextCheckingTypeDate, range, date);
}
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range
                                                 date:(NSDate *)date
                                             timeZone:(NSTimeZone *)zone
                                             duration:(NSTimeInterval)duration {
    __NSMadeResult *result = found(NSTextCheckingTypeDate, range, date);
    result->_zone = [zone copy];
    result->_duration = duration;
    return result;
}
+ (NSTextCheckingResult *)linkCheckingResultWithRange:(NSRange)range URL:(NSURL *)url {
    return found(NSTextCheckingTypeLink, range, url);
}
+ (NSTextCheckingResult *)phoneNumberCheckingResultWithRange:(NSRange)range phoneNumber:(NSString *)number {
    return found(NSTextCheckingTypePhoneNumber, range, number);
}
+ (NSTextCheckingResult *)addressCheckingResultWithRange:(NSRange)range components:(NSDictionary *)components {
    return found(NSTextCheckingTypeAddress, range, components);
}
+ (NSTextCheckingResult *)transitInformationCheckingResultWithRange:(NSRange)range
                                                         components:(NSDictionary *)components {
    return found(NSTextCheckingTypeTransitInformation, range, components);
}
@end

@implementation __NSMadeResult
- (void)dealloc {
    [_expression release];
    [_replacement release];
    [_found release];
    [_zone release];
    [super dealloc];
}
- (NSTextCheckingType)resultType {
    return _type;
}
- (NSRange)range {
    return _ranges[0];
}
- (NSUInteger)numberOfRanges {
    return _count;
}
- (NSRange)rangeAtIndex:(NSUInteger)index {
    CHECK_INDEX(index, _count);
    return _ranges[index];
}
- (NSRegularExpression *)regularExpression {
    return _expression;
}
- (NSString *)replacementString {
    return _replacement;
}
- (NSDate *)date {
    return _type == NSTextCheckingTypeDate ? _found : nil;
}
- (NSTimeZone *)timeZone {
    return _zone;
}
- (NSTimeInterval)duration {
    return _duration;
}
- (NSURL *)URL {
    return _type == NSTextCheckingTypeLink ? _found : nil;
}
- (NSString *)phoneNumber {
    return _type == NSTextCheckingTypePhoneNumber ? _found : nil;
}
- (NSDictionary *)components {
    return _type & (NSTextCheckingTypeAddress | NSTextCheckingTypeTransitInformation) ? _found : nil;
}
- (NSRange)rangeWithName:(NSString *)name {
    CHECK(name, "there is no name");
    NSRange none = NSMakeRange(NSNotFound, 0);
    if (!_expression) return none;
    // An expression of the same pattern gives the number, as the one that found this is not given out.
    _CFRegularExpressionRef its =
        _CFRegularExpressionCreate(NULL, (CFStringRef)[_expression pattern], [_expression options], NULL);
    CFIndex group = its ? _CFRegularExpressionGetCaptureGroupNumberWithName(its, (CFStringRef)name) : kCFNotFound;
    if (its) CFRelease(its);
    return group > 0 && (NSUInteger)group < _count ? _ranges[group] : none;
}
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)offset {
    NSRange moved[_count];
    for (NSUInteger one = 0; one < _count; one++) {
        moved[one] = _ranges[one];
        if (moved[one].location == NSNotFound) continue;
        CHECK((NSInteger)moved[one].location + offset >= 0, "the range would be before the start");
        moved[one].location += (NSUInteger)offset;
    }
    __NSMadeResult *result = make(_type, moved, _count);
    result->_expression = [_expression retain];
    result->_replacement = [_replacement retain];
    result->_found = [_found retain];
    result->_zone = [_zone retain];
    result->_duration = _duration;
    return result;
}
- (NSUInteger)hash {
    return _ranges[0].location * 31 + _ranges[0].length;
}
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (![other isKindOfClass:[__NSMadeResult class]]) return NO;
    __NSMadeResult *its = other;
    return _type == its->_type && _count == its->_count && !memcmp(_ranges, its->_ranges, _count * sizeof(NSRange)) &&
           (_expression == its->_expression || [_expression isEqual:its->_expression]) &&
           (_replacement == its->_replacement || [_replacement isEqual:its->_replacement]) &&
           (_found == its->_found || [_found isEqual:its->_found]) && _duration == its->_duration;
}
- (NSString *)description {
    NSMutableString *text = [NSMutableString
        stringWithFormat:@"<%@: %p>{%lu, %lu}", [self class], self, _ranges[0].location, _ranges[0].length];
    if (_expression) [text appendFormat:@"{%@}", _expression];
    if (_found) [text appendFormat:@"{%@}", _found];
    return text;
}
@end

#pragma mark Expressions

#define ITS ((_CFRegularExpressionRef)_expression)

@implementation NSRegularExpression
+ (NSRegularExpression *)regularExpressionWithPattern:(NSString *)pattern
                                              options:(NSRegularExpressionOptions)options
                                                error:(NSError **)error {
    return [[[self alloc] initWithPattern:pattern options:options error:error] autorelease];
}
- (instancetype)init {
    return [self initWithPattern:@"" options:0 error:NULL];
}
- (instancetype)initWithPattern:(NSString *)pattern
                        options:(NSRegularExpressionOptions)options
                          error:(NSError **)error {
    CHECK(pattern, "there is no pattern");
    if (!(self = [super init])) return nil;
    CFErrorRef failed = NULL;
    _expression = _CFRegularExpressionCreate(NULL, (CFStringRef)pattern, options, &failed);
    [(id)failed autorelease];
    if (_expression) return self;
    if (error)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                     code:NSFormattingError
                                 userInfo:@{@"NSInvalidValue" : pattern}];
    [self release];
    return nil;
}
- (void)dealloc {
    if (_expression) CFRelease(ITS);
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSString *)pattern {
    return (NSString *)_CFRegularExpressionGetPattern(ITS);
}
- (NSRegularExpressionOptions)options {
    return _CFRegularExpressionGetOptions(ITS);
}
- (NSUInteger)numberOfCaptureGroups {
    return (NSUInteger)_CFRegularExpressionGetNumberOfCaptureGroups(ITS);
}
- (NSUInteger)hash {
    return [[self pattern] hash];
}
- (BOOL)isEqual:(id)other {
    return self == other || ([other isKindOfClass:[NSRegularExpression class]] && [self options] == [other options] &&
                             [[self pattern] isEqual:[other pattern]]);
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p> %@ %#lx", [self class], self, [self pattern], [self options]];
}
+ (NSString *)escapedPatternForString:(NSString *)string {
    return [(id)_CFRegularExpressionCreateEscapedPattern((CFStringRef)string) autorelease];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self pattern] forKey:@"NSPattern"];
    [coder encodeInteger:(NSInteger)[self options] forKey:@"NSOptions"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *pattern = [coder decodeObjectOfClass:[NSString class] forKey:@"NSPattern"];
    if (pattern)
        return [self initWithPattern:pattern
                             options:(NSRegularExpressionOptions)[coder decodeIntegerForKey:@"NSOptions"]
                               error:NULL];
    [self release];
    return nil;
}
@end

struct matching {
    NSRegularExpression *expression;
    void (^block)(NSTextCheckingResult *, NSMatchingFlags, BOOL *);
};
static void matched(void *context, CFRange *groups, CFIndex count, _CFRegularExpressionMatchingFlags flags,
                    Boolean *stop) {
    struct matching *its = context;
    BOOL stops = NO;
    @autoreleasepool {
        __NSMadeResult *result = nil;
        if (groups && count > 0) {
            // A CFRange that is not found is at -1.
            NSRange ranges[count];
            for (CFIndex one = 0; one < count; one++)
                ranges[one] = groups[one].location == kCFNotFound
                                  ? NSMakeRange(NSNotFound, 0)
                                  : NSMakeRange((NSUInteger)groups[one].location, (NSUInteger)groups[one].length);
            result = make(NSTextCheckingTypeRegularExpression, ranges, (NSUInteger)count);
            result->_expression = [its->expression retain];
        }
        its->block(result, flags, &stops);
    }
    if (stops) *stop = true;
}

@implementation NSRegularExpression (NSMatching)
- (void)enumerateMatchesInString:(NSString *)string
                         options:(NSMatchingOptions)options
                           range:(NSRange)range
                      usingBlock:(void (^)(NSTextCheckingResult *, NSMatchingFlags, BOOL *))block {
    CHECK(string && block, "there is no string, or no block");
    CHECK_RANGE(range, [string length]);
    struct matching its = {self, block};
    _CFRegularExpressionEnumerateMatchesInString(ITS, (CFStringRef)string, options, CF_RANGE(range), &its, matched);
}
- (NSArray *)matchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range {
    NSMutableArray *all = [NSMutableArray array];
    [self enumerateMatchesInString:string
                           options:options & ~(NSUInteger)(NSMatchingReportProgress | NSMatchingReportCompletion)
                             range:range
                        usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
                            if (result) [all addObject:result];
                        }];
    return all;
}
- (NSUInteger)numberOfMatchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range {
    __block NSUInteger count = 0;
    [self enumerateMatchesInString:string
                           options:options & ~(NSUInteger)(NSMatchingReportProgress | NSMatchingReportCompletion)
                             range:range
                        usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) { count++; }];
    return count;
}
- (NSTextCheckingResult *)firstMatchInString:(NSString *)string
                                     options:(NSMatchingOptions)options
                                       range:(NSRange)range {
    __block NSTextCheckingResult *first = nil;
    [self enumerateMatchesInString:string
                           options:options & ~(NSUInteger)(NSMatchingReportProgress | NSMatchingReportCompletion)
                             range:range
                        usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
                            first = [result retain];
                            *stop = YES;
                        }];
    return [first autorelease];
}
- (NSRange)rangeOfFirstMatchInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range {
    NSTextCheckingResult *first = [self firstMatchInString:string options:options range:range];
    return first ? [first range] : NSMakeRange(NSNotFound, 0);
}
@end

@implementation NSRegularExpression (NSReplacement)
- (NSString *)replacementStringForResult:(NSTextCheckingResult *)result
                                inString:(NSString *)string
                                  offset:(NSInteger)offset
                                template:(NSString *)replacement {
    NSUInteger count = [result numberOfRanges];
    CFRange groups[count];
    for (NSUInteger one = 0; one < count; one++) {
        NSRange its = [result rangeAtIndex:one];
        groups[one] = its.location == NSNotFound ? CFRangeMake(kCFNotFound, 0)
                                                 : CFRangeMake((CFIndex)its.location + offset, (CFIndex)its.length);
    }
    return [(id)_CFMatchCreateReplacement((CFStringRef)string, groups, (CFIndex)count, (CFStringRef)replacement)
        autorelease];
}
- (NSUInteger)replaceMatchesInString:(NSMutableString *)string
                             options:(NSMatchingOptions)options
                               range:(NSRange)range
                        withTemplate:(NSString *)replacement {
    CHECK(replacement, "there is no template");
    NSArray *all = [self matchesInString:string options:options range:range];
    NSInteger offset = 0;
    for (NSTextCheckingResult *result in all) {
        NSRange place = [result range];
        place.location = (NSUInteger)((NSInteger)place.location + offset);
        NSString *text = [self replacementStringForResult:result inString:string offset:offset template:replacement];
        [string replaceCharactersInRange:place withString:text];
        offset += (NSInteger)[text length] - (NSInteger)place.length;
    }
    return [all count];
}
- (NSString *)stringByReplacingMatchesInString:(NSString *)string
                                       options:(NSMatchingOptions)options
                                         range:(NSRange)range
                                  withTemplate:(NSString *)replacement {
    NSMutableString *made = [NSMutableString stringWithString:string];
    [self replaceMatchesInString:made options:options range:range withTemplate:replacement];
    return made;
}
+ (NSString *)escapedTemplateForString:(NSString *)string {
    NSMutableString *made = [NSMutableString stringWithString:string];
    for (NSString *one in @[ @"\\", @"$" ])
        [made replaceOccurrencesOfString:one
                              withString:[@"\\" stringByAppendingString:one]
                                 options:NSLiteralSearch
                                   range:NSMakeRange(0, [made length])];
    return made;
}
@end
