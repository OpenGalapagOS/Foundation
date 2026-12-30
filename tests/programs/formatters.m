// SPDX-License-Identifier: Apache-2.0
// Numbers and dates as text, as Foundation has them.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(string, wanted) \
	do { \
		NSString *is = (string); \
		if (![is isEqual:(wanted)]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [(wanted) UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)

static void numbers(void)
{
	NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
	formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
	IS([formatter stringFromNumber:@1234.56], @"1235");
	SAME(formatter.numberStyle, NSNumberFormatterNoStyle);
	formatter.numberStyle = NSNumberFormatterDecimalStyle;
	IS([formatter stringFromNumber:@1234567.891], @"1,234,567.891");
	IS([formatter stringFromNumber:@-0.5], @"-0.5");
	SAME(formatter.maximumFractionDigits, 3);
	CHECK(formatter.usesGroupingSeparator && formatter.groupingSize == 3);
	formatter.minimumFractionDigits = 2;
	formatter.maximumFractionDigits = 2;
	IS([formatter stringFromNumber:@12], @"12.00");
	formatter.roundingMode = NSNumberFormatterRoundDown;
	IS([formatter stringFromNumber:@1.999], @"1.99");
	IS([formatter stringFromNumber:@(NAN)], @"NaN");
	formatter.positivePrefix = @"+";
	IS([formatter stringFromNumber:@3], @"+3.00");
	IS([formatter stringFromNumber:@(-INFINITY)], @"-∞");

	formatter = [formatter copy];
	formatter.numberStyle = NSNumberFormatterCurrencyStyle;
	formatter.positivePrefix = nil;
	IS([formatter stringFromNumber:@1234.5], @"$1,234.50");
	formatter.currencyCode = @"EUR";
	IS([formatter stringFromNumber:@2], @"€2.00");
	formatter.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
	formatter.currencyCode = nil;
	IS([formatter stringFromNumber:@1234567], @"₩1,234,567");
	formatter.numberStyle = NSNumberFormatterPercentStyle;
	IS([formatter stringFromNumber:@0.42], @"42%");
	formatter.numberStyle = NSNumberFormatterSpellOutStyle;
	formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
	IS([formatter stringFromNumber:@21], @"twenty-one");
	formatter.numberStyle = NSNumberFormatterOrdinalStyle;
	IS([formatter stringFromNumber:@22], @"22nd");

	NSNumberFormatter *own = [[NSNumberFormatter alloc] init];
	own.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
	own.positiveFormat = @"#,##0.0 m";
	IS([own stringFromNumber:@1234.56], @"1,234.6 m");
	IS([own stringFromNumber:@-1], @"-1.0 m");
	own.format = @"0.00;none;(0.00)";
	IS([own stringFromNumber:@-1.5], @"(1.50)");
	IS([own stringFromNumber:@0], @"none");
	IS([own stringForObjectValue:nil], @"");

	NSNumberFormatter *reads = [[NSNumberFormatter alloc] init];
	reads.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
	reads.numberStyle = NSNumberFormatterDecimalStyle;
	CHECK([reads numberFromString:@"1.234,5"].doubleValue == 1234.5);
	CHECK([reads numberFromString:@"12 finches"] == nil && [reads numberFromString:@"x"] == nil);
	CHECK([[reads numberFromString:@"42"] isEqual:@42]);
	reads.maximum = @10;
	CHECK([reads numberFromString:@"11"] == nil && [reads numberFromString:@"9"]);
	NSRange range = NSMakeRange(2, 3);
	id value = nil;
	NSError *error = nil;
	CHECK([reads getObjectValue:&value forString:@"a 7 b" range:&range error:&error] && [value isEqual:@7]);
	CHECK(range.location == 2 && range.length == 1);
	CHECK(![reads getObjectValue:&value forString:@"b" range:NULL error:&error] && error.code == NSFormattingError);
}

static void dates(void)
{
	NSDate *date = [NSDate dateWithTimeIntervalSince1970:1798623660]; // 2026-12-30 09:41
	NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
	formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
	formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
	formatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss.SSS ZZZZZ EEE";
	IS([formatter stringFromDate:date], @"2026-12-30T09:41:00.000 Z Wed");
	formatter.timeZone = [NSTimeZone timeZoneWithName:@"Pacific/Galapagos"];
	formatter.dateFormat = @"d MMMM y, h:mm a";
	IS([formatter stringFromDate:date], @"30 December 2026, 3:41 AM");
	CHECK([[formatter dateFromString:@"30 December 2026, 3:41 AM"] isEqual:date]);
	CHECK([formatter dateFromString:@"30 Finch 2026"] == nil);
	IS(formatter.dateFormat, @"d MMMM y, h:mm a");
	formatter.AMSymbol = @"in the morning";
	IS([formatter stringFromDate:date], @"30 December 2026, 3:41 in the morning");
	IS(formatter.weekdaySymbols[1], @"Monday");

	formatter = [[NSDateFormatter alloc] init];
	formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:9 * 3600];
	formatter.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
	formatter.dateStyle = NSDateFormatterLongStyle;
	formatter.timeStyle = NSDateFormatterShortStyle;
	IS([formatter stringFromDate:date], @"2026년 12월 30일 오후 6:41");
	formatter.timeStyle = NSDateFormatterNoStyle;
	IS([[formatter copy] stringFromDate:date], @"2026년 12월 30일");
	[formatter setLocalizedDateFormatFromTemplate:@"MMMdE"];
	IS([formatter stringFromDate:date], @"12월 30일 (수)");
	NSLocale *english = [NSLocale localeWithLocaleIdentifier:@"en_US"];
	IS([NSDateFormatter dateFormatFromTemplate:@"yMMMd" options:0 locale:english], @"MMM d, y");
	NSDateFormatter *era = [[NSDateFormatter alloc] init];
	era.locale = english;
	era.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierJapanese];
	era.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
	era.dateFormat = @"G y";
	IS([era stringFromDate:date], @"Reiwa 8");

	NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
	IS([iso stringFromDate:date], @"2026-12-30T09:41:00Z");
	CHECK([[iso dateFromString:@"2026-12-30T09:41:00Z"] isEqual:date] && ![iso dateFromString:@"yesterday"]);
	CHECK([[iso dateFromString:@"2026-12-30T18:41:00+09:00"] isEqual:date]);
	iso.formatOptions |= NSISO8601DateFormatWithFractionalSeconds;
	iso.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:-6 * 3600];
	IS([iso stringFromDate:date], @"2026-12-30T03:41:00.000-06:00");
	IS([NSISO8601DateFormatter stringFromDate:date timeZone:iso.timeZone
		formatOptions:NSISO8601DateFormatWithFullDate], @"2026-12-30");
}

static void more(void)
{
	NSLocale *english = [NSLocale localeWithLocaleIdentifier:@"en_US"], *korean = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
	NSDate *date = [NSDate dateWithTimeIntervalSince1970:1798623660], *later = [date dateByAddingTimeInterval:7200];
	NSListFormatter *list = [[NSListFormatter alloc] init];
	list.locale = english;
	IS([list stringFromItems:(@[@"a", @"b", @"c"])], @"a, b, and c");
	IS([list stringFromItems:@[@1]], @"1");
	list.locale = korean;
	IS([list stringFromItems:(@[@"갈라", @"핀치"])], @"갈라 및 핀치");

	NSRelativeDateTimeFormatter *relative = [[NSRelativeDateTimeFormatter alloc] init];
	relative.locale = english;
	IS([relative localizedStringForDate:later relativeToDate:date], @"in 2 hours");
	IS([relative localizedStringForDate:date relativeToDate:[date dateByAddingTimeInterval:86400]], @"1 day ago");
	relative.dateTimeStyle = NSRelativeDateTimeFormatterStyleNamed;
	IS([[relative copy] localizedStringForDate:date relativeToDate:[date dateByAddingTimeInterval:86400]],
		@"yesterday");

	NSDateIntervalFormatter *interval = [[NSDateIntervalFormatter alloc] init];
	interval.locale = korean;
	interval.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
	interval.dateStyle = NSDateIntervalFormatterNoStyle;
	interval.timeStyle = NSDateIntervalFormatterShortStyle;
	IS([interval stringFromDate:date toDate:later], @"오전 9:41 ~ 11:41");
	IS([interval stringFromDateInterval:[[NSDateInterval alloc] initWithStartDate:date endDate:later]],
		@"오전 9:41 ~ 11:41");
}

int bench_main(void)
{
	@autoreleasepool {
		numbers();
		dates();
		more();
	}
	return bench_wrong;
}
