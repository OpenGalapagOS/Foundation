// SPDX-License-Identifier: Apache-2.0
// Decimal numbers out of text.
#import "common.h"

// Reads digits, a point and an exponent from a place in a text. Gives the place after, or the same when there is none.
__attribute__((visibility("hidden"))) NSUInteger _NSDecimalRead(NSString *string, NSUInteger at, id locale,
                                                                NSDecimal *result);
__attribute__((visibility("hidden"))) NSString *_NSDecimalPoint(id locale);
