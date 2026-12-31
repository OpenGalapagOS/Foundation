// SPDX-License-Identifier: Apache-2.0
// Numbers, values, data, dates, exceptions and assertions as Foundation has them.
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

struct Island {
	char kind;
	double area;
	struct { short finches; void *map; } inside[2];
	unsigned flag : 3;
};

static void numbers(void)
{
	// A number is what it is, however it is kept.
	CHECK([@(-3.0) isEqual:@(-3)] && [@(-3) isEqual:@(-3.0)] && [@(-2.5) compare:@(-3)] == NSOrderedDescending);
	CHECK([@(-9007199254740993) compare:@(-9007199254740992.0)] == NSOrderedAscending);
	IS([[[NSNumber alloc] initWithInt:-7] stringValue], @"-7");
	IS([[[NSNumber alloc] initWithDouble:0.1] stringValue], @"0.1");
	IS([[[NSNumber alloc] initWithUnsignedLongLong:ULLONG_MAX] stringValue], @"18446744073709551615");
	CHECK([[NSNumber alloc] initWithBool:YES] == (id)kCFBooleanTrue);
	CHECK([@3 isEqualToNumber:@3.0] && [@3 compare:@4] == NSOrderedAscending && [@(1u << 31) longValue] == 1l << 31);
	CHECK([@'x' charValue] == 'x' && [@(-1) unsignedIntValue] == UINT_MAX && [@1e10 floatValue] == 1e10f);
	NSUInteger size, alignment;
	NSGetSizeAndAlignment(@encode(struct Island), &size, &alignment);
	SAME(size, sizeof(struct Island));
	SAME(alignment, _Alignof(struct Island));
	const char *next = NSGetSizeAndAlignment("^{Map=i[3c]}(U=dc)@\"NSString\"", &size, NULL);
	SAME(size, 8);
	next = NSGetSizeAndAlignment(next, &size, NULL);
	CHECK(size == 8 && *next == '@');

	struct Island isabela = {'v', 4586, {{13, NULL}, {2, NULL}}, 5}, back;
	NSValue *value = [NSValue valueWithBytes:&isabela objCType:@encode(struct Island)];
	[value getValue:&back size:sizeof(back)];
	CHECK(back.area == 4586 && back.inside[1].finches == 2 && back.flag == 5);
	THROWS(([value getValue:&back size:4], 0), NSInvalidArgumentException);
	RANGE([NSValue valueWithRange:NSMakeRange(3, 4)].rangeValue, 3, 4);
	CHECK([[NSValue valueWithRange:NSMakeRange(3, 4)] isEqual:[NSValue valueWithRange:NSMakeRange(3, 4)]]);
	CHECK([NSValue valueWithPointer:&back].pointerValue == &back);
}

static void data(void)
{
	NSData *text = [@"finches" dataUsingEncoding:NSUTF8StringEncoding];
	IS([text base64EncodedStringWithOptions:0], @"ZmluY2hlcw==");
	CHECK([[[NSData alloc] initWithBase64EncodedString:@"ZmluY2hlcw==" options:0] isEqualToData:text]);
	CHECK([[NSData alloc] initWithBase64EncodedString:@"ZmluY2hlcw=" options:0] == nil);
	CHECK([[NSData alloc] initWithBase64EncodedString:@"Zmlu\nY2hlcw==" options:0] == nil);
	CHECK([[[NSData alloc] initWithBase64EncodedString:@"Zmlu\nY2hlcw==" options:NSDataBase64DecodingIgnoreUnknownCharacters] isEqual:text]);
	SAME([[NSMutableData dataWithLength:100] base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength].length, 140);
	RANGE([text rangeOfData:[NSData dataWithBytes:"h" length:1] options:0 range:NSMakeRange(0, 7)], 4, 1);
	RANGE([text rangeOfData:[NSData dataWithBytes:"x" length:1] options:NSDataSearchBackwards range:NSMakeRange(0, 7)], NSNotFound, 0);
	IS(text.description, @"{length = 7, bytes = 0x66696e63686573}");
	__block int freed = 0;
	@autoreleasepool {
		(void)[[NSData alloc] initWithBytesNoCopy:"abc" length:3 deallocator:^(void *bytes, NSUInteger length) { freed += (int)length; }];
	}
	SAME(freed, 3);
	NSMutableData *changing = [text mutableCopy];
	[changing replaceBytesInRange:NSMakeRange(0, 1) withBytes:"cl" length:2];
	[changing resetBytesInRange:NSMakeRange(8, 2)];
	SAME(changing.length, 10);
	CHECK(memcmp(changing.bytes, "clinches\0\0", 10) == 0);
	changing.length = 6;
	[changing setData:[changing subdataWithRange:NSMakeRange(1, 4)]];
	CHECK([changing isEqual:[NSData dataWithBytes:"linc" length:4]]);
	THROWS([text subdataWithRange:NSMakeRange(6, 2)], NSRangeException);
}

static void dates(void)
{
	IS([[NSDate dateWithTimeIntervalSince1970:0] description], @"1970-01-01 00:00:00 +0000");
	IS([[NSDate dateWithTimeIntervalSince1970:951782399.5] description], @"2000-02-28 23:59:59 +0000");
	IS([[NSDate dateWithTimeIntervalSinceReferenceDate:-1] description], @"2000-12-31 23:59:59 +0000");
	IS([[NSDate dateWithTimeIntervalSince1970:4107542400] description], @"2100-03-01 00:00:00 +0000");
	IS([NSDate.distantFuture description], @"4001-01-01 00:00:00 +0000");
	NSDate *now = [NSDate date];
	CHECK(fabs(now.timeIntervalSinceNow) < 5 && [[now dateByAddingTimeInterval:1] laterDate:now] != now);
	CHECK([now isEqualToDate:[[NSDate alloc] initWithTimeInterval:0 sinceDate:now]] && [now compare:NSDate.distantPast] == NSOrderedDescending);
}

@interface Ruled : NSObject
@end
@implementation Ruled
- (void)count:(int)count { NSAssert(count > 0, @"%d is not enough", count); }
@end

static void exceptions(void)
{
	NSString *said = nil;
	@try {
		[NSException raise:NSGenericException format:@"island %d of %@", 3, @"13"];
	} @catch (NSException *exception) {
		said = exception.reason;
		CHECK(exception.callStackReturnAddresses.count > 0);
	}
	IS(said, @"island 3 of 13");
	// What is logged goes here for a moment.
	char *text = NULL;
	size_t length;
	FILE *log = stderr;
	stderr = open_memstream(&text, &length);
	@try {
		@try {
			[[[Ruled alloc] init] count:0];
		} @finally {
			said = @"last";
		}
	} @catch (NSException *exception) {
		IS(said, @"last");
		IS(exception.name, NSInternalInconsistencyException);
		IS(exception.reason, @"0 is not enough");
	}
	fclose(stderr);
	stderr = log;
	CHECK(strstr(text, "] *** Assertion failure in -[Ruled count:], ") != NULL && text[length - 1] == '\n');
	free(text);
	CHECK([[NSException exceptionWithName:@"a" reason:nil userInfo:nil] isEqual:[NSException exceptionWithName:@"a" reason:nil userInfo:nil]]);
}

// A program may ask a value whether it can be copied before it copies it.
static void protocols(void)
{
	id some[] = {@"a", @[], @{}, [NSSet set], [NSData data], [NSDate date], [NSNull null], @1, [NSCharacterSet letterCharacterSet],
		[NSLocale currentLocale], [NSCalendar currentCalendar], [NSURL URLWithString:@"a:b"]};
	for (int one = 0; one < 12; one++) CHECK([some[one] conformsToProtocol:@protocol(NSCopying)]);
	for (int one = 0; one < 5; one++) CHECK([some[one] conformsToProtocol:@protocol(NSMutableCopying)]);
	for (int one = 1; one < 4; one++) CHECK([some[one] conformsToProtocol:@protocol(NSFastEnumeration)]);
}

int bench_main(void)
{
	@autoreleasepool {
		numbers();
		data();
		dates();
		exceptions();
		protocols();
	}
	return bench_wrong;
}
