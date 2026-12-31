// SPDX-License-Identifier: Apache-2.0
// By what objects are put in order.
#import "coder.h"
#include <objc/message.h>

@implementation NSSortDescriptor
- (instancetype)initWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector {
    if ((self = [super init])) {
        _key = [key copy];
        _ascending = ascending;
        _selector = selector ? selector : @selector(compare:);
    }
    return self;
}
- (instancetype)initWithKey:(NSString *)key ascending:(BOOL)ascending {
    return [self initWithKey:key ascending:ascending selector:@selector(compare:)];
}
- (instancetype)initWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator {
    CHECK(comparator, "there is no block that compares");
    if ((self = [super init])) {
        _key = [key copy];
        _ascending = ascending;
        _comparator = [comparator copy];
    }
    return self;
}
+ (instancetype)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending {
    return [[[self alloc] initWithKey:key ascending:ascending] autorelease];
}
+ (instancetype)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector {
    return [[[self alloc] initWithKey:key ascending:ascending selector:selector] autorelease];
}
+ (instancetype)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator {
    return [[[self alloc] initWithKey:key ascending:ascending comparator:comparator] autorelease];
}
- (void)dealloc {
    [_key release];
    [_comparator release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSString *)key {
    return _key;
}
- (BOOL)ascending {
    return _ascending;
}
- (SEL)selector {
    return _selector;
}
- (NSComparator)comparator {
    if (_comparator) return _comparator;
    SEL selector = _selector;
    return [[^NSComparisonResult(id one, id other) {
        return ((NSComparisonResult(*)(id, SEL, id))objc_msgSend)(one, selector, other);
    } copy] autorelease];
}
- (NSComparisonResult)compareObject:(id)one toObject:(id)other {
    CHECK(!_isHeld, "it came from an archive, and allowEvaluation was not called");
    if (_key) {
        one = [one valueForKeyPath:_key];
        other = [other valueForKeyPath:_key];
    }
    // Nothing comes before everything.
    NSComparisonResult result;
    if (!one || !other)
        result = one ? NSOrderedDescending : other ? NSOrderedAscending : NSOrderedSame;
    else if (_comparator)
        result = _comparator(one, other);
    else
        result = ((NSComparisonResult(*)(id, SEL, id))objc_msgSend)(one, _selector, other);
    return _ascending ? result : -result;
}
- (id)reversedSortDescriptor {
    if (_comparator)
        return [[[[self class] alloc] initWithKey:_key ascending:!_ascending comparator:_comparator] autorelease];
    return [[[[self class] alloc] initWithKey:_key ascending:!_ascending selector:_selector] autorelease];
}
- (NSUInteger)hash {
    return [_key hash] + _ascending;
}
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (![other isKindOfClass:[NSSortDescriptor class]]) return NO;
    NSSortDescriptor *its = other;
    return _ascending == its->_ascending && _selector == its->_selector && _comparator == its->_comparator &&
           (_key == its->_key || [_key isEqual:its->_key]);
}
- (NSString *)description {
    return [NSString stringWithFormat:@"(%@, %@, %s)", _key, _ascending ? @"ascending" : @"descending",
                                      _selector ? sel_getName(_selector) : "block"];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    CHECK(!_comparator, "a block can not be written down");
    [coder encodeObject:_key forKey:@"NSKey"];
    [coder encodeBool:_ascending forKey:@"NSAscending"];
    [coder encodeObject:NSStringFromSelector(_selector) forKey:@"NSSelector"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *key = [coder decodeObjectOfClass:[NSString class] forKey:@"NSKey"];
    NSString *selector = [coder decodeObjectOfClass:[NSString class] forKey:@"NSSelector"];
    self = [self initWithKey:key
                   ascending:[coder decodeBoolForKey:@"NSAscending"]
                    selector:selector ? NSSelectorFromString(selector) : NULL];
    // It sends any message that the data names, so someone has to say first that it may.
    _isHeld = [coder requiresSecureCoding];
    return self;
}
- (void)allowEvaluation {
    _isHeld = NO;
}
@end

static NSComparator by(NSArray *descriptors) {
    return [[^NSComparisonResult(id one, id other) {
        for (NSSortDescriptor *its in descriptors) {
            NSComparisonResult result = [its compareObject:one toObject:other];
            if (result) return result;
        }
        return NSOrderedSame;
    } copy] autorelease];
}
@implementation NSArray (NSSortDescriptorSorting)
- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)descriptors {
    return [self sortedArrayWithOptions:NSSortStable usingComparator:by(descriptors)];
}
@end
@implementation NSSet (NSSortDescriptorSorting)
- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)descriptors {
    return [[self allObjects] sortedArrayUsingDescriptors:descriptors];
}
@end
@implementation NSOrderedSet (NSKeyValueSorting)
- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)descriptors {
    return [[self array] sortedArrayUsingDescriptors:descriptors];
}
@end
@implementation NSMutableArray (NSSortDescriptorSorting)
- (void)sortUsingDescriptors:(NSArray *)descriptors {
    [self sortWithOptions:NSSortStable usingComparator:by(descriptors)];
}
@end
@implementation NSMutableOrderedSet (NSKeyValueSorting)
- (void)sortUsingDescriptors:(NSArray *)descriptors {
    [self sortWithOptions:NSSortStable usingComparator:by(descriptors)];
}
@end
