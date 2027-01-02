// SPDX-License-Identifier: Apache-2.0
// NSString's own messages: making, formats, finding, parts, encodings and the forms of Unicode.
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
#define RANGE(range, start, count) \
	do { \
		NSRange its = (range); \
		SAME(its.location, start); \
		SAME(its.length, count); \
	} while (0)
#define THROWS(expression, its) \
	do { \
		NSString *name = nil; \
		@try { \
			(void)(expression); \
		} @catch (NSException *exception) { \
			name = exception.name; \
		} \
		IS(name, its); \
	} while (0)

// A class that writes what the documents say a subclass must, and one more.
@interface Reversed : NSString {
	NSString *kept;
}
@end
@implementation Reversed
- (instancetype)initWithString:(NSString *)string
{
	if ((self = [super init])) kept = [string copy];
	return self;
}
- (NSUInteger)length { return kept.length; }
- (unichar)characterAtIndex:(NSUInteger)index { return [kept characterAtIndex:kept.length - 1 - index]; }
@end

static void making(void)
{
	IS([[NSString alloc] init], @"");
	IS([NSString string], @"");
	IS([NSString stringWithUTF8String:"갈라파고스"], @"갈라파고스");
	CHECK([[NSString alloc] initWithUTF8String:"\xff"] == nil);
	IS(([NSString stringWithFormat:@"%@ has %d islands, %.1f%% of %5.2f|%-4s|%04x", @"Galápagos", 13, 99.5, 3.14159, "ab", 255]),
	   @"Galápagos has 13 islands, 99.5% of  3.14|ab  |00ff");
	IS(([NSString stringWithFormat:@"%2$@ %1$@", @"a", @"b"]), @"b a");
	IS(([NSString stringWithFormat:@"%lu %lld %C %c %@", 18446744073709551615ul, -1ll, (unichar)0xAC00, 'x', nil]),
	   @"18446744073709551615 -1 가 x (null)");
	unichar letters[] = {'f', 'i', 'n', 'c', 'h'};
	IS([NSString stringWithCharacters:letters length:5], @"finch");
	NSMutableString *text = [NSMutableString stringWithCapacity:10];
	[text appendFormat:@"%d", 5];
	[text appendString:@" of 7"];
	[text replaceCharactersInRange:NSMakeRange(0, 1) withString:@"six"];
	IS(text, @"six of 7");
	NSString *copy = [text copy];
	[text setString:@"other"];
	IS(copy, @"six of 7");
	CHECK([[NSMutableString alloc] initWithString:@"x"] != nil && [[@"x" mutableCopy] isKindOfClass:[NSMutableString class]]);
	IS([[Reversed alloc] initWithString:@"stop"], @"pots");
	IS(([[Reversed alloc] initWithFormat:@"%d", 123]), @"321");
	IS([[[Reversed alloc] initWithString:@"drab"] stringByAppendingString:@"!"], @"bard!");
	THROWS([@"abc" characterAtIndex:3], NSRangeException);
	THROWS([@"abc" substringFromIndex:4], NSRangeException);
}

static void finding(void)
{
	NSString *text = @"The marine iguana and the land iguana";
	RANGE([text rangeOfString:@"iguana"], 11, 6);
	RANGE([text rangeOfString:@"iguana" options:NSBackwardsSearch], 31, 6);
	RANGE([text rangeOfString:@"LAND" options:NSCaseInsensitiveSearch], 26, 4);
	RANGE([text rangeOfString:@"land" options:NSAnchoredSearch], NSNotFound, 0);
	CHECK([text containsString:@"marine"] && ![text containsString:@"Marine"]);
	// The same letter, written as one character and as two.
	CHECK([@"\u00e9" compare:@"e\u0301"] == NSOrderedSame && ![@"\u00e9" isEqualToString:@"e\u0301"]);
	CHECK([@"\u00e9" compare:@"e\u0301" options:NSLiteralSearch] != NSOrderedSame);
	CHECK([@"resume" compare:@"résumé" options:NSDiacriticInsensitiveSearch] == NSOrderedSame);
	CHECK([@"file10" compare:@"file9"] == NSOrderedAscending);
	CHECK([@"file10" compare:@"file9" options:NSNumericSearch] == NSOrderedDescending);
	CHECK([@"File10" localizedStandardCompare:@"file9"] == NSOrderedDescending);
	CHECK([@"abc" caseInsensitiveCompare:@"ABD"] == NSOrderedAscending);
	IS([@"Santa Cruz" commonPrefixWithString:@"Santa Fe" options:0], @"Santa ");
	NSCharacterSet *spaces = (__bridge NSCharacterSet *)CFCharacterSetGetPredefined(kCFCharacterSetWhitespace);
	RANGE([text rangeOfCharacterFromSet:spaces], 3, 1);
	IS([@"  a b  " stringByTrimmingCharactersInSet:spaces], @"a b");
	IS([@"   " stringByTrimmingCharactersInSet:spaces], @"");
	RANGE([@"a👨‍👩‍👧b" rangeOfComposedCharacterSequenceAtIndex:3], 1, 8);
	IS([text stringByReplacingOccurrencesOfString:@"iguana" withString:@"finch"], @"The marine finch and the land finch");
	IS([text stringByReplacingCharactersInRange:NSMakeRange(0, 3) withString:@"A"], @"A marine iguana and the land iguana");
}

static void parts(void)
{
	NSArray *words = [@"a, b,, c" componentsSeparatedByString:@","];
	SAME(words.count, 4);
	IS(words[1], @" b");
	IS(words[2], @"");
	IS([words componentsJoinedByString:@"|"], @"a| b|| c");
	SAME([@"" componentsSeparatedByString:@","].count, 1);

	NSMutableArray *lines = [NSMutableArray array];
	[@"one\ntwo\r\n\nfour" enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) { [lines addObject:line]; }];
	IS([lines componentsJoinedByString:@"|"], @"one|two||four");
	RANGE([@"one\ntwo\nthree" lineRangeForRange:NSMakeRange(5, 0)], 4, 4);

	NSMutableArray *found = [NSMutableArray array];
	NSString *text = @"Darwin's finches, 13 kinds.";
	[text enumerateSubstringsInRange:NSMakeRange(0, text.length)
	                         options:NSStringEnumerationByWords
	                      usingBlock:^(NSString *word, NSRange range, NSRange around, BOOL *stop) {
		                      [found addObject:word];
	                      }];
	IS([found componentsJoinedByString:@"|"], @"Darwin's|finches|13|kinds");
	[found removeAllObjects];
	[@"가나다" enumerateSubstringsInRange:NSMakeRange(0, 3)
	                           options:NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationReverse
	                        usingBlock:^(NSString *part, NSRange range, NSRange around, BOOL *stop) {
		                        [found addObject:part];
		                        *stop = range.location == 1;
	                        }];
	IS([found componentsJoinedByString:@"|"], @"다|나");
	IS([@"7" stringByPaddingToLength:3 withString:@"0" startingAtIndex:0], @"700");
}

static void forms(void)
{
	IS([@"isla santa cruz" capitalizedString], @"Isla Santa Cruz");
	IS([@"straße" uppercaseString], @"STRASSE");
	SAME([@"\u00e9" decomposedStringWithCanonicalMapping].length, 2);
	SAME([@"e\u0301" precomposedStringWithCanonicalMapping].length, 1);
	IS([@"Ａ①" precomposedStringWithCompatibilityMapping], @"A1");
	IS([@"Crème Brûlée" stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch locale:nil],
	   @"creme brulee");
	IS([@"갈라파고스" stringByApplyingTransform:NSStringTransformToLatin reverse:NO], @"gallapagoseu");
	SAME([@" -42abc" integerValue], -42);
	SAME([@"9223372036854775808" longLongValue], LLONG_MAX);
	SAME([@"-9223372036854775809" longLongValue], LLONG_MIN);
	CHECK([@"YES" boolValue] && [@" 1" boolValue] && [@"-007" boolValue] && ![@"no" boolValue] && ![@"0" boolValue]);
	CHECK([@"1e3x" doubleValue] == 1000);
}

static void bytes(void)
{
	NSString *korean = @"가 A";
	SAME([korean dataUsingEncoding:NSUTF8StringEncoding].length, 5);
	SAME([korean lengthOfBytesUsingEncoding:NSUTF16LittleEndianStringEncoding], 6);
	CHECK([korean dataUsingEncoding:NSASCIIStringEncoding] == nil && ![korean canBeConvertedToEncoding:NSASCIIStringEncoding]);
	IS([[NSString alloc] initWithData:[korean dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES]
	                         encoding:NSASCIIStringEncoding], @"? A");
	NSStringEncoding cp949 = CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingDOSKorean);
	NSData *old = [korean dataUsingEncoding:cp949];
	SAME(old.length, 4);
	IS([[NSString alloc] initWithData:old encoding:cp949], korean);
	CHECK(strcmp([korean cStringUsingEncoding:NSUTF8StringEncoding], "가 A") == 0);
	char room[6];
	CHECK([korean getCString:room maxLength:6 encoding:NSUTF8StringEncoding] && !strcmp(room, "가 A"));
	CHECK(![korean getCString:room maxLength:5 encoding:NSUTF8StringEncoding]);
	NSUInteger used;
	NSRange rest;
	CHECK([korean getBytes:room maxLength:4 usedLength:&used encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0, 3) remainingRange:&rest]);
	SAME(used, 4);
	RANGE(rest, 2, 1);
	CHECK([NSString availableStringEncodings][0] != 0);
}

/* The calls that do not say which encoding a text in C is in */
static void old_c_strings(void)
{
	char room[8];
	CHECK(strcmp([@"plain" cString], "plain") == 0 && strcmp([@"plain" lossyCString], "plain") == 0);
	SAME([@"plain" cStringLength], 5);
	[@"plain" getCString:room maxLength:3];
	CHECK(strcmp(room, "pla") == 0);
	IS([NSString stringWithCString:"plain" length:2], @"pl");
	IS([[NSString alloc] initWithCString:"plain"], @"plain");
	NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"old"];
	CHECK([@"가 and more" writeToFile:path atomically:YES]);
	IS([NSString stringWithContentsOfFile:path], @"가 and more");
	unichar all[2];
	[@"가A" getCharacters:all];
	CHECK(all[0] == 0xAC00 && all[1] == 'A');
}

int bench_main(void)
{
	@autoreleasepool {
		making();
		finding();
		parts();
		forms();
		bytes();
		old_c_strings();
		IS(NSStringFromSelector(@selector(initWithString:)), @"initWithString:");
		CHECK(NSClassFromString(@"NSString") == [NSString class] && NSClassFromString(@"NoSuchClass") == Nil);
		IS(NSStringFromRange(NSRangeFromString(@"{3, 14}")), @"{3, 14}");
	}
	return bench_wrong;
}
