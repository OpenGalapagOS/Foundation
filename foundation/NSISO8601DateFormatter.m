// SPDX-License-Identifier: Apache-2.0
// Dates as computers write them to each other.
#import "coder.h"

@implementation NSISO8601DateFormatter
- (instancetype)init {
    if ((self = [super init])) {
        _formatOptions = NSISO8601DateFormatWithInternetDateTime;
        _timeZone = [[NSTimeZone timeZoneForSecondsFromGMT:0] copy];
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    NSISO8601DateFormatter *copy = [super copyWithZone:zone];
    [copy setTimeZone:[self timeZone]];
    [copy setFormatOptions:[self formatOptions]];
    return copy;
}
- (void)dealloc {
    if (_formatter) CFRelease(_formatter);
    [_timeZone release];
    [super dealloc];
}

// Another thread may use the one that was made before, so each use holds it.
- (CFDateFormatterRef)_held {
    @synchronized(self) {
        if (!_formatter) {
            _formatter = CFDateFormatterCreateISO8601Formatter(NULL, _formatOptions);
            CFDateFormatterSetProperty(_formatter, kCFDateFormatterTimeZone, _timeZone);
        }
        return (CFDateFormatterRef)CFRetain(_formatter);
    }
}
- (void)_forget {
    if (_formatter) CFRelease(_formatter);
    _formatter = NULL;
}
- (NSTimeZone *)timeZone {
    @synchronized(self) {
        return [[_timeZone retain] autorelease];
    }
}
- (void)setTimeZone:(NSTimeZone *)zone {
    @synchronized(self) {
        [_timeZone autorelease];
        _timeZone = zone ? [zone copy] : [[NSTimeZone timeZoneForSecondsFromGMT:0] retain];
        [self _forget];
    }
}
- (NSISO8601DateFormatOptions)formatOptions {
    return _formatOptions;
}
- (void)setFormatOptions:(NSISO8601DateFormatOptions)options {
    @synchronized(self) {
        _formatOptions = options;
        [self _forget];
    }
}

- (NSString *)stringFromDate:(NSDate *)date {
    CHECK(date, "there is no date");
    CFDateFormatterRef formatter = [self _held];
    CFStringRef string = CFDateFormatterCreateStringWithDate(NULL, formatter, (CFDateRef)date);
    CFRelease(formatter);
    return [(id)string autorelease];
}
- (NSDate *)dateFromString:(NSString *)string {
    CHECK(string, "there is no string");
    CFDateFormatterRef formatter = [self _held];
    CFDateRef date = CFDateFormatterCreateDateFromString(NULL, formatter, (CFStringRef)string, NULL);
    CFRelease(formatter);
    return [(id)date autorelease];
}
+ (NSString *)stringFromDate:(NSDate *)date
                    timeZone:(NSTimeZone *)zone
               formatOptions:(NSISO8601DateFormatOptions)options {
    NSISO8601DateFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setTimeZone:zone];
    [formatter setFormatOptions:options];
    return [formatter stringFromDate:date];
}
- (NSString *)stringForObjectValue:(id)object {
    return [object isKindOfClass:[NSDate class]] ? [self stringFromDate:object] : nil;
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    NSDate *date = [self dateFromString:string];
    if (error) *error = date ? nil : @"Formatting error.";
    if (object && date) *object = date;
    return date != nil;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:[self timeZone] forKey:@"NS.timeZone"];
    [coder encodeInteger:(NSInteger)_formatOptions forKey:@"NS.formatOptions"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [self init])) return nil;
    [self setTimeZone:[coder decodeObjectOfClass:[NSTimeZone class] forKey:@"NS.timeZone"]];
    [self setFormatOptions:(NSISO8601DateFormatOptions)[coder decodeIntegerForKey:@"NS.formatOptions"]];
    return self;
}
@end
