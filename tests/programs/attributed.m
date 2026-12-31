// SPDX-License-Identifier: Apache-2.0
// Strings with attributes as Foundation has them.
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

// What a view for text has: a string and one attribute for each character, and a count of its changes.
@interface Storage : NSMutableAttributedString {
	NSMutableAttributedString *_inside;
}
@property int changes;
@end
@implementation Storage
- (instancetype)init
{
	if ((self = [super init])) _inside = [[NSMutableAttributedString alloc] init];
	return self;
}
- (NSString *)string
{
	return _inside.string;
}
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRangePointer)range
{
	return [_inside attributesAtIndex:index effectiveRange:range];
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string
{
	[_inside replaceCharactersInRange:range withString:string];
	self.changes++;
}
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range
{
	[_inside setAttributes:attributes range:range];
	self.changes++;
}
@end

// The same for a string of either kind.
static void changed(NSMutableAttributedString *text)
{
	NSRange run;
	SAME(text.length, 11);
	[text addAttribute:@"Color" value:@"red" range:NSMakeRange(0, 5)];
	[text addAttributes:@{@"Size": @12, @"Link": @"x"} range:NSMakeRange(3, 4)];
	IS([text attribute:@"Color" atIndex:4 effectiveRange:&run], @"red");
	RANGE(run, 3, 2);
	IS([text attribute:@"Color" atIndex:4 longestEffectiveRange:&run inRange:NSMakeRange(1, 9)], @"red");
	RANGE(run, 1, 4);
	SAME([text attributesAtIndex:3 effectiveRange:NULL].count, 3);
	CHECK([text attribute:@"Color" atIndex:8 longestEffectiveRange:&run inRange:NSMakeRange(0, 11)] == nil);
	RANGE(run, 5, 6);
	[text removeAttribute:@"Link" range:NSMakeRange(0, 11)];
	SAME([text attributesAtIndex:3 effectiveRange:NULL].count, 2);

	NSMutableString *parts = [NSMutableString string];
	[text enumerateAttribute:@"Size" inRange:NSMakeRange(0, 11) options:0
		usingBlock:^(id value, NSRange range, BOOL *stop) {
			[parts appendFormat:@"%@%@ ", value, NSStringFromRange(range)];
		}];
	IS(parts, @"(null){0, 3} 12{3, 4} (null){7, 4} ");
	__block int count = 0;
	[text enumerateAttributesInRange:NSMakeRange(0, 11) options:NSAttributedStringEnumerationReverse
		usingBlock:^(NSDictionary *attributes, NSRange range, BOOL *stop) {
			if (count++ == 0) RANGE(range, 7, 4);
			*stop = count == 3;
		}];
	SAME(count, 3);

	[text replaceCharactersInRange:NSMakeRange(0, 5) withString:@"Hi"];
	IS(text.string, @"Hi world");
	IS([text attribute:@"Color" atIndex:1 effectiveRange:NULL], @"red");
	[text insertAttributedString:[[NSAttributedString alloc] initWithString:@"!" attributes:@{@"Bold": @YES}] atIndex:2];
	CHECK([[text attribute:@"Bold" atIndex:2 effectiveRange:&run] boolValue]);
	RANGE(run, 2, 1);
	[text.mutableString replaceOccurrencesOfString:@"world" withString:@"reef" options:0
		range:NSMakeRange(0, text.length)];
	IS(text.string, @"Hi! reef");
	[text deleteCharactersInRange:NSMakeRange(2, 1)];
	NSAttributedString *copy = [text copy];
	CHECK([copy isEqualToAttributedString:text] && [text isEqual:copy] && [[text mutableCopy] isEqual:copy]);
	[text appendAttributedString:text];
	IS(text.string, @"Hi reefHi reef");
	IS([text attribute:@"Color" atIndex:8 effectiveRange:NULL], @"red");
	IS(copy.string, @"Hi reef");
	NSAttributedString *part = [text attributedSubstringFromRange:NSMakeRange(1, 3)];
	IS(part.string, @"i r");
	IS([part attribute:@"Color" atIndex:0 effectiveRange:&run], @"red");
	RANGE(run, 0, 1);
	NSString *thrown = nil;
	@try {
		[text attribute:@"Color" atIndex:40 effectiveRange:NULL];
	} @catch (NSException *exception) {
		thrown = exception.name;
	}
	IS(thrown, NSRangeException);
	@try {
		[(NSMutableAttributedString *)copy addAttribute:@"a" value:@"b" range:NSMakeRange(0, 1)];
	} @catch (NSException *exception) {
		thrown = exception.name;
	}
	IS(thrown, NSInvalidArgumentException);
}

int bench_main(void)
{
	@autoreleasepool {
		changed([[NSMutableAttributedString alloc] initWithString:@"Hello world"]);
		Storage *storage = [[Storage alloc] initWithString:@"Hello world" attributes:nil];
		changed(storage);
		CHECK(storage.changes > 10);

		// CoreFoundation's functions with an object of a program's class.
		[storage setAttributedString:[[NSAttributedString alloc] initWithString:@"tide" attributes:@{@"a": @1}]];
		CFMutableAttributedStringRef text = (__bridge CFMutableAttributedStringRef)storage;
		SAME(CFAttributedStringGetLength(text), 4);
		CFAttributedStringSetAttribute(text, CFRangeMake(1, 2), CFSTR("b"), CFSTR("x"));
		IS([storage attribute:@"b" atIndex:2 effectiveRange:NULL], @"x");
		NSAttributedString *one = [[NSAttributedString alloc] initWithString:@"ab" attributes:@{@"k": @"v"}];
		IS(one.description, @"ab{\n    k = v;\n}");
		SAME([[NSAttributedString alloc] init].length, 0);
	}
	return bench_wrong;
}
