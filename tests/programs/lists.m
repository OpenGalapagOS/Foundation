// SPDX-License-Identifier: Apache-2.0
// JSON, property lists, regular expressions and putting objects in order.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(string, ...) \
	do { \
		NSString *is = [NSString stringWithFormat:@"%@", (string)], *wanted = (__VA_ARGS__); \
		if (![is isEqual:wanted]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [wanted UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)
#define THROWS(expression) \
	do { \
		BOOL thrown = NO; \
		@try { (void)(expression); } @catch (NSException *exception) { thrown = [[exception name] isEqual:NSInvalidArgumentException]; } \
		CHECK(thrown); \
	} while (0)

static id from(NSString *text, NSJSONReadingOptions options) {
	return [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:options error:NULL];
}
static NSString *wrong(NSString *text) {
	NSError *error = nil;
	id value = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:NSJSONReadingFragmentsAllowed error:&error];
	return value ? @"nothing is wrong" : [error code] == NSPropertyListReadCorruptError ? [error userInfo][NSDebugDescriptionErrorKey] : [error description];
}
static NSString *to(id object, NSJSONWritingOptions options) {
	return [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:object options:options error:NULL] encoding:NSUTF8StringEncoding];
}

static void json(void) {
	NSDictionary *nest = from(@" {\"eggs\": [1, -2, 2.5, 1e3, 18446744073709551615, 0.1], \"in\": {}, \"is\": true, \"no\":false,\n\"none\":null, \"name\":\"\\u00e9\\ud83d\\ude00\\n\\/\\\"새\"} ", 0);
	CHECK([nest count] == 6 && [nest[@"in"] isEqual:@{}] && nest[@"none"] == [NSNull null]);
	CHECK((nest[@"is"] == (__bridge id)kCFBooleanTrue && nest[@"no"] == (__bridge id)kCFBooleanFalse));
	NSArray *eggs = @[@1, @-2, @2.5, @1000.0, @ULLONG_MAX, @0.1];
	CHECK([nest[@"eggs"] isEqual:eggs]);
	IS(nest[@"name"], @"é😀\n/\"새");
	CHECK(![nest isKindOfClass:[NSMutableDictionary class]] || ![from(@"[]", 0) isKindOfClass:[NSMutableArray class]]);
	NSMutableArray *more = from(@"[[\"a\"]]", NSJSONReadingMutableContainers | NSJSONReadingMutableLeaves);
	[more[0][0] appendString:@"b"];
	[more[0] addObject:@1];
	IS(to(more, 0), @"[[\"ab\",1]]");
	CHECK(!from(@"3", 0) && [from(@"3", NSJSONReadingFragmentsAllowed) isEqual:@3]);
	CHECK([[NSJSONSerialization JSONObjectWithData:[@"[\"새\"]" dataUsingEncoding:NSUTF16LittleEndianStringEncoding] options:0 error:NULL] isEqual:@[@"새"]]);

	IS(wrong(@"[1,]"), @"Invalid value around line 1, column 3.");
	IS(wrong(@"[1,\n 2 3]"), @"Badly formed array around line 2, column 3.");
	IS(wrong(@"{\"a\" 1}"), @"No value for key in object around line 1, column 5.");
	IS(wrong(@"{a:1}"), @"No string key for value in object around line 1, column 1.");
	IS(wrong(@"[1] 2"), @"Garbage at end around line 1, column 4.");
	IS(wrong(@"\"a"), @"Unterminated string around line 1, column 0.");
	IS(wrong(@"[01]"), @"Number with leading zero around line 1, column 1.");
	IS(wrong(@""), @"Unexpected end of file around line 1, column 0.");
	for (NSString *text in @[@"[", @"{", @"[1", @"{\"a\":", @"[\"\\ud800\"]", @"[\"\\x\"]", @"[1.]", @"[-]", @"[+1]", @"[.5]", @"[1e]", @"[tru]", @"[\"\t\"]", @"[1e999]", @"nul"])
		if ([wrong(text) isEqual:@"nothing is wrong"]) { printf("%s\n", [text UTF8String]); bench_wrong++; }
	NSString *deep = [@"" stringByPaddingToLength:600 withString:@"[" startingAtIndex:0];
	CHECK([wrong(deep) hasPrefix:@"Too many nested"]);
	CHECK(![NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:"[\"\xff\"]" length:5] options:0 error:NULL]);

	NSDictionary *loose = from(@"// a remark\n{one: 'it\\'s', $two: [0x1F, +1, .5, 2., -Infinity,], /* more */ \"three\": 'a\\\nb',}", NSJSONReadingJSON5Allowed);
	IS(loose[@"one"], @"it's");
	IS(loose[@"three"], @"ab");
	NSArray *numbers = @[@31, @1, @0.5, @2, @(-INFINITY)];
	CHECK([loose[@"$two"] isEqual:numbers]);
	CHECK([from(@"\"a\": 1, \"b\": 2", NSJSONReadingTopLevelDictionaryAssumed) count] == 2);

	IS(to(@[@YES, @NO, @1, @1.5, @0.1, @1e100, [NSNull null], @"a/\"\\\n\x01é"], 0), @"[true,false,1,1.5,0.1,1e+100,null,\"a\\/\\\"\\\\\\n\\u0001é\"]");
	IS(to(@[@"a/b"], NSJSONWritingWithoutEscapingSlashes), @"[\"a/b\"]");
	NSDictionary *some = @{@"b": @[@1, @{}], @"a10": @2, @"a9": @[]};
	IS(to(some, NSJSONWritingSortedKeys), @"{\"a9\":[],\"a10\":2,\"b\":[1,{}]}");
	IS(to(some, NSJSONWritingSortedKeys | NSJSONWritingPrettyPrinted),
		@"{\n  \"a9\" : [\n\n  ],\n  \"a10\" : 2,\n  \"b\" : [\n    1,\n    {\n\n    }\n  ]\n}");
	IS(to(@"a", NSJSONWritingFragmentsAllowed), @"\"a\"");
	CHECK([NSJSONSerialization isValidJSONObject:some] && ![NSJSONSerialization isValidJSONObject:@1]);
	CHECK(![NSJSONSerialization isValidJSONObject:@[[NSDate date]]] && ![NSJSONSerialization isValidJSONObject:@{@1: @1}]);
	THROWS(to(@[@(NAN)], 0));
	THROWS(to(@1, 0));
}

static void property_lists(void) {
	NSDictionary *nest = @{@"a": @[@1, @"b"], @"c": [NSData dataWithBytes:"12" length:2]};
	for (NSNumber *format in @[@(NSPropertyListXMLFormat_v1_0), @(NSPropertyListBinaryFormat_v1_0)]) {
		NSData *data = [NSPropertyListSerialization dataWithPropertyList:nest format:[format unsignedIntegerValue] options:0 error:NULL];
		NSPropertyListFormat was = 0;
		NSMutableDictionary *again = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:&was error:NULL];
		CHECK([again isEqual:nest] && was == [format unsignedIntegerValue]);
		[again[@"a"] addObject:@3];
		CHECK([again[@"a"] count] == 3);
	}
	NSError *error = nil;
	CHECK(![NSPropertyListSerialization propertyListWithData:[@"<plist" dataUsingEncoding:4] options:0 format:NULL error:&error] && error);
	CHECK(![NSPropertyListSerialization propertyList:@[[NSObject new]] isValidForFormat:NSPropertyListXMLFormat_v1_0]);
	CHECK([[NSPropertyListSerialization propertyListWithData:[@"{a = (1, 2);}" dataUsingEncoding:4] options:0 format:NULL error:NULL][@"a"][1] isEqual:@"2"]);
}

static void expressions(void) {
	NSString *text = @"Ada: 12, Bo: 7, 새: 30";
	NSRange all = NSMakeRange(0, [text length]);
	NSRegularExpression *pair = [NSRegularExpression regularExpressionWithPattern:@"(?<name>\\w+): (\\d+)(x)?" options:0 error:NULL];
	CHECK([pair numberOfCaptureGroups] == 3);
	NSArray *found = [pair matchesInString:text options:0 range:all];
	CHECK([found count] == 3 && [pair numberOfMatchesInString:text options:0 range:all] == 3);
	NSTextCheckingResult *second = found[1];
	CHECK([second resultType] == NSTextCheckingTypeRegularExpression && [second numberOfRanges] == 4);
	IS([text substringWithRange:[second rangeAtIndex:1]], @"Bo");
	IS([text substringWithRange:[second rangeWithName:@"name"]], @"Bo");
	CHECK([second rangeAtIndex:3].location == NSNotFound && [second rangeWithName:@"none"].location == NSNotFound);
	CHECK([[second resultByAdjustingRangesWithOffset:2] range].location == [second range].location + 2);
	IS([pair stringByReplacingMatchesInString:text options:0 range:all withTemplate:@"$2=\\$$1$3"], @"12=$Ada, 7=$Bo, 30=$새");
	CHECK([pair rangeOfFirstMatchInString:text options:NSMatchingAnchored range:NSMakeRange(4, 5)].location == NSNotFound);
	__block int seen = 0;
	[pair enumerateMatchesInString:text options:0 range:all usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
		seen++;
		*stop = YES;
	}];
	CHECK(seen == 1);
	NSError *error = nil;
	CHECK(![NSRegularExpression regularExpressionWithPattern:@"(" options:0 error:&error] && [error code] == NSFormattingError);
	IS([NSRegularExpression escapedPatternForString:@"a.b"], @"a\\.b");
	IS([NSRegularExpression escapedTemplateForString:@"$1\\"], @"\\$1\\\\");
	CHECK([[NSRegularExpression regularExpressionWithPattern:@"ADA" options:NSRegularExpressionCaseInsensitive error:NULL] firstMatchInString:text options:0 range:all]);

	CHECK(NSEqualRanges([text rangeOfString:@"[0-9]+" options:NSRegularExpressionSearch], NSMakeRange(5, 2)));
	CHECK([text rangeOfString:@"ada" options:NSRegularExpressionSearch].location == NSNotFound);
	IS([text stringByReplacingOccurrencesOfString:@"(\\w+): " withString:@"$1 " options:NSRegularExpressionSearch range:all], @"Ada 12, Bo 7, 새 30");
}

@interface Bird : NSObject
@property (copy) NSString *name;
@property int age;
@end
@implementation Bird
+ (Bird *)named:(NSString *)name age:(int)age {
	Bird *bird = [Bird new];
	bird.name = name;
	bird.age = age;
	return bird;
}
@end

static void order(void) {
	NSArray *birds = @[[Bird named:@"b" age:2], [Bird named:@"A" age:1], [Bird named:nil age:3], [Bird named:@"a" age:4], [Bird named:@"b" age:1]];
	NSSortDescriptor *name = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)];
	NSSortDescriptor *age = [NSSortDescriptor sortDescriptorWithKey:@"age" ascending:NO];
	NSArray *both = @[name, age], *texts = @[@"ccc", @"a", @"bb"];
	IS([[[birds sortedArrayUsingDescriptors:both] valueForKey:@"age"] componentsJoinedByString:@" "], @"3 4 1 2 1");
	NSMutableArray *other = [birds mutableCopy];
	[other sortUsingDescriptors:@[[age reversedSortDescriptor]]];
	IS([[other valueForKey:@"age"] componentsJoinedByString:@" "], @"1 1 2 3 4");
	NSSortDescriptor *length = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES comparator:^NSComparisonResult(id one, id other) {
		return [@([one length]) compare:@([other length])];
	}];
	IS([[texts sortedArrayUsingDescriptors:@[length]] componentsJoinedByString:@" "], @"a bb ccc");
	CHECK([([[NSSet setWithObjects:@2, @1, nil] sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"self" ascending:YES]]][0]) isEqual:@1]);
	CHECK([age isEqual:[NSSortDescriptor sortDescriptorWithKey:@"age" ascending:NO]] && [age compareObject:birds[0] toObject:birds[1]] == NSOrderedAscending);
}

int bench_main(void) {
	@autoreleasepool {
		json();
		property_lists();
		expressions();
		order();
	}
	return bench_wrong;
}
