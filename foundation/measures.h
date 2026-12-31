// SPDX-License-Identifier: Apache-2.0
// Numbers with units as text, which ICU knows for every language.
#import "coder.h"
#include <_foundation_unicode/uameasureformat.h>

#define HIDDEN __attribute__((visibility("hidden")))
// What ICU does not know.
#define NONE ((UAMeasureUnit)-1)
HIDDEN UAMeasureUnit _NSMeasureUnitOf(NSUnit *unit);
HIDDEN NSUnit *_NSUnitOfMeasure(UAMeasureUnit unit);
static inline UAMeasureFormatWidth _NSWidthOf(NSFormattingUnitStyle style) {
    return style == NSFormattingUnitStyleShort ? UAMEASFMT_WIDTH_NARROW
           : style == NSFormattingUnitStyleLong ? UAMEASFMT_WIDTH_WIDE : UAMEASFMT_WIDTH_SHORT;
}
// One number and its unit. The number as its formatter writes it.
HIDDEN NSString *_NSMeasured(NSLocale *locale, UAMeasureFormatWidth width, NSNumberFormatter *numbers, double value,
                             UAMeasureUnit unit);
// The unit alone, as it stands with a number.
HIDDEN NSString *_NSUnitWith(NSLocale *locale, UAMeasureFormatWidth width, double value, UAMeasureUnit unit);
// And as it is called.
HIDDEN NSString *_NSUnitName(NSLocale *locale, UAMeasureFormatWidth width, UAMeasureUnit unit);
// The units that people in a place use for something.
HIDDEN int _NSUnitsForUsage(NSLocale *locale, const char *category, const char *usage, UAMeasureUnit *units, int room);
HIDDEN NSNumberFormatter *_NSDecimalFormatter(NSLocale *locale);
// The part of ICU's text that a call fills in, with as much room as it needs.
#define ICU_TEXT(result, call) \
    do { \
        int32_t room = 64, length; \
        UChar *characters = malloc(64 * sizeof(UChar)); \
        UErrorCode status = U_ZERO_ERROR; \
        while ((length = (call)) > room || status == U_BUFFER_OVERFLOW_ERROR) { \
            room = length + 1; \
            characters = reallocf(characters, (size_t)room * sizeof(UChar)); \
            status = U_ZERO_ERROR; \
        } \
        result = U_FAILURE(status) ? nil : [NSString stringWithCharacters:characters length:(NSUInteger)length]; \
        free(characters); \
    } while (0)
