// SPDX-License-Identifier: Apache-2.0
// The messages of arrays, dictionaries, sets, ordered sets and sets of indexes that Foundation adds.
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

@interface Range : NSArray
@end
@implementation Range
- (NSUInteger)count { return 5; }
- (id)objectAtIndex:(NSUInteger)index { return @(index); }
@end

@interface Diary : NSMutableDictionary {
	NSMutableArray *names, *notes;
}
@end
@implementation Diary
- (instancetype)initWithCapacity:(NSUInteger)capacity
{
	if ((self = [super init])) {
		names = [NSMutableArray array];
		notes = [NSMutableArray array];
	}
	return self;
}
- (instancetype)init { return [self initWithCapacity:0]; }
- (NSUInteger)count { return names.count; }
- (id)objectForKey:(id)key
{
	NSUInteger index = [names indexOfObject:key];
	return index == NSNotFound ? nil : notes[index];
}
- (NSEnumerator *)keyEnumerator { return names.objectEnumerator; }
- (void)setObject:(id)object forKey:(id)key
{
	[self removeObjectForKey:key];
	[names addObject:key];
	[notes addObject:object];
}
- (void)removeObjectForKey:(id)key
{
	NSUInteger index = [names indexOfObject:key];
	if (index == NSNotFound) return;
	[names removeObjectAtIndex:index];
	[notes removeObjectAtIndex:index];
}
@end

#define JOINED(collection, wanted) IS([(collection) componentsJoinedByString:@" "], wanted)

static void arrays(void)
{
	CHECK([[NSArray alloc] init].count == 0 && [NSArray array].count == 0 && @[].count == 0);
	NSArray *array = [NSArray arrayWithObjects:@"c", @"a", @"b", nil];
	JOINED(array, @"c a b");
	JOINED([array sortedArrayUsingSelector:@selector(compare:)], @"a b c");
	JOINED([array arrayByAddingObject:@"d"], @"c a b d");
	JOINED([array subarrayWithRange:NSMakeRange(1, 2)], @"a b");
	JOINED(array.reverseObjectEnumerator.allObjects, @"b a c");
	JOINED([array objectsAtIndexes:[NSIndexSet indexSetWithIndex:2]], @"b");
	SAME([array indexOfObjectPassingTest:^BOOL(id object, NSUInteger index, BOOL *stop) { return [object isEqual:@"a"]; }], 1);
	CHECK(![array isKindOfClass:[NSMutableArray class]] || [array copy] == array);
	THROWS([array objectAtIndex:3], NSRangeException);
	THROWS([(NSMutableArray *)array addObject:@"x"], NSInvalidArgumentException);
	THROWS([NSArray arrayWithObject:(id __nonnull)nil], NSInvalidArgumentException);

	// Many, with equal ones that have to stay in their order.
	NSMutableArray *many = [NSMutableArray array];
	for (unsigned index = 0; index < 1000; index++) [many addObject:@(index * 7919 % 1000)];
	NSArray *sorted = [many sortedArrayWithOptions:NSSortStable usingComparator:^(id one, id other) {
		return [@([one intValue] / 10) compare:@([other intValue] / 10)];
	}];
	int wrong = 0;
	for (NSUInteger index = 1; index < 1000; index++) {
		int one = [sorted[index - 1] intValue], other = [sorted[index] intValue];
		if (one / 10 > other / 10) wrong++;
		if (one / 10 == other / 10 && [many indexOfObject:@(one)] > [many indexOfObject:@(other)]) wrong++;
	}
	SAME(wrong, 0);
	[many sortUsingSelector:@selector(compare:)];
	SAME([many indexOfObject:@500 inSortedRange:NSMakeRange(0, 1000) options:0 usingComparator:^(id one, id other) {
		return [one compare:other];
	}], 500);
	SAME([many indexOfObject:@99999 inSortedRange:NSMakeRange(0, 1000) options:NSBinarySearchingInsertionIndex
	            usingComparator:^(id one, id other) { return [one compare:other]; }], 1000);

	NSMutableArray *text = [@[ @1, @2, @3, @2, @4 ] mutableCopy];
	[text removeObject:@2];
	JOINED(text, @"1 3 4");
	[text insertObject:@0 atIndex:0];
	[text exchangeObjectAtIndex:0 withObjectAtIndex:3];
	JOINED(text, @"4 1 3 0");
	[text replaceObjectsInRange:NSMakeRange(1, 2) withObjectsFromArray:@[ @7, @8, @9 ]];
	JOINED(text, @"4 7 8 9 0");
	NSMutableIndexSet *indexes = [NSMutableIndexSet indexSetWithIndex:0];
	[indexes addIndex:4];
	[text removeObjectsAtIndexes:indexes];
	JOINED(text, @"7 8 9");
	[text insertObjects:@[ @"a", @"b" ] atIndexes:indexes];
	JOINED(text, @"a 7 8 9 b");
	text[5] = @"end";
	[text setArray:text];
	SAME(text.count, 6);
	@try {
		for (id object in text) [text removeObject:object];
		CHECK(!"the change was not noticed");
	} @catch (NSException *exception) {
		CHECK([exception.reason containsString:@"mutated while being enumerated"]);
	}

	Range *own = [[Range alloc] init];
	JOINED(own, @"0 1 2 3 4");
	JOINED([own sortedArrayUsingComparator:^(id one, id other) { return [other compare:one]; }], @"4 3 2 1 0");
	JOINED([NSMutableArray arrayWithArray:own], @"0 1 2 3 4");
	__block int sum = 0;
	[own enumerateObjectsWithOptions:NSEnumerationReverse usingBlock:^(id object, NSUInteger index, BOOL *stop) {
		sum = sum * 10 + [object intValue];
		*stop = index == 2;
	}];
	SAME(sum, 432);
	IS([(@[ @"a", @"b c", @[ @1, @-1.5 ], @"\u00e9\n" ]) description],
	   @"(\n    a,\n    \"b c\",\n        (\n        1,\n        \"-1.5\"\n    ),\n    \"\\U00e9\\n\"\n)");
}

static void dictionaries(void)
{
	NSDictionary *map = [NSDictionary dictionaryWithObjectsAndKeys:@1, @"one", @2, @"two", nil];
	SAME(map.count, 2);
	CHECK([map isEqual:(@{ @"two" : @2, @"one" : @1 })]);
	CHECK(([map isEqual:[NSDictionary dictionaryWithObjects:@[ @1, @2 ] forKeys:@[ @"one", @"two" ]]]));
	JOINED([map keysSortedByValueUsingSelector:@selector(compare:)], @"one two");
	JOINED([map allKeysForObject:@2], @"two");
	JOINED(([map objectsForKeys:@[ @"one", @"none" ] notFoundMarker:@"-"]), @"1 -");
	SAME([map keysOfEntriesPassingTest:^BOOL(id key, id object, BOOL *stop) { return [object intValue] > 1; }].count, 1);
	IS([(@{ @"b" : @{ @"x y" : @1 }, @"a" : @[ @2 ] }) description],
	   @"{\n    a =     (\n        2\n    );\n    b =     {\n        \"x y\" = 1;\n    };\n}");
	NSMutableString *key = [@"key" mutableCopy];
	NSMutableDictionary *changing = [NSMutableDictionary dictionaryWithObject:@1 forKey:key];
	[key appendString:@"s"];
	CHECK(changing[@"key"] != nil && changing[@"keys"] == nil);
	[changing addEntriesFromDictionary:map];
	[changing removeObjectsForKeys:@[ @"key", @"one" ]];
	IS(changing.allKeys.firstObject, @"two");
	THROWS([changing setObject:(id __nonnull)nil forKey:@"x"], NSInvalidArgumentException);
	THROWS([(NSMutableDictionary *)map removeAllObjects], NSInvalidArgumentException);

	Diary *diary = [Diary dictionaryWithDictionary:map];
	CHECK([diary isKindOfClass:[Diary class]] && [diary isEqual:map] && [map isEqual:diary]);
	diary[@"three"] = @3;
	diary[@"one"] = nil;
	SAME(diary.count, 2);
	SAME(CFDictionaryGetCount((__bridge CFDictionaryRef)diary), 2);
	CHECK([[diary copy] isEqual:(@{ @"two" : @2, @"three" : @3 })]);
	[diary removeAllObjects];
	SAME(diary.count, 0);
}

static void sets(void)
{
	NSSet *set = [NSSet setWithObjects:@1, @2, @2, nil];
	SAME(set.count, 2);
	CHECK([set isSubsetOfSet:[set setByAddingObject:@3]] && [set intersectsSet:[NSSet setWithObject:@2]] && ![set containsObject:@3]);
	IS([[NSSet setWithObject:@"x"] description], @"{(\n    x\n)}");
	NSMutableSet *changing = [NSMutableSet setWithArray:@[ @1, @2, @3, @4 ]];
	[changing minusSet:set];
	CHECK([changing isEqual:([NSSet setWithObjects:@3, @4, nil])]);
	[changing unionSet:set];
	[changing intersectSet:[NSSet setWithArray:@[ @1, @4, @9 ]]];
	CHECK([changing isEqual:([NSSet setWithObjects:@4, @1, nil])]);

	NSCountedSet *counted = [NSCountedSet setWithArray:@[ @"a", @"b", @"a" ]];
	SAME(counted.count, 2);
	SAME([counted countForObject:@"a"], 2);
	[counted removeObject:@"a"];
	CHECK([counted containsObject:@"a"]);
	[counted removeObject:@"a"];
	CHECK(![counted containsObject:@"a"]);

	NSOrderedSet *ordered = [NSOrderedSet orderedSetWithObjects:@"c", @"a", @"c", @"b", nil];
	JOINED(ordered.array, @"c a b");
	SAME([ordered indexOfObject:@"b"], 2);
	JOINED(ordered.reversedOrderedSet.array, @"b a c");
	CHECK([ordered.set isEqual:([NSSet setWithObjects:@"a", @"b", @"c", nil])] && [ordered isEqual:[ordered mutableCopy]]);
	NSMutableOrderedSet *open = [ordered mutableCopy];
	[open addObject:@"a"];
	[open insertObject:@"z" atIndex:1];
	[open exchangeObjectAtIndex:0 withObjectAtIndex:3];
	JOINED(open.array, @"b z a c");
	[open moveObjectsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)] toIndex:2];
	JOINED(open.array, @"a c b z");
	[open minusSet:[NSSet setWithObject:@"c"]];
	open[0] = @"q";
	[open sortUsingComparator:^(id one, id other) { return [other compare:one]; }];
	JOINED(open.array, @"z q b");
}

static NSString *listed(NSIndexSet *set)
{
	NSMutableArray *ranges = [NSMutableArray array];
	[set enumerateRangesUsingBlock:^(NSRange range, BOOL *stop) { [ranges addObject:NSStringFromRange(range)]; }];
	return [ranges componentsJoinedByString:@" "];
}

static void indexes(void)
{
	NSMutableIndexSet *set = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 5)];
	[set addIndex:15];
	[set addIndex:20];
	[set addIndexesInRange:NSMakeRange(3, 2)];
	IS(listed(set), @"{3, 2} {10, 6} {20, 1}");
	SAME(set.count, 9);
	SAME([set indexGreaterThanIndex:4], 10);
	SAME([set indexLessThanIndex:10], 4);
	SAME([set indexLessThanOrEqualToIndex:2], NSNotFound);
	SAME([set countOfIndexesInRange:NSMakeRange(4, 8)], 3);
	CHECK([set containsIndexesInRange:NSMakeRange(10, 6)] && ![set containsIndexesInRange:NSMakeRange(10, 7)]);
	[set removeIndexesInRange:NSMakeRange(12, 2)];
	IS(listed(set), @"{3, 2} {10, 2} {14, 2} {20, 1}");
	[set shiftIndexesStartingAtIndex:11 by:3];
	IS(listed(set), @"{3, 2} {10, 1} {14, 1} {17, 2} {23, 1}");
	[set shiftIndexesStartingAtIndex:14 by:-4];
	IS(listed(set), @"{3, 2} {10, 1} {13, 2} {19, 1}");
	[set addIndexesInRange:NSMakeRange(5, 8)];
	IS(listed(set), @"{3, 12} {19, 1}");
	NSUInteger got[4];
	NSRange range = NSMakeRange(12, 100);
	SAME([set getIndexes:got maxCount:4 inIndexRange:&range], 4);
	CHECK(got[0] == 12 && got[2] == 14 && got[3] == 19);
	SAME(range.location, 20);
	// Compared with the plainest way to do the same.
	char plain[64] = {0};
	[set removeAllIndexes];
	unsigned next = 1, wrong = 0;
	for (int step = 0; step < 2000; step++) {
		next = next * 1103515245 + 12345;
		NSRange some = NSMakeRange(next >> 16 & 31, next >> 22 & 15);
		if (next >> 30 & 1) [set addIndexesInRange:some];
		else [set removeIndexesInRange:some];
		memset(plain + some.location, next >> 30 & 1, some.length);
		NSUInteger count = 0;
		for (NSUInteger index = 0; index < 64; index++) {
			count += (NSUInteger)plain[index];
			wrong += [set containsIndex:index] != plain[index];
		}
		wrong += set.count != count;
	}
	SAME(wrong, 0);
}

int bench_main(void)
{
	@autoreleasepool {
		arrays();
		dictionaries();
		sets();
		indexes();
	}
	return bench_wrong;
}
