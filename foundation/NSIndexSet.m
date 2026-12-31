// SPDX-License-Identifier: Apache-2.0
// Sets of indexes, kept as ranges in order that neither touch nor overlap.
#import "coder.h"

@implementation NSIndexSet
+ (instancetype)indexSet {
    return [[[self alloc] init] autorelease];
}
+ (instancetype)indexSetWithIndex:(NSUInteger)value {
    return [[[self alloc] initWithIndex:value] autorelease];
}
+ (instancetype)indexSetWithIndexesInRange:(NSRange)range {
    return [[[self alloc] initWithIndexesInRange:range] autorelease];
}
- (instancetype)init {
    return [super init];
}
- (instancetype)initWithIndexesInRange:(NSRange)range {
    CHECK(range.length <= NSNotFound && range.location <= NSNotFound - range.length,
          "the range is beyond the last index");
    if ((self = [super init]) && range.length) {
        _ranges = malloc(sizeof(NSRange));
        _ranges[0] = range;
        _rangeCount = 1;
        _count = range.length;
    }
    return self;
}
- (instancetype)initWithIndexSet:(NSIndexSet *)set {
    CHECK(set, "there is no set");
    if ((self = [super init]) && set->_rangeCount) {
        _ranges = malloc(set->_rangeCount * sizeof(NSRange));
        memcpy(_ranges, set->_ranges, set->_rangeCount * sizeof(NSRange));
        _rangeCount = set->_rangeCount;
        _count = set->_count;
    }
    return self;
}
- (instancetype)initWithIndex:(NSUInteger)value {
    return [self initWithIndexesInRange:NSMakeRange(value, 1)];
}
- (void)dealloc {
    free(_ranges);
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[NSMutableIndexSet alloc] initWithIndexSet:self];
}

- (NSUInteger)hash {
    return _count + (_rangeCount ? _ranges[0].location : 0);
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSIndexSet class]] && [self isEqualToIndexSet:object]);
}
- (BOOL)isEqualToIndexSet:(NSIndexSet *)set {
    return set && set->_rangeCount == _rangeCount && !memcmp(_ranges, set->_ranges, _rangeCount * sizeof(NSRange));
}
- (NSString *)description {
    NSMutableString *text = [NSMutableString stringWithFormat:@"<%s: %p>", object_getClassName(self), self];
    if (!_count) {
        [text appendString:@"(no indexes)"];
        return text;
    }
    [text appendFormat:@"[number of indexes: %lu (in %lu ranges), indexes: (", _count, _rangeCount];
    for (NSUInteger index = 0; index < _rangeCount; index++) {
        if (index) [text appendString:@" "];
        [text appendFormat:@"%lu", _ranges[index].location];
        if (_ranges[index].length > 1) [text appendFormat:@"-%lu", NSMaxRange(_ranges[index]) - 1];
    }
    [text appendString:@")]"];
    return text;
}

#pragma mark Asking

// The first range that ends after an index.
static NSUInteger from(NSIndexSet *set, NSUInteger index) {
    NSUInteger start = 0, end = set->_rangeCount;
    while (start < end) {
        NSUInteger half = start + (end - start) / 2;
        if (NSMaxRange(set->_ranges[half]) <= index)
            start = half + 1;
        else
            end = half;
    }
    return start;
}

- (NSUInteger)count {
    return _count;
}
- (NSUInteger)firstIndex {
    return _rangeCount ? _ranges[0].location : NSNotFound;
}
- (NSUInteger)lastIndex {
    return _rangeCount ? NSMaxRange(_ranges[_rangeCount - 1]) - 1 : NSNotFound;
}
- (NSUInteger)indexGreaterThanOrEqualToIndex:(NSUInteger)value {
    NSUInteger place = from(self, value);
    return place < _rangeCount ? MAX(_ranges[place].location, value) : NSNotFound;
}
- (NSUInteger)indexGreaterThanIndex:(NSUInteger)value {
    return value >= NSNotFound ? NSNotFound : [self indexGreaterThanOrEqualToIndex:value + 1];
}
- (NSUInteger)indexLessThanOrEqualToIndex:(NSUInteger)value {
    NSUInteger place = from(self, value);
    if (place < _rangeCount && _ranges[place].location <= value) return value;
    return place ? NSMaxRange(_ranges[place - 1]) - 1 : NSNotFound;
}
- (NSUInteger)indexLessThanIndex:(NSUInteger)value {
    return value ? [self indexLessThanOrEqualToIndex:value - 1] : NSNotFound;
}
- (NSUInteger)countOfIndexesInRange:(NSRange)range {
    NSUInteger count = 0;
    for (NSUInteger place = from(self, range.location);
         place < _rangeCount && _ranges[place].location < NSMaxRange(range); place++)
        count += NSIntersectionRange(_ranges[place], range).length;
    return count;
}
- (BOOL)containsIndex:(NSUInteger)value {
    NSUInteger place = from(self, value);
    return place < _rangeCount && _ranges[place].location <= value;
}
- (BOOL)containsIndexesInRange:(NSRange)range {
    NSUInteger place = from(self, range.location);
    return range.length && place < _rangeCount && _ranges[place].location <= range.location &&
           NSMaxRange(range) <= NSMaxRange(_ranges[place]);
}
- (BOOL)containsIndexes:(NSIndexSet *)set {
    for (NSUInteger place = 0; place < set->_rangeCount; place++)
        if (![self containsIndexesInRange:set->_ranges[place]]) return NO;
    return YES;
}
- (BOOL)intersectsIndexesInRange:(NSRange)range {
    return [self countOfIndexesInRange:range] != 0;
}
- (NSUInteger)getIndexes:(NSUInteger *)buffer maxCount:(NSUInteger)size inIndexRange:(NSRangePointer)range {
    NSUInteger count = 0, next = range ? range->location : 0, end = range ? NSMaxRange(*range) : NSNotFound;
    while (count < size) {
        next = [self indexGreaterThanOrEqualToIndex:next];
        if (next >= end) {
            next = end;
            break;
        }
        buffer[count++] = next++;
    }
    if (range) *range = NSMakeRange(next, end - MIN(next, end));
    return count;
}

#pragma mark Blocks

- (void)enumerateIndexesInRange:(NSRange)range
                        options:(NSEnumerationOptions)options
                     usingBlock:(void (^)(NSUInteger, BOOL *))block {
    CHECK(block, "there is no block");
    BOOL stop = NO;
    // Of a copy: the block may change the set.
    NSIndexSet *set = [[[NSIndexSet alloc] initWithIndexSet:self] autorelease];
    for (NSUInteger place = 0; place < set->_rangeCount && !stop; place++) {
        NSRange part = set->_ranges[options & NSEnumerationReverse ? set->_rangeCount - 1 - place : place];
        part = NSIntersectionRange(part, range);
        for (NSUInteger index = 0; index < part.length && !stop; index++)
            block(part.location + (options & NSEnumerationReverse ? part.length - 1 - index : index), &stop);
    }
}
- (void)enumerateIndexesWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(NSUInteger, BOOL *))block {
    [self enumerateIndexesInRange:NSMakeRange(0, NSNotFound) options:options usingBlock:block];
}
- (void)enumerateIndexesUsingBlock:(void (^)(NSUInteger, BOOL *))block {
    [self enumerateIndexesWithOptions:0 usingBlock:block];
}
- (NSUInteger)indexPassingTest:(BOOL (^)(NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    __block NSUInteger found = NSNotFound;
    [self enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        if (!test(index, stop)) return;
        found = index;
        *stop = YES;
    }];
    return found;
}
- (NSIndexSet *)indexesPassingTest:(BOOL (^)(NSUInteger, BOOL *))test {
    CHECK(test, "there is no test");
    NSMutableIndexSet *found = [NSMutableIndexSet indexSet];
    [self enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        if (test(index, stop)) [found addIndex:index];
    }];
    return found;
}
- (void)enumerateRangesWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(NSRange, BOOL *))block {
    CHECK(block, "there is no block");
    BOOL stop = NO;
    NSIndexSet *set = [[[NSIndexSet alloc] initWithIndexSet:self] autorelease];
    for (NSUInteger place = 0; place < set->_rangeCount && !stop; place++)
        block(set->_ranges[options & NSEnumerationReverse ? set->_rangeCount - 1 - place : place], &stop);
}
- (void)enumerateRangesUsingBlock:(void (^)(NSRange, BOOL *))block {
    [self enumerateRangesWithOptions:0 usingBlock:block];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
// Ranges as numbers of seven bits a byte, the lowest first.
static void add_number(NSMutableData *data, NSUInteger value) {
    do {
        uint8_t byte = (value & 0x7f) | (value > 0x7f ? 0x80 : 0);
        [data appendBytes:&byte length:1];
        value >>= 7;
    } while (value);
}
static BOOL next_number(const uint8_t **at, const uint8_t *end, NSUInteger *value) {
    *value = 0;
    for (int shift = 0; *at < end && shift < 64; shift += 7) {
        uint8_t byte = *(*at)++;
        *value |= (NSUInteger)(byte & 0x7f) << shift;
        if (!(byte & 0x80)) return YES;
    }
    return NO;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:(NSInteger)_rangeCount forKey:@"NSRangeCount"];
    if (_rangeCount == 1) {
        [coder encodeInteger:(NSInteger)_ranges[0].location forKey:@"NSLocation"];
        [coder encodeInteger:(NSInteger)_ranges[0].length forKey:@"NSLength"];
    } else if (_rangeCount) {
        NSMutableData *data = [NSMutableData data];
        for (NSUInteger one = 0; one < _rangeCount; one++) {
            add_number(data, _ranges[one].location);
            add_number(data, _ranges[one].length);
        }
        [coder encodeObject:[[data copy] autorelease] forKey:@"NSRangeData"];
    }
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSInteger count = [coder decodeIntegerForKey:@"NSRangeCount"];
    NSMutableIndexSet *all = [NSMutableIndexSet indexSet];
    if (count == 1) {
        [all addIndexesInRange:NSMakeRange((NSUInteger)[coder decodeIntegerForKey:@"NSLocation"],
                                           (NSUInteger)[coder decodeIntegerForKey:@"NSLength"])];
    } else if (count) {
        NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"NSRangeData"];
        const uint8_t *at = [data bytes], *end = at + [data length];
        NSRange range;
        while (next_number(&at, end, &range.location) && next_number(&at, end, &range.length))
            [all addIndexesInRange:range];
    }
    return [self initWithIndexSet:all];
}
@end

#pragma mark Changing

@implementation NSMutableIndexSet
- (id)copyWithZone:(NSZone *)zone {
    return [[NSIndexSet alloc] initWithIndexSet:self];
}

// Puts ranges in the place of others.
static void put(NSMutableIndexSet *set, NSUInteger place, NSUInteger gone, const NSRange *ranges, NSUInteger count) {
    NSUInteger after = set->_rangeCount - place - gone;
    if (count > gone) set->_ranges = realloc(set->_ranges, (set->_rangeCount + count - gone) * sizeof(NSRange));
    memmove(set->_ranges + place + count, set->_ranges + place + gone, after * sizeof(NSRange));
    memcpy(set->_ranges + place, ranges, count * sizeof(NSRange));
    set->_rangeCount += count - gone;
}

- (void)addIndexesInRange:(NSRange)range {
    CHECK(range.length <= NSNotFound && range.location <= NSNotFound - range.length,
          "the range is beyond the last index");
    if (!range.length) return;
    // A range that ends where this one starts becomes one with it.
    NSUInteger place = range.location ? from(self, range.location - 1) : 0, gone = 0;
    for (; place + gone < _rangeCount && _ranges[place + gone].location <= NSMaxRange(range); gone++) {
        _count -= _ranges[place + gone].length;
        range = NSUnionRange(range, _ranges[place + gone]);
    }
    put(self, place, gone, &range, 1);
    _count += range.length;
}
- (void)removeIndexesInRange:(NSRange)range {
    NSUInteger place = from(self, range.location), gone = 0, left = 0;
    NSRange rest[2];
    for (; place + gone < _rangeCount && _ranges[place + gone].location < NSMaxRange(range); gone++) {
        NSRange one = _ranges[place + gone];
        _count -= NSIntersectionRange(one, range).length;
        if (one.location < range.location) rest[left++] = NSMakeRange(one.location, range.location - one.location);
        if (NSMaxRange(one) > NSMaxRange(range))
            rest[left++] = NSMakeRange(NSMaxRange(range), NSMaxRange(one) - NSMaxRange(range));
    }
    if (gone) put(self, place, gone, rest, left);
}
- (void)addIndex:(NSUInteger)value {
    [self addIndexesInRange:NSMakeRange(value, 1)];
}
- (void)removeIndex:(NSUInteger)value {
    [self removeIndexesInRange:NSMakeRange(value, 1)];
}
- (void)addIndexes:(NSIndexSet *)set {
    [set enumerateRangesUsingBlock:^(NSRange range, BOOL *stop) { [self addIndexesInRange:range]; }];
}
- (void)removeIndexes:(NSIndexSet *)set {
    [set enumerateRangesUsingBlock:^(NSRange range, BOOL *stop) { [self removeIndexesInRange:range]; }];
}
- (void)removeAllIndexes {
    _count = _rangeCount = 0;
}
- (void)shiftIndexesStartingAtIndex:(NSUInteger)index by:(NSInteger)delta {
    NSUInteger last = [self lastIndex];
    if (!delta || last == NSNotFound || last < index) return;
    NSRange moved = NSMakeRange(index, last + 1 - index);
    NSMutableIndexSet *parts = [NSMutableIndexSet indexSet];
    for (NSUInteger place = from(self, index); place < _rangeCount; place++) {
        NSRange one = NSIntersectionRange(_ranges[place], moved);
        [parts addIndexesInRange:NSMakeRange(one.location + (NSUInteger)delta, one.length)];
    }
    // Those that are moved over are gone.
    if (delta < 0) moved = NSMakeRange(index + (NSUInteger)delta, last + 1 - index - (NSUInteger)delta);
    [self removeIndexesInRange:moved];
    [self addIndexes:parts];
}
@end
