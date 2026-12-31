// SPDX-License-Identifier: Apache-2.0
// Values read, set and watched by their names.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <objc/runtime.h>

#define IS(string, wanted) \
	do { \
		NSString *is = [NSString stringWithFormat:@"%@", (string)]; \
		if (![is isEqual:(wanted)]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [(wanted) UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)
#define THROWS(expression, wanted) \
	do { \
		NSString *name = @"nothing"; \
		@try { (void)(expression); } @catch (NSException *exception) { name = [exception name]; } \
		IS(name, wanted); \
	} while (0)

typedef struct { float a, b, c; } Three;

@interface Bird : NSObject {
@public
	int _age;
	NSString *isColour;
	NSString *_hidden;
	Three place;
	NSMutableArray *_eggs;
	NSMutableSet *_friends;
	int asked;
}
@property (copy) NSString *name, *family;
@property double weight;
@property (getter=isTame) BOOL tame;
@property NSRange range;
@property Three three;
@property (retain) Bird *mate;
@property (copy) NSArray *songs;
@property (copy) NSSet *seeds;
@property (copy) NSOrderedSet *steps;
@property char letter;
@property unsigned long long number;
@property Class kind;
@end
@implementation Bird
- (NSString *)getMotto { return @"up"; }
- (NSString *)fullName { return [NSString stringWithFormat:@"%@ %@", _name, _family]; }
+ (NSSet *)keyPathsForValuesAffectingFullName { return [NSSet setWithObjects:@"name", @"family", nil]; }
- (NSString *)mateName { return [_mate name]; }
+ (NSSet *)keyPathsForValuesAffectingMateName { return [NSSet setWithObject:@"mate.name"]; }
- (int)ring { return asked; }
- (void)setRing:(int)ring {
	[self willChangeValueForKey:@"ring"];
	asked = ring;
	[self didChangeValueForKey:@"ring"];
}
+ (BOOL)automaticallyNotifiesObserversOfRing { return NO; }
- (BOOL)validateName:(id *)value error:(NSError **)error {
	if ([*value length]) return YES;
	*value = @"none";
	return NO;
}
// An array that only the messages of the object show.
- (NSUInteger)countOfSquares { return 4; }
- (id)objectInSquaresAtIndex:(NSUInteger)index { return @(index * index); }
- (NSUInteger)countOfLetters { return 2; }
- (NSEnumerator *)enumeratorOfLetters { return [@[@"a", @"b"] objectEnumerator]; }
- (id)memberOfLetters:(id)one { return [@[@"a", @"b"] containsObject:one] ? one : nil; }
// Collections with messages to change them.
- (NSArray *)eggs { return _eggs; }
- (void)insertObject:(id)egg inEggsAtIndex:(NSUInteger)index {
	if (!_eggs) _eggs = [NSMutableArray new];
	[_eggs insertObject:egg atIndex:index];
}
- (void)removeObjectFromEggsAtIndex:(NSUInteger)index { [_eggs removeObjectAtIndex:index]; }
- (void)replaceObjectInEggsAtIndex:(NSUInteger)index withObject:(id)egg {
	[_eggs replaceObjectAtIndex:index withObject:egg];
}
- (NSSet *)friends { return _friends; }
- (void)addFriendsObject:(id)one {
	if (!_friends) _friends = [NSMutableSet new];
	[_friends addObject:one];
}
- (void)removeFriendsObject:(id)one { [_friends removeObject:one]; }
// Looks like a change to a set, and is none.
- (void)addName:(NSString *)more { [self setName:[_name stringByAppendingString:more]]; }
@end

// Keeps what it hears.
@interface Watcher : NSObject {
@public
	NSMutableArray *heard;
	void (^then)(void);
}
@end
@implementation Watcher
- (instancetype)init {
	if ((self = [super init])) heard = [NSMutableArray new];
	return self;
}
static NSString *flat(id value) {
	if ([value isKindOfClass:[NSArray class]]) return [value componentsJoinedByString:@"+"];
	if ([value isKindOfClass:[NSSet class]]) return [[value allObjects] componentsJoinedByString:@"+"];
	if ([value isKindOfClass:[NSOrderedSet class]]) return [[value array] componentsJoinedByString:@"+"];
	return value ? value == [NSNull null] ? @"nil" : [value description] : @"-";
}
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
	NSIndexSet *indexes = change[NSKeyValueChangeIndexesKey];
	[heard addObject:[NSString stringWithFormat:@"%@%@ %@ %@>%@%@%s", path, change[NSKeyValueChangeNotificationIsPriorKey] ? @"?" : @"",
		change[NSKeyValueChangeKindKey], flat(change[NSKeyValueChangeOldKey]), flat(change[NSKeyValueChangeNewKey]),
		indexes ? [NSString stringWithFormat:@" at %lu", [indexes firstIndex]] : @"", context ? (char *)context : ""]];
	if (then) then();
}
- (NSString *)all {
	NSString *all = [heard componentsJoinedByString:@"; "];
	[heard removeAllObjects];
	return all;
}
@end
#define HEARD(wanted) IS([watcher all], wanted)
enum { BOTH = NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld };

static void reading(void) {
	Bird *bird = [Bird new];
	[bird setValue:@"Ada" forKey:@"name"];
	IS([bird name], @"Ada");
	IS([bird valueForKey:@"motto"], @"up");
	[bird setValue:@3 forKey:@"age"];
	CHECK(bird->_age == 3);
	IS([bird valueForKey:@"age"], @"3");
	[bird setValue:@"red" forKey:@"colour"];
	IS(bird->isColour, @"red");
	IS([bird valueForKey:@"colour"], @"red");
	[bird setValue:@YES forKey:@"tame"];
	CHECK([bird isTame]);
	IS([bird valueForKey:@"tame"], @"1");
	[bird setValue:@2.5 forKey:@"weight"];
	CHECK([bird weight] == 2.5);
	[bird setValue:@"4.25" forKey:@"weight"];
	CHECK([bird weight] == 4.25);
	[bird setValue:@'x' forKey:@"letter"];
	CHECK([bird letter] == 'x');
	[bird setValue:@ULLONG_MAX forKey:@"number"];
	CHECK([bird number] == ULLONG_MAX);
	[bird setValue:[NSData class] forKey:@"kind"];
	CHECK([bird valueForKey:@"kind"] == [NSData class]);

	// Structures come and go in values.
	[bird setValue:[NSValue valueWithRange:NSMakeRange(3, 4)] forKey:@"range"];
	CHECK(NSEqualRanges([bird range], NSMakeRange(3, 4)));
	CHECK(NSEqualRanges([[bird valueForKey:@"range"] rangeValue], NSMakeRange(3, 4)));
	Three three = {1, 2, 3}, again = {0};
	[bird setValue:[NSValue value:&three withObjCType:@encode(Three)] forKey:@"place"];
	CHECK(bird->place.c == 3);
	[[bird valueForKey:@"place"] getValue:&again];
	CHECK(again.a == 1 && again.b == 2 && again.c == 3);
	THROWS([bird setValue:@"no" forKey:@"range"], NSInvalidArgumentException);

	THROWS([bird valueForKey:@"nest"], NSUndefinedKeyException);
	THROWS([bird setValue:@1 forKey:@"nest"], NSUndefinedKeyException);
	THROWS([bird setValue:nil forKey:@"weight"], NSInvalidArgumentException);
	THROWS([bird setValue:nil forKey:@"age"], NSInvalidArgumentException);
	[bird setValue:nil forKey:@"name"];
	CHECK(![bird name]);

	id value = @"";
	CHECK(![bird validateValue:&value forKey:@"name" error:NULL]);
	IS(value, @"none");
	CHECK([bird validateValue:&value forKey:@"family" error:NULL]);

	NSArray *squares = [bird valueForKey:@"squares"];
	CHECK([squares isKindOfClass:[NSArray class]]);
	IS([squares componentsJoinedByString:@" "], @"0 1 4 9");
	NSSet *letters = [bird valueForKey:@"letters"];
	CHECK([letters isKindOfClass:[NSSet class]] && [letters containsObject:@"b"] && [letters count] == 2);

	[bird setValuesForKeysWithDictionary:@{@"name": @"Bo", @"family": [NSNull null], @"weight": @1}];
	NSDictionary *some = [bird dictionaryWithValuesForKeys:@[@"name", @"family"]];
	IS(some[@"name"], @"Bo");
	CHECK(some[@"family"] == [NSNull null]);
}

static void paths(void) {
	NSMutableArray *birds = [NSMutableArray array];
	for (int one = 0; one < 4; one++) {
		Bird *bird = [Bird new];
		[bird setName:[NSString stringWithFormat:@"b%d", one % 3]];
		[bird setWeight:one];
		bird->_age = 10 * one;
		[bird setSongs:one == 1 ? nil : @[@"la", @(one)]];
		if (one) [bird setMate:birds[one - 1]];
		[birds addObject:bird];
	}
	Bird *last = birds[3];
	IS([last valueForKeyPath:@"mate.mate.name"], @"b1");
	[last setValue:@"new" forKeyPath:@"mate.name"];
	IS([birds[2] name], @"new");
	[last setValue:@"b2" forKeyPath:@"mate.name"];
	CHECK(![last valueForKeyPath:@"mate.mate.mate.mate.name"]);
	IS([[birds valueForKey:@"name"] componentsJoinedByString:@" "], @"b0 b1 b2 b0");
	CHECK([birds valueForKey:@"mate"][0] == [NSNull null]);
	IS([birds valueForKeyPath:@"@count"], @"4");
	IS([birds valueForKeyPath:@"@sum.age"], @"60");
	IS([birds valueForKeyPath:@"@avg.weight"], @"1.5");
	IS([birds valueForKeyPath:@"@max.age"], @"30");
	IS([birds valueForKeyPath:@"@min.name"], @"b0");
	CHECK([[birds valueForKeyPath:@"@distinctUnionOfObjects.name"] count] == 3);
	CHECK([[birds valueForKeyPath:@"@unionOfObjects.name"] count] == 4);
	CHECK([[birds valueForKeyPath:@"@unionOfObjects.songs"] count] == 3);
	IS([birds valueForKeyPath:@"@unionOfObjects.mate.name"][1], @"b1");
	NSArray *two = @[birds, @[last]];
	CHECK([[two valueForKeyPath:@"@unionOfArrays.age"] count] == 5);
	CHECK([[two valueForKeyPath:@"@distinctUnionOfArrays.age"] count] == 4);
	IS(([@[@3, @1, @2] valueForKeyPath:@"@max.self"]), @"3");
	NSSet *set = [NSSet setWithArray:birds];
	CHECK([[set valueForKey:@"name"] count] == 3 && [[set valueForKey:@"mate"] count] == 3);
	[birds setValue:@7 forKey:@"age"];
	CHECK(last->_age == 7);

	NSMutableDictionary *names = [NSMutableDictionary dictionaryWithObject:last forKey:@"last"];
	IS([names valueForKeyPath:@"last.name"], @"b0");
	IS([names valueForKey:@"@count"], @"1");
	[names setValue:@1 forKey:@"one"];
	[names setValue:nil forKey:@"last"];
	IS([[names allKeys] componentsJoinedByString:@" "], @"one");
	CHECK(![[NSNull null] valueForKeyPath:@"any"]);
}

static void collections(void) {
	Bird *bird = [Bird new];
	[bird setSongs:@[@"a", @"b"]];
	NSMutableArray *songs = [bird mutableArrayValueForKey:@"songs"];
	[songs addObject:@"c"];
	[songs removeObjectAtIndex:0];
	[songs replaceObjectAtIndex:0 withObject:@"B"];
	IS([[bird songs] componentsJoinedByString:@""], @"Bc");
	NSMutableArray *eggs = [bird mutableArrayValueForKey:@"eggs"];
	[eggs addObjectsFromArray:@[@1, @2, @3]];
	[eggs removeLastObject];
	[eggs exchangeObjectAtIndex:0 withObjectAtIndex:1];
	IS([bird->_eggs componentsJoinedByString:@""], @"21");
	NSMutableSet *friends = [bird mutableSetValueForKey:@"friends"];
	[friends addObjectsFromArray:@[@"x", @"y"]];
	[friends removeObject:@"x"];
	CHECK([bird->_friends isEqual:[NSSet setWithObject:@"y"]]);
	[[bird mutableSetValueForKey:@"seeds"] addObject:@"oat"];
	CHECK([[bird seeds] containsObject:@"oat"]);
	NSMutableOrderedSet *steps = [bird mutableOrderedSetValueForKey:@"steps"];
	[bird setSteps:[NSOrderedSet orderedSetWithObject:@1]];
	[steps addObject:@2];
	[steps addObject:@1];
	IS([[[bird steps] array] componentsJoinedByString:@""], @"12");
}

static void watching(void) {
	Bird *bird = [Bird new];
	Watcher *watcher = [Watcher new];
	Class before = object_getClass(bird);
	[bird addObserver:watcher forKeyPath:@"name" options:BOTH | NSKeyValueObservingOptionInitial context:" c"];
	HEARD(@"name 1 ->nil c");
	CHECK([bird class] == before && [bird isMemberOfClass:before] && object_getClass(bird) != before);
	[bird setName:@"Ada"];
	HEARD(@"name 1 nil>Ada c");
	[bird setValue:@"Bo" forKey:@"name"];
	HEARD(@"name 1 Ada>Bo c");
	[bird addName:@"b"];
	HEARD(@"name 1 Bo>Bob c");
	[[Bird new] setName:@"other"];
	HEARD(@"");
	THROWS([bird removeObserver:watcher forKeyPath:@"family"], NSRangeException);
	THROWS([bird removeObserver:watcher forKeyPath:@"name" context:"other"], NSRangeException);
	[bird removeObserver:watcher forKeyPath:@"name"];
	CHECK(object_getClass(bird) == before && ![bird observationInfo]);
	[bird setName:@"Cy"];
	HEARD(@"");

	// Values of every kind, and one kept without a message.
	[bird addObserver:watcher forKeyPath:@"weight" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"tame" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"letter" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"number" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"kind" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"range" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"three" options:NSKeyValueObservingOptionPrior context:NULL];
	[bird addObserver:watcher forKeyPath:@"age" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"ring" options:BOTH context:NULL];
	[bird setWeight:1.5];
	[bird setTame:YES];
	[bird setLetter:'c'];
	[bird setNumber:1ull << 40];
	[bird setKind:[NSData class]];
	HEARD(@"weight 1 0>1.5; tame 1 0>1; letter 1 0>99; number 1 0>1099511627776; kind 1 nil>NSData");
	[bird setRange:NSMakeRange(1, 2)];
	CHECK(NSEqualRanges([bird range], NSMakeRange(1, 2)));
	HEARD(@"range 1 NSRange: {0, 0}>NSRange: {1, 2}");
	[bird setThree:(Three){1, 2, 3}];
	CHECK([bird three].b == 2);
	HEARD(@"three? 1 ->-; three 1 ->-");
	[bird setValue:@2 forKey:@"age"];
	HEARD(@"age 1 0>2");
	[bird setRing:5];
	HEARD(@"ring 1 0>5");
	for (NSString *key in @[@"weight", @"tame", @"letter", @"number", @"kind", @"range", @"three", @"age", @"ring"])
		[bird removeObserver:watcher forKeyPath:key];
	CHECK(object_getClass(bird) == before);
}

static void watching_far(void) {
	Bird *bird = [Bird new], *one = [Bird new], *two = [Bird new];
	Watcher *watcher = [Watcher new];
	[one setName:@"one"];
	[two setName:@"two"];
	[bird addObserver:watcher forKeyPath:@"mate.name" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"mateName" options:BOTH context:NULL];
	[bird addObserver:watcher forKeyPath:@"fullName" options:NSKeyValueObservingOptionNew context:NULL];
	[bird setMate:one];
	HEARD(@"mate.name 1 nil>one; mateName 1 nil>one");
	[one setName:@"1"];
	HEARD(@"mate.name 1 one>1; mateName 1 one>1");
	[bird setMate:two];
	HEARD(@"mate.name 1 1>two; mateName 1 1>two");
	[one setName:@"gone"];
	HEARD(@"");
	CHECK(object_getClass(one) == [Bird class]);
	[two setName:@"2"];
	HEARD(@"mate.name 1 two>2; mateName 1 two>2");
	[bird setName:@"N"];
	[bird setFamily:@"F"];
	HEARD(@"fullName 1 ->N (null); fullName 1 ->N F");
	[bird removeObserver:watcher forKeyPath:@"mate.name"];
	[bird removeObserver:watcher forKeyPath:@"mateName"];
	[bird removeObserver:watcher forKeyPath:@"fullName"];
	CHECK(object_getClass(two) == [Bird class] && object_getClass(bird) == [Bird class]);
	THROWS([@[bird] addObserver:watcher forKeyPath:@"name" options:0 context:NULL], NSInvalidArgumentException);

	NSArray *both = @[one, two];
	NSIndexSet *all = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)];
	[both addObserver:watcher toObjectsAtIndexes:all forKeyPath:@"weight" options:0 context:NULL];
	[both setValue:@1 forKey:@"weight"];
	HEARD(@"weight 1 ->-; weight 1 ->-");
	[both removeObserver:watcher fromObjectsAtIndexes:all forKeyPath:@"weight"];
}

static void watching_collections(void) {
	Bird *bird = [Bird new];
	Watcher *watcher = [Watcher new];
	for (NSString *key in @[@"songs", @"eggs", @"friends", @"seeds"])
		[bird addObserver:watcher forKeyPath:key options:BOTH context:NULL];
	[bird setSongs:@[@"a"]];
	NSMutableArray *songs = [bird mutableArrayValueForKey:@"songs"];
	[songs addObject:@"b"];
	[songs removeObjectAtIndex:0];
	[songs replaceObjectAtIndex:0 withObject:@"c"];
	HEARD(@"songs 1 nil>a; songs 2 ->b at 1; songs 3 a>- at 0; songs 4 b>c at 0");
	[bird insertObject:@1 inEggsAtIndex:0];
	[[bird mutableArrayValueForKey:@"eggs"] addObject:@2];
	[bird replaceObjectInEggsAtIndex:1 withObject:@3];
	[bird removeObjectFromEggsAtIndex:0];
	HEARD(@"eggs 2 ->1 at 0; eggs 2 ->2 at 1; eggs 4 2>3 at 1; eggs 3 1>- at 0");
	[bird addFriendsObject:@"x"];
	NSMutableSet *friends = [bird mutableSetValueForKey:@"friends"];
	[friends addObject:@"y"];
	[friends removeObject:@"x"];
	HEARD(@"friends 2 ->x; friends 2 ->y; friends 3 x>-");
	[[bird mutableSetValueForKey:@"seeds"] setSet:[NSSet setWithObject:@"oat"]];
	[[bird mutableSetValueForKey:@"seeds"] setSet:[NSSet setWithObject:@"rye"]];
	[[bird mutableSetValueForKey:@"seeds"] intersectSet:[NSSet set]];
	HEARD(@"seeds 4 ->oat; seeds 4 oat>rye; seeds 3 rye>-");
	for (NSString *key in @[@"songs", @"eggs", @"friends", @"seeds"]) [bird removeObserver:watcher forKeyPath:key];
	CHECK(object_getClass(bird) == [Bird class]);
}

static void lives(void) {
	// An observer that goes away is told nothing more, and an object that goes away takes its watches with it.
	Bird *mate = [Bird new];
	__block Bird *bird = [Bird new];
	Watcher *watcher = [Watcher new];
	__unsafe_unretained Watcher *watching = watcher;
	[bird setMate:mate];
	[bird addObserver:watcher forKeyPath:@"mate.name" options:BOTH context:NULL];
	@autoreleasepool {
		[bird addObserver:[Watcher new] forKeyPath:@"name" options:BOTH context:NULL];
	}
	[bird setName:@"new"];
	@autoreleasepool { bird = nil; }
	[mate setName:@"later"];
	HEARD(@"");
	CHECK(object_getClass(mate) == [Bird class]);

	// An observer may set the value again, and may leave while it is told.
	watcher->then = ^{ if ([mate weight] < 3) [mate setWeight:[mate weight] + 1]; };
	[mate addObserver:watcher forKeyPath:@"weight" options:NSKeyValueObservingOptionNew context:NULL];
	[mate setWeight:1];
	HEARD(@"weight 1 ->1; weight 1 ->2; weight 1 ->3");
	watcher->then = ^{ [mate removeObserver:watching forKeyPath:@"weight"]; };
	[mate setWeight:1];
	[mate setWeight:2];
	HEARD(@"weight 1 ->1");
	CHECK(object_getClass(mate) == [Bird class]);

	CHECK(object_getClass(mate) == [Bird class] && ![mate observationInfo]);

	Bird *unready = [Bird new], *plain = [Bird new];
	[unready addObserver:plain forKeyPath:@"name" options:0 context:NULL];
	THROWS([unready setName:@"x"], NSInternalInconsistencyException);
	[unready removeObserver:plain forKeyPath:@"name"];
}

int bench_main(void) {
	@autoreleasepool {
		reading();
		paths();
		collections();
		watching();
		watching_far();
		watching_collections();
		lives();
	}
	return bench_wrong;
}
