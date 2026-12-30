// SPDX-License-Identifier: Apache-2.0
// Sets of characters, errors, locales and time zones as Foundation has them.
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

// Classes of a program that say only what theirs must.
@interface Vowels : NSCharacterSet
@end
@implementation Vowels
- (BOOL)longCharacterIsMember:(UTF32Char)character
{
	return character < 128 && strchr("aeiou", (int)character) && character;
}
@end

@interface Failure : NSError
@end
@implementation Failure
- (NSString *)localizedDescription
{
	return @"It did not work.";
}
@end

@interface Island : NSTimeZone
@end
@implementation Island
- (NSString *)name
{
	return @"Island/Time";
}
- (NSData *)data
{
	return [NSTimeZone timeZoneWithName:@"America/New_York"].data;
}
@end

static void characters(void)
{
	NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
	CHECK([digits characterIsMember:'7'] && ![digits characterIsMember:'x'] && [digits longCharacterIsMember:0x1D7CE]);
	CHECK([digits hasMemberInPlane:1] && ![digits hasMemberInPlane:3]);
	CHECK([[NSCharacterSet alphanumericCharacterSet] isSupersetOfSet:digits]);
	CHECK(![digits isSupersetOfSet:[NSCharacterSet alphanumericCharacterSet]]);
	CHECK([[digits invertedSet] characterIsMember:'x'] && ![[digits invertedSet] characterIsMember:'7']);
	CHECK([[NSCharacterSet characterSetWithRange:NSMakeRange('a', 3)]
		isEqual:[NSCharacterSet characterSetWithCharactersInString:@"cba"]]);
	CHECK([[NSCharacterSet characterSetWithBitmapRepresentation:digits.bitmapRepresentation] isEqual:digits]);

	NSMutableCharacterSet *some = [[NSMutableCharacterSet alloc] init];
	CHECK(![some characterIsMember:'a'] && [some isKindOfClass:[NSMutableCharacterSet class]]);
	[some addCharactersInString:@"abc"];
	[some addCharactersInRange:NSMakeRange('0', 10)];
	[some removeCharactersInString:@"b"];
	NSCharacterSet *copy = [some copy];
	[some formIntersectionWithCharacterSet:digits];
	CHECK(![some characterIsMember:'a'] && [some characterIsMember:'0']);
	CHECK([copy characterIsMember:'a'] && ![copy characterIsMember:'b']);
	[some formUnionWithCharacterSet:[[Vowels alloc] init]];
	[some invert];
	CHECK(![some characterIsMember:'e'] && [some characterIsMember:'f'] && ![some characterIsMember:'5']);
	NSString *thrown = nil;
	@try {
		[(NSMutableCharacterSet *)copy addCharactersInString:@"z"];
	} @catch (NSException *exception) {
		thrown = exception.name;
	}
	IS(thrown, NSInvalidArgumentException);
	NSMutableCharacterSet *white = [NSMutableCharacterSet whitespaceCharacterSet];
	[white addCharactersInString:@"_"];
	IS([@"_ finch _" stringByTrimmingCharactersInSet:white], @"finch");

	// A class of the program's, asked by CoreFoundation.
	Vowels *vowels = [[Vowels alloc] init];
	CHECK([vowels characterIsMember:'e'] && [vowels hasMemberInPlane:0] && ![vowels hasMemberInPlane:1]);
	SAME([@"xyzebra" rangeOfCharacterFromSet:vowels].location, 3);
	IS([[@"galapagos" componentsSeparatedByCharactersInSet:vowels] componentsJoinedByString:@"-"], @"g-l-p-g-s");
	CHECK([[NSCharacterSet characterSetWithCharactersInString:@"uoiea"] isEqual:vowels]);
	CHECK([vowels isEqual:[NSCharacterSet characterSetWithCharactersInString:@"uoiea"]]);
	CHECK([[vowels invertedSet] characterIsMember:'b'] && ![[vowels invertedSet] characterIsMember:'a']);
	CHECK([[vowels copy] characterIsMember:'u'] && [[vowels mutableCopy] characterIsMember:'u']);
}

static void errors(void)
{
	NSError *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:ENOENT userInfo:nil];
	SAME(error.code, 2);
	IS(error.domain, @"NSPOSIXErrorDomain");
	SAME(error.userInfo.count, 0);
	CHECK([error.localizedDescription hasSuffix:@"No such file or directory"]);
	CHECK([error isEqual:[NSError errorWithDomain:NSPOSIXErrorDomain code:ENOENT userInfo:@{}]]);
	CHECK(![error isEqual:[NSError errorWithDomain:NSPOSIXErrorDomain code:EPERM userInfo:nil]]);

	NSError *outer = [NSError errorWithDomain:@"Reef" code:3 userInfo:@{
		NSLocalizedDescriptionKey: @"The tide is out.", NSLocalizedFailureReasonErrorKey: @"The moon.",
		NSUnderlyingErrorKey: error, NSLocalizedRecoveryOptionsErrorKey: @[@"Wait"]}];
	IS(outer.localizedDescription, @"The tide is out.");
	IS(outer.localizedFailureReason, @"The moon.");
	CHECK(!outer.localizedRecoverySuggestion && !outer.helpAnchor && outer.underlyingErrors[0] == error);
	IS(outer.localizedRecoveryOptions[0], @"Wait");
	IS(outer.description, ([NSString stringWithFormat:@"Error Domain=Reef Code=3 \"The tide is out.\" UserInfo=%@",
		[outer.description componentsSeparatedByString:@"UserInfo="].lastObject]));

	// The same object on both sides.
	CFErrorRef plain = CFErrorCreate(NULL, CFSTR("Reef"), 3, (__bridge CFDictionaryRef)outer.userInfo);
	SAME(CFErrorGetCode((__bridge CFErrorRef)outer), 3);
	CHECK(CFEqual(plain, (__bridge CFErrorRef)outer) && [outer isEqual:(__bridge id)plain]);
	NSError *its = (__bridge_transfer NSError *)plain;
	IS(its.localizedFailureReason, @"The moon.");
	CFStringRef words = CFErrorCopyDescription((__bridge CFErrorRef)[[Failure alloc] initWithDomain:@"x" code:1 userInfo:nil]);
	IS((__bridge_transfer NSString *)words, @"It did not work.");

	[NSError setUserInfoValueProviderForDomain:@"Tide" provider:^id(NSError *asked, NSErrorUserInfoKey key) {
		if ([key isEqual:NSLocalizedDescriptionKey]) return [NSString stringWithFormat:@"Tide %ld", asked.code];
		return [key isEqual:NSHelpAnchorErrorKey] ? @"tides" : nil;
	}];
	NSError *tide = [NSError errorWithDomain:@"Tide" code:8 userInfo:nil];
	IS(tide.localizedDescription, @"Tide 8");
	IS(tide.helpAnchor, @"tides");
	CHECK([NSError userInfoValueProviderForDomain:@"Tide"] != nil);
	[NSError setUserInfoValueProviderForDomain:@"Tide" provider:nil];
	CHECK([NSError userInfoValueProviderForDomain:@"Tide"] == nil && !tide.helpAnchor);
}

static void locales(void)
{
	NSLocale *korean = [[NSLocale alloc] initWithLocaleIdentifier:@"ko_KR"];
	IS(korean.localeIdentifier, @"ko_KR");
	IS(korean.languageCode, @"ko");
	IS(korean.countryCode, @"KR");
	IS(korean.currencyCode, @"KRW");
	IS(korean.currencySymbol, @"₩");
	IS([korean localizedStringForLanguageCode:@"en"], @"영어");
	IS([korean localizedStringForCountryCode:@"EC"], @"에콰도르");
	IS([korean displayNameForKey:NSLocaleIdentifier value:@"es_EC"], @"스페인어(에콰도르)");
	CHECK(korean.usesMetricSystem && [korean.exemplarCharacterSet characterIsMember:0xAC00]);
	NSLocale *german = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
	IS(german.decimalSeparator, @",");
	IS(german.groupingSeparator, @".");
	IS(german.quotationBeginDelimiter, @"„");
	IS(german.calendarIdentifier, @"gregorian");
	CHECK([german isEqual:[NSLocale localeWithLocaleIdentifier:@"de_DE"]] && ![german isEqual:korean]);
	CHECK([NSLocale currentLocale].localeIdentifier && [NSLocale systemLocale]);
	IS([NSLocale componentsFromLocaleIdentifier:@"zh_Hant_TW"][NSLocaleScriptCode], @"Hant");
	IS([NSLocale canonicalLanguageIdentifierFromString:@"iw"], @"he");
	SAME([NSLocale characterDirectionForLanguage:@"ar"], NSLocaleLanguageDirectionRightToLeft);
	CHECK([[NSLocale ISOCountryCodes] containsObject:@"EC"] && [NSLocale availableLocaleIdentifiers].count > 300);
	IS([@"title" uppercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"tr"]], @"TİTLE");
	IS(([[NSString alloc] initWithFormat:@"%.1f" locale:german, 2.5]), @"2,5");
}

static void zones(void)
{
	NSDate *winter = [NSDate dateWithTimeIntervalSince1970:1767225600], // 2026-01-01
	       *summer = [NSDate dateWithTimeIntervalSince1970:1782864000]; // 2026-07-01
	NSTimeZone *york = [NSTimeZone timeZoneWithName:@"America/New_York"];
	IS(york.name, @"America/New_York");
	SAME([york secondsFromGMTForDate:winter], -5 * 3600);
	SAME([york secondsFromGMTForDate:summer], -4 * 3600);
	IS([york abbreviationForDate:summer], @"EDT");
	CHECK([york isDaylightSavingTimeForDate:summer] && ![york isDaylightSavingTimeForDate:winter]);
	SAME([york daylightSavingTimeOffsetForDate:summer], 3600);
	IS([york nextDaylightSavingTimeTransitionAfterDate:winter].description, @"2026-03-08 07:00:00 +0000");
	IS([york localizedName:NSTimeZoneNameStyleStandard locale:[NSLocale localeWithLocaleIdentifier:@"en_US"]],
		@"Eastern Standard Time");

	NSTimeZone *nine = [NSTimeZone timeZoneForSecondsFromGMT:9 * 3600];
	IS(nine.name, @"GMT+0900");
	SAME(nine.secondsFromGMT, 32400);
	CHECK(!nine.nextDaylightSavingTimeTransition && [nine isEqualToTimeZone:[NSTimeZone timeZoneWithName:@"GMT+0900"]]);
	IS([NSTimeZone timeZoneWithAbbreviation:@"KST"].name, @"Asia/Seoul");
	CHECK(![NSTimeZone timeZoneWithName:@"Atlantis/Reef"]);
	CHECK([[NSTimeZone knownTimeZoneNames] containsObject:@"Pacific/Galapagos"] && [NSTimeZone timeZoneDataVersion]);

	NSTimeZone *local = [NSTimeZone localTimeZone];
	[NSTimeZone setDefaultTimeZone:york];
	IS(local.name, @"America/New_York");
	SAME([local secondsFromGMTForDate:summer], -4 * 3600);
	[NSTimeZone setDefaultTimeZone:nine];
	SAME([local secondsFromGMTForDate:summer], 32400);

	// A class of the program's, asked by CoreFoundation.
	Island *island = [[Island alloc] init];
	SAME((long)CFTimeZoneGetSecondsFromGMT((__bridge CFTimeZoneRef)island, summer.timeIntervalSinceReferenceDate), -14400);
	IS([island abbreviationForDate:winter], @"EST");
	CHECK([island isDaylightSavingTimeForDate:summer] && ![island isEqual:york]);
}

int bench_main(void)
{
	@autoreleasepool {
		characters();
		errors();
		locales();
		zones();
	}
	return bench_wrong;
}
