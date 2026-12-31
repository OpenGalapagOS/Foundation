// SPDX-License-Identifier: Apache-2.0
// Conditions that an object meets or does not.
#import "predicates.h"
#include <objc/message.h>

@interface __NSTruePredicate : NSPredicate
@end
@interface __NSFalsePredicate : NSPredicate
@end
@interface __NSBlockPredicate : NSPredicate {
  @public
    BOOL (^_block)(id, NSDictionary *);
}
@end

@implementation NSPredicate
+ (NSPredicate *)predicateWithFormat:(NSString *)format argumentArray:(NSArray *)arguments {
    return _NSParsePredicate(format, (struct arguments){.array = arguments ? arguments : @[]});
}
+ (NSPredicate *)predicateWithFormat:(NSString *)format arguments:(va_list)arguments {
    va_list copy;
    va_copy(copy, arguments);
    NSPredicate *made = _NSParsePredicate(format, (struct arguments){.list = &copy});
    va_end(copy);
    return made;
}
+ (NSPredicate *)predicateWithFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    NSPredicate *made = [self predicateWithFormat:format arguments:arguments];
    va_end(arguments);
    return made;
}
+ (NSPredicate *)predicateWithValue:(BOOL)value {
    return [[[(value ? [__NSTruePredicate class] : [__NSFalsePredicate class]) alloc] init] autorelease];
}
+ (NSPredicate *)predicateWithBlock:(BOOL (^)(id, NSDictionary *))block {
    CHECK(block, "there is no block");
    __NSBlockPredicate *made = [[__NSBlockPredicate alloc] init];
    made->_block = [block copy];
    return [made autorelease];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSString *)predicateFormat {
    ABSTRACT;
}
- (NSString *)description {
    return [self predicateFormat];
}
- (instancetype)predicateWithSubstitutionVariables:(NSDictionary *)variables {
    return [[self retain] autorelease];
}
- (BOOL)evaluateWithObject:(id)object {
    return [self evaluateWithObject:object substitutionVariables:nil];
}
- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)bindings {
    ABSTRACT;
}
- (void)_hold {
    _isHeld = YES;
}
- (void)allowEvaluation {
    _isHeld = NO;
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) _isHeld = [coder requiresSecureCoding];
    return self;
}
@end
#define FREE \
    if (_isHeld) \
        [NSException raise:NSInternalInconsistencyException \
                    format:@"This predicate has evaluation disabled: it came from an archive"]

// They are written down as what they are, which the general way does not do for names of this kind.
#define FIXED(Class_, value, text) \
    @implementation Class_ \
    -(BOOL)evaluateWithObject : (id)object substitutionVariables : (NSDictionary *)bindings { \
        FREE; \
        return value; \
    } \
    -(NSString *)predicateFormat { \
        return text; \
    } \
    -(Class)classForCoder { \
        return [self class]; \
    } \
    -(NSUInteger)hash { \
        return value; \
    } \
    -(BOOL)isEqual : (id)object { \
        return [object isKindOfClass:[self class]]; \
    } \
    @end
// clang-format off
FIXED(__NSTruePredicate, YES, @"TRUEPREDICATE")
FIXED(__NSFalsePredicate, NO, @"FALSEPREDICATE")
// clang-format on

@implementation __NSBlockPredicate
- (void)dealloc {
    [_block release];
    [super dealloc];
}
- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)bindings {
    return _block(object, bindings);
}
- (NSString *)predicateFormat {
    return [NSString stringWithFormat:@"BLOCKPREDICATE(%p)", _block];
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(NO, "a block can not be written down");
}
@end

#pragma mark Several of them

@implementation NSCompoundPredicate
- (instancetype)initWithType:(NSCompoundPredicateType)type subpredicates:(NSArray *)parts {
    if ((self = [super init])) {
        _type = type;
        _parts = parts ? [parts copy] : [@[] retain];
    }
    return self;
}
- (instancetype)init {
    return [self initWithType:NSAndPredicateType subpredicates:@[]];
}
- (void)dealloc {
    [_parts release];
    [super dealloc];
}
+ (NSCompoundPredicate *)andPredicateWithSubpredicates:(NSArray *)parts {
    return [[[self alloc] initWithType:NSAndPredicateType subpredicates:parts] autorelease];
}
+ (NSCompoundPredicate *)orPredicateWithSubpredicates:(NSArray *)parts {
    return [[[self alloc] initWithType:NSOrPredicateType subpredicates:parts] autorelease];
}
+ (NSCompoundPredicate *)notPredicateWithSubpredicate:(NSPredicate *)part {
    CHECK(part, "there is no condition to turn round");
    return [[[self alloc] initWithType:NSNotPredicateType subpredicates:@[part]] autorelease];
}
- (NSCompoundPredicateType)compoundPredicateType {
    return _type;
}
- (NSArray *)subpredicates {
    return _parts;
}
- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)bindings {
    FREE;
    if (_type == NSNotPredicateType)
        return ![[_parts firstObject] evaluateWithObject:object substitutionVariables:bindings];
    for (NSPredicate *one in _parts)
        if ([one evaluateWithObject:object substitutionVariables:bindings] == (_type == NSOrPredicateType))
            return _type == NSOrPredicateType;
    return _type != NSOrPredicateType;
}
- (NSString *)predicateFormat {
    if (![_parts count]) return _type == NSOrPredicateType ? @"FALSEPREDICATE" : @"TRUEPREDICATE";
    NSMutableArray *texts = [NSMutableArray array];
    for (NSPredicate *one in _parts) {
        NSString *text = [one predicateFormat];
        // One that would be read otherwise without them is in parentheses.
        BOOL apart = [one isKindOfClass:[NSCompoundPredicate class]] && [[(NSCompoundPredicate *)one subpredicates] count] &&
                     [(NSCompoundPredicate *)one compoundPredicateType] != NSNotPredicateType &&
                     [(NSCompoundPredicate *)one compoundPredicateType] != _type;
        [texts addObject:apart ? [NSString stringWithFormat:@"(%@)", text] : text];
    }
    if (_type == NSNotPredicateType) return [@"NOT " stringByAppendingString:[texts objectAtIndex:0]];
    return [texts componentsJoinedByString:_type == NSAndPredicateType ? @" AND " : @" OR "];
}
- (instancetype)predicateWithSubstitutionVariables:(NSDictionary *)variables {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSPredicate *one in _parts) [parts addObject:[one predicateWithSubstitutionVariables:variables]];
    return [[[[self class] alloc] initWithType:_type subpredicates:parts] autorelease];
}
- (void)allowEvaluation {
    [super allowEvaluation];
    for (NSPredicate *one in _parts) [one allowEvaluation];
}
- (NSUInteger)hash {
    return _type ^ [_parts hash];
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSCompoundPredicate class]] &&
                              [object compoundPredicateType] == _type && [[object subpredicates] isEqual:_parts]);
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:(NSInteger)_type forKey:@"NSCompoundPredicateType"];
    [coder encodeObject:_parts forKey:@"NSSubpredicates"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *parts = [coder decodeArrayOfObjectsOfClass:[NSPredicate class] forKey:@"NSSubpredicates"];
    NSInteger type = [coder decodeIntegerForKey:@"NSCompoundPredicateType"];
    if (!parts || type < 0 || type > 2 || (type == NSNotPredicateType && [parts count] != 1)) {
        [self release];
        return nil;
    }
    if ((self = [self initWithType:(NSCompoundPredicateType)type subpredicates:parts]) && [coder requiresSecureCoding])
        [self _hold];
    return self;
}
@end

#pragma mark Two values

@implementation NSComparisonPredicate
- (instancetype)initWithLeftExpression:(NSExpression *)left
                       rightExpression:(NSExpression *)right
                              modifier:(NSComparisonPredicateModifier)modifier
                                  type:(NSPredicateOperatorType)type
                               options:(NSComparisonPredicateOptions)options {
    CHECK(left && right, "there is nothing to compare");
    if ((self = [super init])) {
        _left = [left retain];
        _right = [right retain];
        _modifier = modifier;
        _operatorType = type;
        _options = options;
    }
    return self;
}
- (instancetype)initWithLeftExpression:(NSExpression *)left
                       rightExpression:(NSExpression *)right
                        customSelector:(SEL)selector {
    if ((self = [self initWithLeftExpression:left
                             rightExpression:right
                                    modifier:NSDirectPredicateModifier
                                        type:NSCustomSelectorPredicateOperatorType
                                     options:0]))
        _selector = selector;
    return self;
}
+ (NSComparisonPredicate *)predicateWithLeftExpression:(NSExpression *)left
                                       rightExpression:(NSExpression *)right
                                              modifier:(NSComparisonPredicateModifier)modifier
                                                  type:(NSPredicateOperatorType)type
                                               options:(NSComparisonPredicateOptions)options {
    return [[[self alloc] initWithLeftExpression:left
                                 rightExpression:right
                                        modifier:modifier
                                            type:type
                                         options:options] autorelease];
}
+ (NSComparisonPredicate *)predicateWithLeftExpression:(NSExpression *)left
                                       rightExpression:(NSExpression *)right
                                        customSelector:(SEL)selector {
    return [[[self alloc] initWithLeftExpression:left rightExpression:right customSelector:selector] autorelease];
}
- (void)dealloc {
    [_left release];
    [_right release];
    [super dealloc];
}
- (NSPredicateOperatorType)predicateOperatorType {
    return _operatorType;
}
- (NSComparisonPredicateModifier)comparisonPredicateModifier {
    return _modifier;
}
- (NSExpression *)leftExpression {
    return _left;
}
- (NSExpression *)rightExpression {
    return _right;
}
- (SEL)customSelector {
    return _selector;
}
- (NSComparisonPredicateOptions)options {
    return _options;
}

// A text without what is not to count.
static NSString *folded(NSString *text, NSComparisonPredicateOptions options) {
    NSStringCompareOptions what = 0;
    if (options & NSCaseInsensitivePredicateOption) what |= NSCaseInsensitiveSearch;
    if (options & NSDiacriticInsensitivePredicateOption) what |= NSDiacriticInsensitiveSearch;
    return what && !(options & NSNormalizedPredicateOption) ? [text stringByFoldingWithOptions:what locale:nil] : text;
}
static BOOL is_text(id value) { return [value isKindOfClass:[NSString class]]; }
static BOOL is_list(id value) {
    return [value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSSet class]] ||
           [value isKindOfClass:[NSOrderedSet class]] || [value isKindOfClass:[NSDictionary class]];
}
// What `*` and `?` stand for.
static BOOL is_like(const unichar *text, NSUInteger length, const unichar *pattern, NSUInteger count) {
    NSUInteger at = 0, in = 0, star = NSNotFound, from = 0;
    while (at < length) {
        BOOL is_exact = in + 1 < count && pattern[in] == '\\';
        if (in < count && pattern[in] == '*') {
            star = in++;
            from = at;
        } else if (in < count && (is_exact ? pattern[in + 1] == text[at] : pattern[in] == '?' || pattern[in] == text[at])) {
            in += is_exact ? 2 : 1;
            at++;
        } else if (star != NSNotFound) {
            // The star takes one more.
            in = star + 1;
            at = ++from;
        } else {
            return NO;
        }
    }
    while (in < count && pattern[in] == '*') in++;
    return in == count;
}
static BOOL like(NSString *text, NSString *pattern) {
    NSUInteger length = [text length], count = [pattern length];
    unichar *characters = malloc((length + count + 1) * sizeof(unichar));
    [text getCharacters:characters range:NSMakeRange(0, length)];
    [pattern getCharacters:characters + length range:NSMakeRange(0, count)];
    BOOL is = is_like(characters, length, characters + length, count);
    free(characters);
    return is;
}
static BOOL matches(NSString *text, NSString *pattern) {
    NSError *error = nil;
    NSString *whole = [NSString stringWithFormat:@"(?:%@)\\z", pattern];
    NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:whole options:0 error:&error];
    if (!expression)
        [NSException raise:NSInvalidArgumentException format:@"Can't do regex matching, reason: %@", error];
    return [expression firstMatchInString:text options:NSMatchingAnchored range:NSMakeRange(0, [text length])] != nil;
}

- (BOOL)_compare:(id)left with:(id)right {
    if (left == [NSNull null]) left = nil;
    if (right == [NSNull null]) right = nil;
    BOOL are_texts = is_text(left) && is_text(right);
    if (are_texts && _options && _operatorType != NSMatchesPredicateOperatorType) {
        left = folded(left, _options);
        right = folded(right, _options);
    }
    switch (_operatorType) {
    case NSEqualToPredicateOperatorType: return left == right || [left isEqual:right];
    case NSNotEqualToPredicateOperatorType: return !(left == right || [left isEqual:right]);
    case NSLessThanPredicateOperatorType:
    case NSLessThanOrEqualToPredicateOperatorType:
    case NSGreaterThanPredicateOperatorType:
    case NSGreaterThanOrEqualToPredicateOperatorType: {
        if (!left || !right) return NO;
        // Only what is of one kind has an order.
        Class kinds[] = {[NSNumber class], [NSString class], [NSDate class]};
        for (int one = 0; one < 3; one++)
            if ([left isKindOfClass:kinds[one]] != [right isKindOfClass:kinds[one]])
                [NSException raise:NSInvalidArgumentException format:@"%@ and %@ can not be compared", left, right];
        NSComparisonResult order = [left compare:right];
        if (_operatorType == NSLessThanPredicateOperatorType) return order < 0;
        if (_operatorType == NSLessThanOrEqualToPredicateOperatorType) return order <= 0;
        return _operatorType == NSGreaterThanPredicateOperatorType ? order > 0 : order >= 0;
    }
    case NSBetweenPredicateOperatorType:
        if (![right isKindOfClass:[NSArray class]] || [right count] != 2)
            [NSException raise:NSInvalidArgumentException format:@"BETWEEN is asked with %@, not two values", right];
        if (!left) return NO;
        return [left compare:[right objectAtIndex:0]] >= 0 && [left compare:[right objectAtIndex:1]] <= 0;
    case NSContainsPredicateOperatorType:
    case NSInPredicateOperatorType: {
        id whole = _operatorType == NSInPredicateOperatorType ? right : left, part = whole == right ? left : right;
        if (_operatorType == NSInPredicateOperatorType) part = left;
        if (!whole) return NO;
        if (is_text(whole)) return is_text(part) && [whole rangeOfString:part].location != NSNotFound;
        if (!is_list(whole))
            [NSException raise:NSInvalidArgumentException format:@"Can't look for %@ in %@", part, whole];
        if ([whole isKindOfClass:[NSDictionary class]]) whole = [whole allValues];
        if (!part) return [whole containsObject:[NSNull null]];
        if (!_options || !is_text(part)) return [whole containsObject:part];
        part = folded(part, _options);
        for (id one in whole)
            if (is_text(one) && [folded(one, _options) isEqual:part]) return YES;
        return NO;
    }
    case NSCustomSelectorPredicateOperatorType:
        return ((BOOL(*)(id, SEL, id))objc_msgSend)(left, _selector, right);
    default: break;
    }
    if (!left || !right) return NO;
    if (!are_texts)
        [NSException raise:NSInvalidArgumentException format:@"%@ and %@ are not both texts", left, right];
    switch (_operatorType) {
    case NSBeginsWithPredicateOperatorType:
        return ![right length] || [left rangeOfString:right options:NSAnchoredSearch].location != NSNotFound;
    case NSEndsWithPredicateOperatorType:
        return ![right length] ||
               [left rangeOfString:right options:NSAnchoredSearch | NSBackwardsSearch].location != NSNotFound;
    case NSLikePredicateOperatorType: return like(left, right);
    case NSMatchesPredicateOperatorType: {
        // The letters of a pattern may be signs, so it says itself that their size does not count.
        NSComparisonPredicateOptions marks = _options & ~(NSUInteger)NSCaseInsensitivePredicateOption;
        if (_options & NSCaseInsensitivePredicateOption) right = [@"(?i)" stringByAppendingString:right];
        return matches(folded(left, marks), folded(right, marks));
    }
    default: ABSTRACT;
    }
}
- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)bindings {
    FREE;
    NSMutableDictionary *context = [bindings isKindOfClass:[NSMutableDictionary class]] || !bindings
                                       ? (id)bindings : [[bindings mutableCopy] autorelease];
    id left = [_left expressionValueWithObject:object context:context];
    id right = [_right expressionValueWithObject:object context:context];
    if (_modifier == NSDirectPredicateModifier) return [self _compare:left with:right];
    if (left && !is_list(left))
        [NSException raise:NSInvalidArgumentException
                    format:@"The left hand side for an ALL or ANY operator must be either an NSArray or an NSSet."];
    if ([left isKindOfClass:[NSDictionary class]]) left = [left allValues];
    BOOL any = _modifier == NSAnyPredicateModifier;
    for (id one in left)
        if ([self _compare:one with:right] == any) return any;
    return !any;
}
- (NSString *)predicateFormat {
    static NSString *const signs[] = {@"<", @"<=", @">", @">=", @"==", @"!=",
                                      @"MATCHES", @"LIKE", @"BEGINSWITH", @"ENDSWITH", @"IN"};
    NSString *sign;
    if (_operatorType == NSContainsPredicateOperatorType)
        sign = @"CONTAINS";
    else if (_operatorType == NSBetweenPredicateOperatorType)
        sign = @"BETWEEN";
    else
        sign = _operatorType < 11 ? signs[_operatorType] : NSStringFromSelector(_selector);
    if (_options)
        sign = [sign stringByAppendingFormat:@"[%s%s%s]", _options & NSCaseInsensitivePredicateOption ? "c" : "",
                                             _options & NSDiacriticInsensitivePredicateOption ? "d" : "",
                                             _options & NSNormalizedPredicateOption ? "n" : ""];
    return [NSString stringWithFormat:@"%@%@ %@ %@",
                                      _modifier == NSAnyPredicateModifier   ? @"ANY "
                                      : _modifier == NSAllPredicateModifier ? @"ALL " : @"", _left, sign, _right];
}
- (instancetype)predicateWithSubstitutionVariables:(NSDictionary *)variables {
    NSComparisonPredicate *made = [[[self class] alloc] initWithLeftExpression:[_left _replacing:variables]
                                                               rightExpression:[_right _replacing:variables]
                                                                      modifier:_modifier
                                                                          type:_operatorType
                                                                       options:_options];
    made->_selector = _selector;
    return [made autorelease];
}
- (void)allowEvaluation {
    [super allowEvaluation];
    [_left allowEvaluation];
    [_right allowEvaluation];
}
- (NSUInteger)hash {
    return [_left hash] ^ [_right hash] ^ _operatorType;
}
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSComparisonPredicate class]]) return NO;
    NSComparisonPredicate *its = object;
    return _operatorType == its->_operatorType && _modifier == its->_modifier && _options == its->_options &&
           _selector == its->_selector && [_left isEqual:its->_left] && [_right isEqual:its->_right];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_left forKey:@"NSLeftExpression"];
    [coder encodeObject:_right forKey:@"NSRightExpression"];
    [coder encodeInteger:(NSInteger)_operatorType forKey:@"NSOperatorType"];
    [coder encodeInteger:(NSInteger)_modifier forKey:@"NSModifier"];
    [coder encodeInteger:(NSInteger)_options forKey:@"NSOptions"];
    if (_selector) [coder encodeObject:NSStringFromSelector(_selector) forKey:@"NSSelectorName"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSExpression *left = [coder decodeObjectOfClass:[NSExpression class] forKey:@"NSLeftExpression"];
    NSExpression *right = [coder decodeObjectOfClass:[NSExpression class] forKey:@"NSRightExpression"];
    NSInteger type = [coder decodeIntegerForKey:@"NSOperatorType"];
    NSString *selector = [coder decodeObjectOfClass:[NSString class] forKey:@"NSSelectorName"];
    BOOL is_known = (type >= 0 && type <= NSInPredicateOperatorType) || type == NSContainsPredicateOperatorType ||
                    type == NSBetweenPredicateOperatorType ||
                    (type == NSCustomSelectorPredicateOperatorType && selector);
    if (!left || !right || !is_known) {
        [self release];
        return nil;
    }
    self = [self initWithLeftExpression:left
                        rightExpression:right
                               modifier:(NSComparisonPredicateModifier)[coder decodeIntegerForKey:@"NSModifier"]
                                   type:(NSPredicateOperatorType)type
                                options:(NSComparisonPredicateOptions)[coder decodeIntegerForKey:@"NSOptions"]];
    if (selector) _selector = NSSelectorFromString(selector);
    if ([coder requiresSecureCoding]) [self _hold];
    return self;
}
@end

#pragma mark Collections

@implementation NSArray (NSPredicateSupport)
- (NSArray *)filteredArrayUsingPredicate:(NSPredicate *)predicate {
    CHECK(predicate, "there is no condition");
    NSMutableArray *found = [NSMutableArray array];
    for (id one in self)
        if ([predicate evaluateWithObject:one]) [found addObject:one];
    return found;
}
@end
@implementation NSMutableArray (NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate {
    [self setArray:[self filteredArrayUsingPredicate:predicate]];
}
@end
@implementation NSSet (NSPredicateSupport)
- (NSSet *)filteredSetUsingPredicate:(NSPredicate *)predicate {
    return [NSSet setWithArray:[[self allObjects] filteredArrayUsingPredicate:predicate]];
}
@end
@implementation NSMutableSet (NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate {
    [self intersectSet:[self filteredSetUsingPredicate:predicate]];
}
@end
@implementation NSOrderedSet (NSPredicateSupport)
- (NSOrderedSet *)filteredOrderedSetUsingPredicate:(NSPredicate *)predicate {
    return [NSOrderedSet orderedSetWithArray:[[self array] filteredArrayUsingPredicate:predicate]];
}
@end
@implementation NSMutableOrderedSet (NSPredicateSupport)
- (void)filterUsingPredicate:(NSPredicate *)predicate {
    [self intersectOrderedSet:[self filteredOrderedSetUsingPredicate:predicate]];
}
@end
