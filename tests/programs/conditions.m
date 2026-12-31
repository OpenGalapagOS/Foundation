// SPDX-License-Identifier: Apache-2.0
// Conditions written as text, and what they say of objects.
#import <Foundation/Foundation.h>
#include <bench.h>

#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)
#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)

static NSDictionary *finch;
static BOOL holds(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSPredicate *predicate = [NSPredicate predicateWithFormat:format arguments:arguments];
    va_end(arguments);
    BOOL answer = [predicate evaluateWithObject:finch];
    // What is written out is read again as the same.
    NSPredicate *again = [NSPredicate predicateWithFormat:predicate.predicateFormat argumentArray:nil];
    if (![again.predicateFormat isEqual:predicate.predicateFormat])
        NSLog(@"%@ became %@", predicate.predicateFormat, again.predicateFormat);
    CHECK([again.predicateFormat isEqual:predicate.predicateFormat]);
    CHECK([again evaluateWithObject:finch] == answer);
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:predicate requiringSecureCoding:YES error:NULL];
    NSPredicate *read = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:data error:NULL];
    THROWS(@([read evaluateWithObject:finch]));
    [read allowEvaluation];
    if (![read isEqual:predicate]) NSLog(@"%@ is not %@", read, predicate);
    CHECK([read isEqual:predicate] && [read evaluateWithObject:finch] == answer);
    return answer;
}
static id value(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSExpression *expression = [NSExpression expressionWithFormat:format arguments:arguments];
    va_end(arguments);
    return [expression expressionValueWithObject:finch context:nil];
}

static void comparing(void) {
    CHECK(holds(@"name == 'Geospiza'") && !holds(@"name == 'geospiza'") && holds(@"name ==[c] 'geospiza'"));
    CHECK(holds(@"weight > 14 AND weight < 15.5") && holds(@"weight BETWEEN {14, 15}") &&
          !holds(@"weight BETWEEN {1, 2}"));
    CHECK(holds(@"%K = %@", @"name", @"Geospiza") && holds(@"eggs >= %d && eggs <= %ld", 4, 4L) &&
          holds(@"weight != %f", 2.5));
    CHECK(holds(@"NOT eggs == 3") && holds(@"!(eggs == 3 OR eggs == 5)") &&
          holds(@"eggs == 3 OR eggs == 4 AND eggs == 4"));
    CHECK(holds(@"color == nil") && !holds(@"name == NULL") && !holds(@"color > 3") && holds(@"color != 3"));
    CHECK(holds(@"TRUEPREDICATE") && !holds(@"FALSEPREDICATE") && holds(@"NOT FALSEPREDICATE"));
    CHECK(holds(@"alive == YES") && holds(@"alive == true") && !holds(@"alive == NO"));
    CHECK(holds(@"SELF.name == 'Geospiza'") && holds(@"nest.place == \"cactus\""));
    CHECK(holds(@"seen < %@", [NSDate dateWithTimeIntervalSinceReferenceDate:200.123457]) && holds(@"seen == CAST(100.5, 'NSDate')"));
    THROWS(@(holds(@"name > 3")));
}
static void texts(void) {
    CHECK(holds(@"name BEGINSWITH 'Geo'") && holds(@"name ENDSWITH[c] 'ZA'") && !holds(@"name BEGINSWITH 'eo'"));
    CHECK(holds(@"name CONTAINS 'spi'") && holds(@"'spi' IN name") && holds(@"name CONTAINS[cd] 'SPÍ'"));
    CHECK(holds(@"name LIKE 'G*z?'") && holds(@"name LIKE[c] '*SPI*'") && !holds(@"name LIKE 'G?z'") &&
          holds(@"name LIKE '*'"));
    CHECK(holds(@"name MATCHES 'G[a-z]+'") && !holds(@"name MATCHES 'G[a-z]'") && holds(@"name MATCHES[c] 'g|ge.*'"));
    CHECK(holds(@"said == 'a \"b\" \\\\ \\u00e9\\n'") && holds(@"said LIKE 'a*'"));
    CHECK(!holds(@"color BEGINSWITH 'r'") && !holds(@"color LIKE '*'"));
    THROWS(@(holds(@"eggs LIKE '4'")));
    THROWS(@(holds(@"name MATCHES '('")));
}
static void collections(void) {
    CHECK(holds(@"eggs IN {1, 2, 4}") && !holds(@"eggs IN %@", @[ @1, @2 ]) && holds(@"food CONTAINS 'seed'"));
    CHECK(holds(@"name IN[c] {'geospiza', 'x'}"));
    CHECK(holds(@"ANY food BEGINSWITH 'cac'") && !holds(@"ALL food BEGINSWITH 'cac'") && holds(@"NONE food == 'fish'"));
    CHECK(holds(@"ANY chicks.weight > 5") && holds(@"ALL chicks.weight > 1") && holds(@"SOME chicks.weight == 3"));
    CHECK(holds(@"food[0] == 'seed'") && holds(@"food[LAST] == 'cactus'") && holds(@"food[SIZE] == 3") &&
          holds(@"food[FIRST] == 'seed'"));
    CHECK(holds(@"food.@count == 3") && holds(@"chicks.@max.weight == 7") && holds(@"max(chicks.weight) == 7"));
    CHECK(holds(@"SUBQUERY(chicks, $x, $x.weight > 2 AND $x.name != 'b').@count == 1"));
    CHECK(holds(@"count(food UNION {'fish'}) == 4") && holds(@"count(food MINUS {'seed'}) == 2"));
    THROWS(@(holds(@"ANY name == 'x'")));
}
static void calculating(void) {
    IS(value(@"1 + 2 * 3"), @7);
    IS(value(@"(1 + 2) * 3"), @9);
    IS(value(@"10 - 4 - 3"), @3);
    IS(value(@"2 ** 3 ** 2"), @512);
    IS(value(@"7 / 2"), @3);
    IS(value(@"7 / 2.0"), @3.5);
    IS(value(@"-3 + -weight"), @(-17.5));
    IS(value(@"0x1F | 0b100000"), @63);
    IS(value(@"6 & 3"), @2);
    IS(value(@"1 << 4"), @16);
    IS(value(@"sum({1, 2, 3.5})"), @6.5);
    IS(value(@"sum(1, 2)"), @3);
    IS(value(@"average({1, 2, 6})"), @3);
    IS(value(@"median({5, 1, 3})"), @3);
    IS(value(@"stddev({2, 4, 4, 4, 5, 5, 7, 9})"), @2);
    IS(value(@"min({3, 1, 2})"), @1);
    IS(value(@"mode({1, 2, 2})"), @[ @2 ]);
    IS(value(@"modulus:by:(7, 4)"), @3);
    IS(value(@"sqrt(16)"), @4);
    IS(value(@"floor(-2.5)"), @(-3));
    IS(value(@"abs(-4)"), @4);
    IS(value(@"uppercase(name)"), @"GEOSPIZA");
    IS(value(@"FUNCTION(name, 'substringFromIndex:', 6)"), @"za");
    IS(value(@"FUNCTION(name, 'length')"), @8);
    IS(value(@"TERNARY(eggs > 3, 'many', 'few')"), @"many");
    IS(value(@"CAST('12.5', 'NSNumber')"), @12.5);
    IS(value(@"%@ + 0.2", [NSDecimalNumber decimalNumberWithString:@"0.1"]),
       [NSDecimalNumber decimalNumberWithString:@"0.3"]);
    IS(value(@"9223372036854775807 + 1"), @9223372036854775808.0);
    THROWS(value(@"1 / 0"));
    THROWS(value(@"what(3)"));
    IS([[NSExpression expressionWithFormat:@"(a + b) * c"] description], @"(a + b) * c");
}
static void writing(void) {
#define SAYS(given, text) IS([[NSPredicate predicateWithFormat:given argumentArray:nil] predicateFormat], text)
    SAYS(@"a=1 and (b<>2 or c=<3)", @"a == 1 AND (b != 2 OR c <= 3)");
    SAYS(@"not a contains[cd] 'x'", @"NOT a CONTAINS[cd] \"x\"");
    SAYS(@"any a.b in {1,'two',$three}", @"ANY a.b IN {1, \"two\", $three}");
    SAYS(@"#size > 3", @"#size > 3");
    SAYS(@"((a == 1))", @"a == 1");
    THROWS([NSPredicate predicateWithFormat:@"a =="]);
    THROWS([NSPredicate predicateWithFormat:@"a == 1 b"]);
    THROWS([NSPredicate predicateWithFormat:@"(a == 1"]);
    THROWS([NSPredicate predicateWithFormat:@"a == 'x"]);
    THROWS([NSPredicate predicateWithFormat:@"a == %@" argumentArray:@[]]);
    THROWS([NSPredicate predicateWithFormat:@""]);
}
static void making(void) {
    NSPredicate *open = [NSPredicate predicateWithFormat:@"eggs == $count"];
    THROWS(@([open evaluateWithObject:finch]));
    CHECK([open evaluateWithObject:finch substitutionVariables:@{@"count" : @4}]);
    NSPredicate *closed = [open predicateWithSubstitutionVariables:@{@"count" : @4}];
    CHECK([closed evaluateWithObject:finch]);
    IS(closed.predicateFormat, @"eggs == 4");
    NSPredicate *block = [NSPredicate
        predicateWithBlock:^BOOL(id object, NSDictionary *bindings) { return [object[@"eggs"] intValue] == 4; }];
    CHECK([block evaluateWithObject:finch]);
    NSComparisonPredicate *made =
        [NSComparisonPredicate predicateWithLeftExpression:[NSExpression expressionForKeyPath:@"name"]
                                           rightExpression:[NSExpression expressionForConstantValue:@"Geospiza"]
                                            customSelector:@selector(isEqualToString:)];
    CHECK([made evaluateWithObject:finch] && made.customSelector == @selector(isEqualToString:));
    NSCompoundPredicate *both = [NSCompoundPredicate andPredicateWithSubpredicates:@[ made, block ]];
    CHECK([both evaluateWithObject:finch] && both.subpredicates.count == 2);
    CHECK([[NSCompoundPredicate andPredicateWithSubpredicates:@[]] evaluateWithObject:nil]);
    CHECK(![[NSCompoundPredicate orPredicateWithSubpredicates:@[]] evaluateWithObject:nil]);

    NSArray *names = @[ @"ara", @"booby", @"cormorant" ];
    NSPredicate *longer = [NSPredicate predicateWithFormat:@"length > 3"];
    IS([names filteredArrayUsingPredicate:longer], (@[ @"booby", @"cormorant" ]));
    NSMutableArray *some = [names mutableCopy];
    [some filterUsingPredicate:[NSPredicate predicateWithFormat:@"SELF CONTAINS 'o'"]];
    CHECK(some.count == 2);
    NSMutableSet *set = [NSMutableSet setWithArray:names];
    [set filterUsingPredicate:longer];
    CHECK(set.count == 2 &&
          [[NSOrderedSet orderedSetWithArray:names] filteredOrderedSetUsingPredicate:longer].count == 2);
    id answer = [[NSExpression
        expressionForBlock:^id(id object, NSArray *parts, NSMutableDictionary *context) { return @(parts.count); }
                 arguments:@[ [NSExpression expressionForEvaluatedObject] ]] expressionValueWithObject:nil context:nil];
    IS(answer, @1);
}

int bench_main(void) {
    @autoreleasepool {
        finch = @{
            @"name" : @"Geospiza",
            @"weight" : @14.5,
            @"eggs" : @4,
            @"alive" : @YES,
            @"said" : @"a \"b\" \\ é\n",
            @"seen" : [NSDate dateWithTimeIntervalSinceReferenceDate:100.5],
            @"nest" : @{@"place" : @"cactus"},
            @"food" : @[ @"seed", @"fruit", @"cactus" ],
            @"chicks" : @[ @{@"name" : @"a",
                             @"weight" : @3},
                           @{@"name" : @"b",
                             @"weight" : @7} ],
        };
        comparing();
        texts();
        collections();
        calculating();
        writing();
        making();
    }
    return 0;
}
