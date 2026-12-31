// SPDX-License-Identifier: Apache-2.0
// Numbers of ten.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) CHECK([(one) isEqual:(other)])
#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)

static NSDecimalNumber *of(NSString *text) { return [NSDecimalNumber decimalNumberWithString:text]; }
#define SAYS(number, text) \
    do { \
        NSString *its = [(number) description]; \
        if (![its isEqual:text]) NSLog(@"%@ and not %@", its, text); \
        IS(its, text); \
    } while (0)

static void text(void) {
    for (NSString *one in @[
             @"0", @"1", @"-1", @"0.1", @"-0.001", @"123.456", @"1000000", @"0.00000000000000000001",
             @"99999999999999999999999999999999999999", @"340282366920938463463374607431768211455"
         ])
        SAYS(of(one), one);
    SAYS(of(@"1.500"), @"1.5");
    SAYS(of(@"12e3"), @"12000");
    SAYS(of(@"-12.5E-3 and more"), @"-0.0125");
    SAYS(of(@".5"), @"0.5");
    SAYS(of(@"what"), @"NaN");
    SAYS(of(@"1e500"), @"NaN");
    SAYS([NSDecimalNumber decimalNumberWithString:@"3,25" locale:[NSLocale localeWithLocaleIdentifier:@"de_DE"]],
         @"3.25");
    IS([of(@"3.25") descriptionWithLocale:[NSLocale localeWithLocaleIdentifier:@"de_DE"]], @"3,25");
    SAYS([NSDecimalNumber decimalNumberWithMantissa:1234 exponent:-2 isNegative:YES], @"-12.34");
    // More digits than there is room for are rounded.
    SAYS(of(@"0.33333333333333333333333333333333333333333333333333"), @"0.333333333333333333333333333333333333333");
    SAYS(of(@"1.99999999999999999999999999999999999999999999999999"), @"2");
    SAYS([NSDecimalNumber numberWithDouble:0.1], @"0.1");
    SAYS([NSDecimalNumber numberWithInt:-7], @"-7");
    SAYS([NSDecimalNumber numberWithUnsignedLongLong:ULLONG_MAX], @"18446744073709551615");
}

static void calculate(void) {
    SAYS([of(@"0.1") decimalNumberByAdding:of(@"0.2")], @"0.3");
    SAYS([of(@"1") decimalNumberBySubtracting:of(@"1.0")], @"0");
    SAYS([of(@"-5") decimalNumberByAdding:of(@"3")], @"-2");
    SAYS([of(@"1e30") decimalNumberByAdding:of(@"1e-8")], @"1000000000000000000000000000000.00000001");
    SAYS([of(@"1.1") decimalNumberByMultiplyingBy:of(@"-1.1")], @"-1.21");
    SAYS([of(@"99999999999999999999") decimalNumberByMultiplyingBy:of(@"99999999999999999999")],
         @"9999999999999999999800000000000000000000");
    SAYS([of(@"1") decimalNumberByDividingBy:of(@"8")], @"0.125");
    SAYS([of(@"1") decimalNumberByDividingBy:of(@"3")], @"0.333333333333333333333333333333333333333");
    SAYS([of(@"2") decimalNumberByDividingBy:of(@"3")], @"0.66666666666666666666666666666666666667");
    SAYS([of(@"1.5") decimalNumberByRaisingToPower:3], @"3.375");
    SAYS([of(@"7") decimalNumberByRaisingToPower:0], @"1");
    SAYS([of(@"1.5") decimalNumberByMultiplyingByPowerOf10:-3], @"0.0015");
    THROWS([of(@"1") decimalNumberByDividingBy:[NSDecimalNumber zero]]);
    THROWS([[NSDecimalNumber maximumDecimalNumber] decimalNumberByMultiplyingBy:of(@"10")]);
    THROWS([of(@"1e-100") decimalNumberByMultiplyingBy:of(@"1e-100")]);

    NSString *wanted[4][5] = {
        {@"2.3", @"2.3", @"-2.3", @"-2.3", @"2.4"},
        {@"2.2", @"2.2", @"-2.3", @"-2.3", @"2.3"},
        {@"2.3", @"2.3", @"-2.2", @"-2.2", @"2.4"},
        {@"2.2", @"2.3", @"-2.2", @"-2.3", @"2.4"},
    };
    NSArray *given = @[ @"2.25", @"2.251", @"-2.25", @"-2.251", @"2.35" ];
    for (NSRoundingMode mode = NSRoundPlain; mode <= NSRoundBankers; mode++) {
        NSDecimalNumberHandler *handler = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:mode
                                                                                                 scale:1
                                                                                      raiseOnExactness:NO
                                                                                       raiseOnOverflow:NO
                                                                                      raiseOnUnderflow:NO
                                                                                   raiseOnDivideByZero:NO];
        for (int one = 0; one < 5; one++)
            SAYS([of(given[one]) decimalNumberByRoundingAccordingToBehavior:handler], wanted[mode][one]);
        IS([of(@"1") decimalNumberByDividingBy:[NSDecimalNumber zero] withBehavior:handler],
           [NSDecimalNumber notANumber]);
        SAYS([of(@"0.0001") decimalNumberByRoundingAccordingToBehavior:handler], mode == NSRoundUp ? @"0.1" : @"0");
    }
    NSDecimalNumberHandler *exact = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain
                                                                                           scale:2
                                                                                raiseOnExactness:YES
                                                                                 raiseOnOverflow:YES
                                                                                raiseOnUnderflow:YES
                                                                             raiseOnDivideByZero:YES];
    THROWS([of(@"1") decimalNumberByDividingBy:of(@"8") withBehavior:exact]);
    SAYS([of(@"1") decimalNumberByDividingBy:of(@"4") withBehavior:exact], @"0.25");
    NSDecimal hundreds, value = of(@"1250").decimalValue;
    NSDecimalRound(&hundreds, &value, -2, NSRoundPlain);
    IS(NSDecimalString(&hundreds, nil), @"1300");
    NSDecimal one = of(@"3").decimalValue, other = of(@"0.25").decimalValue;
    CHECK(NSDecimalNormalize(&one, &other, NSRoundPlain) == NSCalculationNoError);
    CHECK(one._exponent == other._exponent && one._mantissa[0] == 300 && NSDecimalCompare(&one, &other) > 0);
    NSDecimalCompact(&one);
    CHECK(one._mantissa[0] == 3 && one._exponent == 0);
}

static void as_numbers(void) {
    CHECK([of(@"2") compare:@2] == NSOrderedSame && [of(@"2.5") compare:@2] == NSOrderedDescending);
    CHECK([@2 compare:of(@"2.5")] == NSOrderedAscending);
    IS(of(@"2"), @2);
    IS(@2.5, of(@"2.5"));
    CHECK(of(@"2.5").hash == [@2.5 hash] && of(@"2").hash == [@2 hash]);
    CHECK([of(@"-3") compare:of(@"-2")] == NSOrderedAscending && [of(@"-3") compare:of(@"2")] == NSOrderedAscending);
    CHECK(of(@"0.1").doubleValue == 0.1 && of(@"-7.9").intValue == -7 && of(@"0.4").boolValue);
    CHECK(of(@"9223372036854775807").longLongValue == LLONG_MAX);
    CHECK(of(@"18446744073709551615").unsignedLongLongValue == ULLONG_MAX);
    CHECK(isnan([NSDecimalNumber notANumber].doubleValue));
    NSScanner *scanner = [NSScanner scannerWithString:@" 12.75 left"];
    NSDecimal value;
    CHECK([scanner scanDecimal:&value] && [scanner scanString:@"left" intoString:NULL]);
    IS(NSDecimalString(&value, nil), @"12.75");
    NSDecimal same = [@12.75 decimalValue];
    CHECK(NSDecimalCompare(&value, &same) == NSOrderedSame);
    for (NSString *one in @[ @"-12.5", @"0", @"340282366920938463463374607431768211455" ]) {
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:of(one) requiringSecureCoding:YES error:NULL];
        SAYS([NSKeyedUnarchiver unarchivedObjectOfClass:[NSDecimalNumber class] fromData:data error:NULL], one);
    }
    IS([(@[ of(@"3"), @1, of(@"2.5") ]) sortedArrayUsingSelector:@selector(compare:)], (@[ @1, of(@"2.5"), of(@"3") ]));
}

int bench_main(void) {
    @autoreleasepool {
        text();
        calculate();
        as_numbers();
    }
    return 0;
}
