// SPDX-License-Identifier: Apache-2.0
// Tables that say whose their objects are, a cache, and other small things.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) CHECK([(one) isEqual:(other)])
#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)

static id again(id object, Class class) {
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:NULL];
    return [NSKeyedUnarchiver unarchivedObjectOfClass:class fromData:data error:NULL];
}

static void numbers(void) {
    NSUUID *made = [NSUUID UUID], *other = [NSUUID UUID];
    CHECK(![made isEqual:other] && made.UUIDString.length == 36);
    CHECK([made.UUIDString characterAtIndex:14] == '4');
    IS([[NSUUID alloc] initWithUUIDString:made.UUIDString], made);
    NSUUID *known = [[NSUUID alloc] initWithUUIDString:@"e621e1f8-c36c-495a-93fc-0c247a3e6e5f"];
    IS(known.UUIDString, @"E621E1F8-C36C-495A-93FC-0C247A3E6E5F");
    CHECK(![[NSUUID alloc] initWithUUIDString:@"E621E1F8"]);
    IS(again(known, [NSUUID class]), known);
    CHECK(known.hash == [again(known, [NSUUID class]) hash]);

    NSUInteger way[] = {1, 4, 3};
    NSIndexPath *path = [NSIndexPath indexPathWithIndexes:way length:3];
    IS([[[NSIndexPath indexPathWithIndex:1] indexPathByAddingIndex:4] indexPathByAddingIndex:3], path);
    CHECK([path indexAtPosition:1] == 4 && [path indexAtPosition:3] == NSNotFound && path.length == 3);
    CHECK([[path indexPathByRemovingLastIndex] compare:path] == NSOrderedAscending);
    CHECK([path compare:[NSIndexPath indexPathWithIndex:2]] == NSOrderedAscending);
    IS(again(path, [NSIndexPath class]), path);
    IS(again([NSIndexPath indexPathWithIndex:9], [NSIndexPath class]), [NSIndexPath indexPathWithIndex:9]);
}

static void words(void) {
    NSScanner *scanner = [NSScanner scannerWithString:@"  Product: Acme 0x1F, cost -12.50e1 left 99999999999999999999"];
    NSString *text = nil;
    unsigned hex = 0;
    double cost = 0;
    long long large = 0;
    CHECK([scanner scanString:@"product:" intoString:&text]);
    IS(text, @"Product:");
    CHECK([scanner scanUpToString:@"0X" intoString:&text]);
    IS(text, @"Acme ");
    CHECK([scanner scanHexInt:&hex] && hex == 31);
    CHECK(![scanner scanInt:NULL]);
    CHECK([scanner scanString:@"," intoString:NULL] && [scanner scanUpToCharactersFromSet:
        [NSCharacterSet characterSetWithCharactersInString:@"-0123456789"] intoString:&text]);
    IS(text, @"cost ");
    CHECK([scanner scanDouble:&cost] && cost == -125);
    CHECK([scanner scanCharactersFromSet:[NSCharacterSet letterCharacterSet] intoString:&text]);
    IS(text, @"left");
    CHECK(!scanner.atEnd && [scanner scanLongLong:&large] && large == LLONG_MAX && scanner.atEnd);
    scanner = [NSScanner scannerWithString:@"-9223372036854775808 7 -3000000000 1,5 .5 x"];
    CHECK([scanner scanLongLong:&large] && large == LLONG_MIN);
    int small = 0;
    CHECK([scanner scanInt:&small] && small == 7 && [scanner scanInt:&small] && small == INT_MIN);
    scanner.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
    CHECK([scanner scanDouble:&cost] && cost == 1.5);
    scanner.locale = nil;
    CHECK([scanner scanDouble:&cost] && cost == 0.5 && ![scanner scanDouble:&cost]);
    scanner.caseSensitive = YES;
    CHECK(![scanner scanString:@"X" intoString:NULL]);
    THROWS(scanner.scanLocation = 1000);
    scanner = [NSScanner scannerWithString:@"0x1.8p3 0xffffffffff"];
    CHECK([scanner scanHexDouble:&cost] && cost == 12 && [scanner scanHexInt:&hex] && hex == UINT_MAX);
}

@interface Watcher : NSObject <NSCacheDelegate>
@property (strong) NSMutableArray *gone;
@end
@implementation Watcher
- (void)cache:(NSCache *)cache willEvictObject:(id)object {
    [_gone addObject:object];
}
@end

static void cache(void) {
    NSCache *cache = [NSCache new];
    Watcher *watcher = [Watcher new];
    watcher.gone = [NSMutableArray new];
    cache.delegate = watcher;
    cache.countLimit = 2;
    [cache setObject:@"one" forKey:@1];
    [cache setObject:@"two" forKey:@2];
    IS([cache objectForKey:@1], @"one");
    // The one that was asked for last stays.
    [cache setObject:@"three" forKey:@3];
    CHECK(![cache objectForKey:@2] && [cache objectForKey:@1]);
    IS(watcher.gone, @[@"two"]);
    cache.countLimit = 0;
    cache.totalCostLimit = 10;
    [cache setObject:@"heavy" forKey:@4 cost:8];
    [cache setObject:@"more" forKey:@5 cost:5];
    CHECK(![cache objectForKey:@4] && [cache objectForKey:@5]);
    [cache removeObjectForKey:@5];
    [cache removeAllObjects];
    CHECK(![cache objectForKey:@5] && ![cache objectForKey:@1]);
}

static void maps(void) {
    NSMapTable *map = [NSMapTable strongToWeakObjectsMapTable];
    NSObject *kept = [NSObject new];
    @autoreleasepool {
        NSObject *lost = [NSObject new];
        [map setObject:kept forKey:@"kept"];
        [map setObject:lost forKey:@"lost"];
        CHECK([map objectForKey:@"lost"] == lost);
    }
    CHECK([map objectForKey:@"kept"] == kept && ![map objectForKey:@"lost"]);
    IS(map.objectEnumerator.allObjects, @[kept]);
    IS(map.dictionaryRepresentation, @{@"kept": kept});
    NSMapTable *weak = [NSMapTable weakToStrongObjectsMapTable];
    @autoreleasepool {
        for (int one = 0; one < 100; one++) [weak setObject:@(one) forKey:[NSObject new]];
        [weak setObject:@"own" forKey:kept];
    }
    IS([weak objectForKey:kept], @"own");
    int seen = 0;
    for (id key in weak) seen += key == kept;
    CHECK(seen == 1 && weak.keyEnumerator.allObjects.count == 1);

    // Many, and by what they are or where they are.
    map = [NSMapTable strongToStrongObjectsMapTable];
    for (int one = 0; one < 1000; one++) [map setObject:@(one * 2) forKey:[NSString stringWithFormat:@"%d", one]];
    CHECK(map.count == 1000);
    IS([map objectForKey:@"500"], @1000);
    for (int one = 0; one < 1000; one += 2) [map removeObjectForKey:[NSString stringWithFormat:@"%d", one]];
    seen = 0;
    for (NSString *key in map) seen += key.intValue % 2;
    CHECK(seen == 500 && map.count == 500);
    IS([map copy], map);
    IS(again(@[[map copy]], [NSMapTable class]) ?: @"", @"");
    IS(again(map, [NSMapTable class]), map);
    THROWS(({ for (id key in map) [map removeObjectForKey:key]; }));
    NSMapTable *places = [NSMapTable mapTableWithKeyOptions:NSMapTableObjectPointerPersonality valueOptions:0];
    NSMutableString *one = [@"a" mutableCopy], *other = [@"a" mutableCopy];
    [places setObject:@1 forKey:one];
    CHECK([places objectForKey:one] && ![places objectForKey:other]);

    NSMapTable *plain = NSCreateMapTable(NSIntegerMapKeyCallBacks, NSObjectMapValueCallBacks, 0);
    NSMapInsert(plain, (void *)3, (__bridge void *)@"three");
    NSMapInsert(plain, (void *)0, (__bridge void *)@"none");
    IS((__bridge id)NSMapGet(plain, (void *)3), @"three");
    CHECK(!NSMapGet(plain, (void *)4) && NSCountMapTable(plain) == 2);
    NSMapEnumerator all = NSEnumerateMapTable(plain);
    void *key, *value;
    NSInteger sum = 0;
    while (NSNextMapEnumeratorPair(&all, &key, &value)) sum += (NSInteger)key + 1;
    CHECK(sum == 5);
    CHECK(NSMapInsertIfAbsent(plain, (void *)3, (__bridge void *)@"other") == NSMapGet(plain, (void *)3));
    THROWS(({ NSMapInsertKnownAbsent(plain, (void *)3, (__bridge void *)@"other"); 0; }));
    NSMapRemove(plain, (void *)3);
    CHECK(NSCountMapTable(plain) == 1);
}

static void sets(void) {
    NSHashTable *table = [NSHashTable weakObjectsHashTable];
    NSObject *kept = [NSObject new];
    @autoreleasepool {
        [table addObject:kept];
        [table addObject:[NSObject new]];
        [table addObject:kept];
    }
    IS(table.allObjects, @[kept]);
    CHECK(table.anyObject == kept && [table containsObject:kept]);
    NSHashTable *one = [NSHashTable hashTableWithOptions:0], *other = [NSHashTable hashTableWithOptions:0];
    for (id item in @[@1, @2, @3]) [one addObject:item];
    for (id item in @[@2, @3, @4]) [other addObject:item];
    NSHashTable *both = [one copy];
    [both intersectHashTable:other];
    IS(both.setRepresentation, ([NSSet setWithObjects:@2, @3, nil]));
    CHECK([both isSubsetOfHashTable:one] && ![one isSubsetOfHashTable:both] && [one intersectsHashTable:other]);
    [one unionHashTable:other];
    CHECK(one.count == 4);
    [one minusHashTable:both];
    IS(one.setRepresentation, ([NSSet setWithObjects:@1, @4, nil]));
    IS(again(one, [NSHashTable class]), one);

    // Texts of C, by what they say.
    NSHashTable *texts = [[NSHashTable alloc] initWithOptions:NSPointerFunctionsMallocMemory |
                                                              NSPointerFunctionsCStringPersonality |
                                                              NSPointerFunctionsCopyIn
                                                     capacity:0];
    char word[] = "finch";
    NSHashInsert(texts, word);
    word[0] = 'F';
    CHECK(NSHashGet(texts, "finch") && !NSHashGet(texts, "Finch") && NSHashGet(texts, "finch") != word);
    NSHashTable *integers = NSCreateHashTable(NSIntegerHashCallBacks, 0);
    for (NSInteger item = 1; item < 50; item++) NSHashInsert(integers, (void *)item);
    NSHashEnumerator all = NSEnumerateHashTable(integers);
    NSInteger sum = 0;
    for (void *item; (item = NSNextHashEnumeratorItem(&all));) sum += (NSInteger)item;
    CHECK(sum == 1225);

    NSPointerArray *array = [NSPointerArray weakObjectsPointerArray];
    @autoreleasepool {
        [array addPointer:(__bridge void *)[NSObject new]];
        for (int item = 0; item < 20; item++) [array addPointer:(__bridge void *)kept];
        [array insertPointer:NULL atIndex:1];
    }
    CHECK(array.count == 22 && ![array pointerAtIndex:0] && ![array pointerAtIndex:1]);
    CHECK(array.allObjects.count == 20);
    [array compact];
    CHECK(array.count == 20 && [array pointerAtIndex:0] == (__bridge void *)kept);
    [array removePointerAtIndex:3];
    array.count = 25;
    CHECK(![array pointerAtIndex:24] && [array pointerAtIndex:18]);
    THROWS(@((NSInteger)[array pointerAtIndex:25]));
}

int bench_main(void) {
    @autoreleasepool {
        numbers();
        words();
        cache();
        maps();
        sets();
    }
    return 0;
}
