// SPDX-License-Identifier: Apache-2.0
// Calendars as Foundation has them.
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
#define DAY(date, wanted) IS((date).description, @wanted " +0000")

static NSCalendar *calendar;
static NSDate *at(NSInteger year, NSInteger month, NSInteger day, NSInteger hour, NSInteger minute)
{
	return [calendar dateWithEra:1 year:year month:month day:day hour:hour minute:minute second:0 nanosecond:0];
}

static void values(void)
{
	NSDate *date = at(2026, 12, 30, 9, 41);
	DAY(date, "2026-12-30 09:41:00");
	NSDateComponents *its = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitWeekday |
		NSCalendarUnitWeekOfYear | NSCalendarUnitMinute | NSCalendarUnitTimeZone fromDate:date];
	SAME(its.year, 2026);
	SAME(its.month, 12);
	SAME(its.weekday, 4);
	SAME(its.minute, 41);
	SAME(its.day, NSDateComponentUndefined);
	IS(its.timeZone.name, @"GMT");
	CHECK([its isEqual:[its copy]] && !its.calendar && !its.leapMonth);
	SAME([calendar component:NSCalendarUnitWeekOfYear fromDate:date], 1);
	NSInteger hour, second, year;
	[calendar getHour:&hour minute:NULL second:&second nanosecond:NULL fromDate:date];
	CHECK(hour == 9 && second == 0);
	[calendar getEra:NULL yearForWeekOfYear:&year weekOfYear:NULL weekday:NULL fromDate:date];
	SAME(year, 2027);

	NSDateComponents *parts = [[NSDateComponents alloc] init];
	parts.year = 2024;
	parts.month = 2;
	parts.day = 29;
	CHECK([parts isValidDateInCalendar:calendar] && !parts.validDate);
	parts.calendar = calendar;
	parts.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:9 * 3600];
	CHECK(parts.validDate);
	DAY(parts.date, "2024-02-28 15:00:00");
	parts.year = 2023;
	CHECK(!parts.validDate);
	IS([calendar componentsInTimeZone:parts.timeZone fromDate:date].timeZone.name, @"GMT+0900");
	SAME([calendar componentsInTimeZone:parts.timeZone fromDate:date].hour, 18);
}

static void reckoning(void)
{
	NSDate *date = at(2024, 1, 31, 12, 0);
	DAY([calendar dateByAddingUnit:NSCalendarUnitMonth value:1 toDate:date options:0], "2024-02-29 12:00:00");
	DAY([calendar dateByAddingUnit:NSCalendarUnitSecond value:86400 * 365 * 100l toDate:date options:0],
		"2124-01-07 12:00:00");
	DAY([calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:date options:NSCalendarWrapComponents],
		"2024-01-01 12:00:00");
	NSDateComponents *between = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
		fromDate:date toDate:at(2026, 12, 30, 0, 0) options:0];
	SAME(between.year, 2);
	SAME(between.month, 10);
	SAME(between.day, 29);
	SAME([calendar components:NSCalendarUnitDay fromDate:date toDate:at(2024, 1, 1, 0, 0) options:0].day, -30);

	NSRange days = [calendar rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:at(2024, 2, 5, 0, 0)];
	CHECK(days.location == 1 && days.length == 29);
	SAME([calendar maximumRangeOfUnit:NSCalendarUnitDay].length, 31);
	SAME([calendar ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitYear forDate:at(2024, 3, 1, 0, 0)], 61);
	NSDate *start = nil;
	NSTimeInterval length = 0;
	CHECK([calendar rangeOfUnit:NSCalendarUnitMonth startDate:&start interval:&length forDate:date]);
	DAY(start, "2024-01-01 00:00:00");
	CHECK(length == 31 * 86400);
	DAY([calendar startOfDayForDate:date], "2024-01-31 00:00:00");

	CHECK([calendar isDate:date inSameDayAsDate:at(2024, 1, 31, 23, 59)]);
	SAME([calendar compareDate:date toDate:at(2024, 2, 1, 0, 0) toUnitGranularity:NSCalendarUnitMonth], -1);
	SAME([calendar compareDate:date toDate:at(2024, 2, 1, 0, 0) toUnitGranularity:NSCalendarUnitYear], 0);
	CHECK([calendar isDateInToday:[NSDate date]] && ![calendar isDateInTomorrow:[NSDate date]]);
	CHECK([calendar isDateInYesterday:[NSDate dateWithTimeIntervalSinceNow:-86400]]);
}

static void searching(void)
{
	NSDate *date = at(2026, 12, 30, 9, 41);
	DAY([calendar nextDateAfterDate:date matchingHour:8 minute:0 second:0 options:NSCalendarMatchNextTime],
		"2026-12-31 08:00:00");
	DAY([calendar nextDateAfterDate:date matchingUnit:NSCalendarUnitWeekday value:2
		options:NSCalendarMatchNextTime | NSCalendarSearchBackwards], "2026-12-28 00:00:00");
	DAY([calendar dateBySettingHour:18 minute:30 second:0 ofDate:date options:0], "2026-12-30 18:30:00");
	NSDateComponents *leap = [[NSDateComponents alloc] init];
	leap.month = 2;
	leap.day = 29;
	__block int found = 0;
	[calendar enumerateDatesStartingAfterDate:date matchingComponents:leap options:NSCalendarMatchStrictly
		usingBlock:^(NSDate *one, BOOL exact, BOOL *stop) {
			if (++found == 2) {
				DAY(one, "2032-02-29 00:00:00");
				CHECK(exact);
				*stop = YES;
			}
		}];
	SAME(found, 2);
	CHECK([calendar date:at(2028, 2, 29, 5, 0) matchesComponents:leap]);

	// The clocks of New York go from 2 to 3 on this day.
	NSCalendar *york = [calendar copy];
	york.timeZone = [NSTimeZone timeZoneWithName:@"America/New_York"];
	IS(calendar.timeZone.name, @"GMT");
	NSDate *before = at(2026, 3, 8, 5, 0);
	DAY([york nextDateAfterDate:before matchingHour:2 minute:30 second:0 options:NSCalendarMatchNextTime],
		"2026-03-08 07:00:00");
	DAY([york nextDateAfterDate:before matchingHour:2 minute:30 second:0
		options:NSCalendarMatchNextTimePreservingSmallerUnits], "2026-03-08 07:30:00");
	CHECK([york startOfDayForDate:before].timeIntervalSinceReferenceDate == before.timeIntervalSinceReferenceDate);

	NSDate *start = nil;
	NSTimeInterval length = 0;
	CHECK([calendar nextWeekendStartDate:&start interval:&length options:0 afterDate:date]);
	DAY(start, "2027-01-02 00:00:00");
	CHECK(length == 2 * 86400);
	CHECK([calendar isDateInWeekend:start] && ![calendar isDateInWeekend:date]);
	CHECK([calendar rangeOfWeekendStartDate:&start interval:NULL containingDate:at(2026, 12, 27, 20, 0)]);
	DAY(start, "2026-12-26 00:00:00");
	CHECK(![calendar rangeOfWeekendStartDate:&start interval:NULL containingDate:date]);
	NSString *thrown = nil;
	@try {
		[calendar nextDateAfterDate:date matchingComponents:leap options:0];
	} @catch (NSException *exception) {
		thrown = exception.name;
	}
	IS(thrown, NSInvalidArgumentException);
}

static void kinds(void)
{
	IS(calendar.monthSymbols[11], @"December");
	IS(calendar.shortWeekdaySymbols[0], @"Sun");
	IS(calendar.PMSymbol, @"PM");
	NSCalendar *korean = [calendar copy];
	korean.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
	IS(korean.weekdaySymbols[3], @"수요일");
	korean.firstWeekday = 2;
	SAME(korean.firstWeekday, 2);
	SAME(calendar.firstWeekday, 1);
	CHECK(![korean isEqual:calendar] && [[calendar copy] isEqual:calendar]);

	NSDate *date = at(2026, 12, 30, 9, 41);
	NSCalendar *buddhist = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierBuddhist];
	SAME([buddhist component:NSCalendarUnitYear fromDate:date], 2569);
	NSCalendar *week = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierISO8601];
	SAME([week component:NSCalendarUnitWeekOfYear fromDate:date], 53);
	NSCalendar *chinese = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
	chinese.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
	CHECK([chinese components:NSCalendarUnitMonth fromDate:at(2025, 8, 1, 0, 0)].leapMonth);
	CHECK(![NSCalendar calendarWithIdentifier:@"atlantis"] && [NSCalendar currentCalendar].calendarIdentifier);
	IS([NSLocale localeWithLocaleIdentifier:@"th_TH"].calendarIdentifier, NSCalendarIdentifierBuddhist);

	NSDateInterval *day = [[NSDateInterval alloc] initWithStartDate:at(2026, 1, 1, 0, 0) duration:86400],
		*night = [[NSDateInterval alloc] initWithStartDate:at(2026, 1, 1, 20, 0) endDate:at(2026, 1, 2, 6, 0)];
	CHECK([day containsDate:at(2026, 1, 1, 5, 0)] && [day intersectsDateInterval:night]);
	CHECK([day intersectionWithDateInterval:night].duration == 4 * 3600 && [day compare:night] == NSOrderedAscending);
	CHECK([day isEqual:[day copy]] && ![day isEqual:night]);
}

int bench_main(void)
{
	@autoreleasepool {
		calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
		calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
		calendar.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
		values();
		reckoning();
		searching();
		kinds();
	}
	return bench_wrong;
}
