// SPDX-License-Identifier: Apache-2.0
// Objects written into an archive and made again from it.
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

@interface Island : NSObject <NSSecureCoding>
@property(copy) NSString *name;
@property NSInteger people;
@property double area;
@property BOOL isWild;
@property(strong) NSMutableArray<Island *> *near;
@property(weak) Island *ferry;
@end
@implementation Island
+ (BOOL)supportsSecureCoding {
    return YES;
}
+ (Island *)named:(NSString *)name {
    Island *island = [Island new];
    island.name = name;
    island.near = [NSMutableArray new];
    return island;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_name forKey:@"name"];
    [coder encodeInteger:_people forKey:@"people"];
    [coder encodeDouble:_area forKey:@"area"];
    [coder encodeBool:_isWild forKey:@"$wild"];
    [coder encodeObject:_near forKey:@"near"];
    [coder encodeConditionalObject:_ferry forKey:@"ferry"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super init])) return nil;
    _name = [coder decodeObjectOfClass:[NSString class] forKey:@"name"];
    _people = [coder decodeIntegerForKey:@"people"];
    _area = [coder decodeDoubleForKey:@"area"];
    _isWild = [coder decodeBoolForKey:@"$wild"];
    _near = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [Island class], nil] forKey:@"near"];
    _ferry = [coder decodeObjectOfClass:[Island class] forKey:@"ferry"];
    return self;
}
@end

// One that is not careful, and one that was changed and did not say that it still is.
@interface Plain : NSObject <NSCoding>
@property(strong) id inside;
@end
@implementation Plain
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_inside];
    int numbers[3] = {7, 8, 9};
    [coder encodeArrayOfObjCType:@encode(int) count:3 at:numbers];
    float half = 0.5;
    SEL selector = @selector(inside);
    [coder encodeValuesOfObjCTypes:"f:", &half, &selector];
    [coder encodeRect:NSMakeRect(1, 2, 3.5, 4)];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super init])) return nil;
    _inside = [coder decodeObject];
    int numbers[3] = {0};
    [coder decodeArrayOfObjCType:@encode(int) count:3 at:numbers];
    CHECK(numbers[0] == 7 && numbers[2] == 9);
    float half = 0;
    SEL selector = NULL;
    [coder decodeValuesOfObjCTypes:"f:", &half, &selector];
    CHECK(half == 0.5f && selector == @selector(inside));
    CHECK(NSEqualRects([coder decodeRect], NSMakeRect(1, 2, 3.5, 4)));
    return self;
}
@end
@interface Careless : Island
@end
@implementation Careless
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [super initWithCoder:coder];
}
@end

static id again(id object, Class class) {
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:&error];
    if (error) NSLog(@"%@: %@", class, error);
    CHECK(data && !error);
    id made = [NSKeyedUnarchiver unarchivedObjectOfClass:class fromData:data error:&error];
    if (error) NSLog(@"%@: %@", class, error);
    CHECK(made && !error);
    return made;
}
static void same(id object, Class class) {
    id made = again(object, class);
    if (![made isEqual:object]) NSLog(@"%@ became %@", object, made);
    IS(made, object);
}

static void values(void) {
    same(@"finch", [NSString class]);
    same(@42, [NSNumber class]);
    same(@YES, [NSNumber class]);
    same(@2.5, [NSNumber class]);
    same([NSData dataWithBytes:"abc" length:3], [NSData class]);
    same([NSDate dateWithTimeIntervalSinceReferenceDate:12345.678], [NSDate class]);
    CHECK(again([NSNull null], [NSNull class]) == [NSNull null]);
    NSArray *mixed = @[ @"a", @1, @{@"b" : @[ @2.5, [NSDate dateWithTimeIntervalSince1970:0] ]} ];
    same(mixed, [NSArray class]);
    same(@{@"one" : @1, @"two" : @[]}, [NSDictionary class]);
    same([NSSet setWithObjects:@"x", @"y", nil], [NSSet class]);
    same([NSOrderedSet orderedSetWithObjects:@"z", @"y", @"x", nil], [NSOrderedSet class]);
    NSCountedSet *counted = [NSCountedSet setWithObjects:@"x", @"y", @"x", nil];
    NSCountedSet *made = again(counted, [NSCountedSet class]);
    CHECK([made countForObject:@"x"] == 2 && [made count] == 2);
    same([NSURL URLWithString:@"a/b?c#d" relativeToURL:[NSURL URLWithString:@"https://example.org/x/"]], [NSURL class]);
    same([NSValue valueWithRange:NSMakeRange(3, 4)], [NSValue class]);
    same([NSValue valueWithPoint:NSMakePoint(0.1, -2)], [NSValue class]);
    same([NSValue valueWithSize:NSMakeSize(1e300, 1.0 / 3)], [NSValue class]);
    same([NSValue valueWithRect:NSMakeRect(1, 2, 3, 4)], [NSValue class]);
    same([NSValue valueWithEdgeInsets:NSEdgeInsetsMake(1, 2, 3, 4)], [NSValue class]);
    same([NSLocale localeWithLocaleIdentifier:@"ko_KR"], [NSLocale class]);
    same([NSTimeZone timeZoneWithName:@"Asia/Seoul"], [NSTimeZone class]);
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneWithName:@"Pacific/Galapagos"];
    calendar.firstWeekday = 3;
    NSCalendar *other = again(calendar, [NSCalendar class]);
    IS(other.timeZone.name, @"Pacific/Galapagos");
    CHECK(other.firstWeekday == 3);
    NSDateComponents *components = [NSDateComponents new];
    components.year = 1835;
    components.month = 9;
    components.day = 15;
    same(components, [NSDateComponents class]);
    NSMutableIndexSet *indexes = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(2, 3)];
    same(indexes, [NSIndexSet class]);
    [indexes addIndexesInRange:NSMakeRange(1000, 50000)];
    [indexes addIndex:1000000];
    same(indexes, [NSIndexSet class]);
    same([NSCharacterSet characterSetWithCharactersInString:@"ab가"], [NSCharacterSet class]);
    same([NSURLQueryItem queryItemWithName:@"a" value:nil], [NSURLQueryItem class]);
    same([[NSDateInterval alloc] initWithStartDate:[NSDate date] duration:60], [NSDateInterval class]);
    NSError *inside = [NSError errorWithDomain:NSPOSIXErrorDomain code:2 userInfo:nil];
    NSError *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:260
                                     userInfo:@{NSUnderlyingErrorKey : inside, NSFilePathErrorKey : @"/a"}];
    same(error, [NSError class]);
    NSException *exception = [NSException exceptionWithName:@"Lost" reason:@"fog" userInfo:@{@"at" : @3}];
    NSException *caught = again(exception, [NSException class]);
    IS(caught.name, @"Lost");
    IS(caught.reason, @"fog");
    IS(caught.userInfo, exception.userInfo);
    NSRegularExpression *expression =
        [NSRegularExpression regularExpressionWithPattern:@"(a)(b)?"
                                                  options:NSRegularExpressionCaseInsensitive
                                                    error:NULL];
    same(expression, [NSRegularExpression class]);
    same([expression firstMatchInString:@"xxA" options:0 range:NSMakeRange(0, 3)], [NSTextCheckingResult class]);
}

static void kinds(void) {
    // What can change comes back as what can change, and the other way round.
    NSMutableString *string = again([@"a" mutableCopy], [NSMutableString class]);
    [string appendString:@"b"];
    IS(string, @"ab");
    NSMutableArray *array = again([@[ @1 ] mutableCopy], [NSArray class]);
    [array addObject:@2];
    IS(array, (@[ @1, @2 ]));
    NSMutableDictionary *dictionary = again([@{@"a" : @1} mutableCopy], [NSDictionary class]);
    dictionary[@"b"] = @2;
    CHECK(dictionary.count == 2);
    NSMutableSet *set = again([NSMutableSet setWithObject:@1], [NSSet class]);
    [set addObject:@2];
    CHECK(set.count == 2);
    NSMutableData *data = again([NSMutableData dataWithBytes:"ab" length:2], [NSData class]);
    [data appendBytes:"c" length:1];
    IS(data, [NSData dataWithBytes:"abc" length:3]);
    NSMutableCharacterSet *characters =
        again([NSMutableCharacterSet characterSetWithCharactersInString:@"a"], [NSCharacterSet class]);
    [characters addCharactersInString:@"b"];
    CHECK([characters characterIsMember:'a'] && [characters characterIsMember:'b']);
    NSArray *fixed = again(@[ @1 ], [NSArray class]);
    THROWS([(NSMutableArray *)fixed addObject:@2]);
    THROWS([(NSMutableDictionary *)again(@{@"a" : @1}, [NSDictionary class]) setObject:@2 forKey:@"b"]);
    IS([@"a" classForCoder], [NSString class]);
    IS([[@"a" mutableCopy] classForCoder], [NSMutableString class]);
    IS([[NSMutableArray array] classForCoder], [NSMutableArray class]);
    IS([@[ @1 ] classForCoder], [NSArray class]);
    IS([@{} classForCoder], [NSDictionary class]);

    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"red blue red"];
    [text addAttribute:@"color" value:@"red" range:NSMakeRange(0, 3)];
    [text addAttribute:@"color" value:@"blue" range:NSMakeRange(4, 4)];
    [text addAttribute:@"color" value:@"red" range:NSMakeRange(9, 3)];
    same(text, [NSMutableAttributedString class]);
    NSAttributedString *still = [[NSAttributedString alloc] initWithString:@"one" attributes:@{@"size" : @12}];
    same(still, [NSAttributedString class]);
    IS([still classForCoder], [NSAttributedString class]);
    IS([text classForCoder], [NSMutableAttributedString class]);
}

static void formatters(void) {
    NSDateFormatter *dates = [NSDateFormatter new];
    dates.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
    dates.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    dates.dateFormat = @"yyyy MMMM a";
    dates.AMSymbol = @"아침";
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:dates requiringSecureCoding:NO error:NULL];
    NSDateFormatter *made = [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:data error:NULL];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:0];
    IS([made stringFromDate:date], [dates stringFromDate:date]);
    IS(made.dateFormat, @"yyyy MMMM a");
    CHECK([[made stringFromDate:date] hasSuffix:@"아침"]);
    NSNumberFormatter *numbers = [NSNumberFormatter new];
    numbers.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
    numbers.numberStyle = NSNumberFormatterDecimalStyle;
    numbers.minimumFractionDigits = 2;
    data = [NSKeyedArchiver archivedDataWithRootObject:numbers requiringSecureCoding:NO error:NULL];
    NSNumberFormatter *counted = [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:data error:NULL];
    IS([counted stringFromNumber:@1234.5], @"1.234,50");
    NSISO8601DateFormatter *plain = [NSISO8601DateFormatter new];
    plain.formatOptions = NSISO8601DateFormatWithFullDate;
    IS([again(plain, [NSISO8601DateFormatter class]) stringFromDate:date], @"1970-01-01");
}

static void objects(void) {
    Island *isabela = [Island named:@"Isabela"], *baltra = [Island named:@"Baltra"];
    isabela.people = 1800;
    isabela.area = 4640.5;
    baltra.isWild = YES;
    // Around in a circle.
    [isabela.near addObject:baltra];
    [baltra.near addObject:isabela];
    baltra.ferry = isabela;
    Island *made = again(isabela, [Island class]);
    IS(made.name, @"Isabela");
    CHECK(made.people == 1800 && made.area == 4640.5 && !made.isWild && !made.ferry);
    Island *other = made.near[0];
    CHECK(other.isWild && other.near[0] == made && other.ferry == made);
    [other.near removeAllObjects];
    [isabela.near removeAllObjects];
    // Nobody else wrote the ferry down, so it stays away.
    [baltra.near removeAllObjects];
    CHECK(!((Island *)again(baltra, [Island class])).ferry);

    // The same object once, and equal texts once.
    NSArray *pair = @[ baltra, baltra ];
    NSData *twice = [NSKeyedArchiver archivedDataWithRootObject:pair requiringSecureCoding:YES error:NULL];
    pair = [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[Island class] fromData:twice error:NULL];
    CHECK(pair.count == 2 && pair[0] == pair[1]);

    Plain *plain = [Plain new];
    plain.inside = @[ @"x" ];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:plain requiringSecureCoding:NO error:NULL];
    IS([(Plain *)[NSKeyedUnarchiver unarchiveTopLevelObjectWithData:data error:NULL] inside], @[ @"x" ]);
    NSError *error = nil;
    CHECK(![NSKeyedArchiver archivedDataWithRootObject:plain requiringSecureCoding:YES error:&error] && error);
    error = nil;
    CHECK(![NSKeyedArchiver archivedDataWithRootObject:[Careless new] requiringSecureCoding:YES error:&error] && error);
    // An object that has no way to be written down.
    error = nil;
    CHECK(![NSKeyedArchiver archivedDataWithRootObject:[NSObject new] requiringSecureCoding:YES error:&error] && error);
}

static void careful(void) {
    NSData *island = [NSKeyedArchiver archivedDataWithRootObject:[Island named:@"Wolf"]
                                           requiringSecureCoding:YES
                                                           error:NULL];
    // Only what was asked for.
    NSError *error = nil;
    CHECK(![NSKeyedUnarchiver unarchivedObjectOfClass:[NSString class] fromData:island error:&error]);
    IS(error.domain, NSCocoaErrorDomain);
    CHECK(error.code == NSCoderReadCorruptError);
    NSData *list = [NSKeyedArchiver archivedDataWithRootObject:@[ [Island named:@"Wolf"] ]
                                         requiringSecureCoding:YES
                                                         error:NULL];
    CHECK(![NSKeyedUnarchiver unarchivedObjectOfClass:[NSArray class] fromData:list error:&error]);
    NSArray *islands = [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[Island class] fromData:list error:&error];
    IS([islands[0] name], @"Wolf");
    CHECK(![NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSNumber class] fromData:list error:&error]);
    NSData *ages = [NSKeyedArchiver archivedDataWithRootObject:@{@"Rosa" : @3} requiringSecureCoding:YES error:NULL];
    IS(
        [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class]
                                                objectsOfClass:[NSNumber class]
                                                      fromData:ages
                                                         error:NULL],
        @{@"Rosa" : @3});
    CHECK(![NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class]
                                                   objectsOfClass:[NSString class]
                                                         fromData:ages
                                                            error:NULL]);

    // Data that is no archive, or that ends too early or was changed, is an error and nothing worse.
    CHECK(![NSKeyedUnarchiver unarchivedObjectOfClass:[Island class] fromData:[NSData data] error:&error]);
    THROWS([[NSKeyedUnarchiver alloc] initForReadingWithData:[NSData dataWithBytes:"abc" length:3]]);
    for (NSUInteger at = 0; at < island.length; at++)
        for (int change = 1; change < 256; change *= 4) @autoreleasepool {
                NSMutableData *changed = [island mutableCopy];
                ((uint8_t *)changed.mutableBytes)[at] ^= change;
                @try {
                    [NSKeyedUnarchiver unarchivedObjectOfClass:[Island class] fromData:changed error:NULL];
                } @catch (NSException *exception) {
                    NSLog(@"byte %lu: %@", at, exception);
                    CHECK(NO);
                }
            }

    // A way to compare that came from outside waits for a word.
    NSArray *numbers = @[ @2, @1 ];
    NSSortDescriptor *order =
        again([NSSortDescriptor sortDescriptorWithKey:nil ascending:YES], [NSSortDescriptor class]);
    THROWS([numbers sortedArrayUsingDescriptors:@[ order ]]);
    [order allowEvaluation];
    IS([numbers sortedArrayUsingDescriptors:@[ order ]], (@[ @1, @2 ]));
}

@interface Watcher : NSObject <NSKeyedArchiverDelegate, NSKeyedUnarchiverDelegate>
@property int written, made, ends;
@end
@implementation Watcher
- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object {
    return [object isEqual:@"secret"] ? @"hidden" : object;
}
- (void)archiver:(NSKeyedArchiver *)archiver didEncodeObject:(id)object {
    _written++;
}
- (void)archiverDidFinish:(NSKeyedArchiver *)archiver {
    _ends++;
}
- (Class)unarchiver:(NSKeyedUnarchiver *)unarchiver
    cannotDecodeObjectOfClassName:(NSString *)name
                  originalClasses:(NSArray *)names {
    IS(name, @"Atoll");
    IS(names, (@[ @"Atoll", @"NSObject" ]));
    return [Island class];
}
- (id)unarchiver:(NSKeyedUnarchiver *)unarchiver didDecodeObject:(id)object {
    _made++;
    return object;
}
- (void)unarchiverDidFinish:(NSKeyedUnarchiver *)unarchiver {
    _ends++;
}
@end

static void settings(void) {
    Watcher *watcher = [Watcher new];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
    archiver.delegate = watcher;
    archiver.outputFormat = NSPropertyListXMLFormat_v1_0;
    [archiver setClassName:@"Atoll" forClass:[Island class]];
    [archiver encodeObject:[Island named:@"secret"] forKey:@"first"];
    [archiver encodeInt:-3 forKey:@"count"];
    [archiver encodeFloat:1.5 forKey:@"float"];
    [archiver encodeInt64:INT64_MAX forKey:@"large"];
    [archiver encodeBytes:(const uint8_t *)"xyz" length:3 forKey:@"bytes"];
    [archiver encodePoint:NSMakePoint(1, 2) forKey:@"point"];
    [archiver finishEncoding];
    CHECK(watcher.ends == 1 && watcher.written >= 2);
    THROWS([archiver encodeInt:1 forKey:@"late"]);

    NSDictionary *all = [NSPropertyListSerialization propertyListWithData:archiver.encodedData
                                                                  options:0
                                                                   format:NULL
                                                                    error:NULL];
    IS(all[@"$archiver"], @"NSKeyedArchiver");
    IS(all[@"$version"], @100000);
    IS(all[@"$objects"][0], @"$null");
    IS(all[@"$objects"][1][@"$$wild"], @NO);
    IS(all[@"$top"][@"count"], @-3);

    NSKeyedUnarchiver *reader = [[NSKeyedUnarchiver alloc] initForReadingFromData:archiver.encodedData error:NULL];
    reader.delegate = watcher;
    IS([(Island *)[reader decodeObjectOfClass:[Island class] forKey:@"first"] name], @"hidden");
    CHECK([reader decodeIntForKey:@"count"] == -3 && [reader decodeFloatForKey:@"float"] == 1.5);
    CHECK([reader decodeInt64ForKey:@"large"] == INT64_MAX);
    THROWS([reader decodeInt32ForKey:@"large"]);
    NSUInteger length = 0;
    CHECK(!memcmp([reader decodeBytesForKey:@"bytes" returnedLength:&length], "xyz", 3) && length == 3);
    CHECK(NSEqualPoints([reader decodePointForKey:@"point"], NSMakePoint(1, 2)));
    CHECK([reader containsValueForKey:@"count"] && ![reader containsValueForKey:@"none"]);
    CHECK(![reader decodeObjectOfClass:[NSString class] forKey:@"none"] && !reader.error);
    [reader finishDecoding];
    CHECK(watcher.ends == 2 && watcher.made >= 1);

    [NSKeyedUnarchiver setClass:[Island class] forClassName:@"Atoll"];
    IS([NSKeyedUnarchiver classForClassName:@"Atoll"], [Island class]);
    reader = [[NSKeyedUnarchiver alloc] initForReadingFromData:archiver.encodedData error:NULL];
    IS([(Island *)[reader decodeObjectOfClass:[Island class] forKey:@"first"] name], @"hidden");
    [NSKeyedUnarchiver setClass:nil forClassName:@"Atoll"];
}

static void rectangles(void) {
    NSRect rect = NSMakeRect(10, 20, 30, 40), slice, rest;
    IS(NSStringFromRect(rect), @"{{10, 20}, {30, 40}}");
    IS(NSStringFromPoint(NSMakePoint(0.1, -1.5)), @"{0.1, -1.5}");
    CHECK(NSEqualRects(NSRectFromString(@"{{10, 20}, {30, 40}}"), rect));
    CHECK(NSEqualSizes(NSSizeFromString(@"3 by 4"), NSMakeSize(3, 4)) &&
          NSEqualPoints(NSPointFromString(@""), NSZeroPoint));
    CHECK(NSEqualRects(NSUnionRect(rect, NSMakeRect(0, 0, 5, 5)), NSMakeRect(0, 0, 40, 60)));
    CHECK(NSEqualRects(NSUnionRect(rect, NSZeroRect), rect));
    CHECK(NSEqualRects(NSIntersectionRect(rect, NSMakeRect(0, 0, 15, 25)), NSMakeRect(10, 20, 5, 5)));
    CHECK(!NSIntersectsRect(rect, NSMakeRect(40, 20, 5, 5)) && NSIsEmptyRect(NSMakeRect(1, 1, 0, 5)));
    NSDivideRect(rect, &slice, &rest, 10, NSMaxXEdge);
    CHECK(NSEqualRects(slice, NSMakeRect(30, 20, 10, 40)) && NSEqualRects(rest, NSMakeRect(10, 20, 20, 40)));
    CHECK(NSPointInRect(NSMakePoint(10, 20), rect) && !NSPointInRect(NSMakePoint(40, 20), rect));
    CHECK(!NSMouseInRect(NSMakePoint(10, 20), rect, NO) && NSMouseInRect(NSMakePoint(10, 60), rect, NO));
    CHECK(NSContainsRect(rect, NSInsetRect(rect, 1, 1)) && !NSContainsRect(rect, NSOffsetRect(rect, 1, 0)));
    CHECK(NSEqualRects(NSIntegralRect(NSMakeRect(0.5, 0.5, 1, 1)), NSMakeRect(0, 0, 2, 2)));
    NSRect inner = NSIntegralRectWithOptions(NSMakeRect(0.5, 0.5, 2, 2), NSAlignAllEdgesInward);
    CHECK(NSEqualRects(inner, NSMakeRect(1, 1, 1, 1)));
    THROWS(NSStringFromRect(NSIntegralRectWithOptions(rect, NSAlignMinXInward)));
    CHECK([NSValue valueWithRect:rect].rectValue.size.height == 40);
}

int bench_main(void) {
    @autoreleasepool {
        values();
        kinds();
        formatters();
        objects();
        careful();
        settings();
        rectangles();
    }
    return 0;
}
