// SPDX-License-Identifier: Apache-2.0
// The values that a condition compares.
#import "predicates.h"
#include <math.h>
#include <objc/message.h>

#pragma mark The functions that are known

// What a function without a target is asked of.
@interface _NSPredicateUtilities : NSObject
@end
static NSArray *list(id value) {
    if (!value) return @[];
    if ([value isKindOfClass:[NSArray class]]) return value;
    if ([value respondsToSelector:@selector(allObjects)]) return [value allObjects];
    if ([value isKindOfClass:[NSOrderedSet class]]) return [value array];
    if ([value isKindOfClass:[NSDictionary class]]) return [value allValues];
    return @[value];
}
static BOOL is_real(NSNumber *number) {
    return CFGetTypeID(number) == CFNumberGetTypeID() && CFNumberIsFloatType((CFNumberRef)number);
}
static NSNumber *number(id value) {
    if ([value isKindOfClass:[NSNumber class]]) return value;
    if ([value isKindOfClass:[NSDate class]]) return @([value timeIntervalSinceReferenceDate]);
    [NSException raise:NSInvalidArgumentException format:@"%@ is not a number", value];
    return nil;
}
// Decimal numbers stay decimal, and whole numbers whole for as long as they have room.
static id calculate(char what, id one, id other) {
    if (!one || !other) return nil;
    BOOL is_date = [one isKindOfClass:[NSDate class]] && what != '/' && what != '*';
    BOOL are_dates = is_date && [other isKindOfClass:[NSDate class]];
    NSNumber *a = number(one), *b = number(other);
    if ([a isKindOfClass:[NSDecimalNumber class]] || [b isKindOfClass:[NSDecimalNumber class]]) {
        NSDecimal left = [a decimalValue], right = [b decimalValue], result;
        switch (what) {
        case '+': NSDecimalAdd(&result, &left, &right, NSRoundPlain); break;
        case '-': NSDecimalSubtract(&result, &left, &right, NSRoundPlain); break;
        case '*': NSDecimalMultiply(&result, &left, &right, NSRoundPlain); break;
        default: NSDecimalDivide(&result, &left, &right, NSRoundPlain); break;
        }
        return [NSDecimalNumber decimalNumberWithDecimal:result];
    }
    if (!is_real(a) && !is_real(b)) {
        long long left = [a longLongValue], right = [b longLongValue], result;
        switch (what) {
        case '+':
            if (!__builtin_add_overflow(left, right, &result)) return @(result);
            break;
        case '-':
            if (!__builtin_sub_overflow(left, right, &result)) return @(result);
            break;
        case '*':
            if (!__builtin_mul_overflow(left, right, &result)) return @(result);
            break;
        default:
            if (!right) [NSException raise:NSInvalidArgumentException format:@"a number is divided by zero"];
            if (right != -1 || left != LLONG_MIN) return @(left / right);
        }
    }
    double left = [a doubleValue], right = [b doubleValue];
    double result = what == '+' ? left + right : what == '-' ? left - right : what == '*' ? left * right : left / right;
    if (is_date && !are_dates) return [NSDate dateWithTimeIntervalSinceReferenceDate:result];
    return @(result);
}
static id total(NSArray *numbers) {
    id sum = @0;
    for (id one in numbers) sum = calculate('+', sum, one);
    return sum;
}
static double mean(NSArray *numbers) { return [total(numbers) doubleValue] / (double)[numbers count]; }

@implementation _NSPredicateUtilities
+ (id)sum:(id)values {
    return total(list(values));
}
+ (id)count:(id)values {
    return @([values isKindOfClass:[NSDictionary class]] ? [values count] : [list(values) count]);
}
+ (id)min:(id)values {
    return [[list(values) sortedArrayUsingSelector:@selector(compare:)] firstObject];
}
+ (id)max:(id)values {
    return [[list(values) sortedArrayUsingSelector:@selector(compare:)] lastObject];
}
+ (id)average:(id)values {
    NSArray *all = list(values);
    return [all count] ? @(mean(all)) : nil;
}
+ (id)median:(id)values {
    NSArray *all = [list(values) sortedArrayUsingSelector:@selector(compare:)];
    NSUInteger count = [all count];
    if (!count) return nil;
    if (count % 2) return [all objectAtIndex:count / 2];
    return @(mean([all subarrayWithRange:NSMakeRange(count / 2 - 1, 2)]));
}
+ (id)mode:(id)values {
    NSCountedSet *all = [NSCountedSet setWithArray:list(values)];
    NSUInteger most = 0;
    for (id one in all) most = MAX(most, [all countForObject:one]);
    NSMutableArray *modes = [NSMutableArray array];
    for (id one in all)
        if ([all countForObject:one] == most) [modes addObject:one];
    return [modes sortedArrayUsingSelector:@selector(compare:)];
}
+ (id)stddev:(id)values {
    NSArray *all = list(values);
    if (![all count]) return nil;
    double middle = mean(all), sum = 0;
    for (NSNumber *one in all) sum += ([one doubleValue] - middle) * ([one doubleValue] - middle);
    return @(sqrt(sum / (double)[all count]));
}
+ (id)add:(id)one to:(id)other {
    return calculate('+', one, other);
}
+ (id)from:(id)one subtract:(id)other {
    return calculate('-', one, other);
}
+ (id)multiply:(id)one by:(id)other {
    return calculate('*', one, other);
}
+ (id)divide:(id)one by:(id)other {
    return calculate('/', one, other);
}
+ (id)modulus:(id)one by:(id)other {
    long long by = [number(other) longLongValue];
    if (!by) [NSException raise:NSInvalidArgumentException format:@"a number is divided by zero"];
    return by == -1 ? @0 : @([number(one) longLongValue] % by);
}
+ (id)raise:(id)one toPower:(id)other {
    double result = pow([number(one) doubleValue], [number(other) doubleValue]);
    if (!is_real(number(one)) && !is_real(number(other)) && result == trunc(result) && fabs(result) < 9e15)
        return @((long long)result);
    return @(result);
}
#define FUNCTION(name, function) \
    +(id)name : (id)value { \
        return value ? @(function([number(value) doubleValue])) : nil; \
    }
// clang-format off
FUNCTION(sqrt, sqrt) FUNCTION(log, log10) FUNCTION(ln, log) FUNCTION(exp, exp)
// clang-format on
// A whole number stays whole.
#define PLACE(name, function) \
    +(id)name : (id)value { \
        return !value || !is_real(number(value)) ? value : @(function([value doubleValue])); \
    }
// clang-format off
PLACE(floor, floor) PLACE(ceiling, ceil) PLACE(trunc, trunc)
// clang-format on
+ (id)abs:(id)value {
    if (!value) return nil;
    return is_real(number(value)) ? @(fabs([value doubleValue])) : @(llabs([value longLongValue]));
}
+ (id)random {
    return @((double)arc4random() / UINT32_MAX);
}
+ (id)randomn:(id)limit {
    return @(arc4random_uniform((uint32_t)[number(limit) unsignedIntValue]));
}
+ (id)now {
    return [NSDate date];
}
#define BITS(name, second, expression) \
    +(id)name : (id)a second : (id)b { \
        long long one = [number(a) longLongValue], other = [number(b) longLongValue]; \
        return @(expression); \
    }
// clang-format off
BITS(bitwiseAnd, with, one & other)
BITS(bitwiseOr, with, one | other)
BITS(bitwiseXor, with, one ^ other)
BITS(leftshift, by, other >= 0 && other < 64 ? (long long)((unsigned long long)one << other) : 0)
BITS(rightshift, by, other >= 0 && other < 64 ? one >> other : 0)
// clang-format on
+ (id)onesComplement:(id)value {
    return @(~[number(value) longLongValue]);
}
+ (id)uppercase:(id)value {
    return [value uppercaseString];
}
+ (id)lowercase:(id)value {
    return [value lowercaseString];
}
+ (id)canonical:(id)value {
    return [value stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
}
+ (id)length:(id)value {
    return @([value length]);
}
+ (id)noindex:(id)value {
    return value;
}
+ (id)distinct:(id)values {
    return [[NSOrderedSet orderedSetWithArray:list(values)] array];
}
+ (id)inverseOrderKey:(id)value {
    return value;
}
+ (id)castObject:(id)value toType:(id)type {
    if (!value) return nil;
    if ([type isEqual:@"NSDate"])
        return [value isKindOfClass:[NSDate class]]
                   ? value : [NSDate dateWithTimeIntervalSinceReferenceDate:[value doubleValue]];
    if ([type isEqual:@"NSNumber"] && [value isKindOfClass:[NSString class]]) return @([value doubleValue]);
    if ([type isEqual:@"NSNumber"]) return number(value);
    if ([type isEqual:@"NSDecimalNumber"])
        return [NSDecimalNumber decimalNumberWithDecimal:[[NSDecimalNumber decimalNumberWithString:[value description]]
                                                             decimalValue]];
    if ([type isEqual:@"NSString"]) return [value description];
    if ([type isEqual:@"Class"]) return NSClassFromString(value);
    if ([type isEqual:@"NSUUID"]) return [[[NSUUID alloc] initWithUUIDString:value] autorelease];
    if ([type isEqual:@"NSURL"]) return [NSURL URLWithString:value];
    [NSException raise:NSInvalidArgumentException format:@"Don't know how to cast to %@", type];
    return nil;
}
+ (id)objectFrom:(id)from withIndex:(id)index {
    if ([from isKindOfClass:[NSDictionary class]]) return [from objectForKey:index];
    NSArray *all = list(from);
    if ([index isEqual:@"FIRST"]) return [all firstObject];
    if ([index isEqual:@"LAST"]) return [all lastObject];
    if ([index isEqual:@"SIZE"]) return @([all count]);
    return [all objectAtIndex:[number(index) unsignedIntegerValue]];
}
@end

@implementation NSExpression
- (instancetype)initWithExpressionType:(NSExpressionType)type {
    if ((self = [super init])) _expressionType = type;
    return self;
}
- (instancetype)init {
    return [self initWithExpressionType:NSConstantValueExpressionType];
}
- (void)dealloc {
    [_value release];
    [_name release];
    [_collection release];
    [_operand release];
    [_left release];
    [_right release];
    [_predicate release];
    [_block release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}

#pragma mark Making them

static NSExpression *make(NSExpressionType type) {
    return [[[NSExpression alloc] initWithExpressionType:type] autorelease];
}
+ (NSExpression *)expressionWithFormat:(NSString *)format argumentArray:(NSArray *)arguments {
    return _NSParseExpression(format, (struct arguments){.array = arguments ? arguments : @[]});
}
+ (NSExpression *)expressionWithFormat:(NSString *)format arguments:(va_list)arguments {
    va_list copy;
    va_copy(copy, arguments);
    NSExpression *made = _NSParseExpression(format, (struct arguments){.list = &copy});
    va_end(copy);
    return made;
}
+ (NSExpression *)expressionWithFormat:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    NSExpression *made = [self expressionWithFormat:format arguments:arguments];
    va_end(arguments);
    return made;
}
+ (NSExpression *)expressionForConstantValue:(id)value {
    NSExpression *made = make(NSConstantValueExpressionType);
    made->_value = [value retain];
    return made;
}
+ (NSExpression *)expressionForEvaluatedObject {
    return make(NSEvaluatedObjectExpressionType);
}
+ (NSExpression *)expressionForAnyKey {
    return make(NSAnyKeyExpressionType);
}
+ (NSExpression *)expressionForVariable:(NSString *)name {
    NSExpression *made = make(NSVariableExpressionType);
    made->_name = [name copy];
    return made;
}
+ (NSExpression *)expressionForKeyPath:(NSString *)path {
    CHECK(path, "there is no key path");
    NSExpression *made = make(NSKeyPathExpressionType);
    made->_name = [path copy];
    return made;
}
+ (NSExpression *)expressionForAggregate:(NSArray *)parts {
    NSExpression *made = make(NSAggregateExpressionType);
    made->_collection = [parts copy];
    return made;
}
static NSExpression *pair(NSExpressionType type, NSExpression *left, NSExpression *right) {
    NSExpression *made = make(type);
    made->_left = [left retain];
    made->_right = [right retain];
    return made;
}
+ (NSExpression *)expressionForUnionSet:(NSExpression *)left with:(NSExpression *)right {
    return pair(NSUnionSetExpressionType, left, right);
}
+ (NSExpression *)expressionForIntersectSet:(NSExpression *)left with:(NSExpression *)right {
    return pair(NSIntersectSetExpressionType, left, right);
}
+ (NSExpression *)expressionForMinusSet:(NSExpression *)left with:(NSExpression *)right {
    return pair(NSMinusSetExpressionType, left, right);
}
+ (NSExpression *)expressionForConditional:(NSPredicate *)predicate
                            trueExpression:(NSExpression *)yes
                           falseExpression:(NSExpression *)no {
    NSExpression *made = pair(NSConditionalExpressionType, yes, no);
    made->_predicate = [predicate retain];
    return made;
}
+ (NSExpression *)expressionForSubquery:(NSExpression *)collection
                  usingIteratorVariable:(NSString *)variable
                              predicate:(NSPredicate *)predicate {
    NSExpression *made = make(NSSubqueryExpressionType);
    made->_collection = [collection retain];
    made->_name = [variable copy];
    made->_predicate = [predicate retain];
    return made;
}
+ (NSExpression *)expressionForBlock:(id (^)(id, NSArray<NSExpression *> *, NSMutableDictionary *))block
                           arguments:(NSArray<NSExpression *> *)arguments {
    CHECK(block, "there is no block");
    NSExpression *made = make(NSBlockExpressionType);
    made->_block = [block copy];
    made->_collection = [arguments copy];
    return made;
}
+ (NSExpression *)expressionForFunction:(NSExpression *)target
                           selectorName:(NSString *)name
                              arguments:(NSArray *)arguments {
    CHECK(name, "there is no name of a function");
    NSExpression *made = make(NSFunctionExpressionType);
    made->_operand = [target retain];
    made->_name = [name copy];
    made->_collection = arguments ? [arguments copy] : [@[] retain];
    return made;
}

+ (NSExpression *)expressionForFunction:(NSString *)name arguments:(NSArray *)arguments {
    CHECK(name, "there is no name of a function");
    // The one name for those that have several.
    Class known = object_getClass([_NSPredicateUtilities class]);
    BOOL is_known = class_getInstanceMethod(known, NSSelectorFromString(name)) != NULL &&
                    !class_getInstanceMethod(object_getClass([NSObject class]), NSSelectorFromString(name));
    if (!is_known && [arguments count]) {
        name = [name stringByAppendingString:@":"];
        is_known = class_getInstanceMethod(known, NSSelectorFromString(name)) != NULL;
        // One that takes a single thing is asked of all of them at once.
        if ([arguments count] > 1) arguments = @[[NSExpression expressionForAggregate:arguments]];
    }
    if (!is_known)
        [NSException raise:NSInvalidArgumentException format:@"Unsupported function expression %@", name];
    return [self expressionForFunction:nil selectorName:name arguments:arguments];
}

#pragma mark What they are

- (NSExpressionType)expressionType {
    return _expressionType;
}
#define PART(type, name, condition, value) \
    -(type)name { \
        CHECK(condition, "an expression of this type has no such part"); \
        return value; \
    }
#define IS(kind) (_expressionType == NS##kind##ExpressionType)
// clang-format off
PART(id, constantValue, IS(ConstantValue), _value)
PART(NSString *, function, IS(Function), _name)
PART(NSString *, variable, IS(Variable) || IS(Subquery), _name)
PART(NSArray *, arguments, IS(Function) || IS(Block) || IS(KeyPath), _collection)
PART(id, collection, IS(Aggregate) || IS(Subquery), _collection)
PART(NSPredicate *, predicate, IS(Subquery) || IS(Conditional), _predicate)
PART(NSExpression *, leftExpression, IS(UnionSet) || IS(IntersectSet) || IS(MinusSet), _left)
PART(NSExpression *, rightExpression, IS(UnionSet) || IS(IntersectSet) || IS(MinusSet), _right)
PART(NSExpression *, trueExpression, IS(Conditional), _left)
PART(NSExpression *, falseExpression, IS(Conditional), _right)
PART(id, expressionBlock, IS(Block), _block)
// clang-format on
- (NSString *)keyPath {
    if (IS(KeyPath)) return _name;
    // One that starts from something else is a message to it.
    CHECK(IS(Function) && [_name isEqual:@"valueForKeyPath:"], "an expression of this type has no such part");
    return [[_collection objectAtIndex:0] constantValue];
}
- (NSExpression *)operand {
    if (IS(KeyPath)) return [NSExpression expressionForEvaluatedObject];
    CHECK(IS(Function), "an expression of this type has no such part");
    return _operand ? _operand : [NSExpression expressionForConstantValue:[_NSPredicateUtilities class]];
}
static BOOL same(id one, id other) { return one == other || [one isEqual:other]; }
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSExpression class]]) return NO;
    NSExpression *its = object;
    return _expressionType == its->_expressionType && same(_value, its->_value) && same(_name, its->_name) &&
           same(_collection, its->_collection) && same(_operand, its->_operand) && same(_left, its->_left) &&
           same(_right, its->_right) && same(_predicate, its->_predicate) && _block == its->_block;
}
- (NSUInteger)hash {
    return _expressionType ^ [_value hash] ^ [_name hash] ^ [_collection hash];
}

#pragma mark What they come to

static NSMutableSet *set_of(id value) {
    if (![value isKindOfClass:[NSSet class]] && ![value isKindOfClass:[NSArray class]] &&
        ![value isKindOfClass:[NSOrderedSet class]] && ![value isKindOfClass:[NSDictionary class]])
        [NSException raise:NSInvalidArgumentException format:@"%@ is not a collection", value];
    return [NSMutableSet setWithArray:list(value)];
}
- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context {
    if (_isHeld)
        [NSException raise:NSInternalInconsistencyException
                    format:@"This expression has evaluation disabled: it came from an archive"];
    switch (_expressionType) {
    case NSConstantValueExpressionType: return _value;
    case NSEvaluatedObjectExpressionType: return object;
    case NSVariableExpressionType: {
        id value = [context objectForKey:_name];
        if (!value)
            [NSException raise:NSInvalidArgumentException
                        format:@"Can't get value for '%@' in bindings %@.", _name, context];
        return value == [NSNull null] ? nil : value;
    }
    case NSKeyPathExpressionType: return [object valueForKeyPath:_name];
    case NSAggregateExpressionType: {
        NSMutableArray *values = [NSMutableArray array];
        for (NSExpression *one in _collection) {
            id value = [one isKindOfClass:[NSExpression class]] ? [one expressionValueWithObject:object context:context]
                                                                : one;
            [values addObject:value ? value : [NSNull null]];
        }
        return values;
    }
    case NSUnionSetExpressionType:
    case NSIntersectSetExpressionType:
    case NSMinusSetExpressionType: {
        NSMutableSet *left = set_of([_left expressionValueWithObject:object context:context]);
        NSMutableSet *right = set_of([_right expressionValueWithObject:object context:context]);
        if (IS(UnionSet)) [left unionSet:right];
        if (IS(IntersectSet)) [left intersectSet:right];
        if (IS(MinusSet)) [left minusSet:right];
        return left;
    }
    case NSConditionalExpressionType:
        return [[_predicate evaluateWithObject:object substitutionVariables:context] ? _left : _right
            expressionValueWithObject:object context:context];
    case NSBlockExpressionType:
        return ((id(^)(id, NSArray *, NSMutableDictionary *))_block)(object, _collection, context);
    case NSSubqueryExpressionType: {
        NSMutableDictionary *inside = context ? [[context mutableCopy] autorelease] : [NSMutableDictionary dictionary];
        NSMutableArray *found = [NSMutableArray array];
        id collection = [_collection expressionValueWithObject:object context:context];
        for (id one in list(collection)) {
            [inside setObject:one forKey:_name];
            if ([_predicate evaluateWithObject:object substitutionVariables:inside]) [found addObject:one];
        }
        return found;
    }
    case NSFunctionExpressionType: break;
    default: ABSTRACT;
    }

    // A message, whose arguments and answer are objects.
    id target = _operand ? [_operand expressionValueWithObject:object context:context] : [_NSPredicateUtilities class];
    if (!target) return nil;
    SEL selector = NSSelectorFromString(_name);
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    if (!signature) [target doesNotRecognizeSelector:selector];
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    NSUInteger count = [_collection count];
    CHECK(count + 2 == [signature numberOfArguments], "a function is not given as many arguments as it takes");
    [invocation setSelector:selector];
    for (NSUInteger at = 0; at < count; at++) {
        id value = [[_collection objectAtIndex:at] expressionValueWithObject:object context:context];
        const char *type = [signature getArgumentTypeAtIndex:at + 2];
        if (*type == '@' || *type == '#') {
            [invocation setArgument:&value atIndex:(NSInteger)at + 2];
            continue;
        }
        NSUInteger size;
        NSGetSizeAndAlignment(type, &size, NULL);
        CHECK(size <= 8 && [value isKindOfClass:[NSNumber class]], "a function takes what is not an object");
        double real = [value doubleValue];
        float small = [value floatValue];
        long long whole = [value longLongValue];
        [invocation setArgument:*type == 'd' ? (void *)&real : *type == 'f' ? (void *)&small : (void *)&whole
                        atIndex:(NSInteger)at + 2];
    }
    [invocation invokeWithTarget:target];
    const char *type = [signature methodReturnType];
    if (*type == 'v') return nil;
    NSUInteger size = [signature methodReturnLength];
    if (*type == '@' || *type == '#') {
        id answer = nil;
        [invocation getReturnValue:&answer];
        return answer;
    }
    char answer[size ? size : 1];
    [invocation getReturnValue:answer];
    return strlen(type) == 1 && strchr("cCsSiIlLqQfdB", *type)
               ? [[(id)[NSNumber alloc] initWithBytes:answer objCType:type] autorelease]
               : [NSValue valueWithBytes:answer objCType:type];
}

#pragma mark As text

static NSString *quoted(NSString *text) {
    text = [text stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    text = [text stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    text = [text stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"];
    text = [text stringByReplacingOccurrencesOfString:@"\t" withString:@"\\t"];
    return [NSString stringWithFormat:@"\"%@\"", text];
}
static NSString *constant(id value) {
    if (!value || value == [NSNull null]) return @"nil";
    if ([value isKindOfClass:[NSString class]]) return quoted(value);
    if ([value isKindOfClass:[NSNumber class]]) return [value description];
    if ([value isKindOfClass:[NSDate class]])
        return [NSString stringWithFormat:@"CAST(%f, \"NSDate\")", [value timeIntervalSinceReferenceDate]];
    if ([value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSSet class]] ||
        [value isKindOfClass:[NSOrderedSet class]]) {
        NSMutableArray *parts = [NSMutableArray array];
        for (id one in value) [parts addObject:constant(one)];
        return [NSString stringWithFormat:@"{%@}", [parts componentsJoinedByString:@", "]];
    }
    return [value description];
}
static NSString *named(NSString *path) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *one in [path componentsSeparatedByString:@"."])
        [names addObject:_NSIsPredicateWord([one uppercaseString]) ? [@"#" stringByAppendingString:one] : one];
    return [names componentsJoinedByString:@"."];
}
- (NSString *)description {
    return [self _formatInside:NO];
}
- (NSString *)_formatInside:(BOOL)inside {
    switch (_expressionType) {
    case NSConstantValueExpressionType: return constant(_value);
    case NSEvaluatedObjectExpressionType: return @"SELF";
    case NSAnyKeyExpressionType: return @"ANYKEY";
    case NSVariableExpressionType: return [@"$" stringByAppendingString:_name];
    case NSKeyPathExpressionType: return named(_name);
    case NSBlockExpressionType: return [NSString stringWithFormat:@"BLOCK(%p, %@)", _block, _collection];
    case NSSubqueryExpressionType:
        return [NSString stringWithFormat:@"SUBQUERY(%@, $%@, %@)", _collection, _name, [_predicate predicateFormat]];
    case NSConditionalExpressionType:
        return [NSString stringWithFormat:@"TERNARY(%@, %@, %@)", [_predicate predicateFormat], _left, _right];
    case NSUnionSetExpressionType:
    case NSIntersectSetExpressionType:
    case NSMinusSetExpressionType:
        return [NSString stringWithFormat:inside ? @"(%@ %@ %@)" : @"%@ %@ %@", [_left _formatInside:YES],
                                          IS(UnionSet) ? @"UNION" : IS(MinusSet) ? @"MINUS" : @"INTERSECT",
                                          [_right _formatInside:YES]];
    default: break;
    }
    NSMutableArray *parts = [NSMutableArray array];
    for (id one in _collection)
        [parts addObject:[one isKindOfClass:[NSExpression class]] ? [one _formatInside:NO] : constant(one)];
    NSString *all = [parts componentsJoinedByString:@", "];
    if (IS(Aggregate)) return [NSString stringWithFormat:@"{%@}", all];
    if (_operand) {
        if ([_name isEqual:@"valueForKeyPath:"] && [[_collection firstObject] expressionType] == 0)
            return [NSString stringWithFormat:@"%@.%@", [_operand _formatInside:YES],
                                              named([[_collection firstObject] constantValue])];
        return [NSString stringWithFormat:[parts count] ? @"FUNCTION(%@, \"%@\" , %@)" : @"FUNCTION(%@, \"%@\")",
                                          _operand, _name, all];
    }
    NSString *sign = [@{
        @"add:to:": @"+",
        @"from:subtract:": @"-",
        @"multiply:by:": @"*",
        @"divide:by:": @"/",
        @"raise:toPower:": @"**",
        @"bitwiseAnd:with:": @"&",
        @"bitwiseOr:with:": @"|",
        @"bitwiseXor:with:": @"^",
        @"leftshift:by:": @"<<",
        @"rightshift:by:": @">>",
    } objectForKey:_name];
    if (sign)
        return [NSString stringWithFormat:inside ? @"(%@ %@ %@)" : @"%@ %@ %@",
                                          [[_collection objectAtIndex:0] _formatInside:YES], sign,
                                          [[_collection objectAtIndex:1] _formatInside:YES]];
    if ([_name isEqual:@"castObject:toType:"]) return [NSString stringWithFormat:@"CAST(%@)", all];
    if ([_name isEqual:@"objectFrom:withIndex:"]) {
        id index = [_collection objectAtIndex:1];
        NSString *text = [index description];
        for (NSString *one in @[@"FIRST", @"LAST", @"SIZE"])
            if ([index expressionType] == 0 && [[index constantValue] isEqual:one]) text = one;
        return [NSString stringWithFormat:@"%@[%@]", [[_collection objectAtIndex:0] _formatInside:YES], text];
    }
    return [NSString stringWithFormat:@"%@(%@)", _name, all];
}

#pragma mark Parts of a condition

- (NSExpression *)_replacing:(NSDictionary *)variables {
    if (IS(Variable)) {
        id value = [variables objectForKey:_name];
        if (!value) return self;
        return [value isKindOfClass:[NSExpression class]]
                   ? value : [NSExpression expressionForConstantValue:value == [NSNull null] ? nil : value];
    }
    NSExpression *made = make(_expressionType);
    // The variable of a question inside is its own.
    if (IS(Subquery) && [variables objectForKey:_name]) {
        NSMutableDictionary *others = [[variables mutableCopy] autorelease];
        [others removeObjectForKey:_name];
        made->_predicate = [[_predicate predicateWithSubstitutionVariables:others] retain];
    } else {
        made->_predicate = [[_predicate predicateWithSubstitutionVariables:variables] retain];
    }
    made->_value = [_value retain];
    made->_name = [_name retain];
    made->_block = [_block retain];
    made->_operand = [[_operand _replacing:variables] retain];
    made->_left = [[_left _replacing:variables] retain];
    made->_right = [[_right _replacing:variables] retain];
    if ([_collection isKindOfClass:[NSArray class]]) {
        NSMutableArray *parts = [NSMutableArray array];
        for (id one in _collection)
            [parts addObject:[one isKindOfClass:[NSExpression class]] ? [one _replacing:variables] : one];
        made->_collection = [parts copy];
    } else {
        made->_collection = [[_collection _replacing:variables] retain];
    }
    return made;
}
- (void)_forEachPart:(void (^)(id part))tell {
    if (_operand) tell(_operand);
    if (_left) tell(_left);
    if (_right) tell(_right);
    if (_predicate) tell(_predicate);
    if ([_collection isKindOfClass:[NSArray class]]) {
        for (id one in _collection)
            if ([one isKindOfClass:[NSExpression class]]) tell(one);
    } else if (_collection) {
        tell(_collection);
    }
}
- (void)_hold {
    _isHeld = YES;
}
- (void)allowEvaluation {
    _isHeld = NO;
    [self _forEachPart:^(id part) { [part allowEvaluation]; }];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(!_block, "a block can not be written down");
    [coder encodeInteger:(NSInteger)_expressionType forKey:@"NSExpressionType"];
    [coder encodeObject:_value forKey:@"NSConstantValue"];
    [coder encodeObject:_name forKey:@"NSName"];
    [coder encodeObject:_collection forKey:@"NSCollection"];
    [coder encodeObject:_operand forKey:@"NSOperand"];
    [coder encodeObject:_left forKey:@"NSLeftExpression"];
    [coder encodeObject:_right forKey:@"NSRightExpression"];
    [coder encodeObject:_predicate forKey:@"NSPredicate"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    Class class = [NSExpression class];
    if (!(self = [self initWithExpressionType:(NSExpressionType)[coder decodeIntegerForKey:@"NSExpressionType"]]))
        return nil;
    _value = [[coder _decodePartForKey:@"NSConstantValue"
                               classes:[NSNull class], [NSSet class], [NSOrderedSet class], [NSURL class],
                                       [NSUUID class], [NSValue class], nil] retain];
    _name = [[coder decodeObjectOfClass:[NSString class] forKey:@"NSName"] copy];
    _collection = [[coder decodeObjectOfClasses:[NSSet setWithObjects:class, [NSArray class], nil]
                                         forKey:@"NSCollection"] retain];
    _operand = [[coder decodeObjectOfClass:class forKey:@"NSOperand"] retain];
    _left = [[coder decodeObjectOfClass:class forKey:@"NSLeftExpression"] retain];
    _right = [[coder decodeObjectOfClass:class forKey:@"NSRightExpression"] retain];
    _predicate = [[coder decodeObjectOfClass:[NSPredicate class] forKey:@"NSPredicate"] retain];
    // The parts that each kind can not be without.
    BOOL is_list = [_collection isKindOfClass:[NSArray class]], is_whole;
    switch (_expressionType) {
    case NSConstantValueExpressionType:
    case NSEvaluatedObjectExpressionType:
    case NSAnyKeyExpressionType: is_whole = YES; break;
    case NSVariableExpressionType:
    case NSKeyPathExpressionType: is_whole = _name != nil; break;
    case NSAggregateExpressionType: is_whole = is_list; break;
    case NSFunctionExpressionType: is_whole = _name && is_list; break;
    case NSSubqueryExpressionType: is_whole = _name && _predicate && _collection && !is_list; break;
    case NSConditionalExpressionType: is_whole = _left && _right && _predicate; break;
    case NSUnionSetExpressionType:
    case NSIntersectSetExpressionType:
    case NSMinusSetExpressionType: is_whole = _left && _right; break;
    default: is_whole = NO; break;
    }
    if (!is_whole) {
        [self release];
        return nil;
    }
    _isHeld = [coder requiresSecureCoding];
    return self;
}
@end
