// SPDX-License-Identifier: Apache-2.0
// Numbers of ten, as people write them. Every calculation is done whole in more words than its result has room for,
// and then rounded once.
#import "decimal.h"

typedef unsigned __int128 whole;
enum { WORDS = 36 };
// A large whole number, the lowest word first, times a power of ten.
struct large {
    uint32_t words[WORDS];
    int exponent;
    BOOL negative;
};

static whole mantissa(const NSDecimal *number) {
    whole value = 0;
    for (int one = (int)number->_length - 1; one >= 0; one--) value = value << 16 | number->_mantissa[one];
    return value;
}
static void set(NSDecimal *result, whole value, int exponent, BOOL negative) {
    memset(result, 0, sizeof(*result));
    // Without the zeros at the end, so that equal numbers are written the same.
    while (value && exponent < 127 && value % 10 == 0) {
        value /= 10;
        exponent++;
    }
    result->_isCompact = 1;
    if (!value) return;
    result->_exponent = exponent;
    result->_isNegative = negative;
    for (; value; value >>= 16) result->_mantissa[result->_length++] = (unsigned short)value;
}
static void set_nan(NSDecimal *result) {
    memset(result, 0, sizeof(*result));
    result->_isNegative = 1;
}

static void load(struct large *number, whole value) {
    memset(number->words, 0, sizeof(number->words));
    for (int one = 0; one < 4; one++) number->words[one] = (uint32_t)(value >> (32 * one));
}
static void times(struct large *number, uint32_t by, uint32_t plus) {
    uint64_t carry = plus;
    for (int one = 0; one < WORDS; one++) {
        carry += (uint64_t)number->words[one] * by;
        number->words[one] = (uint32_t)carry;
        carry >>= 32;
    }
}
static uint32_t over(struct large *number, uint32_t by) {
    uint64_t rest = 0;
    for (int one = WORDS - 1; one >= 0; one--) {
        rest = rest << 32 | number->words[one];
        number->words[one] = (uint32_t)(rest / by);
        rest %= by;
    }
    return (uint32_t)rest;
}
static void lift(struct large *number, int by) {
    number->exponent -= by;
    for (; by >= 9; by -= 9) times(number, 1000000000, 0);
    while (by-- > 0) times(number, 10, 0);
}
static int compare(const struct large *one, const struct large *other) {
    for (int word = WORDS - 1; word >= 0; word--)
        if (one->words[word] != other->words[word]) return one->words[word] < other->words[word] ? -1 : 1;
    return 0;
}
static BOOL fits(const struct large *number) {
    for (int word = 4; word < WORDS; word++)
        if (number->words[word]) return NO;
    return YES;
}
static whole low(const struct large *number) {
    whole value = 0;
    for (int one = 3; one >= 0; one--) value = value << 32 | number->words[one];
    return value;
}

// What was cut off at the end: the last digit of it, and whether there was more than nothing behind.
struct cut {
    uint32_t digit;
    BOOL more;
};
static void cut_digit(struct large *number, struct cut *cut) {
    cut->more = cut->more || cut->digit;
    cut->digit = over(number, 10);
    number->exponent++;
}
static BOOL round_up(struct cut cut, BOOL is_odd, BOOL negative, NSRoundingMode mode) {
    switch (mode) {
    case NSRoundDown: return negative && (cut.digit || cut.more);
    case NSRoundUp: return !negative && (cut.digit || cut.more);
    case NSRoundBankers: return cut.digit > 5 || (cut.digit == 5 && (cut.more || is_odd));
    default: return cut.digit >= 5;
    }
}
// Into the room there is. Digits are cut off until there is enough, or to the exponent that is asked for.
static NSCalculationError finish(NSDecimal *result, struct large *number, int least, NSRoundingMode mode) {
    struct cut cut = {0};
    BOOL was_something = !fits(number) || low(number);
    while (!fits(number) || number->exponent < least) {
        cut_digit(number, &cut);
        // Nothing but nothing is left, however far it goes.
        if (fits(number) && !low(number) && !cut.digit && number->exponent < least) {
            number->exponent = least;
            break;
        }
    }
    if (round_up(cut, number->words[0] & 1, number->negative, mode)) {
        times(number, 1, 1);
        // One too large by one digit ends with a digit that is known.
        if (!fits(number)) {
            struct cut next = {0};
            cut_digit(number, &next);
            if (round_up(next, number->words[0] & 1, number->negative, mode)) times(number, 1, 1);
        }
    }
    whole value = low(number);
    while (value && number->exponent > 127 && value <= (whole)-1 / 10) {
        value *= 10;
        number->exponent--;
    }
    if (value && number->exponent > 127) {
        set_nan(result);
        return NSCalculationOverflow;
    }
    set(result, value, number->exponent, number->negative);
    if (was_something && !value && least == -128) {
        set_nan(result);
        return NSCalculationUnderflow;
    }
    return cut.digit || cut.more ? NSCalculationLossOfPrecision : NSCalculationNoError;
}

#pragma mark Reading and writing

NSString *_NSDecimalPoint(id locale) {
    NSString *point = locale ? [locale objectForKey:NSLocaleDecimalSeparator] : nil;
    return [point length] ? point : @".";
}
NSUInteger _NSDecimalRead(NSString *string, NSUInteger at, id locale, NSDecimal *result) {
    unichar point = [_NSDecimalPoint(locale) characterAtIndex:0];
    NSUInteger length = [string length], digits = 0;
    struct large number = {0};
    struct cut cut = {0};
#define NEXT (at < length ? [string characterAtIndex:at] : 0)
    NSUInteger start = at;
    if (NEXT == '-' || NEXT == '+') number.negative = [string characterAtIndex:at++] == '-';
    for (BOOL is_part = NO;; at++) {
        unichar next = NEXT;
        if (next == point && !is_part) {
            is_part = YES;
            continue;
        }
        if (next < '0' || next > '9') break;
        digits++;
        // More digits than any number can keep only say whether there is more than nothing.
        if (number.words[WORDS / 2]) {
            cut.more = cut.more || next != '0';
            if (!is_part && number.exponent < 100000) number.exponent++;
        } else {
            times(&number, 10, next - '0');
            if (is_part) number.exponent--;
        }
    }
    if (!digits) return start;
    if (NEXT == 'e' || NEXT == 'E') {
        NSUInteger mark = at++;
        BOOL is_less = NEXT == '-';
        if (is_less || NEXT == '+') at++;
        int exponent = 0;
        NSUInteger first = at;
        for (; NEXT >= '0' && NEXT <= '9'; at++)
            if (exponent < 100000) exponent = exponent * 10 + ([string characterAtIndex:at] - '0');
        if (at == first)
            at = mark;
        else
            number.exponent += is_less ? -exponent : exponent;
    }
#undef NEXT
    if (cut.more) {
        times(&number, 10, 1);
        number.exponent--;
    }
    if (number.exponent < -2000) number.exponent = -2000;
    finish(result, &number, -128, NSRoundPlain);
    return at;
}
NSString *NSDecimalString(const NSDecimal *number, id locale) {
    if (NSDecimalIsNotANumber(number)) return @"NaN";
    char digits[40];
    int count = 0, exponent = number->_exponent;
    whole value = mantissa(number);
    if (!value) return @"0";
    for (; value; value /= 10) digits[count++] = '0' + (char)(value % 10);
    NSMutableString *text = [NSMutableString stringWithString:number->_isNegative ? @"-" : @""];
    if (count + exponent <= 0) [text appendString:@"0"];
    // From the highest place that has a digit, or the first after the point, down to the last.
    int top = count + exponent - 1;
    if (top < 0) top = -1;
    for (int place = top; place >= exponent || place >= 0; place--) {
        if (place == -1) [text appendString:_NSDecimalPoint(locale)];
        int which = place - exponent;
        [text appendFormat:@"%c", which >= 0 && which < count ? digits[which] : '0'];
    }
    return text;
}

#pragma mark Calculating

void NSDecimalCopy(NSDecimal *destination, const NSDecimal *source) { *destination = *source; }
void NSDecimalCompact(NSDecimal *number) {
    if (!NSDecimalIsNotANumber(number)) set(number, mantissa(number), number->_exponent, number->_isNegative);
}
// Two numbers with the same exponent, the lower of theirs.
static void align(const NSDecimal *one, const NSDecimal *other, struct large *a, struct large *b) {
    load(a, mantissa(one));
    load(b, mantissa(other));
    a->exponent = one->_exponent;
    b->exponent = other->_exponent;
    a->negative = one->_isNegative;
    b->negative = other->_isNegative;
    lift(a, a->exponent > b->exponent ? a->exponent - b->exponent : 0);
    lift(b, b->exponent > a->exponent ? b->exponent - a->exponent : 0);
}
NSComparisonResult NSDecimalCompare(const NSDecimal *one, const NSDecimal *other) {
    // What is no number is less than every number, and the same as itself.
    if (NSDecimalIsNotANumber(one)) return NSDecimalIsNotANumber(other) ? NSOrderedSame : NSOrderedAscending;
    if (NSDecimalIsNotANumber(other)) return NSOrderedDescending;
    struct large a, b;
    align(one, other, &a, &b);
    int result = compare(&a, &b);
    if (one->_isNegative != other->_isNegative)
        result = one->_isNegative ? -1 : 1;
    else if (one->_isNegative)
        result = -result;
    return result < 0 ? NSOrderedAscending : result ? NSOrderedDescending : NSOrderedSame;
}
void NSDecimalRound(NSDecimal *result, const NSDecimal *number, NSInteger scale, NSRoundingMode mode) {
    if (NSDecimalIsNotANumber(number) || scale == NSDecimalNoScale || -(NSInteger)number->_exponent <= scale) {
        *result = *number;
        return;
    }
    struct large value = {.exponent = number->_exponent, .negative = number->_isNegative};
    load(&value, mantissa(number));
    // To nothing it may well be rounded, which is no failure.
    int least = scale < -127 ? 127 : (int)-scale;
    if (least == -128) return (void)(*result = *number);
    finish(result, &value, least, mode);
}
NSCalculationError NSDecimalNormalize(NSDecimal *one, NSDecimal *other, NSRoundingMode mode) {
    if (NSDecimalIsNotANumber(one) || NSDecimalIsNotANumber(other)) return NSCalculationNoError;
    if (one->_exponent == other->_exponent) return NSCalculationNoError;
    NSDecimal *high = one->_exponent > other->_exponent ? one : other, *least = high == one ? other : one;
    whole value = mantissa(high);
    int exponent = high->_exponent, target = least->_exponent;
    while (exponent > target && value <= (whole)-1 / 10) {
        value *= 10;
        exponent--;
    }
#define PLACE(number, what, exponent_) \
    do { \
        whole its = what; \
        memset((number)->_mantissa, 0, sizeof((number)->_mantissa)); \
        (number)->_length = 0; \
        (number)->_isCompact = 0; \
        (number)->_exponent = exponent_; \
        for (; its; its >>= 16) (number)->_mantissa[(number)->_length++] = (unsigned short)its; \
        if (!(number)->_length) (number)->_isNegative = 0; \
    } while (0)
    PLACE(high, value, exponent);
    if (exponent == target) return NSCalculationNoError;
    // There is no room for all, so the one with the smaller parts loses some of them.
    struct large rest = {.exponent = target, .negative = least->_isNegative};
    struct cut cut = {0};
    load(&rest, mantissa(least));
    while (rest.exponent < exponent) cut_digit(&rest, &cut);
    if (round_up(cut, rest.words[0] & 1, rest.negative, mode)) times(&rest, 1, 1);
    PLACE(least, low(&rest), exponent);
#undef PLACE
    return cut.digit || cut.more ? NSCalculationLossOfPrecision : NSCalculationNoError;
}
#define NUMBERS(one, other) \
    if (NSDecimalIsNotANumber(one) || NSDecimalIsNotANumber(other)) { \
        set_nan(result); \
        return NSCalculationOverflow; \
    }
NSCalculationError NSDecimalAdd(NSDecimal *result, const NSDecimal *one, const NSDecimal *other, NSRoundingMode mode) {
    NUMBERS(one, other)
    struct large a, b;
    align(one, other, &a, &b);
    if (a.negative == b.negative) {
        uint64_t carry = 0;
        for (int word = 0; word < WORDS; word++) {
            carry += (uint64_t)a.words[word] + b.words[word];
            a.words[word] = (uint32_t)carry;
            carry >>= 32;
        }
        return finish(result, &a, -128, mode);
    }
    struct large *more = compare(&a, &b) < 0 ? &b : &a, *less = more == &a ? &b : &a;
    int64_t borrow = 0;
    for (int word = 0; word < WORDS; word++) {
        borrow += (int64_t)more->words[word] - less->words[word];
        more->words[word] = (uint32_t)borrow;
        borrow >>= 32;
    }
    return finish(result, more, -128, mode);
}
NSCalculationError NSDecimalSubtract(NSDecimal *result, const NSDecimal *one, const NSDecimal *other,
                                     NSRoundingMode mode) {
    NUMBERS(one, other)
    NSDecimal turned = *other;
    if (turned._length) turned._isNegative = !turned._isNegative;
    return NSDecimalAdd(result, one, &turned, mode);
}
NSCalculationError NSDecimalMultiply(NSDecimal *result, const NSDecimal *one, const NSDecimal *other,
                                     NSRoundingMode mode) {
    NUMBERS(one, other)
    struct large a, b, product = {.exponent = one->_exponent + other->_exponent,
                                  .negative = one->_isNegative != other->_isNegative};
    load(&a, mantissa(one));
    load(&b, mantissa(other));
    for (int low = 0; low < 4; low++) {
        uint64_t carry = 0;
        for (int high = 0; high < 4; high++) {
            carry += (uint64_t)a.words[low] * b.words[high] + product.words[low + high];
            product.words[low + high] = (uint32_t)carry;
            carry >>= 32;
        }
        product.words[low + 4] = (uint32_t)carry;
    }
    return finish(result, &product, -128, mode);
}
NSCalculationError NSDecimalDivide(NSDecimal *result, const NSDecimal *one, const NSDecimal *other,
                                   NSRoundingMode mode) {
    NUMBERS(one, other)
    whole by = mantissa(other);
    if (!by) {
        set_nan(result);
        return NSCalculationDivideByZero;
    }
    struct large number = {.exponent = one->_exponent - other->_exponent,
                           .negative = one->_isNegative != other->_isNegative};
    load(&number, mantissa(one));
    // Enough digits more than there is room for in the end.
    int exponent = number.exponent;
    number.exponent = 0;
    lift(&number, 80);
    number.exponent = exponent - 80;
    whole rest = 0;
    for (int bit = WORDS * 32 - 1; bit >= 0; bit--) {
        BOOL is_over = rest >> 127;
        uint32_t *word = &number.words[bit / 32], mask = 1U << (bit % 32);
        rest = rest << 1 | ((*word & mask) != 0);
        if (is_over || rest >= by) {
            rest -= by;
            *word |= mask;
        } else {
            *word &= ~mask;
        }
    }
    if (rest) {
        times(&number, 10, 1);
        number.exponent--;
    }
    return finish(result, &number, -128, mode);
}
NSCalculationError NSDecimalPower(NSDecimal *result, const NSDecimal *number, NSUInteger power, NSRoundingMode mode) {
    NUMBERS(number, number)
    NSDecimal value, base = *number;
    NSCalculationError worst = NSCalculationNoError;
    set(&value, 1, 0, NO);
    for (; power; power >>= 1) {
        NSCalculationError error = NSCalculationNoError;
        if (power & 1) error = NSDecimalMultiply(&value, &value, &base, mode);
        if (error > worst) worst = error;
        if (power > 1 && worst < NSCalculationUnderflow) {
            error = NSDecimalMultiply(&base, &base, &base, mode);
            if (error > worst) worst = error;
        }
        if (worst >= NSCalculationUnderflow) {
            set_nan(result);
            return worst;
        }
    }
    *result = value;
    return worst;
}
NSCalculationError NSDecimalMultiplyByPowerOf10(NSDecimal *result, const NSDecimal *number, short power,
                                                NSRoundingMode mode) {
    NUMBERS(number, number)
    struct large value = {.exponent = number->_exponent + power, .negative = number->_isNegative};
    load(&value, mantissa(number));
    return finish(result, &value, -128, mode);
}
