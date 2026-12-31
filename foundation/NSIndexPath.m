// SPDX-License-Identifier: Apache-2.0
// The way to something in a tree, as the place that is taken at every branch.
#import "coder.h"

@implementation NSIndexPath
+ (instancetype)indexPathWithIndex:(NSUInteger)index {
    return [[[self alloc] initWithIndex:index] autorelease];
}
+ (instancetype)indexPathWithIndexes:(const NSUInteger[])indexes length:(NSUInteger)length {
    return [[[self alloc] initWithIndexes:indexes length:length] autorelease];
}
- (instancetype)init {
    return [self initWithIndexes:NULL length:0];
}
- (instancetype)initWithIndex:(NSUInteger)index {
    return [self initWithIndexes:&index length:1];
}
- (instancetype)initWithIndexes:(const NSUInteger[])indexes length:(NSUInteger)length {
    CHECK(indexes || !length, "there are no indexes");
    if ((self = [super init])) {
        _length = length;
        _indexes = malloc((length + 1) * sizeof(NSUInteger));
        if (length) memcpy(_indexes, indexes, length * sizeof(NSUInteger));
    }
    return self;
}
- (void)dealloc {
    free(_indexes);
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSIndexPath *)indexPathByAddingIndex:(NSUInteger)index {
    NSIndexPath *longer = [[[NSIndexPath alloc] initWithIndexes:_indexes length:_length] autorelease];
    // There is always room for one more.
    longer->_indexes[_length] = index;
    longer->_indexes = reallocf(longer->_indexes, (_length + 2) * sizeof(NSUInteger));
    longer->_length++;
    return longer;
}
- (NSIndexPath *)indexPathByRemovingLastIndex {
    return [NSIndexPath indexPathWithIndexes:_indexes length:_length ? _length - 1 : 0];
}
- (NSUInteger)indexAtPosition:(NSUInteger)position {
    return position < _length ? _indexes[position] : NSNotFound;
}
- (NSUInteger)length {
    return _length;
}
- (void)getIndexes:(NSUInteger *)indexes range:(NSRange)range {
    CHECK_RANGE(range, _length);
    memcpy(indexes, _indexes + range.location, range.length * sizeof(NSUInteger));
}
- (void)getIndexes:(NSUInteger *)indexes {
    [self getIndexes:indexes range:NSMakeRange(0, _length)];
}
- (NSComparisonResult)compare:(NSIndexPath *)other {
    CHECK(other, "there is nothing to compare with");
    NSUInteger length = [other length];
    for (NSUInteger at = 0; at < _length && at < length; at++) {
        NSUInteger its = [other indexAtPosition:at];
        if (_indexes[at] != its) return _indexes[at] < its ? NSOrderedAscending : NSOrderedDescending;
    }
    return _length < length ? NSOrderedAscending : _length > length ? NSOrderedDescending : NSOrderedSame;
}
- (NSUInteger)hash {
    NSUInteger hash = _length;
    for (NSUInteger at = 0; at < _length; at++) hash = hash * 31 + _indexes[at];
    return hash;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSIndexPath class]] && [self compare:object] == NSOrderedSame);
}
- (NSString *)description {
    NSMutableString *text = [NSMutableString stringWithFormat:@"<%@: %p> {length = %lu, path = ", [self class], self,
                                                              _length];
    for (NSUInteger at = 0; at < _length; at++) [text appendFormat:at ? @" - %lu" : @"%lu", _indexes[at]];
    [text appendString:@"}"];
    return text;
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:(NSInteger)_length forKey:@"NSIndexPathLength"];
    if (_length == 1) return [coder encodeInteger:(NSInteger)_indexes[0] forKey:@"NSIndexPathValue"];
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger at = 0; at < _length; at++) _NSAppendNumber(data, _indexes[at]);
    [coder encodeObject:[[data copy] autorelease] forKey:@"NSIndexPathData"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ([coder decodeIntegerForKey:@"NSIndexPathLength"] == 1)
        return [self initWithIndex:(NSUInteger)[coder decodeIntegerForKey:@"NSIndexPathValue"]];
    NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"NSIndexPathData"];
    const uint8_t *next = [data bytes], *end = next + [data length];
    // A number has a byte at least.
    NSUInteger *indexes = malloc(([data length] + 1) * sizeof(NSUInteger)), length = 0;
    while (_NSNextNumber(&next, end, &indexes[length])) length++;
    self = [self initWithIndexes:indexes length:length];
    free(indexes);
    return self;
}
@end
