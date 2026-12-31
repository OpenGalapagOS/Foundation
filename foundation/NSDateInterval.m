// SPDX-License-Identifier: Apache-2.0
// The time from one date to another.
#import "coder.h"

@implementation NSDateInterval
- (instancetype)init {
    return [self initWithStartDate:[NSDate date] duration:0];
}
- (instancetype)initWithStartDate:(NSDate *)start duration:(NSTimeInterval)duration {
    CHECK(start, "there is no start");
    CHECK(duration >= 0, "it ends before it starts");
    if ((self = [super init])) {
        _start = [start copy];
        _duration = duration;
    }
    return self;
}
- (instancetype)initWithStartDate:(NSDate *)start endDate:(NSDate *)end {
    CHECK(end, "there is no end");
    return [self initWithStartDate:start duration:[end timeIntervalSinceDate:start]];
}
- (void)dealloc {
    [_start release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSDate *)startDate {
    return _start;
}
- (NSDate *)endDate {
    return [_start dateByAddingTimeInterval:_duration];
}
- (NSTimeInterval)duration {
    return _duration;
}

- (NSUInteger)hash {
    return [_start hash] ^ (NSUInteger)_duration;
}
- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[NSDateInterval class]] && [self isEqualToDateInterval:object];
}
- (BOOL)isEqualToDateInterval:(NSDateInterval *)interval {
    return interval && [[self startDate] isEqualToDate:[interval startDate]] && [self duration] == [interval duration];
}
- (NSComparisonResult)compare:(NSDateInterval *)interval {
    NSComparisonResult result = [[self startDate] compare:[interval startDate]];
    if (result != NSOrderedSame) return result;
    NSTimeInterval more = [self duration] - [interval duration];
    return more < 0 ? NSOrderedAscending : more > 0 ? NSOrderedDescending : NSOrderedSame;
}
- (BOOL)containsDate:(NSDate *)date {
    NSTimeInterval after = [date timeIntervalSinceDate:[self startDate]];
    return after >= 0 && after <= [self duration];
}
- (BOOL)intersectsDateInterval:(NSDateInterval *)interval {
    return [self containsDate:[interval startDate]] || [interval containsDate:[self startDate]];
}
- (NSDateInterval *)intersectionWithDateInterval:(NSDateInterval *)interval {
    if (![self intersectsDateInterval:interval]) return nil;
    NSDate *start = [[self startDate] laterDate:[interval startDate]],
           *end = [[self endDate] earlierDate:[interval endDate]];
    return [[[NSDateInterval alloc] initWithStartDate:start endDate:end] autorelease];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p> (Start Date) %@ + (Duration) %f seconds = (End Date) %@", [self class],
                                      self, [self startDate], [self duration], [self endDate]];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_start forKey:@"NS.startDate"];
    [coder encodeDouble:_duration forKey:@"NS.duration"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSDate *start = [coder decodeObjectOfClass:[NSDate class] forKey:@"NS.startDate"];
    double duration = [coder decodeDoubleForKey:@"NS.duration"];
    if (start && duration >= 0) return [self initWithStartDate:start duration:duration];
    [self release];
    return nil;
}
@end
