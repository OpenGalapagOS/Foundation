// SPDX-License-Identifier: Apache-2.0
// Dates, calendars and what a language makes of dates and numbers. The data is ICU's.
#include <CoreFoundation/CoreFoundation.h>
#include <bench.h>
#include <string.h>

static void is(CFStringRef value, const char *wanted, int line)
{
	char text[256] = "nothing";

	if (value == NULL || !CFStringGetCString(value, text, sizeof(text), kCFStringEncodingUTF8) || strcmp(text, wanted)) {
		printf("line %d: %s is not %s\n", line, text, wanted);
		bench_wrong++;
	}
	if (value != NULL) CFRelease(value);
}
#define IS(value, wanted) is(value, wanted, __LINE__)

static CFStringRef date(const char *language, CFTimeZoneRef zone, CFDateFormatterStyle style, CFAbsoluteTime when)
{
	CFStringRef name = CFStringCreateWithCString(NULL, language, kCFStringEncodingASCII);
	CFLocaleRef locale = CFLocaleCreate(NULL, name);
	CFDateFormatterRef formatter = CFDateFormatterCreate(NULL, locale, style, kCFDateFormatterNoStyle);
	CFDateFormatterSetProperty(formatter, kCFDateFormatterTimeZone, zone);
	CFStringRef made = CFDateFormatterCreateStringWithAbsoluteTime(NULL, formatter, when);

	CFRelease(name);
	CFRelease(locale);
	CFRelease(formatter);
	return made;
}

static CFStringRef number(const char *language, CFNumberFormatterStyle style, double value)
{
	CFStringRef name = CFStringCreateWithCString(NULL, language, kCFStringEncodingASCII);
	CFLocaleRef locale = CFLocaleCreate(NULL, name);
	CFNumberFormatterRef formatter = CFNumberFormatterCreate(NULL, locale, style);
	CFStringRef made = CFNumberFormatterCreateStringWithValue(NULL, formatter, kCFNumberDoubleType, &value);

	CFRelease(name);
	CFRelease(locale);
	CFRelease(formatter);
	return made;
}

int bench_main(void)
{
	CFTimeZoneRef zone = CFTimeZoneCreateWithTimeIntervalFromGMT(NULL, 9 * 3600);
	// 2026-12-30 21:00 in Seoul.
	const CFAbsoluteTime when = 820324800.0;

	IS(date("ko_KR", zone, kCFDateFormatterFullStyle, when), "2026년 12월 30일 수요일");
	IS(date("en_US", zone, kCFDateFormatterLongStyle, when), "December 30, 2026");
	IS(date("de_DE", zone, kCFDateFormatterMediumStyle, when), "30.12.2026");
	IS(number("en_US", kCFNumberFormatterDecimalStyle, 1234567.891), "1,234,567.891");
	IS(number("de_DE", kCFNumberFormatterDecimalStyle, 1234567.891), "1.234.567,891");
	IS(number("ko_KR", kCFNumberFormatterCurrencyStyle, 1500), "₩1,500");
	IS(number("en_US", kCFNumberFormatterPercentStyle, 0.25), "25%");

	CFCalendarRef calendar = CFCalendarCreateWithIdentifier(NULL, kCFGregorianCalendar);
	CFCalendarSetTimeZone(calendar, zone);
	int year, month, day, hour;
	CHECK(CFCalendarDecomposeAbsoluteTime(calendar, when, "yMdH", &year, &month, &day, &hour));
	CHECK(year == 2026 && month == 12 && day == 30 && hour == 21);
	CFAbsoluteTime later = when;
	CHECK(CFCalendarAddComponents(calendar, &later, 0, "M", 2));
	CHECK(CFCalendarDecomposeAbsoluteTime(calendar, later, "yMd", &year, &month, &day));
	CHECK(year == 2027 && month == 2 && day == 28);
	CFRelease(calendar);
	CFRelease(zone);

	CFLocaleRef korean = CFLocaleCreate(NULL, CFSTR("ko_KR"));
	CHECK(CFEqual(CFLocaleGetValue(korean, kCFLocaleCountryCode), CFSTR("KR")));
	IS(CFLocaleCopyDisplayNameForPropertyValue(korean, kCFLocaleLanguageCode, CFSTR("en")), "영어");
	CFRelease(korean);
	return bench_wrong;
}
