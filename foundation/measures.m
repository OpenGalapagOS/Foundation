// SPDX-License-Identifier: Apache-2.0
// Numbers with units as text, which ICU knows for every language.
#import "measures.h"
#include <_foundation_unicode/ufieldpositer.h>
#include <math.h>

NSNumberFormatter *_NSDecimalFormatter(NSLocale *locale) {
    NSNumberFormatter *numbers = [[[NSNumberFormatter alloc] init] autorelease];
    if (locale) [numbers setLocale:locale];
    [numbers setNumberStyle:NSNumberFormatterDecimalStyle];
    return numbers;
}
static UAMeasureFormat *open_format(NSLocale *locale, UAMeasureFormatWidth width) {
    UErrorCode status = U_ZERO_ERROR;
    UAMeasureFormat *format = uameasfmt_open([[locale localeIdentifier] UTF8String], width, NULL, &status);
    return U_FAILURE(status) ? NULL : format;
}
// The whole text of a measurement, and where in it the number is.
static NSString *whole_text(NSLocale *locale, UAMeasureFormatWidth width, double value, UAMeasureUnit unit,
                            NSRange *number) {
    NSString *whole = nil;
    UAMeasureFormat *format = open_format(locale, width);
    if (!format) return nil;
    // A sign is the number's, wherever its formatter puts it.
    UAMeasure measure = {fabs(value), unit};
    UErrorCode status = U_ZERO_ERROR;
    UFieldPositionIterator *fields = ufieldpositer_open(&status);
    ICU_TEXT(whole, uameasfmt_formatMultipleForFields(format, &measure, 1, characters, room, fields, &status));
    *number = NSMakeRange(0, 0);
    int32_t start, end;
    for (int32_t field; whole && (field = ufieldpositer_next(fields, &start, &end)) >= 0;)
        if (field & UAMEASFMT_NUMERIC_FIELD_FLAG) *number = NSMakeRange((NSUInteger)start, (NSUInteger)(end - start));
    ufieldpositer_close(fields);
    uameasfmt_close(format);
    return whole;
}
NSString *_NSMeasured(NSLocale *locale, UAMeasureFormatWidth width, NSNumberFormatter *numbers, double value,
                      UAMeasureUnit unit) {
    // The form of the unit goes by the number that is seen, not by what was rounded away.
    NSString *number = [numbers stringFromNumber:@(value)];
    NSNumber *seen = [numbers numberFromString:number];
    NSRange range;
    NSString *whole = whole_text(locale, width, seen ? [seen doubleValue] : value, unit, &range);
    return whole ? [whole stringByReplacingCharactersInRange:range withString:number] : number;
}
NSString *_NSUnitWith(NSLocale *locale, UAMeasureFormatWidth width, double value, UAMeasureUnit unit) {
    NSRange range;
    NSString *whole = whole_text(locale, width, value, unit, &range);
    return [[whole stringByReplacingCharactersInRange:range withString:@""]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
}
NSString *_NSUnitName(NSLocale *locale, UAMeasureFormatWidth width, UAMeasureUnit unit) {
    UAMeasureFormat *format = open_format(locale, width);
    NSString *name = nil;
    if (!format) return nil;
    ICU_TEXT(name, uameasfmt_getUnitName(format, unit, characters, room, &status));
    uameasfmt_close(format);
    return name;
}
int _NSUnitsForUsage(NSLocale *locale, const char *category, const char *usage, UAMeasureUnit *units, int room) {
    UErrorCode status = U_ZERO_ERROR;
    int count =
        uameasfmt_getUnitsForUsage([[locale localeIdentifier] UTF8String], category, usage, units, room, &status);
    return U_FAILURE(status) ? 0 : count;
}
