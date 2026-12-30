// SPDX-License-Identifier: Apache-2.0
// Values of CoreFoundation as Objective-C's objects, and objects of a program's own as values: each takes what
// is written for the other.
#include "objects.h"
#include <bench.h>
#include <objc/runtime.h>
#include <string.h>

// They know no more than a subclass must.

@interface Letters : NSString {
	const char *letters;
}
@end
@implementation Letters
+ (Letters *)of:(const char *)letters
{
	Letters *made = [[self alloc] init];
	made->letters = letters;
	return made;
}
- (NSUInteger)length { return strlen(letters); }
- (unichar)characterAtIndex:(NSUInteger)index { return (unichar)letters[index]; }
@end

@interface Page : NSMutableString {
	unichar room[100];
	NSUInteger used;
}
@end
@implementation Page
- (NSUInteger)length { return used; }
- (unichar)characterAtIndex:(NSUInteger)index { return room[index]; }
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string
{
	unichar rest[100];
	NSUInteger length = [string length], after = used - range.location - range.length;
	memcpy(rest, room + range.location + range.length, after * sizeof(unichar));
	[string getCharacters:room + range.location range:NSMakeRange(0, length)];
	memcpy(room + range.location + length, rest, after * sizeof(unichar));
	used = range.location + length + after;
}
@end

@interface Squares : NSArray
@end
@implementation Squares
- (NSUInteger)count { return 20; }
- (id)objectAtIndex:(NSUInteger)index { return @(index * index); }
@end

@interface Names : NSDictionary
@end
@implementation Names
- (NSUInteger)count { return 2; }
- (id)objectForKey:(id)key { return [key isEqual:@"one"] ? @1 : [key isEqual:@"two"] ? @2 : nil; }
- (NSEnumerator *)keyEnumerator { return [@[ @"one", @"two" ] objectEnumerator]; }
@end

@interface Counted : NSObject
@end
static int left;
@implementation Counted
- (void)dealloc { left++; }
- (BOOL)isEqual:(id)object { return [object isKindOfClass:[Counted class]]; }
- (NSUInteger)hash { return 7; }
- (NSString *)description { return @"counted"; }
@end

#define CF(type, object) ((__bridge type)(object))
#define NS(type, value) ((__bridge type *)(value))
#define SPELLED(string, wanted) CHECK(strcmp([(string) UTF8String], wanted) == 0)

static void strings(void)
{
	NSString *constant = @"Galapagos";
	SAME([constant length], 9);
	SAME([constant characterAtIndex:4], 'p');
	CHECK([constant isKindOfClass:[NSString class]]);
	CHECK((__bridge void *)[constant copy] == (__bridge void *)constant);
	SPELLED([constant substringFromIndex:4], "pagos");
	SPELLED([constant stringByAppendingString:@" 갈라파고스"], "Galapagos 갈라파고스");
	SPELLED([constant uppercaseString], "GALAPAGOS");
	CHECK([constant hasPrefix:@"Gala"] && ![constant hasPrefix:@"gala"] && [constant hasSuffix:@"gos"]);
	SAME([constant rangeOfString:@"pag"].location, 4);
	SAME([constant rangeOfString:@"os x"].location, NSNotFound);
	SAME([constant compare:@"Galbraith"], -1);
	SAME([@" 42 islands" intValue], 42);
	CHECK([@"2.5" doubleValue] == 2.5);

	CFStringRef made = CFStringCreateWithFormat(NULL, NULL, CFSTR("%d finches, %@"), 13, constant);
	SPELLED(NS(NSString, made), "13 finches, Galapagos");
	SAME(CFGetRetainCount(made), 1);
	@autoreleasepool {
		id kept = NS(NSString, made);
		CHECK([kept isEqual:@"13 finches, Galapagos"] && [@"13 finches, Galapagos" isEqual:kept]);
		SAME([kept hash], CFHash(made));
		SAME([kept hash], [@"13 finches, Galapagos" hash]);
	}
	SAME(CFGetRetainCount(made), 1);
	__weak NSString *weak = NS(NSString, made);
	CHECK(weak != nil);
	CFRelease(made);
	CHECK(weak == nil);

	CFMutableStringRef changing = CFStringCreateMutable(NULL, 0);
	[NS(NSMutableString, changing) appendString:@"tortoise"];
	[NS(NSMutableString, changing) insertString:@"giant " atIndex:0];
	[NS(NSMutableString, changing) replaceOccurrencesOfString:@"t" withString:@"T" options:0 range:NSMakeRange(0, 8)];
	SPELLED(NS(NSString, changing), "gianT Tortoise");
	NSString *copy = [NS(NSString, changing) copy];
	[NS(NSMutableString, changing) deleteCharactersInRange:NSMakeRange(0, 6)];
	SPELLED(copy, "gianT Tortoise");
	SPELLED(NS(NSString, changing), "Tortoise");
	CFRelease(changing);
}

static void own_strings(void)
{
	Letters *letters = [Letters of:"marine iguana"];
	CFStringRef string = CF(CFStringRef, letters);
	char text[32];
	SAME(CFGetTypeID(string), CFStringGetTypeID());
	SAME(CFStringGetLength(string), 13);
	SAME(CFStringGetCharacterAtIndex(string, 7), 'i');
	CHECK(CFStringGetCString(string, text, sizeof(text), kCFStringEncodingUTF8) && !strcmp(text, "marine iguana"));
	CHECK(!CFStringGetCString(string, text, 13, kCFStringEncodingUTF8));
	CHECK(CFEqual(string, CFSTR("marine iguana")) && CFEqual(CFSTR("marine iguana"), string));
	CHECK(!CFEqual(string, CFSTR("marine iguanas")));
	SAME(CFHash(string), CFHash(CFSTR("marine iguana")));
	SAME(CFStringFind(string, CFSTR("iguana"), 0).location, 7);
	CHECK(CFStringGetCStringPtr(string, kCFStringEncodingUTF8) == NULL);

	CFStringRef part = CFStringCreateWithSubstring(NULL, string, CFRangeMake(0, 6));
	CHECK(CFEqual(part, CFSTR("marine")));
	CFRelease(part);
	CFStringRef told = CFStringCreateWithFormat(NULL, NULL, CFSTR("<%@>"), string);
	CHECK(CFEqual(told, CFSTR("<marine iguana>")));
	CFRelease(told);
	CFStringRef joined = CFStringCreateMutableCopy(NULL, 0, string);
	CFStringAppend((CFMutableStringRef)joined, string);
	SAME(CFStringGetLength(joined), 26);
	CFRelease(joined);

	Page *page = [[Page alloc] init];
	CFMutableStringRef changing = CF(CFMutableStringRef, page);
	CFStringAppend(changing, CFSTR("  sea lion"));
	CFStringAppendCString(changing, "s ", kCFStringEncodingUTF8);
	CFStringTrimWhitespace(changing);
	SPELLED(page, "sea lions");
	CFStringUppercase(changing, NULL);
	CFStringReplace(changing, CFRangeMake(0, 3), CFSTR("Sea"));
	CFStringInsert(changing, 0, CFSTR("two "));
	CFStringAppendFormat(changing, NULL, CFSTR(", %d"), 5);
	SPELLED(page, "two Sea LIONS, 5");
	SAME(CFStringFindAndReplace(changing, CFSTR("S"), CFSTR("z"), CFRangeMake(0, 13), 0), 2);
	SPELLED(page, "two zea LIONz, 5");
}

static void collections(void)
{
	NSArray *array = @[ @"finch", @"tortoise", @3 ];
	CFArrayRef list = CF(CFArrayRef, array);
	SAME(CFArrayGetCount(list), 3);
	CHECK(CFEqual(CFArrayGetValueAtIndex(list, 1), CFSTR("tortoise")));
	CHECK([array containsObject:@"finch"] && [array indexOfObject:@4] == NSNotFound);
	int seen = 0;
	for (id object in array) seen += [object isEqual:array[(NSUInteger)seen]] ? 1 : 100;
	SAME(seen, 3);

	Squares *squares = [[Squares alloc] init];
	list = CF(CFArrayRef, squares);
	SAME(CFArrayGetCount(list), 20);
	CHECK([NS(NSNumber, CFArrayGetValueAtIndex(list, 5)) intValue] == 25);
	int nine = 9;
	CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &nine);
	SAME(CFArrayGetFirstIndexOfValue(list, CFRangeMake(0, 20), number), 3);
	CFRelease(number);
	int total = 0;
	for (NSNumber *square in squares) total += [square intValue];
	SAME(total, 2470);
	CFArrayRef copy = CFArrayCreateCopy(NULL, list);
	CHECK(CFEqual(copy, list) && CFEqual(list, copy) && [squares isEqual:NS(NSArray, copy)]);
	CFRelease(copy);

	NSDictionary *islands = @{ @"Isabela" : @4586, @"Fernandina" : @642 };
	SAME([islands[@"Isabela"] intValue], 4586);
	CHECK(CFDictionaryContainsKey(CF(CFDictionaryRef, islands), CFSTR("Fernandina")) && islands[@"Baltra"] == nil);
	total = 0;
	for (NSString *name in islands) total += [islands[name] intValue];
	SAME(total, 5228);
	Names *names = [[Names alloc] init];
	CFDictionaryRef map = CF(CFDictionaryRef, names);
	SAME(CFDictionaryGetCount(map), 2);
	CHECK(CFEqual(CFDictionaryGetValue(map, CFSTR("two")), (__bridge CFTypeRef)@2));
	const void *found = NULL;
	CHECK(CFDictionaryGetValueIfPresent(map, CFSTR("one"), &found) && [NS(NSNumber, found) intValue] == 1);
	CHECK(!CFDictionaryGetValueIfPresent(map, CFSTR("three"), &found));
	NSDictionary *same = @{ @"one" : @1, @"two" : @2 };
	CHECK([names isEqual:same] && [same isEqual:names]);

	CFMutableDictionaryRef changing = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
	                                                            &kCFTypeDictionaryValueCallBacks);
	NSMutableDictionary *dictionary = NS(NSMutableDictionary, changing);
	CFMutableArrayRef objects = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	CFMutableSetRef set = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
	@autoreleasepool {
		dictionary[@"key"] = [[Counted alloc] init];
		[NS(NSMutableArray, objects) addObject:[[Counted alloc] init]];
		[NS(NSMutableSet, set) addObject:[[Counted alloc] init]];
		[NS(NSMutableSet, set) addObject:[[Counted alloc] init]];
		SAME([NS(NSSet, set) count], 1);
		CHECK(CFSetContainsValue(set, CFDictionaryGetValue(changing, CFSTR("key"))));
	}
	SAME(left, 1);
	CFRelease(objects);
	CFRelease(set);
	SAME(left, 3);
	dictionary[@"key"] = nil;
	SAME(left, 4);
	dictionary = nil;
	CFRelease(changing);
}

static void values(void)
{
	SAME(CFGetTypeID(CF(CFTypeRef, @1)), CFNumberGetTypeID());
	CHECK(CF(CFBooleanRef, @YES) == kCFBooleanTrue && [NS(NSNumber, kCFBooleanFalse) boolValue] == NO);
	CHECK([@YES isEqual:@1] && [@1 isEqual:@YES] && [@1 isEqual:@1.0] && ![@1 isEqual:@"1"]);
	SAME([@1 hash], [@1.0 hash]);
	SAME([@(-3) longLongValue], -3);
	CHECK([@(-3.75) intValue] == -3 && [@(-3) doubleValue] == -3.0 && [@0.5 boolValue]);
	CHECK([@(0xFFFFFFFFFFFFFFFFull) unsignedLongLongValue] == 0xFFFFFFFFFFFFFFFFull);
	SPELLED([@(0xFFFFFFFFFFFFFFFFull) description], "18446744073709551615");
	SPELLED([@(1.5) description], "1.5");
	SAME([@2 compare:@10], -1);
	CHECK(strcmp([@(1.5) objCType], "d") == 0 && strcmp([@YES objCType], "c") == 0);
	CHECK([NSNull null] == NS(NSNull, kCFNull) && CFEqual(kCFNull, CF(CFTypeRef, [NSNull null])));

	CFMutableDataRef bytes = CFDataCreateMutable(NULL, 0);
	[NS(NSMutableData, bytes) appendBytes:"island" length:6];
	[NS(NSMutableData, bytes) replaceBytesInRange:NSMakeRange(0, 2) withBytes:"gr" length:2];
	CHECK([NS(NSData, bytes) length] == 6 && memcmp([NS(NSData, bytes) bytes], "grland", 6) == 0);
	[NS(NSMutableData, bytes) setLength:2];
	SAME(CFDataGetLength(bytes), 2);
	CFRelease(bytes);

	CFDateRef early = CFDateCreate(NULL, 10), late = CFDateCreate(NULL, 20);
	CHECK([NS(NSDate, late) timeIntervalSinceDate:NS(NSDate, early)] == 10);
	SAME([NS(NSDate, early) compare:NS(NSDate, late)], -1);
	CFRelease(early);
	CFRelease(late);
}

static void others(void)
{
	Counted *counted = [[Counted alloc] init];
	CFStringRef told = CFStringCreateWithFormat(NULL, NULL, CFSTR("%@"), counted);
	CHECK(CFEqual(told, CFSTR("counted")));
	CFRelease(told);
	SAME(CFHash(CF(CFTypeRef, counted)), 7);
	CHECK(CFRetain(CF(CFTypeRef, counted)) == CF(CFTypeRef, counted));
	CFRelease(CF(CFTypeRef, counted));

	// A type without a class of its own.
	CFURLRef url = CFURLCreateWithString(NULL, CFSTR("https://example.org"), NULL);
	CFMutableArrayRef array = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	[NS(NSMutableArray, array) addObject:(__bridge id)url];
	SAME(CFGetRetainCount(url), 2);
	CFRelease(array);
	SAME(CFGetRetainCount(url), 1);
	CFRelease(url);

	// A block that is kept keeps what it holds.
	left = 0;
	@autoreleasepool {
		Counted *held = [[Counted alloc] init];
		int (^block)(void) = ^{ return held ? 5 : 0; };
		NSArray *blocks = @[ block ];
		held = nil;
		block = nil;
		SAME(left, 0);
		SAME(((int (^)(void))blocks[0])(), 5);
		CHECK([blocks[0] isKindOfClass:[NSObject class]]);
	}
	SAME(left, 1);
}

// What Apple's compiler writes into a program for `@7`, `@[ ]` and `@{ }` of what is known: the values as they lie
// in memory. The compiler of this test does not.
static void constants(void)
{
	struct { __unsafe_unretained Class is; const char *type; long long value; } whole = {
		objc_getClass("NSConstantIntegerNumber"), "i", -7};
	struct { __unsafe_unretained Class is; double value; } real = {objc_getClass("NSConstantDoubleNumber"), 2.5};
	const void *objects[] = {&whole, &real}, *keys[] = {CFSTR("a"), CFSTR("b")};
	struct { __unsafe_unretained Class is; unsigned long count; const void **objects; } list = {
		objc_getClass("NSConstantArray"), 2, objects};
	struct { __unsafe_unretained Class is; unsigned long options, count; const void **keys, **objects; } map = {
		objc_getClass("NSConstantDictionary"), 1, 2, keys, objects};
	CHECK([NS(NSNumber, &whole) isEqual:@(-7)] && [@(-7) isEqual:NS(NSNumber, &whole)]);
	CHECK([NS(NSNumber, &real) doubleValue] == 2.5 && [NS(NSNumber, &real) intValue] == 2);
	CHECK([NS(NSArray, &list) isEqual:(@[ @(-7), @2.5 ])] && CFArrayGetCount((CFArrayRef)&list) == 2);
	CHECK([NS(NSDictionary, &map) isEqual:(@{ @"a" : @(-7), @"b" : @2.5 })]);
	SAME([[NS(NSDictionary, &map) keyEnumerator] nextObject] != nil, 1);
}

static void wrong_uses(void)
{
	int caught = 0;
	@try {
		[(NSMutableString *)@"constant" appendString:@"!"];
	} @catch (NSException *exception) {
		CHECK([[exception name] isEqual:NSInvalidArgumentException]);
		caught++;
	}
	@try {
		(void)@[ @1 ][1];
	} @catch (NSException *exception) {
		CHECK([[exception name] isEqual:NSRangeException]);
		SPELLED([exception reason], "*** -[__NSCFArray objectAtIndex:]: the index is beyond the end");
		caught++;
	}
	@try {
		[(id)@"text" nextObject];
	} @catch (NSException *exception) {
		CHECK([[exception reason] hasPrefix:@"-[__NSCFConstantString nextObject]: unrecognized selector"]);
		caught++;
	}
	SAME(caught, 3);
}

int bench_main(void)
{
	@autoreleasepool {
		strings();
		own_strings();
		collections();
		values();
		others();
		constants();
		wrong_uses();
	}
	return bench_wrong;
}
